#ifndef PTY_SHIM_H
#define PTY_SHIM_H

#include <sys/ioctl.h>
#include <termios.h>

/// Fork a new process with a pseudo-terminal.
/// Returns child PID to parent (>0), 0 to child, -1 on error. The child comes
/// back with every signal at its default disposition and none blocked, so the
/// server's ignored SIGCHLD/SIGPIPE never reach the session's programs.
int relay_forkpty(int *master_fd, struct winsize *ws);

/// Set terminal window size on the given master fd.
int relay_set_winsize(int fd, unsigned short rows, unsigned short cols);

/// Read the terminal window size currently held by the kernel for `fd`.
/// Writes rows/cols through the out-params. Returns 0 on success, -1 on error
/// with errno set. Both pointers are required; neither may be NULL — checked by
/// an `assert` in debug builds, and undefined behaviour in a release build, not
/// an error return.
///
/// Why callers read the size from here rather than from a shell: see
/// `PTYSession._testOnly_kernelWindowSize()`.
int relay_get_winsize(int fd, unsigned short *rows, unsigned short *cols);

/// Get the foreground process group ID for the given fd via tcgetpgrp.
/// Returns the PGID, or -1 on error.
int relay_get_foreground_pgid(int fd);

/// Get the executable name for the given PID via sysctl(KERN_PROCARGS2).
/// Writes into `buf` (max `bufsize` bytes). Returns 0 on success, -1 on error.
int relay_get_process_name(int pid, char *buf, int bufsize);

/// Get argv[1] (typically the script path for node/python/ruby scripts) for
/// the given PID via sysctl(KERN_PROCARGS2). Writes the basename into `buf`
/// (max `bufsize` bytes). Returns 0 on success, -1 on error or if argv[1]
/// is absent. Used to detect script-based agents whose executable is an
/// interpreter (e.g. `node /opt/homebrew/bin/codex` → returns "codex").
int relay_get_process_script_name(int pid, char *buf, int bufsize);

/// Get the basename of argv[0] — the name the program was launched as — with
/// a login shell's leading '-' dropped. Returns 0 on success, -1 on error.
///
/// Not the same as `relay_get_process_name` when the program is reached
/// through a symlink: Linux reports the RESOLVED executable there, so Claude
/// Code's native install (`~/.local/bin/claude` → `…/versions/2.1.358`) is
/// named "2.1.358" by that call and "claude" by this one.
int relay_get_process_argv0_name(int pid, char *buf, int bufsize);

/// Get the parent PID of the given PID via sysctl(KERN_PROC).
/// Returns the PPID, or -1 on error.
int relay_get_parent_pid(int pid);

/// Collect the PIDs belonging to terminal session `sid` into `out`, returning
/// how many were written (capped at `max_out`), or -1 on error. `out` must be
/// non-NULL and `max_out` > 0 — checked by `assert`.
///
/// This is the set `PTYSession.terminate` must signal. A process *group* is too
/// narrow: `forkpty` calls `setsid()`, so the child leads a new session, but the
/// interactive `zsh` inside it puts every job in its OWN group via `setpgid` as
/// part of normal job control. Signalling only the leader's group therefore
/// reaches `login` and nothing else. The session is the boundary that actually
/// means "everything this PTY started" — job control fragments groups, and
/// nothing can leave the session without calling `setsid()` itself.
///
/// pids 0 and 1 are never reported: signalling them is meaningless or fatal, and
/// neither can be a member of our session.
///
/// NOTE: implemented via KERN_PROC_ALL + `getsid()`, not the KERN_PROC_SESSION
/// filter, which returns ENOENT on macOS 15 for a session that exists.
int relay_get_session_members(int sid, int *out, int max_out);

/// Get the start time of the given PID, packed as microseconds since the
/// Unix epoch, via sysctl(KERN_PROC). Used by PTYSession.terminate to detect
/// PID reuse before sending SIGKILL — see C-10. Returns -1 on error
/// (process gone, sysctl failed, etc.).
long long relay_get_process_start_time(int pid);

/// Get the current working directory of the given PID via
/// proc_pidinfo(PROC_PIDVNODEPATHINFO). Writes the path into `buf` (max
/// `buflen` bytes, NUL-terminated). Returns 0 on success, -1 on error
/// (process gone, path longer than `buflen`, or proc_pidinfo failed).
///
/// NOTE: proc_pidinfo(PROC_PIDVNODEPATHINFO) returns EPERM for sugid-tainted
/// processes when the caller is not root — which includes shells spawned via
/// setuid `login`. Use `relay_proc_cwd_descendant` for the login-shell case.
int relay_proc_cwd(int pid, char *buf, int buflen);

/// Like `relay_proc_cwd`, but robust to the setuid-`login` shell layering used
/// by PTYSession: if `pid` itself is not readable (EPERM on a sugid `login`
/// process), it descends to the first readable child (the real interactive
/// shell) and returns ITS cwd. Walks up to a small fixed depth. Returns 0 on
/// success (writing into `buf`), -1 if no descendant cwd is readable.
int relay_proc_cwd_descendant(int pid, char *buf, int buflen);

/// The platform's `POSIX_SPAWN_SETSID` flag for `posix_spawnattr_setflags`.
/// Exposed as a function because glibc declares the macro only under
/// `_GNU_SOURCE`, which Swift's Glibc module does not define, and its value
/// differs between Darwin (0x0400) and Linux (0x80). Used by the PTY tests to
/// spawn a probe that leads its own session, as `forkpty` does.
short relay_posix_spawn_setsid_flag(void);

#endif /* PTY_SHIM_H */
