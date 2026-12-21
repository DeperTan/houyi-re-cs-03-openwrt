// SPDX-License-Identifier: GPL-2.0-only
/*
 * clone-upper SRC DST -- run as root in preinit, with /proc mounted and both
 * trees offline. The caller checks the partitions and publishes DST only on
 * success. A failed copy is left in staging, never resumed or deleted here.
 * CAP_SYS_ADMIN is needed for Linux to list trusted.* attributes.
 */
#define _GNU_SOURCE
#define _FILE_OFFSET_BITS 64
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <sys/xattr.h>
#include <unistd.h>

static void die(const char *what)
{
	perror(what);
	exit(EXIT_FAILURE);
}

static void require(int ok, const char *what)
{
	if (!ok) {
		fprintf(stderr, "clone-upper: %s\n", what);
		exit(EXIT_FAILURE);
	}
}

#define CHECK(expr) do { if ((expr) < 0) die(#expr); } while (0)

/* st_dev alone cannot detect a bind mount of the same filesystem. */
static unsigned long mount_id(int fd)
{
	char path[64], line[128];
	unsigned long id = 0;
	snprintf(path, sizeof path, "/proc/self/fdinfo/%d", fd);
	FILE *file = fopen(path, "r");
	if (!file)
		die("fdinfo");
	while (fgets(line, sizeof line, file))
		if (sscanf(line, "mnt_id: %lu", &id) == 1)
			break;
	CHECK(fclose(file));
	require(id != 0, "cannot identify mount");
	return id;
}

static unsigned long source_mount;
static struct stat root;

/* Walk arguments one directory at a time. Never resolve an input symlink. */
static int parent_of(char *path, char **leaf)
{
	char *save, *part = strtok_r(path + strspn(path, "/"), "/", &save);
	int fd = open(*path == '/' ? "/" : ".", O_PATH | O_DIRECTORY);
	CHECK(fd);
	require(part != NULL, "missing directory name");
	for (;;) {
		require(strcmp(part, "..") != 0, "parent traversal");
		char *next = strtok_r(NULL, "/", &save);
		if (!next) {
			*leaf = part;
			return fd;
		}
		int child = openat(fd, part, O_PATH | O_NOFOLLOW | O_DIRECTORY);
		CHECK(child);
		CHECK(close(fd));
		fd = child;
		part = next;
	}
}

/* A relative target can start below SRC even when no argument contains .. */
static void check_destination(int parent)
{
	struct stat here, up;
	int fd = dup(parent);
	CHECK(fd);
	CHECK(fstat(fd, &here));
	while (here.st_dev == root.st_dev) {
		require(here.st_ino != root.st_ino && mount_id(fd) == source_mount,
		        "target inside source or ambiguous bind mount");
		int next = openat(fd, "..", O_PATH | O_DIRECTORY);
		CHECK(next);
		CHECK(close(fd));
		fd = next;
		CHECK(fstat(fd, &up));
		if (up.st_dev == here.st_dev && up.st_ino == here.st_ino)
			break;
		here = up;
	}
	CHECK(close(fd));
}

/* Shared buffers bound memory usage even with deep directory trees. */
static char a[65536], b[65536], names[65536];

