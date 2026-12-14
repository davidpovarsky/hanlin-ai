package main

import (
	"bytes"
	"crypto/sha256"
	"debug/buildinfo"
	"encoding/hex"
	"go/build"
	"log"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"slices"
	"strings"
	"sync"
	"sync/atomic"
	"text/template"

	_ "github.com/sagernet/gomobile"
	"github.com/sagernet/sing/common"
	E "github.com/sagernet/sing/common/exceptions"
	"github.com/swipt-automation/SwiptermKit/internal/artifact"
	"github.com/swipt-automation/SwiptermKit/internal/elf2macho"
	"github.com/swipt-automation/SwiptermKit/internal/tool"

	"golang.org/x/sync/errgroup"
)

const (
	gomobileModule = "github.com/sagernet/gomobile"
	iosVersion     = "15.0"
	macOSVersion   = "14.0"
	frameworkName  = "LibSwipterm"
	buildPath      = "build"
	gomobilePath   = buildPath + "/gomobile/" + frameworkName + ".xcframework"
	slicesPath     = buildPath + "/frameworks"
)

type platform struct {
	sdk               string
	target            string
	cpu               string
	kernel            elf2macho.Platform
	slice             string
	bundlePlatform    string
	minimumVersionKey string
	minimumVersion    string
	versioned         bool
}

var platforms = []platform{
	{
		sdk:               "macosx",
		target:            "arm64-apple-macos" + macOSVersion,
		cpu:               "apple-m1",
		kernel:            elf2macho.PlatformMacOS,
		slice:             "macos-arm64",
		bundlePlatform:    "MacOSX",
		minimumVersionKey: "LSMinimumSystemVersion",
		minimumVersion:    macOSVersion,
		versioned:         true,
	},
	{
		sdk:               "iphoneos",
		target:            "arm64-apple-ios" + iosVersion,
		cpu:               "apple-a7",
		kernel:            elf2macho.PlatformIOS,
		slice:             "ios-arm64",
		bundlePlatform:    "iPhoneOS",
		minimumVersionKey: "MinimumOSVersion",
		minimumVersion:    iosVersion,
	},
	{
		sdk:               "iphonesimulator",
		target:            "arm64-apple-ios" + iosVersion + "-simulator",
		cpu:               "apple-m1",
		kernel:            elf2macho.PlatformIOSSimulator,
		slice:             "ios-arm64-simulator",
		bundlePlatform:    "iPhoneSimulator",
		minimumVersionKey: "MinimumOSVersion",
		minimumVersion:    iosVersion,
	},
}

var infoPlist = template.Must(template.New("Info.plist").Parse(`<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>en</string>
	<key>CFBundleExecutable</key>
	<string>{{.Name}}</string>
	<key>CFBundleIdentifier</key>
	<string>io.swipt.{{.Name}}</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>{{.Name}}</string>
	<key>CFBundlePackageType</key>
	<string>FMWK</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0</string>
	<key>CFBundleSupportedPlatforms</key>
	<array>
		<string>{{.Platform}}</string>
	</array>
	<key>CFBundleVersion</key>
	<string>1</string>
	<key>{{.MinimumVersionKey}}</key>
	<string>{{.MinimumVersion}}</string>
</dict>
</plist>
`))

type fileHasher struct {
	access  sync.Mutex
	digests map[string]string
}

func newFileHasher() *fileHasher {
	return &fileHasher{digests: make(map[string]string)}
}

func (h *fileHasher) sum(path string) (string, error) {
	h.access.Lock()
	cached, ok := h.digests[path]
	h.access.Unlock()
	if ok {
		return cached, nil
	}
	data, err := os.ReadFile(path)
	if err != nil {
		return "", err
	}
	sum := sha256.Sum256(data)
	encoded := hex.EncodeToString(sum[:])
	h.access.Lock()
	h.digests[path] = encoded
	h.access.Unlock()
	return encoded, nil
}

