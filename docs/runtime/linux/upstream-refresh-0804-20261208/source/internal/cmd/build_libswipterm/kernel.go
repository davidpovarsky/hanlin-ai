package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"

	E "github.com/sagernet/sing/common/exceptions"
	"github.com/swipt-automation/SwiptermKit/internal/elf2macho"
	"github.com/swipt-automation/SwiptermKit/internal/tool"

	"golang.org/x/sync/errgroup"
)

const (
	kernelFrameworkName = "LibSwiptermKernel"
	kernelPath          = buildPath + "/vmlinux"
	kernelRuntimePath   = "Kernel/runtime"
)

func buildKernel() error {
	kernel, err := os.Open(kernelPath)
	if err != nil {
		return err
	}
	object, err := elf2macho.Convert(kernel, []string{
		"swipterm_kernel_start",
		"swipterm_kernel_irq_replay",
		"swipterm_kernel_async_irq",
		"swipterm_kernel_async_irq_ret",
	})
	kernel.Close()
	if err != nil {
		return E.Cause(err, "convert ", kernelPath)
	}
	frameworks := make([]string, len(platforms))
	var group errgroup.Group
	for index, platform := range platforms {
		group.Go(func() error {
			objects, err := buildKernelObjects(platform, object)
			if err != nil {
				return err
			}
			framework, err := createFramework(kernelFrameworkName, platform, objects, func(contents string) error {
				header := kernelFrameworkName + ".h"
				err := tool.CopyFile(filepath.Join(kernelRuntimePath, "include", header), filepath.Join(contents, "Headers", header), 0o644)
				if err != nil {
					return err
				}
				err = os.MkdirAll(filepath.Join(contents, "Modules"), 0o755)
				if err != nil {
					return err
				}
				return os.WriteFile(filepath.Join(contents, "Modules", "module.modulemap"), []byte(
					"framework module "+kernelFrameworkName+" {\n    umbrella header \""+header+"\"\n    export *\n}\n"), 0o644)
			})
			if err != nil {
				return err
			}
			frameworks[index] = framework
			return nil
		})
	}
	err = group.Wait()
	if err != nil {
		return err
	}
	return createXCFramework(kernelFrameworkName, frameworks)
}

func buildKernelObjects(platform platform, object *elf2macho.Object) ([]string, error) {
	sdkPath, err := tool.Output(exec.Command("xcrun", "--sdk", platform.sdk, "--show-sdk-path"))
	if err != nil {
		return nil, err
	}
	sdkVersion, err := tool.Output(exec.Command("xcrun", "--sdk", platform.sdk, "--show-sdk-version"))
	if err != nil {
		return nil, err
	}
	minimumVersion, err := parseVersion(platform.minimumVersion)
	if err != nil {
		return nil, err
	}
	parsedSDKVersion, err := parseVersion(sdkVersion)
	if err != nil {
		return nil, err
	}
	directory := filepath.Join(buildPath, platform.sdk, "kernel")
	err = os.MkdirAll(directory, 0o755)
	if err != nil {
		return nil, err
	}
	kernelObject := filepath.Join(directory, "vmlinux.o")
	sources := []string{"runtime.c", "image.c", "stack.S", "modules.S"}
	objects := make([]string, 1+len(sources))
	objects[0] = kernelObject
	var group errgroup.Group
	group.Go(func() error {
		return os.WriteFile(kernelObject, object.Encode(elf2macho.Target{
			Platform:       platform.kernel,
			MinimumVersion: minimumVersion,
			SDKVersion:     parsedSDKVersion,
		}), 0o644)
	})
	for index, source := range sources {
		output := filepath.Join(directory, source+".o")
		objects[1+index] = output
		group.Go(func() error {
			arguments := []string{
				"--sdk", platform.sdk, "clang", "-target", platform.target, "-isysroot", sdkPath, "-O2", "-g",
				"-Wall", "-Wextra", "-Werror", "-fvisibility=hidden",
				"-I" + kernelRuntimePath + "/include", "-I" + buildPath,
			}
			if filepath.Ext(source) == ".c" {
				arguments = append(arguments, "-std=gnu2x")
			}
			return tool.Run(exec.Command("xcrun", append(arguments, "-c", filepath.Join(kernelRuntimePath, source), "-o", output)...))
		})
	}
	err = group.Wait()
	if err != nil {
		return nil, err
	}
	return objects, nil
}

func parseVersion(value string) (elf2macho.Version, error) {
	major, minor, _ := strings.Cut(value, ".")
	minor, _, _ = strings.Cut(minor, ".")
	parsedMajor, err := strconv.ParseUint(major, 10, 16)
	if err != nil {
		return elf2macho.Version{}, E.Cause(err, "parse version ", value)
	}
	var parsedMinor uint64
	if minor != "" {
		parsedMinor, err = strconv.ParseUint(minor, 10, 8)
		if err != nil {
			return elf2macho.Version{}, E.Cause(err, "parse version ", value)
		}
	}
	return elf2macho.Version{Major: uint32(parsedMajor), Minor: uint32(parsedMinor)}, nil
}
