package main

import (
	"cmp"
	"compress/gzip"
	"debug/elf"
	"encoding/binary"
	"io"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/sagernet/sing/common"
	E "github.com/sagernet/sing/common/exceptions"
	"github.com/swipt-automation/SwiptermKit/internal/cpio"
	"github.com/swipt-automation/SwiptermKit/internal/tool"

	"golang.org/x/sync/errgroup"
)

const (
	e2fsprogsVersion = "1.47.4"
	e2fsprogsURL     = "https://cdn.kernel.org/pub/linux/kernel/people/tytso/e2fsprogs/v" + e2fsprogsVersion + "/e2fsprogs-" + e2fsprogsVersion + ".tar.xz"
	sourceStamp      = ".swipterm-stamp"
	downloadRetries  = 3
	bpfPseudoMapFD   = 1
)

var (
	e2fsprogsConfigure = []string{
		"--disable-nls", "--disable-fuse2fs", "--disable-debugfs", "--disable-imager", "--disable-resizer",
		"--disable-defrag", "--disable-uuidd", "--disable-e2initrd-helper", "--disable-tdb", "--disable-backtrace",
		"--disable-mmp", "--disable-bmap-stats", "--disable-rpath", "--disable-elf-shlibs",
		"--enable-libuuid", "--enable-libblkid", "--without-libarchive",
		"--without-udev-rules-dir", "--without-crond-dir", "--without-systemd-unit-dir",
		"CFLAGS=-Os -ffunction-sections -fdata-sections",
		"LDFLAGS_STATIC=-static -Wl,--gc-sections",
	}
	staticCFlags = []string{
		"-static", "-Os", "-std=gnu11", "-Wall", "-Wextra", "-Werror",
		"-fno-asynchronous-unwind-tables", "-ffunction-sections", "-fdata-sections",
	}
	staticLDFlags = []string{"-static", "-Wl,--gc-sections"}
)

type initramfsEntry struct {
	path   string
	mode   uint32
	source string
}

var initramfs = []initramfsEntry{
	{"dev", cpio.Directory | 0o755, ""},
	{"mnt", cpio.Directory | 0o755, ""},
	{"mnt/root", cpio.Directory | 0o755, ""},
	{"proc", cpio.Directory | 0o555, ""},
	{"run", cpio.Directory | 0o755, ""},
	{"sbin", cpio.Directory | 0o755, ""},
	{"sys", cpio.Directory | 0o555, ""},
	{"init", cpio.Regular | 0o755, "swiptermd"},
	{"cmd_stub", cpio.Regular | 0o755, "cmd_stub"},
	{"guest_clip", cpio.Regular | 0o755, "guest_clip"},
	{"sbin/modprobe", cpio.Regular | 0o755, "modprobe"},
	{"sbin/e2fsck", cpio.Regular | 0o755, "e2fsprogs/e2fsck"},
	{"sbin/tune2fs", cpio.Regular | 0o755, "e2fsprogs/tune2fs"},
}

type builder struct {
	work      string
	jobs      string
	epoch     int64
	compiler  []string
	e2fsprogs string
}

func newBuilder() *builder {
	cache, err := os.UserCacheDir()
	if err != nil {
		cache = os.TempDir()
	}
	work := filepath.Join(cache, "swipterm-guest")
	b := &builder{
		work:      work,
		jobs:      strconv.Itoa(runtime.NumCPU()),
		compiler:  strings.Fields(os.Getenv("CC")),
		e2fsprogs: filepath.Join(work, "e2fsprogs-"+e2fsprogsVersion),
	}
	b.epoch, _ = strconv.ParseInt(os.Getenv("SOURCE_DATE_EPOCH"), 10, 64)
	if len(b.compiler) == 0 {
		b.compiler = []string{"gcc"}
		if _, err = exec.LookPath("musl-gcc"); err == nil {
			b.compiler = []string{"musl-gcc"}
		}
	}
	return b
}

func (b *builder) build() error {
	if runtime.GOOS != "linux" {
		return E.New("guest artifacts build on Linux")
	}
	err := os.MkdirAll(buildPath, 0o755)
	if err != nil {
		return err
	}
	var group errgroup.Group
	group.Go(func() error {
		err := b.prepareE2fsprogs()
		if err != nil {
			return err
		}
		return b.buildE2fsprogs()
	})
	group.Go(func() error {
		err := b.buildBPF()
		if err != nil {
			return err
		}
		return b.buildDaemons()
	})
	err = group.Wait()
	if err != nil {
		return err
	}
	return b.buildInitramfs()
}