func main() {
	err := os.RemoveAll(slicesPath)
	if err != nil {
		log.Fatal(err)
	}
	var setupGroup errgroup.Group
	setupGroup.Go(prepareInputs)
	setupGroup.Go(installGomobile)
	err = setupGroup.Wait()
	if err != nil {
		log.Fatal(err)
	}
	var buildGroup errgroup.Group
	buildGroup.Go(func() error {
		err := buildLibraries()
		if err != nil {
			return err
		}
		err = bind()
		if err != nil {
			return err
		}
		return assemble()
	})
	buildGroup.Go(buildKernel)
	err = buildGroup.Wait()
	if err != nil {
		log.Fatal(err)
	}
}

func prepareInputs() error {
	var group errgroup.Group
	group.Go(func() error {
		return tool.Run(exec.Command("python3", "Tools/gen_a64/generate.py"))
	})
	for _, input := range []struct {
		artifact  artifact.Artifact
		name      string
		directory string
	}{
		{artifact.Guest, "initramfs.cpio.gz", buildPath},
		{artifact.Kernel, "vmlinux", buildPath},
		{artifact.Kernel, "host.h", buildPath + "/asm"},
		{artifact.Kernel, "modules.cpio", buildPath},
	} {
		group.Go(func() error {
			path := filepath.Join(input.directory, input.name)
			if _, err := os.Stat(path); err == nil {
				return nil
			}
			tag, err := input.artifact.Tag()
			if err != nil {
				return err
			}
			err = tool.Run(exec.Command("gh", "release", "download", tag, "--pattern", input.name, "--dir", input.directory))
			if err != nil {
				return E.Cause(err, "missing ", path, " and download ", tag, " failed")
			}
			return nil
		})
	}
	err := group.Wait()
	if err != nil {
		return err
	}
	const initramfsAsm = ".section __DATA,__const\n.globl _swipterm_initramfs\n.balign 8\n_swipterm_initramfs:\n.incbin \"build/initramfs.cpio.gz\"\n.globl _swipterm_initramfs_end\n_swipterm_initramfs_end:\n"
	asmPath := filepath.Join(buildPath, "initramfs.S")
	existing, err := os.ReadFile(asmPath)
	if err == nil && string(existing) == initramfsAsm {
		return nil
	}
	err = os.MkdirAll(buildPath, 0o755)
	if err != nil {
		return err
	}
	return os.WriteFile(asmPath, []byte(initramfsAsm), 0o644)
}

func installGomobile() error {
	info, loaded := debug.ReadBuildInfo()
	if !loaded {
		return E.New("missing build info")
	}
	module := common.Find(info.Deps, func(module *debug.Module) bool {
		return module.Path == gomobileModule
	})
	if module == nil {
		return E.New("missing ", gomobileModule, " in build info")
	}
	binDirectory := gomobileBinDirectory()
	var missingTools []string
	for _, tool := range []string{"gomobile", "gobind"} {
		info, err := buildinfo.ReadFile(filepath.Join(binDirectory, tool))
		if err != nil || info.Path != gomobileModule+"/cmd/"+tool || info.Main.Path != gomobileModule || info.Main.Version != module.Version {
			missingTools = append(missingTools, tool)
		}
	}
	if len(missingTools) == 0 {
		return nil
	}
	install := exec.Command("go", append([]string{"install", "-v"}, common.Map(missingTools, func(tool string) string {
		return gomobileModule + "/cmd/" + tool + "@" + module.Version
	})...)...)
	install.Env = append(os.Environ(), "GOBIN="+binDirectory)
	return tool.Run(install)
}

func gomobileBinDirectory() string {
	return filepath.Join(filepath.SplitList(build.Default.GOPATH)[0], "bin")
}

