// SPDX-License-Identifier: GPL-2.0-only
/*
 * RE-CS-03, Linux arm64. Run only the trusted diagnostics in RUN/files.
 * isolated /tmp/houyi-r3-XXXXXXXX /dev/loopN /dev/loopM
 * The caller attaches/detaches RUN/p22.img and RUN/p23.img. No real
 * filesystem is mounted by this program. This is not a general sandbox.
 */
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <errno.h>
#include <fcntl.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/loop.h>
#include <linux/magic.h>
#include <linux/seccomp.h>
#include <sched.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <sys/statfs.h>
#include <sys/syscall.h>
#include <sys/sysmacros.h>
#include <sys/wait.h>
#include <unistd.h>

static void die(const char *what)
{
	perror(what);
	exit(125);
}

#define CHECK(x) do { if ((x) < 0) die(#x); } while (0)

static void require(int ok, const char *what)
{
	if (!ok) {
		fprintf(stderr, "isolated: %s\n", what);
		exit(125);
	}
}

static void text_is(const char *path, const char *expected)
{
	char buf[256];
	int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
	CHECK(fd);
	ssize_t n = read(fd, buf, sizeof buf - 1);
	CHECK(n);
	CHECK(close(fd));
	if (n && buf[n - 1] == '\n')
		--n;
	buf[n] = 0;
	require((size_t)n == strlen(expected) && !strcmp(buf, expected), path);
}

static dev_t tmpdev;

static struct stat work_file(const char *path, mode_t type)
{
	struct stat s;
	CHECK(lstat(path, &s));
	require((s.st_mode & S_IFMT) == type && s.st_dev == tmpdev &&
	        !s.st_uid && !(s.st_mode & 022) && (type == S_IFDIR || s.st_nlink == 1),
	        path);
	return s;
}

static dev_t validate_loop(const char *run, const char *dev, const char *file)
{
	char path[128], expected[128];
	unsigned int number;
	struct stat node, image = work_file(file, S_IFREG);
	struct loop_info64 info;
	require(strlen(dev) < 24 && sscanf(dev, "/dev/loop%u", &number) == 1,
	        "expected /dev/loopN");
	snprintf(expected, sizeof expected, "/dev/loop%u", number);
	require(!strcmp(expected, dev), "invalid loop name");
	snprintf(path, sizeof path, "/sys/block/loop%u/loop/backing_file", number);
	snprintf(expected, sizeof expected, "%s/%s", run, file);
	text_is(path, expected);
	CHECK(lstat(dev, &node));
	require(S_ISBLK(node.st_mode) && major(node.st_rdev) == 7, "not a loop device");
	snprintf(path, sizeof path, "/sys/block/loop%u/dev", number);
	snprintf(expected, sizeof expected, "7:%u", (unsigned)minor(node.st_rdev));
	text_is(path, expected);

	/* Hold both loop references in the supervisor until the guest exits. */
	int fd = open(dev, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
	CHECK(fd);
	CHECK(fstat(fd, &node));
	CHECK(ioctl(fd, LOOP_GET_STATUS64, &info));
	require(S_ISBLK(node.st_mode) && major(node.st_rdev) == 7 &&
	        info.lo_number == number && info.lo_inode == image.st_ino &&
	        info.lo_device == image.st_dev && !info.lo_offset && !info.lo_sizelimit &&
	        !(info.lo_flags & LO_FLAGS_READ_ONLY), "loop backing identity mismatch");
	return node.st_rdev;
}

static void bind_ro(const char *source, const char *dest, unsigned long flags)
{
	struct stat st;
	CHECK(lstat(source, &st));
	if (S_ISDIR(st.st_mode)) {
		CHECK(mkdir(dest, 0755));
	} else {
		require(S_ISREG(st.st_mode), source);
		int fd = open(dest, O_CREAT | O_EXCL | O_WRONLY, 0600);
		CHECK(fd);
		CHECK(close(fd));
	}
	CHECK(mount(source, dest, NULL, MS_BIND, NULL));
	CHECK(mount(NULL, dest, NULL, MS_BIND | MS_REMOUNT | MS_RDONLY |
	            MS_NOSUID | MS_NODEV | flags, NULL));
}

/* Keep ordinary mounts and the copier's mknodat(..., S_IFCHR | 0600, 0).
 * No reboot, root changes, remounts or new block devices in the test. */
static void restrict_guest(void)
{
#define LOAD(field) BPF_STMT(BPF_LD | BPF_W | BPF_ABS, offsetof(struct seccomp_data, field))
#define DENY BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ERRNO | EPERM)
#define BAN(n) BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_##n, 0, 1), DENY
	struct sock_filter code[] = {
		LOAD(arch),
		BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, AUDIT_ARCH_AARCH64, 1, 0),
		BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS),
		LOAD(nr),
		BAN(reboot), BAN(kexec_load), BAN(chroot), BAN(pivot_root), BAN(setns),
		BAN(open_by_handle_at), BAN(swapon), BAN(swapoff),
		BAN(move_mount), BAN(mount_setattr), BAN(fsopen), BAN(fspick),
		BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_mount, 0, 4),
		LOAD(args[3]),
		BPF_JUMP(BPF_JMP | BPF_JSET | BPF_K, MS_REMOUNT | MS_MOVE | MS_BIND, 0, 1),
		DENY,
		BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
		BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, SYS_mknodat, 0, 7),
		LOAD(args[2]),
		BPF_STMT(BPF_ALU | BPF_AND | BPF_K, S_IFMT),
		BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, S_IFCHR, 1, 0),
		DENY,
		LOAD(args[3]),
		BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, 0, 1, 0),
		DENY,
		BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW),
	};
	struct sock_fprog prog = { .len = sizeof code / sizeof *code, .filter = code };
	CHECK(prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0));
	CHECK(prctl(PR_SET_SECCOMP, SECCOMP_MODE_FILTER, &prog));
}

