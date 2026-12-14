#define _GNU_SOURCE
#include <seccomp.h>
#include <errno.h>
#include <sys/prctl.h>
#include <unistd.h>
#include <signal.h>
#include <sched.h>
#include <stdio.h>

#ifdef VIDEO_PROCESSING
#include <fcntl.h>
#include <linux/landlock.h>
#include <sys/syscall.h>

static int restrict_files(const char *program, const char *output)
{
    struct landlock_ruleset_attr rules = { .handled_access_fs =
        LANDLOCK_ACCESS_FS_EXECUTE | LANDLOCK_ACCESS_FS_READ_FILE | LANDLOCK_ACCESS_FS_WRITE_FILE |
        LANDLOCK_ACCESS_FS_READ_DIR | LANDLOCK_ACCESS_FS_REMOVE_DIR | LANDLOCK_ACCESS_FS_REMOVE_FILE |
        LANDLOCK_ACCESS_FS_MAKE_CHAR | LANDLOCK_ACCESS_FS_MAKE_DIR | LANDLOCK_ACCESS_FS_MAKE_REG |
        LANDLOCK_ACCESS_FS_MAKE_SOCK | LANDLOCK_ACCESS_FS_MAKE_FIFO | LANDLOCK_ACCESS_FS_MAKE_BLOCK |
        LANDLOCK_ACCESS_FS_MAKE_SYM | LANDLOCK_ACCESS_FS_REFER | LANDLOCK_ACCESS_FS_TRUNCATE };
    if (syscall(SYS_landlock_create_ruleset, NULL, 0, LANDLOCK_CREATE_RULESET_VERSION) < 3)
        return -1;
    int fd = syscall(SYS_landlock_create_ruleset, &rules, sizeof(rules), 0);
    if (fd < 0)
        return -1;
    struct landlock_path_beneath_attr rule = { .allowed_access = LANDLOCK_ACCESS_FS_EXECUTE | LANDLOCK_ACCESS_FS_READ_FILE };
    rule.parent_fd = open(program, O_PATH | O_CLOEXEC);
    if (rule.parent_fd < 0 || syscall(SYS_landlock_add_rule, fd, LANDLOCK_RULE_PATH_BENEATH, &rule, 0) < 0)
        return -1;
    close(rule.parent_fd);
    rule.allowed_access = LANDLOCK_ACCESS_FS_READ_FILE | LANDLOCK_ACCESS_FS_WRITE_FILE | LANDLOCK_ACCESS_FS_TRUNCATE;
    rule.parent_fd = open(output, O_PATH | O_NOFOLLOW | O_CLOEXEC);
    if (rule.parent_fd < 0 || syscall(SYS_landlock_add_rule, fd, LANDLOCK_RULE_PATH_BENEATH, &rule, 0) < 0)
        return -1;
    close(rule.parent_fd);
    if (syscall(SYS_landlock_restrict_self, fd, 0) < 0)
        return -1;
    close(fd);
    return 0;
}
#endif

int main(int argc, char **argv)
{
#ifdef VIDEO_PROCESSING
    const char *program = "/usr/local/libexec/capsule-ffmpeg";
#else
    const char *program = "/usr/local/libexec/capsule-ffprobe";
#endif
    const int syscalls[] = {
        SCMP_SYS(execve), SCMP_SYS(exit), SCMP_SYS(exit_group),
        SCMP_SYS(read), SCMP_SYS(write), SCMP_SYS(writev), SCMP_SYS(close), SCMP_SYS(lseek),
        SCMP_SYS(fstat), SCMP_SYS(newfstatat), SCMP_SYS(fcntl), SCMP_SYS(ioctl), SCMP_SYS(dup),
        SCMP_SYS(brk), SCMP_SYS(mmap), SCMP_SYS(mprotect), SCMP_SYS(munmap), SCMP_SYS(mremap),
        SCMP_SYS(madvise), SCMP_SYS(futex), SCMP_SYS(arch_prctl), SCMP_SYS(set_tid_address),
        SCMP_SYS(set_robust_list), SCMP_SYS(rseq), SCMP_SYS(getrandom),
        SCMP_SYS(clock_gettime), SCMP_SYS(gettimeofday), SCMP_SYS(rt_sigaction),
        SCMP_SYS(rt_sigprocmask), SCMP_SYS(rt_sigreturn), SCMP_SYS(sched_getaffinity),
        SCMP_SYS(getpid), SCMP_SYS(gettid), SCMP_SYS(getuid), SCMP_SYS(geteuid),
        SCMP_SYS(sigaltstack), SCMP_SYS(sched_yield), SCMP_SYS(clock_nanosleep),
#ifdef VIDEO_PROCESSING
        SCMP_SYS(openat), SCMP_SYS(pread64), SCMP_SYS(ftruncate), SCMP_SYS(getrusage),
        SCMP_SYS(access), SCMP_SYS(faccessat), SCMP_SYS(faccessat2),
#endif
    };

    // A worker killed during analysis must not leave its subprocess behind.
    pid_t parent = getppid();
    if (argc < 1 || parent == 1 || prctl(PR_SET_PDEATHSIG, SIGKILL) < 0 ||
        getppid() != parent || prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) < 0)
        return 125;

#ifdef VIDEO_PROCESSING
    if (argc < 2 || restrict_files(program, argv[argc - 1]) < 0)
        return 125;
#endif

    // Thread creation is restricted to the same process. The probe uses
    // inherited descriptors; the encoder can reopen only its precreated output.
    scmp_filter_ctx filter = seccomp_init(SCMP_ACT_ERRNO(EPERM));
    if (!filter)
        return 125;
    for (size_t index = 0; index < sizeof(syscalls) / sizeof(syscalls[0]); index++) {
        if (syscalls[index] == __NR_SCMP_ERROR)
            continue;
        if (seccomp_rule_add(filter, SCMP_ACT_ALLOW, syscalls[index], 0) < 0)
            return 125;
    }
    if (seccomp_rule_add(filter, SCMP_ACT_ERRNO(ENOSYS), SCMP_SYS(clone3), 0) < 0 ||
        seccomp_rule_add(filter, SCMP_ACT_ALLOW, SCMP_SYS(clone), 1,
            SCMP_A0(SCMP_CMP_MASKED_EQ, ~((unsigned long)(CLONE_PARENT_SETTID | CLONE_CHILD_CLEARTID | CLONE_CHILD_SETTID | CLONE_SETTLS)),
                CLONE_VM | CLONE_FS | CLONE_FILES | CLONE_SIGHAND | CLONE_THREAD | CLONE_SYSVSEM)) < 0)
        return 125;
    if (seccomp_rule_add(filter, SCMP_ACT_ALLOW, SCMP_SYS(prlimit64), 1, SCMP_A0(SCMP_CMP_EQ, 0)) < 0 ||
        seccomp_load(filter) < 0)
        return 125;

    argv[0] = (char *)program;
    execv(program, argv);
    return 126;
}
