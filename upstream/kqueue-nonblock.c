/*
 * SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
 *
 * SPDX-License-Identifier: 0BSD OR CC0-1.0
 */

/*
 * Sets O_NONBLOCK on kqueue descriptors and prints what each call did: with
 * ioctl(FIONBIO), with fcntl(F_SETFL), and in the sequence of libuv's
 * uv_poll_init(), which tries ioctl(FIONBIO) and, on ENOTTY, reads the flags
 * with fcntl(F_GETFL) and calls fcntl(F_SETFL) only if O_NONBLOCK is clear.
 * It exits 0 if libuv's sequence succeeds, else 1.
 */
#include <sys/types.h>
#include <sys/event.h>
#include <sys/ioctl.h>

#include <err.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>

static int
newkqueue(void)
{
	int kq;

	if ((kq = kqueue()) == -1)
		err(2, "kqueue");
	return (kq);
}

static int
getfl(int fd)
{
	int flags;

	if ((flags = fcntl(fd, F_GETFL)) == -1)
		err(2, "fcntl(F_GETFL)");
	return (flags);
}

static const char *
nonblock(int fd)
{
	return ((getfl(fd) & O_NONBLOCK) != 0 ? "set" : "clear");
}

/* uv__nonblock_ioctl() and uv__nonblock_fcntl() of libuv 1.53.0 */
static int
uvnonblock(int fd)
{
	int flags, on;

	on = 1;
	if (ioctl(fd, FIONBIO, &on) == 0)
		return (0);
	if (errno != ENOTTY)
		return (errno);
	flags = getfl(fd);
	if ((flags & O_NONBLOCK) != 0)
		return (0);
	if (fcntl(fd, F_SETFL, flags | O_NONBLOCK) == -1)
		return (errno);
	return (0);
}

int
main(void)
{
	const char *result;
	int error, kq, on;

	kq = newkqueue();
	on = 1;
	result = ioctl(kq, FIONBIO, &on) == -1 ? strerror(errno) : "ok";
	printf("ioctl(FIONBIO): %s, O_NONBLOCK %s\n", result, nonblock(kq));

	kq = newkqueue();
	result = fcntl(kq, F_SETFL, getfl(kq) | O_NONBLOCK) == -1 ?
	    strerror(errno) : "ok";
	printf("fcntl(F_SETFL, O_NONBLOCK): %s, O_NONBLOCK %s\n", result,
	    nonblock(kq));

	kq = newkqueue();
	error = uvnonblock(kq);
	result = error != 0 ? strerror(error) : "ok";
	printf("uv_poll_init sequence: %s, O_NONBLOCK %s\n", result,
	    nonblock(kq));

	return (error != 0 ? 1 : 0);
}