static void attributes(int from, int to, const char *name, const char *out, mode_t mode, unsigned depth)
{
	/* l*xattr cannot take a dirfd. Only the pinned parent is dereferenced. */
	char src[NAME_MAX + 64], dst[NAME_MAX + 64];
	snprintf(src, sizeof src, "/proc/self/fd/%d/%s", from, name);
	snprintf(dst, sizeof dst, "/proc/self/fd/%d/%s", to, out);
	ssize_t len = llistxattr(src, names, sizeof names);
	CHECK(len);
	ssize_t wanted = len;
	for (char *key = names; key < names + len; key += strlen(key) + 1) {
		ssize_t n = lgetxattr(src, key, a, sizeof a);
		CHECK(n);
		/* The stock kernel has index, redirects, metacopy and NFS export
		 * disabled. Never transplant the old overlay UUID or lower file
		 * handles; a root origin might require an index, so reject it. */
		if (!strcmp(key, "trusted.overlay.uuid")) {
			require(!depth && S_ISDIR(mode) && n == 16, "unexpected overlay UUID");
			wanted -= strlen(key) + 1;
			continue;
		}
		if (!strcmp(key, "trusted.overlay.origin")) {
			require(depth && n >= 0 && n <= 255, "indexed or invalid overlay origin");
			wanted -= strlen(key) + 1;
			continue;
		}
		if (!strcmp(key, "trusted.overlay.opaque"))
			require(S_ISDIR(mode) && n == 1 && (a[0] == 'y' || a[0] == 'x'),
			        "invalid opaque directory");
		else if (!strcmp(key, "trusted.overlay.impure"))
			require(S_ISDIR(mode) && n == 1 && a[0] == 'y', "invalid impure directory");
		else
			require(!strncmp(key, "user.", 5) && strncmp(key, "user.overlay.", 13),
			        "unsupported extended attribute");
		CHECK(lsetxattr(dst, key, a, n, XATTR_CREATE));
		require(lgetxattr(dst, key, b, sizeof b) == n && !memcmp(a, b, n),
		        "extended attribute mismatch");
	}
	/* Every retained key is present. Any additional key increases the length. */
	require(llistxattr(dst, names, sizeof names) == wanted, "extra target attributes");
}

static void regular(int from, int to, const char *name, off_t size)
{
	int src = openat(from, name, O_RDONLY | O_NOFOLLOW | O_NOATIME);
	CHECK(src);
	int dst = openat(to, name, O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW, 0600);
	CHECK(dst);
	ssize_t n;
	while ((n = read(src, a, sizeof a)) > 0) {
		for (ssize_t done = 0; done < n; ) {
			ssize_t w = write(dst, a + done, n - done);
			CHECK(w);
			require(w != 0, "short write");
			done += w;
		}
	}
	CHECK(n);
	require(lseek(dst, 0, SEEK_CUR) == size, "source size changed");
	CHECK(fsync(dst));
	CHECK(lseek(src, 0, SEEK_SET));
	CHECK(lseek(dst, 0, SEEK_SET));
	while ((n = read(src, a, sizeof a)) > 0)
		require(read(dst, b, n) == n && !memcmp(a, b, n), "file data mismatch");
	CHECK(n);
	require(read(dst, b, 1) == 0, "unexpected target data");
	CHECK(close(src));
	CHECK(close(dst));
}

static void symbolic(int from, int to, const char *name)
{
	struct statvfs fs;
	CHECK(fstatvfs(from, &fs));
	/* O_NOATIME has no effect on readlink(2). */
	require(fs.f_flag & (ST_RDONLY | ST_NOATIME), "mount source ro or noatime");
	ssize_t n = readlinkat(from, name, a, sizeof a - 1);
	CHECK(n);
	require((size_t)n < sizeof a - 1, "oversized symbolic link");
	a[n] = 0;
	CHECK(symlinkat(a, to, name));
	require(readlinkat(to, name, b, sizeof b) == n && !memcmp(a, b, n),
	        "symbolic link mismatch");
}

/* Keep the first parent pinned only until the last link in a group. */
struct group {
	struct group *next;
	ino_t src, dst;
	nlink_t count;
	int parent;
	char name[];
};
static struct group *groups;

static int another_link(int to, const char *name, const struct stat *s)
{
	for (struct group **p = &groups; *p; p = &(*p)->next) {
		struct group *g = *p;
		if (g->src != s->st_ino)
			continue;
		struct stat d;
		CHECK(linkat(g->parent, g->name, to, name, 0));
		CHECK(fstatat(to, name, &d, AT_SYMLINK_NOFOLLOW));
		require(d.st_ino == g->dst && d.st_nlink == ++g->count,
		        "hard link mismatch");
		if (g->count == s->st_nlink) {
			*p = g->next;
			CHECK(close(g->parent));
			free(g);
		}
		return 1;
	}
	return 0;
}

static int same_time(struct timespec x, struct timespec y)
{
	return x.tv_sec == y.tv_sec && x.tv_nsec == y.tv_nsec;
}

static void entry(int from, int to, const char *name, const char *out, unsigned depth);