func buildLibraries() error {
	sources, err := glob("VMM/board/*.c", "VMM/cpu/*.c", "VMM/host/*.c", "VMM/mmu/*.c", "VMM/virtio/*.c", "VMM/cpu/cpu_fast_arm64.S")
	if err != nil {
		return err
	}
	zstdSources, err := glob("VMM/deps/zstd/lib/common/*.c", "VMM/deps/zstd/lib/decompress/*.c")
	if err != nil {
		return err
	}
	xzSources, err := glob("VMM/deps/xz/src/common/*.c", "VMM/deps/xz/src/liblzma/*/*.c")
	if err != nil {
		return err
	}
	clang, err := tool.Output(exec.Command("xcrun", "--find", "clang"))
	if err != nil {
		return err
	}
	libtool, err := tool.Output(exec.Command("xcrun", "--find", "libtool"))
	if err != nil {
		return err
	}
	statistics := "-UCPU_STATS"
	if os.Getenv("SWIPTERM_CPU_STATS") == "1" {
		statistics = "-DCPU_STATS"
	}
	hasher := newFileHasher()
	initramfsSum, err := hasher.sum(filepath.Join(buildPath, "initramfs.cpio.gz"))
	if err != nil {
		return err
	}
	var group errgroup.Group
	group.SetLimit(runtime.NumCPU())
	objects := make([][]string, len(platforms))
	rebuilt := make([]atomic.Bool, len(platforms))
	for index, platform := range platforms {
		sdkPath, err := tool.Output(exec.Command("xcrun", "--sdk", platform.sdk, "--show-sdk-path"))
		if err != nil {
			return err
		}
		sdkVersion, err := tool.Output(exec.Command("xcrun", "--sdk", platform.sdk, "--show-sdk-version"))
		if err != nil {
			return err
		}
		portableBase := []string{
			"-target", platform.target, "-mcpu=" + platform.cpu, "-O3", "-g", "-fno-common",
			"-Ibuild", "-IVMM/include/CSwiptermKit", "-IVMM/deps/zstd/lib", "-IVMM/deps/zstd/lib/common", "-IVMM/deps/xz/src/liblzma/api",
			"-DZSTD_LEGACY_SUPPORT=0", "-DXXH_NAMESPACE=swipterm_zstd_", statistics,
		}
		vmmPortable := append(slices.Clone(portableBase), "-std=gnu2x", "-Wall", "-Wextra", "-Werror")
		zstdPortable := append(slices.Clone(portableBase), "-std=gnu11", "-w")
		xzPortable := append(slices.Clone(portableBase), "-std=gnu11", "-w", "-fvisibility=hidden", "-DHAVE_CONFIG_H", "-DNDEBUG",
			"-IVMM/deps/xz", "-IVMM/deps/xz/src/common", "-IVMM/deps/xz/src/liblzma/common", "-IVMM/deps/xz/src/liblzma/check",
			"-IVMM/deps/xz/src/liblzma/lz", "-IVMM/deps/xz/src/liblzma/rangecoder", "-IVMM/deps/xz/src/liblzma/lzma",
			"-IVMM/deps/xz/src/liblzma/delta", "-IVMM/deps/xz/src/liblzma/simple",
		)
		for _, unit := range []struct{ sources, portable []string }{
			{sources, vmmPortable},
			{zstdSources, zstdPortable},
			{xzSources, xzPortable},
		} {
			compileArgs := append(slices.Clone(unit.portable), "-isysroot", sdkPath)
			signature := sdkVersion + "\n" + strings.Join(unit.portable, " ")
			for _, source := range unit.sources {
				object := filepath.Join(buildPath, platform.sdk, source+".o")
				objects[index] = append(objects[index], object)
				if objectUpToDate(object, signature, hasher) {
					continue
				}
				rebuilt[index].Store(true)
				group.Go(func() error {
					err := os.MkdirAll(filepath.Dir(object), 0o755)
					if err != nil {
						return err
					}
					err = tool.Run(exec.Command(clang, append(slices.Clone(compileArgs), "-MMD", "-MP", "-c", source, "-o", object)...))
					if err != nil {
						return err
					}
					return writeObjectStamp(object, signature, hasher)
				})
			}
		}
		initramfsObj := filepath.Join(buildPath, platform.sdk, "initramfs.o")
		initramfsStamp := filepath.Join(buildPath, platform.sdk, "initramfs.sha256")
		initramfsKey := sdkVersion + ":" + platform.target + ":" + initramfsSum
		objects[index] = append(objects[index], initramfsObj)
		if _, err := os.Stat(initramfsObj); err != nil || readString(initramfsStamp) != initramfsKey {
			rebuilt[index].Store(true)
			target := platform.target
			group.Go(func() error {
				err := os.MkdirAll(filepath.Dir(initramfsObj), 0o755)
				if err != nil {
					return err
				}
				err = tool.Run(exec.Command(clang, "-target", target, "-isysroot", sdkPath, "-c", filepath.Join(buildPath, "initramfs.S"), "-o", initramfsObj))
				if err != nil {
					return err
				}
				return os.WriteFile(initramfsStamp, []byte(initramfsKey), 0o644)
			})
		}
	}
	err = group.Wait()
	if err != nil {
		return err
	}
	var archiveGroup errgroup.Group
	for index, platform := range platforms {
		library := filepath.Join(buildPath, platform.sdk, "libvmm.a")
		if _, err := os.Stat(library); err == nil && !rebuilt[index].Load() {
			continue
		}
		archiveGroup.Go(func() error {
			os.Remove(library)
			return tool.Run(exec.Command(libtool, append([]string{"-static", "-no_warning_for_no_symbols", "-o", library}, objects[index]...)...))
		})
	}
	return archiveGroup.Wait()
}

