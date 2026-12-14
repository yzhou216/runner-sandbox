# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Check the collection pages of a build of the Mutopia Project website.

Usage: check-collections.py DIST SITE_PATH REPO

For each collection with a collections/KEY/collection-info.dat in REPO,
the page DIST/collection/KEY/index.html, when it exists, must show the
description as elements in a div of class description, followed by the
heading Pieces.  A page of a collection without a description must have
neither.  Every link and image of every collection page that stays on the
site must lead to a file in DIST, with the page served at
SITE_PATH/collection/KEY/.  Prints one line per collection and exits 1 on
any failure.
"""

import html
import html.parser
import pathlib
import re
import sys
import urllib.parse


class Page(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.links = []
        self.depth = 0
        self.description = []
        self.has_description = False
        self.headings = []
        self.heading = None

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        for name in ("href", "src"):
            if name in attrs:
                self.links.append(attrs[name])
        if self.depth:
            if tag not in ("br", "img", "hr"):
                self.depth += 1
        elif tag == "div" and attrs.get("class") == "description":
            self.depth = 1
            self.has_description = True
        if tag == "h2":
            self.heading = ""

    def handle_endtag(self, tag):
        if self.depth and tag not in ("br", "img", "hr"):
            self.depth -= 1
        if tag == "h2" and self.heading is not None:
            self.headings.append(self.heading)
            self.heading = None

    def handle_data(self, data):
        if self.depth:
            self.description.append(data)
        if self.heading is not None:
            self.heading += data


def words(text):
    return re.sub(r"\s+", " ", text).strip()


def main():
    dist, site_path, repo = pathlib.Path(sys.argv[1]), sys.argv[2], pathlib.Path(sys.argv[3])
    infos = {p.parent.name: p for p in (repo / "collections").glob("*/collection-info.dat")}
    pages = sorted((dist / "collection").glob("*/index.html"))
    failures = 0
    for key in sorted(set(infos) - {p.parent.name for p in pages}):
        print(f"{key}: description, but no page in this build")
    for page_file in pages:
        key = page_file.parent.name
        source = page_file.read_text(encoding="utf-8")
        page = Page()
        page.feed(source)
        problems = []
        if key in infos:
            raw = infos[key].read_text(encoding="utf-8")
            want = words(html.unescape(re.sub(r"<[^>]+>", " ", raw)))
            got = words(" ".join(page.description))
            if not page.has_description:
                problems.append("no description")
            elif want != got:
                problems.append("description text differs from collection-info.dat")
            if "Pieces" not in page.headings:
                problems.append("no Pieces heading")
            if "&lt;p&gt;" in source:
                problems.append("escaped markup")
        elif page.has_description or "Pieces" in page.headings:
            problems.append("description without collection-info.dat")
        base = f"{site_path}collection/{key}/"
        checked = 0
        for link in page.links:
            url = urllib.parse.urlsplit(urllib.parse.urljoin(base, link))
            if url.scheme or url.netloc:
                continue
            checked += 1
            if not url.path.startswith(site_path):
                problems.append(f"{link} leaves {site_path}")
                continue
            target = dist / urllib.parse.unquote(url.path[len(site_path):])
            if url.path.endswith("/"):
                target = target / "index.html"
            if not target.is_file():
                problems.append(f"{link} -> {url.path} is missing")
        status = "ok" if not problems else "FAIL"
        described = "description" if page.has_description else "no description"
        print(f"{key}: {status}, {described}, {checked} links on the site")
        for problem in problems:
            print(f"  {problem}")
        failures += bool(problems)
    print(f"{len(pages)} collection pages, {failures} failed")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
