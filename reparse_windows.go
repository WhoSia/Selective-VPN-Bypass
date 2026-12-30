//go:build windows

package main

import "syscall"

// isReparsePoint reports whether path itself carries the Windows reparse-point
// attribute. os.ModeSymlink only covers symbolic links, so NTFS junctions and
// other reparse points (mount points, cloud placeholders) would otherwise pass
// the elevated worker preflight as ordinary directories or files.
func isReparsePoint(path string) (bool, error) {
	p, err := syscall.UTF16PtrFromString(path)
	if err != nil {
		return false, err
	}
	attrs, err := syscall.GetFileAttributes(p)
	if err != nil {
		return false, err
	}
	return attrs&syscall.FILE_ATTRIBUTE_REPARSE_POINT != 0, nil
}
