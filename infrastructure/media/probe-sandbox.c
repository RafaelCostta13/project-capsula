#include <seccomp.h>
#include <errno.h>
#include <sys/prctl.h>
#include <unistd.h>
#include <signal.h>
#include <stdio.h>

int main(int argc, char **argv)
{
    const char *probe = "/usr/local/libexec/capsule-ffprobe";
    const int syscalls[] = {
        SCMP_SYS(execve), SCMP_SYS(exit), SCMP_SYS(exit_group),
        SCMP_SYS(read), SCMP_SYS(write), SCMP_SYS(writev), SCMP_SYS(close), SCMP_SYS(lseek),
        SCMP_SYS(fstat), SCMP_SYS(newfstatat), SCMP_SYS(fcntl), SCMP_SYS(ioctl), SCMP_SYS(dup),
        SCMP_SYS(brk), SCMP_SYS(mmap), SCMP_SYS(mprotect), SCMP_SYS(munmap), SCMP_SYS(mremap),
        SCMP_SYS(madvise), SCMP_SYS(futex), SCMP_SYS(arch_prctl), SCMP_SYS(set_tid_address),
        SCMP_SYS(set_robust_list), SCMP_SYS(rseq), SCMP_SYS(getrandom),
        SCMP_SYS(clock_gettime), SCMP_SYS(gettimeofday), SCMP_SYS(rt_sigaction),
        SCMP_SYS(rt_sigprocmask), SCMP_SYS(rt_sigreturn), SCMP_SYS(sched_getaffinity),
        SCMP_SYS(getpid), SCMP_SYS(gettid), SCMP_SYS(getuid), SCMP_SYS(geteuid)
    };

    // A worker killed during analysis must not leave its subprocess behind.
    pid_t parent = getppid();
    if (argc < 1 || parent == 1 || prctl(PR_SET_PDEATHSIG, SIGKILL) < 0 ||
        getppid() != parent || prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) < 0)
        return 125;

    // The static probe needs no filesystem opens, network sockets, children
    // or access to other processes. Inputs and outputs are inherited FDs.
    scmp_filter_ctx filter = seccomp_init(SCMP_ACT_ERRNO(EPERM));
    if (!filter)
        return 125;
    for (size_t index = 0; index < sizeof(syscalls) / sizeof(syscalls[0]); index++) {
        if (syscalls[index] == __NR_SCMP_ERROR)
            continue;
        if (seccomp_rule_add(filter, SCMP_ACT_ALLOW, syscalls[index], 0) < 0)
            return 125;
    }
    if (seccomp_rule_add(filter, SCMP_ACT_ALLOW, SCMP_SYS(prlimit64), 1, SCMP_A0(SCMP_CMP_EQ, 0)) < 0 ||
        seccomp_load(filter) < 0)
        return 125;

    argv[0] = (char *)probe;
    execv(probe, argv);
    return 126;
}