func (b *builder) prepareE2fsprogs() error {
	stamp, _ := os.ReadFile(filepath.Join(b.e2fsprogs, sourceStamp))
	if strings.TrimSpace(string(stamp)) == e2fsprogsURL {
		return nil
	}
	tarball := filepath.Join(b.work, filepath.Base(e2fsprogsURL))
	if _, err := os.Stat(tarball); err != nil {
		err = os.MkdirAll(b.work, 0o755)
		if err != nil {
			return err
		}
		os.Stderr.WriteString("download " + e2fsprogsURL + "\n")
		for retry := 0; ; retry++ {
			err = download(e2fsprogsURL, tarball)
			if err == nil || retry == downloadRetries {
				break
			}
			time.Sleep(time.Second << retry)
		}
		if err != nil {
			return E.Cause(err, "download ", e2fsprogsURL)
		}
	}
	err := os.RemoveAll(b.e2fsprogs)
	if err == nil {
		err = os.MkdirAll(b.e2fsprogs, 0o755)
	}
	if err == nil {
		err = tool.Run(exec.Command("tar", "-xf", tarball, "-C", b.e2fsprogs, "--strip-components=1"))
	}
	if err != nil {
		return err
	}
	return os.WriteFile(filepath.Join(b.e2fsprogs, sourceStamp), []byte(e2fsprogsURL+"\n"), 0o644)
}

func (b *builder) buildE2fsprogs() error {
	output := filepath.Join(buildPath, "e2fsprogs")
	stampPath := filepath.Join(output, "configure")
	stamp, _ := os.ReadFile(stampPath)
	configuration := strings.Join(append([]string{e2fsprogsURL}, e2fsprogsConfigure...), "\n")
	if string(stamp) == configuration {
		return nil
	}
	directory := filepath.Join(b.e2fsprogs, "build")
	err := os.RemoveAll(directory)
	if err == nil {
		err = os.MkdirAll(directory, 0o755)
	}
	if err != nil {
		return err
	}
	configure := exec.Command("../configure", append([]string{"-q"}, e2fsprogsConfigure...)...)
	configure.Dir = directory
	for _, command := range []*exec.Cmd{
		configure,
		exec.Command("make", "-C", directory, "-s", "-j"+b.jobs, "libs"),
	} {
		err = tool.Run(command)
		if err != nil {
			return err
		}
	}
	var toolsGroup errgroup.Group
	toolsGroup.Go(func() error {
		return tool.Run(exec.Command("make", "-C", filepath.Join(directory, "misc"), "-s", "-j"+b.jobs, "tune2fs.static"))
	})
	toolsGroup.Go(func() error {
		return tool.Run(exec.Command("make", "-C", filepath.Join(directory, "e2fsck"), "-s", "-j"+b.jobs, "e2fsck.static"))
	})
	err = toolsGroup.Wait()
	if err != nil {
		return err
	}
	for name, built := range map[string]string{
		"tune2fs": filepath.Join(directory, "misc", "tune2fs.static"),
		"e2fsck":  filepath.Join(directory, "e2fsck", "e2fsck.static"),
	} {
		installed := filepath.Join(output, name)
		err = tool.CopyFile(built, installed, 0o755)
		if err == nil {
			err = tool.Run(exec.Command("strip", "-s", installed))
		}
		if err != nil {
			return err
		}
	}
	return os.WriteFile(stampPath, []byte(configuration), 0o644)
}

