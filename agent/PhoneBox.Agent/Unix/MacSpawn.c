#include <crt_externs.h>
#include <errno.h>
#include <fcntl.h>
#include <libproc.h>
#include <signal.h>
#include <spawn.h>
#include <stdlib.h>
#include <string.h>
#include <sys/event.h>
#include <sys/wait.h>
#include <unistd.h>

static int set_cloexec(int fd) {
    int flags = fcntl(fd, F_GETFD, 0);
    if (flags < 0) return -1;
    return fcntl(fd, F_SETFD, flags | FD_CLOEXEC);
}

static int move_fd_above_stdio(int *fd) {
    if (*fd >= 0 && *fd <= 2) {
        int moved = fcntl(*fd, F_DUPFD_CLOEXEC, 3);
        if (moved < 0) return -1;
        close(*fd);
        *fd = moved;
    }
    return 0;
}

static int make_pipe(int fds[2]) {
    if (pipe(fds) != 0) return errno != 0 ? errno : EIO;
    if (set_cloexec(fds[0]) != 0 || set_cloexec(fds[1]) != 0 ||
        move_fd_above_stdio(&fds[0]) != 0 || move_fd_above_stdio(&fds[1]) != 0) {
        int err = errno != 0 ? errno : EIO;
        close(fds[0]);
        close(fds[1]);
        fds[0] = -1;
        fds[1] = -1;
        return err;
    }
    return 0;
}

static void close_if_open(int *fd) {
    if (*fd >= 0) {
        close(*fd);
        *fd = -1;
    }
}

static int decode_wait_status(int status) {
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return -1;
}

int phonebox_mac_spawn(
    const char *path,
    char *const argv[],
    char *const envp[],
    const char *cwd,
    int redirect_stdin,
    int *out_pid,
    int *out_stdin_fd,
    int *out_stdout_fd,
    int *out_stderr_fd) {
    if (path == NULL || argv == NULL || out_pid == NULL || out_stdout_fd == NULL || out_stderr_fd == NULL) {
        return EINVAL;
    }
    if (redirect_stdin && out_stdin_fd == NULL) {
        return EINVAL;
    }

    *out_pid = -1;
    *out_stdout_fd = -1;
    *out_stderr_fd = -1;
    if (out_stdin_fd != NULL) *out_stdin_fd = -1;

    int in_pipe[2] = { -1, -1 };
    int out_pipe[2] = { -1, -1 };
    int err_pipe[2] = { -1, -1 };
    posix_spawn_file_actions_t actions;
    posix_spawnattr_t attr;
    int actions_init = 0;
    int attr_init = 0;
    int rc = 0;

    rc = make_pipe(out_pipe);
    if (rc != 0) goto cleanup;

    rc = make_pipe(err_pipe);
    if (rc != 0) goto cleanup;

    if (redirect_stdin) {
        rc = make_pipe(in_pipe);
        if (rc != 0) goto cleanup;
    }

    rc = posix_spawn_file_actions_init(&actions);
    if (rc != 0) goto cleanup;
    actions_init = 1;

    if (redirect_stdin) {
        rc = posix_spawn_file_actions_adddup2(&actions, in_pipe[0], STDIN_FILENO);
    } else {
        rc = posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0);
    }
    if (rc != 0) goto cleanup;

    rc = posix_spawn_file_actions_adddup2(&actions, out_pipe[1], STDOUT_FILENO);
    if (rc != 0) goto cleanup;

    rc = posix_spawn_file_actions_adddup2(&actions, err_pipe[1], STDERR_FILENO);
    if (rc != 0) goto cleanup;

    if (cwd != NULL && cwd[0] != '\0') {
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
        rc = posix_spawn_file_actions_addchdir_np(&actions, cwd);
#pragma clang diagnostic pop
        if (rc != 0) goto cleanup;
    }

    rc = posix_spawnattr_init(&attr);
    if (rc != 0) goto cleanup;
    attr_init = 1;

    short flags = POSIX_SPAWN_CLOEXEC_DEFAULT | POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGDEF | POSIX_SPAWN_SETSIGMASK;
    rc = posix_spawnattr_setflags(&attr, flags);
    if (rc != 0) goto cleanup;

    rc = posix_spawnattr_setpgroup(&attr, 0);
    if (rc != 0) goto cleanup;

    sigset_t empty_mask;
    sigemptyset(&empty_mask);
    rc = posix_spawnattr_setsigmask(&attr, &empty_mask);
    if (rc != 0) goto cleanup;

    sigset_t all_sigs;
    sigfillset(&all_sigs);
    rc = posix_spawnattr_setsigdefault(&attr, &all_sigs);
    if (rc != 0) goto cleanup;

    char **use_env = (envp != NULL) ? (char **)envp : *_NSGetEnviron();
    pid_t pid = 0;
    if (strchr(path, '/') != NULL) {
        rc = posix_spawn(&pid, path, &actions, &attr, argv, use_env);
    } else {
        rc = posix_spawnp(&pid, path, &actions, &attr, argv, use_env);
    }

