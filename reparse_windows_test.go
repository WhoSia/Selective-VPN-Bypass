//go:build windows

package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"testing"
)

func createNTFSJunction(t *testing.T, link, target string) {
	t.Helper()
	out, err := exec.Command("cmd.exe", "/c", "mklink", "/J", link, target).CombinedOutput()
	if err != nil {
		t.Fatalf("cannot create NTFS junction for test: %v: %s", err, out)
	}
}

func TestReparsePointDetectsNTFSJunction(t *testing.T) {
	base := t.TempDir()
	target := filepath.Join(base, "real-target")
	link := filepath.Join(base, "junction")
	if err := os.Mkdir(target, 0700); err != nil {
		t.Fatal(err)
	}
	createNTFSJunction(t, link, target)
	defer os.Remove(link)

	isLink, err := isReparsePoint(link)
	if err != nil {
		t.Fatal(err)
	}
	if !isLink {
		t.Fatal("NTFS junction was not reported as a reparse point")
	}
	isTarget, err := isReparsePoint(target)
	if err != nil {
		t.Fatal(err)
	}
	if isTarget {
		t.Fatal("ordinary directory was reported as a reparse point")
	}

	// A portable folder reached through a junction must be refused even when
	// the final component looks like an ordinary directory to os.Lstat.
	if err := os.Mkdir(filepath.Join(target, "portable"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := validatePortableFileBoundary(filepath.Join(link, "portable")); err == nil {
		t.Fatal("accepted a portable folder reached through an NTFS junction")
	}

	// A junction placed at a portable data file path must also be refused.
	dataDir := filepath.Join(base, "portable-data")
	if err := os.Mkdir(dataDir, 0700); err != nil {
		t.Fatal(err)
	}
	dataLink := filepath.Join(dataDir, "Selective-VPN-Bypass.domains.json")
	createNTFSJunction(t, dataLink, target)
	defer os.Remove(dataLink)
	if err := validatePortableFileBoundary(dataDir); err == nil {
		t.Fatal("accepted an NTFS junction at the portable configuration file path")
	}

	// An untouched sibling folder in the same tree remains accepted.
	plain := filepath.Join(base, "plain")
	if err := os.Mkdir(plain, 0700); err != nil {
		t.Fatal(err)
	}
	if err := validatePortableFileBoundary(plain); err != nil {
		t.Fatalf("rejected an ordinary portable folder: %v", err)
	}
}