func glob(patterns ...string) ([]string, error) {
	var matches []string
	for _, pattern := range patterns {
		patternMatches, err := filepath.Glob(pattern)
		if err != nil {
			return nil, err
		}
		matches = append(matches, patternMatches...)
	}
	return matches, nil
}

func readString(path string) string {
	data, err := os.ReadFile(path)
	if err != nil {
		return ""
	}
	return string(data)
}

func objectDigest(object string, signature string, hasher *fileHasher) (string, bool) {
	dependencies, err := os.ReadFile(strings.TrimSuffix(object, ".o") + ".d")
	if err != nil {
		return "", false
	}
	rule, _, _ := strings.Cut(strings.ReplaceAll(string(dependencies), "\\\n", " "), "\n")
	_, prerequisites, found := strings.Cut(rule, ":")
	if !found {
		return "", false
	}
	digest := sha256.New()
	digest.Write([]byte(signature))
	digest.Write([]byte{0})
	for path := range strings.FieldsSeq(prerequisites) {
		sum, err := hasher.sum(path)
		if err != nil {
			return "", false
		}
		digest.Write([]byte(path))
		digest.Write([]byte{'='})
		digest.Write([]byte(sum))
		digest.Write([]byte{'\n'})
	}
	return hex.EncodeToString(digest.Sum(nil)), true
}

func objectUpToDate(object string, signature string, hasher *fileHasher) bool {
	if _, err := os.Stat(object); err != nil {
		return false
	}
	saved := readString(strings.TrimSuffix(object, ".o") + ".sha256")
	if saved == "" {
		return false
	}
	current, ok := objectDigest(object, signature, hasher)
	return ok && current == saved
}

func writeObjectStamp(object string, signature string, hasher *fileHasher) error {
	current, ok := objectDigest(object, signature, hasher)
	if !ok {
		return E.New("missing dependency digest for ", object)
	}
	return os.WriteFile(strings.TrimSuffix(object, ".o")+".sha256", []byte(current), 0o644)
}

func bind() error {
	err := os.RemoveAll(gomobilePath)
	if err == nil {
		err = os.MkdirAll(filepath.Dir(gomobilePath), 0o755)
	}
	if err != nil {
		return err
	}
	binDirectory := gomobileBinDirectory()
	command := exec.Command(filepath.Join(binDirectory, "gomobile"),
		"bind",
		"-v",
		"-target", "ios/arm64,iossimulator/arm64,macos/arm64",
		"-iosversion", iosVersion,
		"-macosversion", macOSVersion,
		"-trimpath",
		"-buildvcs=false",
		"-ldflags", "-s -w -buildid= -checklinkname=0",
		"-o", gomobilePath,
		"./libswipterm",
	)
	command.Env = append(os.Environ(), "PATH="+binDirectory+string(os.PathListSeparator)+os.Getenv("PATH"))
	return tool.Run(command)
}