static void directory(int from, int to, const char *name, const char *out, unsigned depth)
{
	require(depth < 128, "directory nesting limit");
	int src = openat(from, name, O_DIRECTORY | O_NOFOLLOW | O_NOATIME);
	CHECK(src);
	CHECK(mkdirat(to, out, 0700));
	int dst = openat(to, out, O_DIRECTORY | O_NOFOLLOW);
	CHECK(dst);
	DIR *dir = fdopendir(src);
	if (!dir)
		die("fdopendir");
	for (;;) {
		errno = 0;
		struct dirent *de = readdir(dir);
		if (!de) {
			if (errno)
				die("readdir");
			break;
		}
		if (strcmp(de->d_name, ".") && strcmp(de->d_name, ".."))
			entry(src, dst, de->d_name, de->d_name, depth + 1);
	}
	CHECK(closedir(dir));
	CHECK(close(dst));
}

static void entry(int from, int to, const char *name, const char *out, unsigned depth)
{
	struct stat s, d, after;
	int fd = openat(from, name, O_PATH | O_NOFOLLOW);
	CHECK(fd);
	CHECK(fstat(fd, &s));
	require(s.st_dev == root.st_dev && mount_id(fd) == source_mount,
	        "source crosses a mount point");
	CHECK(close(fd));
	int linked = !S_ISDIR(s.st_mode) && s.st_nlink > 1;
	if (linked && another_link(to, name, &s))
		return;
	if (S_ISDIR(s.st_mode))
		directory(from, to, name, out, depth);
	else if (S_ISREG(s.st_mode))
		regular(from, to, name, s.st_size);
	else if (S_ISLNK(s.st_mode))
		symbolic(from, to, name);
	else if (S_ISCHR(s.st_mode) && s.st_rdev == 0)
		CHECK(mknodat(to, name, S_IFCHR | 0600, 0));
	else
		require(0, "unsupported file type");

	CHECK(fstatat(from, name, &after, AT_SYMLINK_NOFOLLOW));
	require(after.st_dev == s.st_dev && after.st_ino == s.st_ino &&
	        same_time(after.st_ctim, s.st_ctim) && same_time(after.st_mtim, s.st_mtim) &&
	        same_time(after.st_atim, s.st_atim), "source changed during copy");
	attributes(from, to, name, out, s.st_mode, depth);
	CHECK(fchownat(to, out, s.st_uid, s.st_gid, AT_SYMLINK_NOFOLLOW));
	if (!S_ISLNK(s.st_mode))
		CHECK(fchmodat(to, out, s.st_mode & 07777, AT_SYMLINK_NOFOLLOW));
	struct timespec times[2] = { s.st_atim, s.st_mtim };
	CHECK(utimensat(to, out, times, AT_SYMLINK_NOFOLLOW));
	CHECK(fstatat(to, out, &d, AT_SYMLINK_NOFOLLOW));
	require(d.st_mode == s.st_mode && d.st_uid == s.st_uid && d.st_gid == s.st_gid &&
	        d.st_rdev == s.st_rdev && (S_ISDIR(s.st_mode) || d.st_size == s.st_size) &&
	        same_time(d.st_atim, s.st_atim) && same_time(d.st_mtim, s.st_mtim),
	        "target metadata mismatch");
	if (linked) {
		struct group *g = malloc(sizeof *g + strlen(name) + 1);
		if (!g)
			die("malloc");
		g->src = s.st_ino;
		g->dst = d.st_ino;
		g->count = 1;
		g->parent = dup(to);
		CHECK(g->parent);
		strcpy(g->name, name);
		g->next = groups;
		groups = g;
	}
}

int main(int argc, char **argv)
{
	require(argc == 3, "usage: clone-upper SRC DST");
	umask(077);
	char *src, *dst;
	int from = parent_of(argv[1], &src);
	int fd = openat(from, src, O_DIRECTORY | O_NOFOLLOW | O_PATH);
	CHECK(fd);
	CHECK(fstat(fd, &root));
	source_mount = mount_id(fd);
	require(source_mount == mount_id(from), "source directory is a mount point");
	CHECK(close(fd));
	int to = parent_of(argv[2], &dst);
	check_destination(to);
	entry(from, to, src, dst, 0);
	require(!groups, "hard link outside source tree");
	CHECK(close(from));
	CHECK(close(to));
	return 0;
}
