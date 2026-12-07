/*
 * SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
 *
 * SPDX-License-Identifier: 0BSD OR CC0-1.0
 */

/*
 * Sets O_NONBLOCK on a kqueue descriptor the way libuv's uv_poll_init() does:
 * ioctl(FIONBIO) first, then fcntl(F_GETFL) and fcntl(F_SETFL).  It prints
 * each result and exits 0 if the flag is set at the end, else 1.
 */
#include <sys/types.h>
#include <sys/event.h>
#include <sys/ioctl.h>

#include <err.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>

static const char *
nonblock(int fd)
{
	int flags;

	if ((flags = fcntl(fd, F_GETFL)) == -1)
		err(2, "fcntl(F_GETFL)");
	return ((flags & O_NONBLOCK) != 0 ? "set" : "clear");
}

int
main(void)
{
	int flags, kq, on;

	if ((kq = kqueue()) == -1)
		err(2, "kqueue");

	on = 1;
	printf("ioctl(FIONBIO): %s\n",
	    ioctl(kq, FIONBIO, &on) == -1 ? strerror(errno) : "ok");
	printf("O_NONBLOCK after ioctl: %s\n", nonblock(kq));

	if ((flags = fcntl(kq, F_GETFL)) == -1)
		err(2, "fcntl(F_GETFL)");
	printf("fcntl(F_SETFL, O_NONBLOCK): %s\n",
	    fcntl(kq, F_SETFL, flags | O_NONBLOCK) == -1 ?
	    strerror(errno) : "ok");
	printf("O_NONBLOCK at the end: %s\n", nonblock(kq));

	return (strcmp(nonblock(kq), "set") == 0 ? 0 : 1);
}