cleanup:
    if (actions_init) posix_spawn_file_actions_destroy(&actions);
    if (attr_init) posix_spawnattr_destroy(&attr);

    close_if_open(&out_pipe[1]);
    close_if_open(&err_pipe[1]);
    close_if_open(&in_pipe[0]);

    if (rc != 0) {
        close_if_open(&out_pipe[0]);
        close_if_open(&err_pipe[0]);
        close_if_open(&in_pipe[1]);
        return rc;
    }

    *out_pid = (int)pid;
    *out_stdout_fd = out_pipe[0];
    *out_stderr_fd = err_pipe[0];
    if (out_stdin_fd != NULL) {
        *out_stdin_fd = redirect_stdin ? in_pipe[1] : -1;
    }
    return 0;
}

int phonebox_mac_kq_create(void) {
    int kq = kqueue();
    if (kq < 0) return -1;
    if (set_cloexec(kq) != 0) {
        int err = errno;
        close(kq);
        errno = err;
        return -1;
    }
    return kq;
}

int phonebox_mac_kq_watch(int kq, int pid) {
    if (kq < 0 || pid <= 0) return EINVAL;
    struct kevent ev;
    EV_SET(&ev, (uintptr_t)pid, EVFILT_PROC, EV_ADD | EV_ONESHOT, NOTE_EXIT | NOTE_EXITSTATUS, 0, NULL);
    for (;;) {
        if (kevent(kq, &ev, 1, NULL, 0, NULL) == 0) return 0;
        if (errno == EINTR) continue;
        return errno != 0 ? errno : EINVAL;
    }
}

int phonebox_mac_kq_wait(int kq, int *out_pid, int *out_exit_code) {
    if (kq < 0 || out_pid == NULL || out_exit_code == NULL) return -1;
    struct kevent ev;
    for (;;) {
        int n = kevent(kq, NULL, 0, &ev, 1, NULL);
        if (n < 0) {
            if (errno == EINTR) continue;
            return -1;
        }
        if (n == 0) continue;
        *out_pid = (int)ev.ident;
        if ((ev.flags & EV_ERROR) != 0) {
            *out_exit_code = -1;
        } else if ((ev.fflags & NOTE_EXITSTATUS) != 0) {
            *out_exit_code = decode_wait_status((int)(ev.data & NOTE_PDATAMASK));
        } else {
            *out_exit_code = -1;
        }
        return 1;
    }
}

int phonebox_mac_reap(int pid, int wait_block, int *out_exit_code) {
    if (pid <= 0 || out_exit_code == NULL) return -1;
    int status = 0;
    int options = wait_block ? 0 : WNOHANG;
    for (;;) {
        pid_t r = waitpid((pid_t)pid, &status, options);
        if (r < 0) {
            if (errno == EINTR) continue;
            *out_exit_code = -1;
            return -1;
        }
        if (r == 0) {
            return 0;
        }
        *out_exit_code = decode_wait_status(status);
        return 1;
    }
}

void phonebox_mac_kill_group(int pid, int sig) {
    if (pid <= 0) return;
    (void)kill(-(pid_t)pid, sig);
    (void)kill((pid_t)pid, sig);
}

int phonebox_mac_kill_pid(int pid, int sig) {
    if (pid <= 0) return EINVAL;
    if (kill((pid_t)pid, sig) == 0) return 0;
    return errno != 0 ? errno : EPERM;
}

int phonebox_mac_pid_info(int pid, int *out_ppid, char *path_buf, int path_buf_len) {
    if (pid <= 0) return 0;
    struct proc_bsdinfo bsd;
    memset(&bsd, 0, sizeof(bsd));
    int bytes = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &bsd, (int)sizeof(bsd));
    if (bytes <= 0) return 0;
    if (out_ppid != NULL) {
        *out_ppid = (int)bsd.pbi_ppid;
    }
    if (path_buf != NULL && path_buf_len > 0) {
        path_buf[0] = '\0';
        int plen = proc_pidpath(pid, path_buf, (uint32_t)path_buf_len);
        if (plen <= 0) {
            path_buf[0] = '\0';
        }
    }
    return 1;
}
