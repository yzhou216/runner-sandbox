#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0
"""Text and font of each span of words of PDFs, music fonts left out."""
import sys

import pymupdf

for path in sys.argv[1:]:
    print("==", path)
    for number, page in enumerate(pymupdf.open(path), 1):
        for block in page.get_text("dict")["blocks"]:
            for line in block.get("lines", []):
                for span in line["spans"]:
                    text = span["text"].strip()
                    if text and "Emmentaler" not in span["font"] and "feta" not in span["font"].lower():
                        print(f"p{number} {span['font']}: {text}")