func assemble() error {
	frameworks := make([]string, len(platforms))
	var group errgroup.Group
	for index, platform := range platforms {
		group.Go(func() error {
			source := filepath.Join(gomobilePath, platform.slice, frameworkName+".framework", "Versions", "A")
			framework, err := createFramework(frameworkName, platform, []string{
				filepath.Join(source, frameworkName), filepath.Join(buildPath, platform.sdk, "libvmm.a"),
			}, func(contents string) error {
				for _, directory := range []string{"Headers", "Modules"} {
					err := os.CopyFS(filepath.Join(contents, directory), os.DirFS(filepath.Join(source, directory)))
					if err != nil {
						return err
					}
				}
				return nil
			})
			if err != nil {
				return err
			}
			frameworks[index] = framework
			return nil
		})
	}
	err := group.Wait()
	if err != nil {
		return err
	}
	return createXCFramework(frameworkName, frameworks)
}

// createFramework links objects into a static framework for platform under slicesPath, and lets
// populate add Headers and Modules to its contents directory.
func createFramework(name string, platform platform, objects []string, populate func(contents string) error) (string, error) {
	libtool, err := tool.Output(exec.Command("xcrun", "--find", "libtool"))
	if err != nil {
		return "", err
	}
	framework, err := filepath.Abs(filepath.Join(slicesPath, platform.slice, name+".framework"))
	if err != nil {
		return "", err
	}
	contents := framework
	resources := framework
	if platform.versioned {
		contents = filepath.Join(framework, "Versions", "A")
		resources = filepath.Join(contents, "Resources")
	}
	err = os.MkdirAll(resources, 0o755)
	if err != nil {
		return "", err
	}
	err = tool.Run(exec.Command(libtool, append([]string{"-static", "-no_warning_for_no_symbols", "-o", filepath.Join(contents, name)}, objects...)...))
	if err != nil {
		return "", err
	}
	err = populate(contents)
	if err != nil {
		return "", err
	}
	var plist bytes.Buffer
	err = infoPlist.Execute(&plist, map[string]string{
		"Name":              name,
		"Platform":          platform.bundlePlatform,
		"MinimumVersionKey": platform.minimumVersionKey,
		"MinimumVersion":    platform.minimumVersion,
	})
	if err != nil {
		return "", err
	}
	err = os.WriteFile(filepath.Join(resources, "Info.plist"), plist.Bytes(), 0o644)
	if err != nil {
		return "", err
	}
	if platform.versioned {
		err = os.Symlink("A", filepath.Join(framework, "Versions", "Current"))
		if err != nil {
			return "", err
		}
		for _, entry := range []string{name, "Headers", "Modules", "Resources"} {
			err = os.Symlink(filepath.Join("Versions", "Current", entry), filepath.Join(framework, entry))
			if err != nil {
				return "", err
			}
		}
	}
	return framework, nil
}

// createXCFramework writes Frameworks/<name>.xcframework and its release archive in buildPath.
func createXCFramework(name string, frameworks []string) error {
	output := "Frameworks/" + name + ".xcframework"
	archive := filepath.Join(buildPath, name+".xcframework.zip")
	err := os.RemoveAll(output)
	if err != nil {
		return err
	}
	arguments := []string{"-create-xcframework"}
	for _, framework := range frameworks {
		arguments = append(arguments, "-framework", framework)
	}
	err = tool.Run(exec.Command("xcodebuild", append(arguments, "-output", output)...))
	if err != nil {
		return err
	}
	err = os.RemoveAll(archive)
	if err != nil {
		return err
	}
	return tool.Run(exec.Command("ditto", "-c", "-k", "--norsrc", "--noextattr", "--keepParent", output, archive))
}
