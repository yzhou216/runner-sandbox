# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

CFLAGS = -O2 -Wall -Wextra
PREFIX = /usr/local

greet: src/greet.c
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ src/greet.c

check: greet
	sh tests/run.sh ./greet

install: greet
	mkdir -p $(DESTDIR)$(PREFIX)/bin
	cp greet $(DESTDIR)$(PREFIX)/bin

clean:
	rm -f greet

.PHONY: check install clean
