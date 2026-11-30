# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Write the main archive of an initrd to a file.

An initrd can start with uncompressed cpio archives in the newc format,
such as the early microcode of galago, before the compressed main
archive.  Skip each of them, with the zero padding after its trailer,
and write the rest, which bsdtar can then list.

Usage: python3 -I initrd-main.py <initrd> <output>
"""

import sys

data = open(sys.argv[1], "rb").read()
pos = 0
while data[pos : pos + 6] in (b"070701", b"070702"):
    # Header of one member: magic and 13 fields of 8 hexadecimal digits
    while True:
        header = data[pos : pos + 110]
        namesize = int(header[94:102], 16)
        filesize = int(header[54:62], 16)
        name = data[pos + 110 : pos + 110 + namesize - 1]
        pos = (pos + 110 + namesize + 3) & ~3
        pos = (pos + filesize + 3) & ~3
        if name == b"TRAILER!!!":
            break
    while pos < len(data) and data[pos] == 0:
        pos += 1
print(f"main archive at byte {pos} of {len(data)}", file=sys.stderr)
open(sys.argv[2], "wb").write(data[pos:])
