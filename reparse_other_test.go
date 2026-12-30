//go:build !windows

package main

import (
	"os"
	"path/filepath"
	"testing"
)

func TestReparsePointStubOnNonWindows(t *testing.T) {
	dir := t.TempDir()
	reparse, err := isReparsePoint(dir)
	if err != nil || reparse {
		t.Fatalf("non-Windows stub reported reparse point: reparse=%v err=%v", reparse, err)
	}
	link := filepath.Join(filepath.Dir(dir), "reparse-other-link")
	if err := os.Symlink(dir, link); err == nil {
		defer os.Remove(link)
		// The stub does not duplicate symlink handling; the boundary check
		// keeps rejecting symlinks through os.ModeSymlink on every platform.
		if err := validatePortableFileBoundary(link); err == nil {
			t.Fatal("accepted a portable folder that is a symbolic link")
		}
	}
}
