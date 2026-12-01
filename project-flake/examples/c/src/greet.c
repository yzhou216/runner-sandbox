/*
 * SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
 *
 * SPDX-License-Identifier: 0BSD OR CC0-1.0
 */

#include <stdio.h>

int main(int argc, char *argv[])
{
	printf("Hello, %s!\n", argc > 1 ? argv[1] : "world");
	return 0;
}
