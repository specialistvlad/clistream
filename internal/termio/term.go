package termio

import (
	"os"

	"golang.org/x/sys/unix"
	"golang.org/x/term"
)

func Setup() func() {
	fd := int(os.Stdin.Fd())
	if !term.IsTerminal(fd) {
		return func() {}
	}
	old, e := term.MakeRaw(fd)
	if e != nil {
		return func() {}
	}
	return func() { term.Restore(fd, old) }
}

// QuietInput keeps terminal-generated signals and discards queued typing on exit.
func QuietInput() (func(), error) {
	fd := int(os.Stdin.Fd())
	if group, err := unix.IoctlGetInt(fd, unix.TIOCGPGRP); err == nil && group > 0 && group != unix.Getpgrp() {
		return func() {}, nil
	}
	prior, err := unix.IoctlGetTermios(fd, getMode)
	if err != nil {
		return nil, err
	}
	mode := *prior
	mode.Lflag &^= unix.ECHO | unix.ECHONL
	if err := unix.IoctlSetTermios(fd, setMode, &mode); err != nil {
		return nil, err
	}
	return func() { _ = unix.IoctlSetTermios(fd, restoreAndFlush, prior) }, nil
}
