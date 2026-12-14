package artifact

import (
	"crypto/sha1"
	"encoding/hex"
	"os/exec"

	F "github.com/sagernet/sing/common/format"
	"github.com/swipt-automation/SwiptermKit/internal/tool"
)

type Artifact struct {
	Name   string
	Inputs []string
}

var (
	Guest = Artifact{"guest", []string{
		"Guest", "internal/cmd/build_guest", "internal/cpio", "internal/tool",
	}}
	Kernel = Artifact{"kernel", []string{
		"internal/cmd/build_kernel", "internal/cpio", "internal/tool",
	}}
	Binary = Artifact{"binary", []string{
		"VMM", "Kernel", "Tools/gen_a64", "Guest", "go.mod", "go.sum", "internal", "libswipterm",
		":(exclude)internal/cmd/release",
	}}
)

// Tag names the release holding this artifact, derived from the git index entries of its inputs.
func (a Artifact) Tag() (string, error) {
	files, err := tool.Output(exec.Command("git", append([]string{"ls-files", "-s", "--"}, a.Inputs...)...))
	if err != nil {
		return "", err
	}
	hash := sha1.New()
	hash.Write([]byte(F.ToString("blob ", len(files), "\x00", files)))
	return a.Name + "." + hex.EncodeToString(hash.Sum(nil))[:12], nil
}
