package main

import "log"

const (
	guestPath  = "Guest"
	buildPath  = guestPath + "/build"
	outputPath = "build/initramfs.cpio.gz"
)

func main() {
	if err := newBuilder().build(); err != nil {
		log.Fatal(err)
	}
}