static void guest(char **args, dev_t src, dev_t dst)
{
	char files[128];
	struct statfs fs;
	CHECK(unshare(CLONE_NEWNS | CLONE_NEWNET));
	CHECK(mount(NULL, "/", NULL, MS_REC | MS_PRIVATE, NULL));
	CHECK(syscall(SYS_close_range, 3U, ~0U, 0));
	CHECK(statfs("/rom", &fs));
	require(fs.f_type == SQUASHFS_MAGIC, "expected squashfs ROM");
	CHECK(mount("tmpfs", "root", "tmpfs", MS_NOSUID | MS_NODEV, "mode=0755"));
	CHECK(chdir("root"));
	bind_ro("/rom/bin", "bin", 0);
	bind_ro("/rom/lib", "lib", 0);
	bind_ro("/rom/usr", "usr", 0);
	/* Deliberately exclude mount_root, reboot and the router's /etc. */
	CHECK(mkdir("sbin", 0755));
	bind_ro("/rom/sbin/block", "sbin/block", 0);
	bind_ro("/rom/sbin/uci", "sbin/uci", 0);
	CHECK(mkdir("etc", 0755));
	CHECK(mkdir("mnt", 0755));
	CHECK(symlink("tmp", "var"));
	snprintf(files, sizeof files, "%s/files", args[1]);
	bind_ro(files, "lab", MS_NOEXEC);
	bind_ro("/sys", "sys", MS_NOEXEC);
	/* A bind of the host's /proc would expose other processes' files. */
	CHECK(mkdir("proc", 0555));
	CHECK(mount("proc", "proc", "proc", MS_RDONLY | MS_NOSUID | MS_NODEV | MS_NOEXEC, NULL));
	CHECK(mkdir("tmp", 0700));
	CHECK(mount("tmpfs", "tmp", "tmpfs", MS_NOSUID | MS_NODEV | MS_NOEXEC, "mode=1777"));
	CHECK(mkdir("dev", 0755));
	CHECK(mount("tmpfs", "dev", "tmpfs", MS_NOSUID | MS_NOEXEC, "mode=0755"));
	CHECK(mknod("dev/null", S_IFCHR | 0600, makedev(1, 3)));
	CHECK(mknod("dev/zero", S_IFCHR | 0600, makedev(1, 5)));
	CHECK(mknod("dev/urandom", S_IFCHR | 0600, makedev(1, 9)));
	CHECK(mknod(args[2] + 1, S_IFBLK | 0600, src));
	CHECK(mknod(args[3] + 1, S_IFBLK | 0600, dst));
	CHECK(mount(NULL, "dev", NULL, MS_REMOUNT | MS_RDONLY | MS_NOSUID | MS_NOEXEC, NULL));
	CHECK(chroot("."));
	CHECK(chdir("/"));
	int fd = open("/dev/null", O_RDONLY);
	CHECK(fd);
	if (fd) {
		CHECK(dup2(fd, STDIN_FILENO));
		CHECK(close(fd));
	}
	restrict_guest();
	char *const argv[] = { "/bin/sh", "/lab/guest.sh", args[2], args[3], NULL };
	char *const env[] = { "PATH=/sbin:/bin:/usr/sbin:/usr/bin", "LC_ALL=C", NULL };
	execve(argv[0], argv, env);
	die("guest.sh");
}

int main(int argc, char **argv)
{
	static const char prefix[] = "/tmp/houyi-r3-";
	struct statfs fs;
	struct stat st;
	char cwd[128];
	require(argc == 4 && !geteuid(), "usage: isolated /tmp/houyi-r3-XXXXXXXX /dev/loopN /dev/loopM");
	require(!strncmp(argv[1], prefix, sizeof prefix - 1) &&
	        strlen(argv[1]) == sizeof prefix - 1 + 8 &&
	        strspn(argv[1] + sizeof prefix - 1,
	               "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789") == 8,
	        "invalid run directory");
	text_is("/tmp/sysinfo/board_name", "jdcloud,re-cs-03");
	CHECK(chdir(argv[1]));
	require(getcwd(cwd, sizeof cwd) && !strcmp(cwd, argv[1]), "run directory alias");
	CHECK(statfs(".", &fs));
	CHECK(stat(".", &st));
	require(fs.f_type == TMPFS_MAGIC && !st.st_uid && !(st.st_mode & 077),
	        "expected private root-owned tmpfs directory");
	tmpdev = st.st_dev;
	work_file("files", S_IFDIR);
	work_file("files/guest.sh", S_IFREG);
	dev_t a = validate_loop(cwd, argv[2], "p22.img");
	dev_t b = validate_loop(cwd, argv[3], "p23.img");
	require(a != b, "duplicate loop");
	umask(022);
	CHECK(unshare(CLONE_NEWPID));
	CHECK(mkdir("root", 0700));
	pid_t pid = fork();
	CHECK(pid);
	if (!pid)
		guest(argv, a, b);
	int status;
	while (waitpid(pid, &status, 0) < 0)
		if (errno != EINTR)
			die("waitpid");
	CHECK(rmdir("root"));
	return WIFEXITED(status) ? WEXITSTATUS(status) : 125;
}