func (b *builder) buildBPF() error {
	object := filepath.Join(buildPath, "sock_addr.bpf.o")
	defer os.Remove(object)
	err := tool.Run(exec.Command(
		"clang", "-target", "bpfel", "-mcpu=v2", "-O2", "-Wall", "-Wextra", "-Werror",
		"-c", filepath.Join(guestPath, "swiptermd", "sock_addr.bpf.c"), "-o", object,
	))
	if err != nil {
		return err
	}
	file, err := elf.Open(object)
	if err != nil {
		return E.Cause(err, "open BPF object")
	}
	defer file.Close()
	symbols, err := file.Symbols()
	if err != nil {
		return E.Cause(err, "read BPF symbols")
	}
	mapSection := slices.IndexFunc(file.Sections, func(section *elf.Section) bool {
		return section.Name == "maps"
	})
	maps := common.Filter(symbols, func(symbol elf.Symbol) bool {
		return int(symbol.Section) == mapSection
	})
	slices.SortFunc(maps, func(a, b elf.Symbol) int {
		return cmp.Compare(a.Value, b.Value)
	})
	var header strings.Builder
	header.WriteString("#include <stdint.h>\n\nenum {\n")
	for _, symbol := range maps {
		header.WriteString("    SOCK_ADDR_MAP_" + strings.ToUpper(symbol.Name) + ",\n")
	}
	header.WriteString("    SOCK_ADDR_MAP_COUNT,\n};\n")
	for _, section := range file.Sections {
		if section.Type != elf.SHT_PROGBITS || section.Flags&elf.SHF_EXECINSTR == 0 || section.Size == 0 {
			continue
		}
		data, err := section.Data()
		if err != nil {
			return E.Cause(err, "read BPF section ", section.Name)
		}
		if len(data)%8 != 0 {
			return E.New("invalid BPF section ", section.Name, " length ", len(data))
		}
		relocations := file.Section(".rel" + section.Name)
		if relocations != nil {
			entries, err := relocations.Data()
			if err != nil {
				return E.Cause(err, "read BPF relocations of ", section.Name)
			}
			for ; len(entries) >= 16; entries = entries[16:] {
				offset := binary.LittleEndian.Uint64(entries)
				symbol := symbols[binary.LittleEndian.Uint64(entries[8:])>>32-1]
				index := slices.IndexFunc(maps, func(candidate elf.Symbol) bool {
					return candidate.Name == symbol.Name
				})
				if index < 0 || offset+8 > uint64(len(data)) {
					return E.New("unsupported BPF relocation against ", symbol.Name, " in ", section.Name)
				}
				data[offset+1] |= bpfPseudoMapFD << 4
				binary.LittleEndian.PutUint32(data[offset+4:], uint32(index))
			}
		}
		header.WriteString("\nstatic const uint64_t " + section.Name + "_prog[] = {\n")
		for offset := 0; offset < len(data); offset += 8 {
			word := binary.LittleEndian.Uint64(data[offset : offset+8])
			header.WriteString("    0x" + strconv.FormatUint(word, 16) + "ULL,\n")
		}
		header.WriteString("};\n")
	}
	return os.WriteFile(filepath.Join(buildPath, "sock_addr_bpf.h"), []byte(header.String()), 0o644)
}

func (b *builder) buildDaemons() error {
	sources, err := filepath.Glob(filepath.Join(guestPath, "swiptermd", "*.c"))
	if err != nil {
		return err
	}
	standalone := []string{"cmd_stub", "guest_clip", "modprobe"}
	daemon := common.Filter(sources, func(source string) bool {
		base := filepath.Base(source)
		return !strings.HasSuffix(base, ".bpf.c") && !slices.Contains(standalone, strings.TrimSuffix(base, ".c"))
	})
	programs := map[string][]string{"swiptermd": daemon}
	for _, name := range standalone {
		programs[name] = []string{filepath.Join(guestPath, "swiptermd", name+".c")}
	}
	var group errgroup.Group
	group.SetLimit(runtime.NumCPU())
	for name, programSources := range programs {
		group.Go(func() error {
			output := filepath.Join(buildPath, name)
			arguments := slices.Concat(b.compiler[1:], staticCFlags, []string{"-I" + buildPath}, programSources, []string{"-o", output}, staticLDFlags)
			err := tool.Run(exec.Command(b.compiler[0], arguments...))
			if err == nil {
				err = tool.Run(exec.Command("strip", "-s", output))
			}
			return err
		})
	}
	return group.Wait()
}

func (b *builder) buildInitramfs() error {
	entries := make([]cpio.Entry, 0, len(initramfs))
	for _, entry := range initramfs {
		var data []byte
		if entry.source != "" {
			var err error
			data, err = os.ReadFile(filepath.Join(buildPath, entry.source))
			if err != nil {
				return err
			}
		}
		entries = append(entries, cpio.Entry{Name: entry.path, Mode: entry.mode, Data: data})
	}
	if err := os.MkdirAll(filepath.Dir(outputPath), 0o755); err != nil {
		return err
	}
	file, err := os.Create(outputPath)
	if err != nil {
		return err
	}
	writer, err := gzip.NewWriterLevel(file, gzip.BestCompression)
	if err == nil {
		err = cpio.Write(writer, entries, b.epoch)
		err = E.Errors(err, writer.Close())
	}
	err = E.Errors(err, file.Close())
	if err != nil {
		os.Remove(outputPath)
	}
	return err
}

func download(link string, destination string) error {
	response, err := http.Get(link)
	if err != nil {
		return err
	}
	defer response.Body.Close()
	if response.StatusCode != http.StatusOK {
		return E.New("unexpected status: ", response.Status)
	}
	file, err := os.CreateTemp(filepath.Dir(destination), "."+filepath.Base(destination)+".*")
	if err != nil {
		return err
	}
	_, err = io.Copy(file, response.Body)
	err = E.Errors(err, file.Close())
	if err == nil {
		err = os.Rename(file.Name(), destination)
	}
	if err != nil {
		os.Remove(file.Name())
	}
	return err
}
