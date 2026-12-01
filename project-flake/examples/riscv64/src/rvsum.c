/*
 * SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
 *
 * SPDX-License-Identifier: 0BSD OR CC0-1.0
 */

/* Sum of the integers in the arguments, added by the RISC-V add instruction */
#include <stdio.h>
#include <stdlib.h>

static long add(long a, long b)
{
	long sum;

	asm("add %0, %1, %2" : "=r"(sum) : "r"(a), "r"(b));
	return sum;
}

int main(int argc, char *argv[])
{
	long sum = 0;

	for (int i = 1; i < argc; i++)
		sum = add(sum, strtol(argv[i], NULL, 10));
	printf("%ld\n", sum);
	return 0;
}
