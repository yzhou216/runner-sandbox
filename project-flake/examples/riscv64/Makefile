# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

CFLAGS = -O2 -Wall -Wextra
RUN =

rvsum: src/rvsum.c
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ src/rvsum.c

check: rvsum
	sh tests/run.sh $(RUN) ./rvsum

clean:
	rm -f rvsum

.PHONY: check clean
