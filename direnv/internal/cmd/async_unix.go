//go:build darwin || dragonfly || freebsd || linux || netbsd || openbsd

package cmd

import (
	"errors"
	"os"
	"os/exec"
	"syscall"
)

const asyncSupported = true

// asyncLockFd is where a worker finds the lock that it holds while it runs
const asyncLockFd = 3

func detachProcess(cmd *exec.Cmd) {
	// In a session of its own, the worker gets neither the signals from the
	// terminal nor its hangup, and killing its process group stops everything
	// that the RC started.
	cmd.SysProcAttr = &syscall.SysProcAttr{Setsid: true}
}

func lockAsyncFile(f *os.File) error {
	return syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB)
}

// asyncLockHeld reports whether a worker still holds the lock at path
func asyncLockHeld(path string) bool {
	f, err := os.Open(path)
	if err != nil {
		return false
	}
	defer func() { _ = f.Close() }()
	err = syscall.Flock(int(f.Fd()), syscall.LOCK_EX|syscall.LOCK_NB)
	return errors.Is(err, syscall.EWOULDBLOCK)
}

// waitAsyncLock blocks until no worker holds the lock at path
func waitAsyncLock(path string) {
	f, err := os.Open(path)
	if err != nil {
		return
	}
	defer func() { _ = f.Close() }()
	for errors.Is(syscall.Flock(int(f.Fd()), syscall.LOCK_SH), syscall.EINTR) {
	}
}

// keepAsyncLock keeps the inherited lock for the lifetime of the worker
// without passing it on to the processes of the RC, which may outlive it
func keepAsyncLock() {
	syscall.CloseOnExec(asyncLockFd)
}

func killAsyncWorker(pid int) {
	if pid > 0 {
		_ = syscall.Kill(-pid, syscall.SIGTERM)
	}
}

// notifyAsyncParent sends SIGUSR1 to the shell that started `direnv
// async-wait`, unless that shell has exited in the meantime
func notifyAsyncParent(ppid int) {
	if ppid > 1 && os.Getppid() == ppid {
		_ = syscall.Kill(ppid, syscall.SIGUSR1)
	}
}
