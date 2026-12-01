# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

CFLAGS = -O2 -Wall -Wextra
PREFIX = /usr/local
RUN =

rvsum: src/rvsum.c
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ src/rvsum.c

check: rvsum
	sh tests/run.sh $(RUN) ./rvsum

install: rvsum
	mkdir -p $(DESTDIR)$(PREFIX)/bin
	cp rvsum $(DESTDIR)$(PREFIX)/bin

clean:
	rm -f rvsum

.PHONY: check install clean
