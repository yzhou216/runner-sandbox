# SPDX-FileCopyrightText: 2026 Yiyu Zhou <yiyu@yiyuzhou.io>
#
# SPDX-License-Identifier: 0BSD OR CC0-1.0

"""Drive the Chromium that record.sh started on the Mutopia sandbox site.

The script finds each link through the remote debugging port of Chromium
and moves the X pointer to it with xdotool, so that Chromium sees a real
hover, rests there while the Network panel of DevTools shows the prefetch,
and clicks.  out/actions.log lists each action with its time and whether
the page that opened came from the prefetch.
"""

import os
import subprocess
import sys
import time

from playwright.sync_api import sync_playwright

SITE = 'https://runner-sandbox.github.io/MutopiaProject/'
# Links to follow, each on the page that the one before opens
STEPS = [
    ('composer/', 'Composers'),
    ('composer/BachJS/', 'Bach'),
    ('piece/BachJS/BWV776/bach-invention-05/', 'Invention No. 5'),
    ('collection/', 'Collections'),
]
SCREEN = (1920, 1080)
# Point of the page beside the column of text, where the pointer rests on no
# link
REST = (1290, 950)

out = sys.argv[1]
t0 = time.monotonic()
log = open(os.path.join(out, 'actions.log'), 'w', encoding='utf-8')
pointer = [SCREEN[0] // 2, SCREEN[1] // 2]


def note(message):
    line = f'{time.monotonic() - t0:7.2f}  {message}'
    print(line, flush=True)
    print(line, file=log, flush=True)


def xdotool(*args):
    subprocess.run(['xdotool', *map(str, args)], check=True)


def shot(name):
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-f', 'x11grab',
                    '-video_size', f'{SCREEN[0]}x{SCREEN[1]}',
                    '-i', os.environ['DISPLAY'], '-frames:v', '1', '-y',
                    os.path.join(out, name + '.png')], check=True)
    note('screenshot ' + name)


def glide(x, y, steps=30):
    """Move the pointer to X, Y in steps, so that the video shows it move."""
    x0, y0 = pointer
    for i in range(1, steps + 1):
        xdotool('mousemove', round(x0 + (x - x0) * i / steps),
                round(y0 + (y - y0) * i / steps))
        time.sleep(0.02)
    pointer[:] = [round(x), round(y)]


def offset(page):
    """Screen position of the top left corner of the page, from a mouse event."""
    page.evaluate('''() => { window.__offset = null;
      addEventListener('mousemove', e => {
        window.__offset = [e.screenX - e.clientX, e.screenY - e.clientY];
      }, {once: true}); }''')
    glide(pointer[0] + 3, pointer[1] + 3, steps=1)
    page.wait_for_function('window.__offset !== null', timeout=5000)
    return page.evaluate('window.__offset')


def show_network_panel(page):
    """Open the Network panel through the command menu of DevTools."""
    width, height = page.evaluate('[innerWidth, innerHeight]')
    if width < SCREEN[0] - 100:
        x, y = (width + SCREEN[0]) // 2, SCREEN[1] - 200
    else:
        x, y = SCREEN[0] // 2, SCREEN[1] - 100
    note(f'page {width}x{height}, click DevTools at {x},{y}')
    glide(x, y)
    xdotool('click', '1')
    time.sleep(0.5)
    xdotool('key', 'ctrl+shift+p')
    time.sleep(0.8)
    xdotool('type', '--delay', '60', 'Show Network')
    time.sleep(0.8)
    xdotool('key', 'Return')
    time.sleep(1)


with sync_playwright() as p:
    browser = p.chromium.connect_over_cdp('http://127.0.0.1:9222')
    page = next(pg for pg in browser.contexts[0].pages if pg.url.startswith(SITE))
    page.wait_for_load_state('load')
    note('loaded ' + page.url)
    glide(*REST)
    show_network_panel(page)
    glide(*REST)
    time.sleep(1.5)
    shot('00-start')
    for i, (target, label) in enumerate(STEPS, 1):
        link = page.locator(f'a[href="/MutopiaProject/{target}"]').first
        link.scroll_into_view_if_needed()
        ox, oy = offset(page)
        box = link.bounding_box()
        x = ox + box['x'] + min(box['width'] / 2, 30)
        y = oy + box['y'] + box['height'] / 2
        note(f'move to the link {label} ({target}) at {x:.0f},{y:.0f}')
        glide(x, y)
        note('rest on the link')
        time.sleep(3)
        shot(f'{i:02}-hover')
        note('click')
        xdotool('click', '1')
        page.wait_for_url(SITE + target)
        page.wait_for_load_state('load')
        delivery = page.evaluate(
            "performance.getEntriesByType('navigation')[0].deliveryType")
        note(f'opened {page.url}, deliveryType {delivery!r}')
        time.sleep(3)
        shot(f'{i:02}-opened')
    browser.close()
