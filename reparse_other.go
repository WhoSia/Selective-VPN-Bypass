//go:build !windows

package main

// Reparse points (NTFS junctions, mount points) are a Windows filesystem
// concept. On other platforms symbolic links are already rejected through
// os.ModeSymlink, so there is no additional reparse attribute to inspect.
func isReparsePoint(path string) (bool, error) { return false, nil }
