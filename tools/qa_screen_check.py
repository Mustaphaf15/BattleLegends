#!/usr/bin/env python3
"""Checks an `adb exec-out screencap` raw capture (RGBA_8888) for the QA run (#50).

The select screen (scenes/ui/mode_select.gd) is drawn on a flat night-blue background,
Color(0.02, 0.035, 0.07) = RGB(5, 9, 18). The arena has a sky and a décor, so almost no
pixel has that colour. This tells the two scenes apart without OCR or extra packages.
Pure black pixels (letterboxing when the device rotates the app) are left out of the share.

Usage: qa_screen_check.py select|arena capture.raw
"""
import struct
import sys

BACKGROUND = (5, 9, 18)
TOLERANCE = 6
SELECT_MIN = 0.20  # share of background pixels expected on the select screen
ARENA_MAX = 0.05   # at most this share in the arena
STEP = 7           # sample one pixel in STEP (keeps pure Python fast)


def background_share(path):
    data = open(path, 'rb').read()
    width, height = struct.unpack_from('<II', data, 0)
    header = len(data) - width * height * 4
    if width <= 0 or height <= 0 or header not in (12, 16):
        raise SystemExit(f'Unexpected screencap layout: {width}x{height}, header {header}')
    total = hits = 0
    for offset in range(header, len(data) - 3, 4 * STEP):
        r, g, b = data[offset], data[offset + 1], data[offset + 2]
        if r <= 2 and g <= 2 and b <= 2:
            continue
        total += 1
        if (abs(r - BACKGROUND[0]) <= TOLERANCE and abs(g - BACKGROUND[1]) <= TOLERANCE
                and abs(b - BACKGROUND[2]) <= TOLERANCE):
            hits += 1
    if total == 0:
        raise SystemExit('Blank capture: every sampled pixel is black')
    return width, height, hits / total


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ('select', 'arena'):
        raise SystemExit(__doc__)
    scene, path = sys.argv[1], sys.argv[2]
    width, height, share = background_share(path)
    print(f'{scene}: {width}x{height}, select-background share {share:.3f}')
    if scene == 'select' and share < SELECT_MIN:
        raise SystemExit(f'Select screen not shown (share {share:.3f} < {SELECT_MIN})')
    if scene == 'arena' and share > ARENA_MAX:
        raise SystemExit(f'Arena not shown: still on the select screen (share {share:.3f} > {ARENA_MAX})')
    print(f'{scene}: PASS')


if __name__ == '__main__':
    main()
