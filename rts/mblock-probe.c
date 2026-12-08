/*
 * SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
 *
 * SPDX-License-Identifier: 0BSD OR CC0-1.0
 */

/*
 * Allocates megablocks as GHC 6.2.2's runtime does with the chain's
 * 0003-mblock-map-window.patch (ghc/rts/MBlock.c: getMBlocks, my_mmap and
 * gen_map_mblocks, HEAP_BASE 0x500000000 and a window of 65536 megablocks),
 * and prints where they land: the first block, how many came back misaligned
 * from the hint and went through the unhinted fallback, and how many fell
 * outside the window, where the patched runtime stops with barf().
 */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>

#define MBLOCK_SIZE (1UL << 20)
#define MBLOCK_MASK (MBLOCK_SIZE - 1)
#define HEAP_BASE 0x500000000UL
#define WINDOW (65536UL * MBLOCK_SIZE)

static int misaligned, outside;

static char *
my_mmap(void *addr, size_t size)
{
	void *ret = mmap(addr, size, PROT_READ | PROT_WRITE | PROT_EXEC,
	    MAP_ANON | MAP_PRIVATE, -1, 0);

	if (ret == MAP_FAILED) {
		perror("mmap");
		exit(2);
	}
	return ret;
}

static char *
gen_map_mblocks(size_t size)
{
	char *ret;
	uintptr_t slop;

	size += MBLOCK_SIZE;
	ret = my_mmap(NULL, size);
	slop = (uintptr_t)ret & MBLOCK_MASK;
	if (munmap(ret, MBLOCK_SIZE - slop) == -1)
		exit(3);
	if (slop > 0 && munmap(ret + size - slop, slop) == -1)
		exit(3);
	return ret + MBLOCK_SIZE - slop;
}

static char *
get_mblocks(unsigned n)
{
	static char *next_request = (char *)HEAP_BASE;
	size_t size = MBLOCK_SIZE * n;
	char *ret = my_mmap(next_request, size);

	if ((uintptr_t)ret & MBLOCK_MASK) {
		misaligned++;
		if (munmap(ret, size) == -1)
			exit(3);
		ret = gen_map_mblocks(size);
	}
	next_request = ret + size;
	if ((uintptr_t)ret < HEAP_BASE ||
	    (uintptr_t)ret + size > HEAP_BASE + WINDOW)
		outside++;
	return ret;
}

int
main(void)
{
	char *first = get_mblocks(1);
	char *last = first;
	int i;

	for (i = 0; i < 200; i++)
		last = get_mblocks(1 + i % 4);
	printf("first %p last %p misaligned %d outside %d\n", (void *)first,
	    (void *)last, misaligned, outside);
	return outside != 0;
}
