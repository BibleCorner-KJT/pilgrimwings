#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Paints every picture of the game "The Missing Traveller", from nothing but
this code. Needs cairocffi, numpy and opencv; the maps need countries-50m.json
of world-atlas (Natural Earth, public domain) as the first argument."""
import json, math, random, sys
from pathlib import Path

import cairocffi as cairo
import cv2
import numpy as np

OUT = Path(__file__).resolve().parent.parent / 'assets/play/traveller'
TAU = math.tau
R = random.Random(7)


def h(s, a=1.0):
    s = s.lstrip('#')
    return tuple(int(s[i:i + 2], 16) / 255 for i in (0, 2, 4)) + (a,)


class P:
    """A sheet to paint on, with short words for what is painted often."""

    def __init__(s, w, hh=None, bg=None):
        s.w, s.h = w, hh or w
        s.sf = cairo.ImageSurface(cairo.FORMAT_ARGB32, s.w, s.h)
        s.c = cairo.Context(s.sf)
        if bg:
            s.rect(0, 0, s.w, s.h, bg)

    def src(s, f, a=1):
        if isinstance(f, str):
            s.c.set_source_rgba(*h(f, a))
        elif isinstance(f, tuple) and isinstance(f[0], str):
            s.c.set_source_rgba(*h(*f))
        else:
            s.c.set_source(f)

    def fill(s, f, line=None, lw=2):
        s.src(f)
        if line:
            s.c.fill_preserve()
            s.src(line)
            s.c.set_line_width(lw)
            s.c.stroke()
        else:
            s.c.fill()

    def rect(s, x, y, w, hh, f, r=0, line=None, lw=2):
        c = s.c
        c.new_path()
        if r:
            for ax, ay, a in ((x + w - r, y + r, -.25), (x + w - r, y + hh - r, 0), (x + r, y + hh - r, .25), (x + r, y + r, .5)):
                c.arc(ax, ay, r, a * TAU, (a + .25) * TAU)
            c.close_path()
        else:
            c.rectangle(x, y, w, hh)
        s.fill(f, line, lw)

    def poly(s, pts, f, line=None, lw=2):
        s.c.new_path()
        for p in pts:
            s.c.line_to(*p)
        s.c.close_path()
        s.fill(f, line, lw)

    def oval(s, x, y, rx, ry, f, line=None, lw=2):
        s.c.new_path()
        s.c.save()
        s.c.translate(x, y)
        s.c.scale(rx, ry)
        s.c.arc(0, 0, 1, 0, TAU)
        s.c.restore()
        s.fill(f, line, lw)

    def line(s, pts, f, lw=2, dash=None):
        s.c.new_path()
        for p in pts:
            s.c.line_to(*p)
        s.src(f)
        s.c.set_line_width(lw)
        s.c.set_line_cap(cairo.LINE_CAP_ROUND)
        s.c.set_line_join(cairo.LINE_JOIN_ROUND)
        s.c.set_dash(dash or [])
        s.c.stroke()
        s.c.set_dash([])

    def curve(s, p, f, lw=2, fill=False):
        """p: start, then groups of three points."""
        s.c.new_path()
        s.c.move_to(*p[0])
        for i in range(1, len(p) - 2, 3):
            s.c.curve_to(*p[i], *p[i + 1], *p[i + 2])
        if fill:
            s.fill(f)
        else:
            s.src(f)
            s.c.set_line_width(lw)
            s.c.set_line_cap(cairo.LINE_CAP_ROUND)
            s.c.stroke()

    def down(s, y0, y1, *stops):
        g = cairo.LinearGradient(0, y0, 0, y1)
        for i, c in enumerate(stops):
            g.add_color_stop_rgba(i / (len(stops) - 1), *(h(c) if isinstance(c, str) else h(*c)))
        return g

    def across(s, x0, x1, *stops):
        g = cairo.LinearGradient(x0, 0, x1, 0)
        for i, c in enumerate(stops):
            g.add_color_stop_rgba(i / (len(stops) - 1), *(h(c) if isinstance(c, str) else h(*c)))
        return g

    def glow(s, x, y, r, c, a=.8):
        g = cairo.RadialGradient(x, y, 0, x, y, r)
        for t in (0, .25, .5, .75, 1):
            g.add_color_stop_rgba(t, *h(c)[:3], a * (1 - t) ** 2)
        s.oval(x, y, r, r, g)

    def text(s, t, x, y, size, f, bold=True, mid=False):
        s.c.select_font_face('DejaVu Sans Mono' if bold == 'mono' else 'DejaVu Serif' if bold == 'serif' else 'DejaVu Sans', 0, 1 if bold else 0)
        s.c.set_font_size(size)
        w = s.c.text_extents(t)[4]
        s.src(f)
        s.c.move_to(x - (w / 2 if mid else 0), y)
        s.c.show_text(t)

    def at(s, x, y, k=1, deg=0):
        s.c.save()
        s.c.translate(x, y)
        s.c.rotate(math.radians(deg))
        s.c.scale(k, k)
        return s

    def __enter__(s):
        return s

    def __exit__(s, *a):
        s.c.restore()

    def array(s):
        s.sf.flush()
        return np.frombuffer(s.sf.get_data(), np.uint8).reshape(s.h, s.w, 4).copy()

    def paint(s, img, x=0, y=0):
        sf = cairo.ImageSurface.create_for_data(bytearray(img.tobytes()), cairo.FORMAT_ARGB32, img.shape[1], img.shape[0])
        s.c.set_source_surface(sf, x, y)
        s.c.paint()

    def soft(s, x, y, w, hh, a=.45, r=20, blur=14):
        """A shadow that lies on the ground."""
        p = P(int(w + blur * 6), int(hh + blur * 6))
        p.rect(blur * 3, blur * 3, w, hh, ('#000000', a), r)
        s.paint(cv2.GaussianBlur(p.array(), (0, 0), blur), x - blur * 3, y - blur * 3)

    def save(s, name, grain=5, vignette=0.0, q=84, alpha=False):
        a = s.array()
        if alpha:
            b = a.astype(np.uint16)
            m = np.maximum(b[..., 3:], 1)
            a = np.dstack([np.minimum(255, b[..., :3] * 255 // m).astype(np.uint8), a[..., 3]])
        else:
            a = a[..., :3]
            n = np.zeros(a.shape[:2], np.int16)
            cv2.randn(n, 0, grain)
            n = cv2.GaussianBlur(n, (0, 0), .8)
            a = np.clip(a.astype(np.int16) + n[..., None], 0, 255).astype(np.uint8)
            if vignette:
                y, x = np.mgrid[-1:1:s.h * 1j, -1:1:s.w * 1j].astype(np.float32)
                v = np.clip(1 - vignette * np.maximum(0, x * x + y * y - .45), 0, 1)
                a = (a * v[..., None]).astype(np.uint8)
        cv2.imwrite(str(OUT / f'{name}.webp'), a, [cv2.IMWRITE_WEBP_QUALITY, q])
        return a


# ------------------------------------------------------------ small things
# Each is painted in a field from -50 to 50.

def paper(p, w, hh, c='#efe3c4'):
    p.rect(-w / 2, -hh / 2, w, hh, p.down(-hh / 2, hh / 2, c, '#dcc99c'), 1.5, ('#7a6236', .6), .8)


def i_pass(p):
    paper(p, 96, 44, '#f4efe2')
    p.rect(-48, -22, 96, 10, '#7a1e3a', 1)
    p.line([(20, -22), (20, 22)], ('#7a6236', .7), .8, [2, 2])
    p.text('DOH', -42, 4, 12, '#22304a')
    p.poly([(-10, -3), (0, 0), (-10, 3), (-8, 0)], '#22304a')
    p.text('I', 4, 4, 12, '#22304a')
    for i in range(16):
        p.rect(-42 + i * 3.4, 10, R.choice([.8, 1.5, 2.2]), 8, '#22304a')
    p.rect(26, -6, 16, 16, ('#22304a', .8))


def i_receipt(p):
    paper(p, 36, 78, '#fbf9f2')
    for i in range(6):
        p.line([(-12, -26 + i * 8), (R.uniform(-2, 5), -26 + i * 8)], ('#444444', .7), 1.4)
        p.line([(8, -26 + i * 8), (13, -26 + i * 8)], ('#444444', .7), 1.4)
    p.text('€ 18', -13, 30, 10, '#222222')


def i_photo(p):
    p.rect(-44, -34, 88, 68, '#f3eee2', 1, ('#6a5a3a', .6), .8)
    p.rect(-39, -29, 78, 54, p.down(-29, 25, '#caa46a', '#8a6a48'))
    p.rect(-39, 8, 78, 17, '#5c7286')
    p.line([(-39, 6), (39, 6)], '#3a2a20', 2)
    for x in (-20, 20):
        p.line([(x, -18), (x, 12)], '#3a2a20', 2.4)
    p.curve([(-39, 2), (-32, -4), (-26, -10), (-20, -18), (-10, 8), (10, 8), (20, -18), (26, -10), (32, -4), (39, 2)], '#3a2a20', 1.4)


def i_watch(p):
    p.curve([(0, -34), (-10, -52), (24, -54), (40, -40), (52, -28), (44, -10), (50, 6)], '#a8863a', 2)
    p.rect(-4, -42, 8, 9, '#c9a24a', 2)
    p.oval(0, 4, 38, 38, p.across(-38, 38, '#f0d48a', '#8c6a22', '#e4c06a'), '#5a4210', 1)
    p.oval(0, 4, 31, 31, '#f7f1e0', '#8c6a22', 1)
    for i in range(12):
        a = i / 12 * TAU
        p.line([(26 * math.sin(a), 4 - 26 * math.cos(a)), (29 * math.sin(a), 4 - 29 * math.cos(a))], '#33271a', 1.8)
    p.line([(0, 4), (16, 5.5)], '#33271a', 3)
    p.line([(0, 4), (20, 4 - 12)], '#33271a', 2)
    p.oval(0, 4, 2.5, 2.5, '#33271a')


def i_tag(p):
    p.poly([(-40, -14), (-28, -20), (42, -20), (42, 20), (-28, 20), (-40, 14)], '#e9dcc0', '#7a6236', 1)
    p.oval(-31, 0, 4, 4, '#4a2c18')
    p.curve([(-31, 0), (-44, -10), (-50, -26), (-40, -36)], '#8a6a3a', 2)
    p.text('IS', -18, 8, 22, '#22304a')
    p.poly([(16, -20), (42, -20), (42, 20), (20, 20), (26, 8), (18, 0), (25, -10)], ('#4a2c18', .85))


def i_key(p):
    p.oval(-26, 0, 15, 15, p.across(-41, -11, '#e8c878', '#8a6420'), '#4a3208', 1.2)
    p.oval(-28, 0, 6, 6, '#3a2412')
    p.rect(-12, -3.6, 52, 7.2, p.down(-4, 4, '#e8c878', '#8a6420'), 1, '#4a3208', .8)
    p.rect(22, 2, 5, 12, '#a98238')
    p.rect(32, 2, 6, 15, '#a98238')


def i_rope(p):
    n = 33
    for i in range(n):
        a = i / n * TAU + .2
        x, y = 27 * math.sin(a), -14 + 25 * math.cos(a)
        p.oval(x, y, 3.7, 3.7, '#17171c', ('#5a5a66', .9), .7)
    for i in range(3):
        p.oval(0, 16 + i * 5, 3, 3, '#17171c', ('#5a5a66', .9), .7)
    cross(p, 0, 39, 22, '#17171c')


def cross(p, x, y, s, c, lw=.13):
    """Orthodox: the slanted bar is raised on the viewer's left."""
    for a, b, d, e in ((0, -.5, 0, .5), (-.14, -.34, .14, -.34), (-.3, -.14, .3, -.14), (-.17, .16, .17, .3)):
        p.c.set_line_cap(cairo.LINE_CAP_BUTT)
        p.c.new_path()
        p.c.move_to(x + a * s, y + b * s)
        p.c.line_to(x + d * s, y + e * s)
        p.src(c)
        p.c.set_line_width(s * lw)
        p.c.stroke()


def i_letter(p):
    p.rect(-44, -28, 88, 56, p.down(-28, 28, '#f3e6c6', '#d9c394'), 2, ('#7a6236', .8), 1)
    p.line([(-44, -28), (0, 6), (44, -28)], ('#7a6236', .8), 1.2)
    p.oval(0, 6, 8, 8, '#8c1f1f', '#5a0f0f', 1)


def i_coins(p):
    for x, y, r, c in ((-18, 8, 17, '#d8b25a'), (12, 14, 14, '#b9b9bd'), (2, -14, 18, '#c88a4e'), (28, -8, 12, '#d8b25a')):
        p.oval(x + 1.5, y + 2, r, r, ('#000000', .3))
        p.oval(x, y, r, r, c, '#4a3a18', 1)
        p.oval(x, y, r * .72, r * .72, (c), ('#4a3a18', .5), 1)
        p.line([(x - r * .3, y + r * .3), (x, y - r * .4), (x + r * .3, y + r * .3)], ('#4a3a18', .6), 1.4)


def i_card(p):
    p.rect(-46, -30, 92, 60, '#f3eee2', 1, ('#6a5a3a', .6), .8)
    p.rect(-43, -27, 86, 54, p.down(-27, 27, '#4d84b4', '#cfe0e6'))
    p.poly([(-43, 27), (-20, -2), (-8, 10), (8, -16), (26, 6), (43, 27)], '#5e6f5c')
    p.poly([(8, -16), (16, -6), (9, -8), (4, -4), (2, -8)], '#ffffff')


def i_stamp(p):
    for i in range(9):
        for y in (-32, 32):
            p.oval(-24 + i * 6, y, 2.2, 2.2, '#efe3c4')
    p.rect(-26, -32, 52, 64, '#efe3c4')
    p.rect(-20, -26, 40, 52, p.down(-26, 26, '#2f5f9a', '#7fa8c8'))
    p.poly([(-20, 26), (-6, -4), (4, 10), (12, 0), (20, 26)], '#1f3a5c')
    p.oval(16, 18, 20, 20, ('#ffffff', 0), ('#1a1a1a', .6), 2)


def i_candle(p):
    p.glow(0, -34, 40, '#ffd27a', .9)
    p.rect(-6, -22, 12, 52, p.across(-6, 6, '#fff3d0', '#d6b678'), 2)
    p.curve([(0, -46), (8, -34), (6, -24), (0, -24), (-6, -24), (-8, -34), (0, -46)], '#ffb23a', fill=True)
    p.curve([(0, -38), (4, -31), (3, -25), (0, -25), (-3, -25), (-4, -31), (0, -38)], '#fff2b0', fill=True)
    p.oval(0, 32, 22, 7, p.across(-22, 22, '#e8c878', '#7a5a1c'), '#4a3208', 1)


def i_gospel(p):
    p.rect(-34, -42, 68, 84, p.across(-34, 34, '#5a0f14', '#8e2228', '#5a0f14'), 3, '#2c0608', 1.5)
    p.rect(-29, -37, 58, 74, ('#000000', 0), 2, '#e2bd5c', 2)
    for x, y in ((-22, -30), (22, -30), (-22, 30), (22, 30)):
        p.oval(x, y, 5, 5, '#e2bd5c', '#8a6420', 1)
    cross(p, 0, 0, 44, '#e2bd5c')
    p.rect(33, -40, 4, 80, '#efe3c4')


def i_register(p):
    p.poly([(-46, -24), (0, -18), (0, 32), (-46, 26)], '#f2e7cb', '#7a6236', 1)
    p.poly([(46, -24), (0, -18), (0, 32), (46, 26)], '#e8d9b4', '#7a6236', 1)
    for i in range(6):
        p.line([(-40, -14 + i * 6.4), (-6, -10 + i * 6.4)], ('#3a2a18', .65), 1.3)
        p.line([(6, -10 + i * 6.4), (R.uniform(24, 40), -13 + i * 6.4)], ('#3a2a18', .65), 1.3)
    p.line([(16, 34), (40, -40)], '#d8d0c0', 4)
    p.line([(16, 34), (20, 22)], '#22304a', 3)


def i_lens(p):
    p.line([(14, 14), (40, 40)], '#5a3416', 9)
    p.oval(-6, -6, 27, 27, ('#cfe4ea', .45), '#b8923e', 5)
    p.curve([(-22, -14), (-18, -24), (-8, -26), (-2, -25)], ('#ffffff', .8), 3)


def i_ticket(p):
    paper(p, 88, 40, '#f0d9a6')
    p.oval(-44, 0, 6, 6, '#6a4a2a')
    p.oval(44, 0, 6, 6, '#6a4a2a')
    p.text('ZH', -34, 6, 14, '#5a1a1a')
    p.poly([(-6, -2), (6, 1), (-6, 5)], '#5a1a1a')
    p.text('Z', 12, 6, 14, '#5a1a1a')
    p.oval(30, -8, 3.6, 3.6, '#3a2412')


def i_cat(p):
    f = p.across(-30, 34, '#d08a3c', '#a8621e')
    p.curve([(26, 34), (48, 30), (48, 0), (34, -6)], '#b87028', 7)
    p.curve([(-24, 38), (-28, 6), (-10, -8), (4, -8), (22, -8), (34, 14), (30, 38)], f, fill=True)
    p.oval(-10, -18, 18, 16, f)
    p.poly([(-26, -24), (-25, -42), (-13, -32)], '#c27a30')
    p.poly([(-6, -33), (5, -42), (7, -24)], '#c27a30')
    for x in (-17, -4):
        p.oval(x, -19, 3, 3.6, '#d8e07a')
        p.oval(x, -19, 1.1, 3, '#1a1a1a')
    p.poly([(-13, -12), (-8, -12), (-10.5, -9)], '#7a2f2a')
    for i in range(3):
        p.line([(6 + i * 8, -4 + i * 3), (9 + i * 8, 10 + i * 3)], '#8a4a14', 3)


def i_lamp(p):
    p.line([(0, -50), (0, -30)], '#6a4a1a', 2)
    p.glow(0, 4, 48, '#ffc25a', .7)
    for i, c in enumerate(('#b8322a', '#e09a2a', '#2a7a8c', '#e0c25a', '#7a2a4a', '#2a8c5a')):
        a0, a1 = i / 6 * math.pi - math.pi / 2, (i + 1) / 6 * math.pi - math.pi / 2
        p.poly([(26 * math.sin(a0), -28), (26 * math.sin(a1), -28), (30 * math.sin(a1), 4), (18 * math.sin(a1), 26), (18 * math.sin(a0), 26), (30 * math.sin(a0), 4)], c, '#6a4a1a', 1.6)
    p.rect(-12, -36, 24, 8, '#a8782a', 2)
    p.oval(0, 28, 9, 4, '#a8782a')


def i_tea(p):
    p.oval(0, 34, 34, 9, '#e8e0d0', '#8a7a5a', 1)
    p.oval(0, 32, 22, 5, '#b8322a')
    p.curve([(-15, -26), (-17, -4), (-7, -4), (-13, 28), (0, 34), (0, 34), (13, 28), (7, -4), (17, -4), (15, -26)], p.down(-26, 30, '#c8641e', '#8a2e0c'), fill=True)
    p.oval(0, -26, 15, 3.5, '#e08a3c', ('#ffffff', .8), 1)
    p.line([(-10, -20), (-8, -6)], ('#ffffff', .6), 2)


def i_rose(p):
    p.curve([(0, 0), (4, 20), (-4, 36), (0, 50)], '#2f6a34', 3)
    p.curve([(1, 28), (14, 14), (28, 20), (30, 26), (18, 32), (8, 32), (1, 28)], '#3a7d3e', fill=True)
    for r, c in ((27, '#8c1420'), (22, '#a81c28'), (16, '#c22a34'), (10, '#d8424a')):
        for i in range(5):
            a = i / 5 * TAU + r
            p.oval(r * .42 * math.cos(a), -16 + r * .4 * math.sin(a), r * .66, r * .6, c, ('#4a060c', .55), .8)
    p.curve([(-5, -18), (-2, -26), (8, -22), (5, -14), (2, -8), (-5, -10), (-3, -16)], ('#5a0810', .9), 1.5)


def i_cacao(p):
    with p.at(0, 0, 1, -28):
        p.oval(0, 0, 44, 20, p.down(-20, 20, '#d8862a', '#8a3a14'), '#4a1c08', 1.2)
        for y, a in ((-9, .5), (0, .7), (9, .5)):
            p.curve([(-41, 0), (-20, y * 1.9), (20, y * 1.9), (43, 0)], ('#4a1c08', a), 1.6)
        p.line([(-44, 0), (-54, -4)], '#5a3a18', 4)


def i_hat(p):
    p.oval(0, 16, 48, 14, p.down(4, 30, '#f7ecd0', '#cbb27c'), '#8a7040', 1)
    p.curve([(-26, 14), (-28, -20), (-20, -32), (-8, -28), (0, -24), (6, -34), (18, -32), (28, -26), (27, 0), (27, 14)], p.across(-28, 28, '#fbf3dc', '#d8c28e'), fill=True)
    p.curve([(-27, 6), (-10, 16), (12, 16), (27, 6), (27, 10), (27, 12), (27, 14), (10, 23), (-10, 23), (-27, 14), (-27, 12), (-27, 10), (-27, 6)], '#22242c', fill=True)
    for i in range(7):
        p.line([(-22 + i * 7, -20 + abs(i - 3)), (-20 + i * 7, 6)], ('#a88e54', .45), .8)


def i_bird(p):
    p.curve([(10, 4), (24, 22), (30, 36), (38, 48), (22, 40), (6, 26), (-2, 10)], '#1f6a8c', fill=True)
    p.curve([(-24, -16), (-14, -26), (4, -20), (12, 0), (14, 14), (4, 20), (-6, 12), (-16, 4), (-20, -4), (-24, -16)], p.down(-26, 20, '#1fa07a', '#0f5a5e'), fill=True)
    p.curve([(-6, -8), (10, -46), (34, -50), (46, -42), (34, -20), (16, 0), (2, 4)], ('#4ac0b8', .9), fill=True)
    p.line([(-22, -15), (-50, -20)], '#1a1a1a', 2.2)
    p.oval(-15, -16, 2.6, 2.6, '#101010')
    p.oval(-15.6, -16.8, .9, .9, '#ffffff')
    p.curve([(-22, -11), (-14, -4), (-8, 2), (-8, 6), (-18, 2), (-22, -4), (-22, -11)], '#7a2fa0', fill=True)


def i_book(p):
    p.rect(-32, -40, 64, 80, p.across(-32, 32, '#4a2c14', '#7a4a22', '#4a2c14'), 3, '#241208', 1.5)
    p.rect(-26, -34, 52, 68, ('#000000', 0), 2, ('#c9a24a', .7), 1.4)
    p.rect(-38, -8, 76, 9, '#2c180a', 2)
    p.oval(0, -3, 7, 7, '#c9a24a', '#6a4a10', 1)


ITEMS = dict(boarding=i_pass, receipt=i_receipt, photo=i_photo, watch=i_watch, tag=i_tag, key=i_key, rope=i_rope, letter=i_letter, coins=i_coins, card=i_card, stamp=i_stamp,
             candle=i_candle, gospel=i_gospel, register=i_register, lens=i_lens, ticket=i_ticket, cat=i_cat, lamp=i_lamp, tea=i_tea, rose=i_rose, cacao=i_cacao, hat=i_hat, bird=i_bird, book=i_book)
SPOTS = {}


def put(p, scene, name, x, y, size, deg=0, shadow=True):
    """Lays a thing into a scene and remembers where."""
    k = size / 100
    if shadow:
        t = P(int(size * 1.6))
        with t.at(t.w / 2 + 6, t.h / 2 + 9, k, deg):
            ITEMS[name](t)
        a = t.array()
        a[..., :3] = 0
        a[..., 3] = (a[..., 3] * .5).astype(np.uint8)
        p.paint(cv2.GaussianBlur(a, (0, 0), 6), x - t.w / 2, y - t.h / 2)
    with p.at(x, y, k, deg):
        ITEMS[name](p)
    SPOTS.setdefault(scene, {})[name] = [round(x / p.w, 3), round(y / p.h, 3), round(size * .5 / p.w, 3)]


# ------------------------------------------------------------------ scenes

def stars(p, n, y1, a=.9):
    for _ in range(n):
        p.oval(R.uniform(0, p.w), R.uniform(0, y1), *(2 * [R.uniform(.6, 2)]), ('#ffffff', R.uniform(.2, a)))


def plane(p, x, y, s, c, deg=0):
    with p.at(x, y, s, deg):
        p.curve([(-40, 0), (-30, -7), (24, -7), (42, 0), (24, 5), (-30, 5), (-40, 0)], c, fill=True)
        p.poly([(-38, -2), (-46, -20), (-38, -20), (-26, -4)], c)
        p.poly([(-4, 1), (-22, 18), (-14, 18), (12, 2)], c)


def suitcase():
    p = P(1200, bg=None)
    p.rect(0, 0, 1200, 1200, p.down(0, 1200, '#0d1a3c', '#1a2c5c', '#101c3e'))
    # The window of the airport by night, in the rain.
    p.rect(60, 40, 1080, 330, p.down(40, 370, '#0a1230', '#22386e', '#c87a3a'))
    for x in range(80, 1130, 46):
        hh = R.uniform(20, 90)
        p.rect(x, 330 - hh, R.uniform(20, 40), hh + 40, ('#0a1026', .95))
        for y in range(int(334 - hh), 366, 12):
            if R.random() < .5:
                p.rect(x + 6, y, 4, 5, ('#ffcf7a', .8))
    plane(p, 820, 130, 1.9, ('#05091a', .95), -12)
    p.glow(745, 146, 26, '#ff5a4a')
    for _ in range(170):
        x, y = R.uniform(60, 1140), R.uniform(40, 350)
        p.line([(x, y), (x - 4, y + R.uniform(8, 30))], ('#bcd0f0', R.uniform(.08, .32)), 1.6)
    for x in (60, 420, 780, 1130):
        p.rect(x - 8, 30, 16, 350, '#060b1c')
    p.rect(40, 366, 1120, 22, '#0a1128')
    # The belt.
    p.rect(0, 388, 1200, 812, p.down(388, 1200, '#23262e', '#14161c'))
    for x in range(-100, 1300, 110):
        p.line([(x + 60, 388), (x - 60, 1200)], ('#000000', .5), 4)
        p.line([(x + 64, 388), (x - 56, 1200)], ('#ffffff', .05), 2)
    p.glow(600, 700, 760, '#ffb45a', .35)
    # The open case.
    p.soft(110, 470, 980, 690, .7, 40, 26)
    leather = p.across(100, 1100, '#5a3012', '#a8652c', '#7a4318', '#a8652c', '#5a3012')
    p.rect(110, 440, 980, 330, leather, 34, '#2c1606', 5)
    p.rect(140, 468, 920, 290, p.down(468, 758, '#2c3f78', '#1c2a56'), 22)
    p.rect(100, 740, 1000, 430, leather, 34, '#2c1606', 5)
    p.rect(134, 764, 932, 378, p.down(764, 1142, '#23356a', '#31488a'), 20)
    for i in range(9):
        for j in range(3):
            x, y = 190 + i * 104, 520 + j * 90
            p.line([(x - 52, y - 45), (x, y), (x + 52, y - 45)], ('#0f1a3c', .7), 2)
            p.oval(x, y, 4, 4, '#c9a24a')
    for x in (300, 900):
        p.rect(x - 26, 742, 52, 26, p.down(742, 768, '#f0d48a', '#8c6a22'), 4, '#4a3208', 2)
    for x, y in ((112, 744), (1050, 744), (112, 1110), (1050, 1110)):
        p.rect(x, y, 44, 54, ('#3a1e0a', .9), 10)
    # Clothes, and the pocket in the lid.
    p.rect(160, 800, 330, 310, p.across(160, 490, '#7a8a9c', '#a4b2c0', '#74849a'), 18, ('#2a3a50', .8), 2)
    for y in (870, 940, 1010):
        p.curve([(170, y), (260, y + 14), (380, y - 14), (480, y + 6)], ('#3a4a60', .45), 3)
    p.rect(520, 790, 250, 220, p.across(520, 770, '#6a2a26', '#8e3e34', '#5e2420'), 16, ('#2a0c0a', .8), 2)
    for y in range(806, 1000, 24):
        p.line([(526, y), (764, y)], ('#c98a5a', .35), 3)
    p.rect(170, 600, 860, 150, ('#14204a', .75), 10, ('#c9a24a', .5), 2)
    put(p, 'suitcase', 'boarding', 330, 628, 230, -8)
    p.rect(170, 660, 860, 92, p.down(660, 752, '#2a3c74', '#1a2750'), 6, ('#c9a24a', .5), 2)
    put(p, 'suitcase', 'photo', 800, 575, 190, 9)
    put(p, 'suitcase', 'watch', 640, 900, 150, 12)
    put(p, 'suitcase', 'receipt', 880, 880, 150, 24)
    put(p, 'suitcase', 'tag', 960, 1050, 150, -14)
    put(p, 'suitcase', 'key', 350, 1040, 120, 28)
    put(p, 'suitcase', 'rope', 300, 880, 150, -10)
    put(p, 'suitcase', 'coins', 680, 1070, 110)
    return p


def street():
    p = P(1200)
    p.rect(0, 0, 1200, 1200, p.down(0, 760, '#1c2a5e', '#6a4a7a', '#e08a4a', '#f4c06a'))
    stars(p, 90, 260)
    p.glow(640, 560, 420, '#ffd88a', .8)
    # The old city on its hill, with domes and slender towers.
    for x, w, hh in ((420, 200, 150), (640, 150, 110), (790, 120, 90)):
        c = '#4a3a62'
        p.rect(x - w / 2, 600 - hh * .5, w, 200, c)
        p.oval(x, 600 - hh * .5, w * .42, hh * .62, c)
        p.line([(x, 600 - hh * 1.1), (x, 600 - hh * 1.3)], c, 4)
        for d in (-w * .62, w * .62):
            p.rect(x + d - 5, 600 - hh * 1.5, 10, 300, c)
            p.poly([(x + d - 7, 600 - hh * 1.5), (x + d, 600 - hh * 1.9), (x + d + 7, 600 - hh * 1.5)], c)
    p.rect(300, 660, 600, 120, p.down(660, 780, '#e0a066', '#5a5a86'))
    for _ in range(60):
        x, y = R.uniform(300, 900), R.uniform(666, 770)
        p.line([(x, y), (x + R.uniform(10, 50), y)], ('#ffe0a0', .35), 2)
    for _ in range(9):
        x, y = R.uniform(480, 860), R.uniform(300, 480)
        p.curve([(x - 12, y - 4), (x - 6, y - 9), (x - 2, y - 4), (x, y), (x + 2, y - 4), (x + 6, y - 9), (x + 12, y - 4)], '#2a2440', 3)

    # Wooden houses on both sides.
    def house(x0, x1, top, c, side):
        p.poly([(x0, top), (x1, top + 90 * side if side > 0 else top + 90), (x1, 1200), (x0, 1200)] if side > 0 else [(x0, top + 90), (x1, top), (x1, 1200), (x0, 1200)], p.across(min(x0, x1), max(x0, x1), *(c if side > 0 else c[::-1])))
    house(0, 330, 90, ('#7a3a2a', '#a85a3a', '#6a2e22'), 1)
    house(870, 1200, 60, ('#2a5a6a', '#3e7a86', '#20444e'), -1)
    for x, s in ((60, 1), (190, 1), (930, -1), (1060, -1)):
        for y in (270, 480):
            p.rect(x, y, 84, 130, '#2a1c1a', 4)
            p.rect(x + 8, y + 8, 68, 114, p.down(y, y + 130, '#ffd88a', '#e09a3a'))
            for k in range(1, 4):
                p.line([(x + 8 + k * 17, y + 8), (x + 8 + k * 17, y + 122)], ('#3a2418', .9), 3)
                p.line([(x + 8, y + 8 + k * 28), (x + 76, y + 8 + k * 28)], ('#3a2418', .9), 3)
            p.rect(x - 8, y + 128, 100, 14, '#3a2418', 2)
            for k in range(5):
                p.oval(x + 6 + k * 19, y + 122, 11, 10, R.choice(['#b8322a', '#d8642a', '#3a7d3e']))
    for y in range(120, 1200, 34):
        p.line([(0, y), (330, y + 60)], ('#000000', .13), 3)
        p.line([(1200, y), (870, y + 60)], ('#000000', .13), 3)
    # The street with its stones.
    p.poly([(330, 760), (870, 760), (1200, 1200), (0, 1200)], p.down(760, 1200, '#6a5a72', '#3a3248'))
    for j in range(12):
        y = 770 + j * j * 3.1 + j * 5
        for i in range(-9, 10):
            k = .42 + (y - 760) / 440 * 1.0
            p.oval(600 + (i + (j % 2) * .5) * 62 * k, y, 27 * k, 9 * k, ('#9a86a0', .3), ('#1c1626', .5), 2)
    p.glow(600, 900, 480, '#ffb45a', .25)
    # A shop with tea and lamps.
    p.rect(880, 690, 320, 400, '#1f1a22')
    p.rect(896, 706, 300, 370, p.down(706, 1076, '#5a3418', '#a8702c'))
    p.poly([(860, 640), (1200, 640), (1200, 716), (850, 716)], '#8c2f22')
    for i in range(6):
        p.poly([(860 + i * 60, 640), (890 + i * 60, 640), (886 + i * 60, 716), (852 + i * 60, 716)], '#e8d8b0')
    p.rect(890, 950, 310, 24, '#3a2010')
    for i in range(6):
        p.oval(930 + i * 46, 925, 17, 26, R.choice(['#b8782a', '#8c3a22', '#2a6a7a']), '#2a1408', 2)
    # A door with a mat.
    p.rect(70, 740, 200, 380, '#2c1410', 6)
    p.rect(86, 756, 168, 360, p.across(86, 254, '#2a4a6a', '#3e6a8c', '#2a4a6a'), 4)
    for y in (780, 940):
        p.rect(104, y, 132, 130, ('#16304a', .6), 4, '#5a86a4', 2)
    p.oval(232, 926, 8, 8, '#e2bd5c')
    p.poly([(60, 1130), (300, 1130), (330, 1180), (30, 1180)], '#7a5a34', '#4a3418', 3)
    put(p, 'street', 'lamp', 965, 800, 130)
    with p.at(1090, 790, 1.0):
        i_lamp(p)
    put(p, 'street', 'letter', 190, 1140, 120, -7)
    put(p, 'street', 'cat', 520, 1010, 150)
    put(p, 'street', 'tea', 1120, 915, 90)
    put(p, 'street', 'stamp', 770, 1090, 74, 24)
    put(p, 'street', 'key', 380, 860, 70, -30)
    put(p, 'street', 'book', 1010, 1130, 130, 78)
    return p


def library():
    p = P(1200)
    p.rect(0, 0, 1200, 1200, p.down(0, 1200, '#3a2414', '#5a3a1e', '#2a180c'))
    for i in range(7):
        for j in range(5):
            x, y = i * 190 + (j % 2) * 95 - 95, j * 130
            p.rect(x + 3, y + 3, 184, 124, R.choice(['#6a4a2c', '#74522f', '#5e4026', '#7a5a38']), 10, ('#2a180c', .7), 3)
    # A window onto the rocks, with a monastery on each.
    p.c.save()
    p.c.new_path()
    p.c.arc(600, 260, 190, math.pi, TAU)
    p.c.line_to(790, 560)
    p.c.line_to(410, 560)
    p.c.close_path()
    p.c.clip()
    p.rect(400, 60, 400, 520, p.down(60, 560, '#4f7fb8', '#bcd2dc', '#f2d8a4'))
    p.glow(700, 330, 200, '#fff2c0', .8)
    for x, y, w, c in ((680, 330, 80, '#9a8a86'), (480, 260, 110, '#7a6a68'), (740, 400, 90, '#6a5a58')):
        p.curve([(x - w / 2, 600), (x - w * .62, y + 120), (x - w * .5, y + 20), (x - w * .3, y), (x, y - 14), (x + w * .3, y - 6), (x + w * .46, y + 10), (x + w * .6, y + 130), (x + w * .5, 500), (x + w * .6, 600)], c, fill=True)
        for d in (-.25, .05, .3):
            p.line([(x + w * d, y + 20), (x + w * d * 1.2, 560)], ('#3a2c2c', .3), 4)
        p.rect(x - w * .3, y - 34, w * .6, 32, '#e8d4b0')
        p.poly([(x - w * .36, y - 34), (x, y - 56), (x + w * .36, y - 34)], '#a84a2c')
        p.oval(x + w * .1, y - 48, w * .12, 14, '#a84a2c')
        cross(p, x + w * .1, y - 72, 20, '#3a2414', .14)
    p.poly([(400, 560), (400, 520), (520, 500), (640, 530), (800, 505), (800, 560)], '#3e5a34')
    p.c.restore()
    p.c.new_path()
    p.c.arc(600, 260, 196, math.pi, TAU)
    p.c.line_to(796, 566)
    p.c.line_to(404, 566)
    p.c.close_path()
    p.src('#2a180c')
    p.c.set_line_width(20)
    p.c.stroke()
    p.line([(600, 70), (600, 560)], '#2a180c', 9)
    p.line([(410, 330), (790, 330)], '#2a180c', 9)
    # Shelves full of old books.
    for x0 in (30, 850):
        p.rect(x0 - 14, 90, 348, 700, '#241208', 6)
        for j in range(4):
            y = 110 + j * 168
            p.rect(x0, y, 320, 150, p.down(y, y + 150, '#120804', '#2c180a'))
            x = x0 + 4
            while x < x0 + 296:
                w, hh = R.uniform(16, 34), R.uniform(96, 136)
                c = R.choice(['#6a1c1c', '#7a4a22', '#2c4a3a', '#22345a', '#8a6a34', '#4a2c14', '#5a2a3a'])
                if x + w > x0 + 318:
                    break
                p.rect(x, y + 148 - hh, w, hh, p.across(x, x + w, '#120804', c, c, '#120804'), 2)
                for k in (.2, .75):
                    p.line([(x + 3, y + 148 - hh * k), (x + w - 3, y + 148 - hh * k)], ('#e2bd5c', .7), 2)
                x += w + 1
            p.rect(x0 - 8, y + 148, 336, 18, '#4a2a12')
    # The table.
    p.poly([(60, 850), (1140, 850), (1200, 1200), (0, 1200)], p.down(850, 1200, '#8a5a2c', '#4a2a12'))
    for i in range(12):
        p.line([(100 + i * 92, 850), (40 + i * 104, 1200)], ('#2a1408', .35), 3)
    p.glow(880, 850, 430, '#ffc25a', .55)
    p.glow(600, 420, 420, '#ffe8b0', .22)
    put(p, 'library', 'candle', 880, 850, 190)
    put(p, 'library', 'gospel', 320, 960, 230, -8)
    put(p, 'library', 'register', 610, 1010, 260)
    put(p, 'library', 'lens', 1010, 1070, 130, 10)
    put(p, 'library', 'card', 150, 1120, 140, 12)
    put(p, 'library', 'rope', 1090, 180 + 440, 90, 0, False)
    return p


def peak(p, pts, c0, c1, snow=None, base=1200):
    ys = [y for _, y in pts]
    p.poly([(pts[0][0], base), *pts, (pts[-1][0], base)], p.down(min(ys), base, c0, c1))
    if snow:
        p.poly(snow, ('#f4f8ff', .95))


def swiss():
    p = P(1200)
    p.rect(0, 0, 1200, 1200, p.down(0, 800, '#1f3a78', '#7a6a9a', '#f0a868', '#ffe0a0'))
    stars(p, 40, 200, .5)
    p.glow(180, 600, 480, '#ffe8a8', .95)
    peak(p, [(300, 640), (460, 520), (560, 560), (700, 420), (800, 500), (980, 380), (1200, 560)], '#8a86b4', '#6a7aa0')
    # One great peak like a horn.
    peak(p, [(430, 760), (560, 560), (640, 440), (706, 200), (742, 158), (776, 226), (820, 330), (930, 520), (1080, 720)], '#5a6a9a', '#3a4a70')
    p.poly([(706, 200), (742, 158), (776, 226), (820, 330), (930, 520), (860, 500), (820, 560), (770, 430), (744, 330), (730, 240)], ('#eef3ff', .95))
    p.poly([(706, 200), (730, 240), (744, 330), (700, 400), (690, 520), (640, 560), (560, 600), (640, 440)], ('#ffcfa0', .85))
    peak(p, [(0, 700), (140, 640), (300, 720), (500, 800), (760, 740), (980, 780), (1200, 690)], '#35604a', '#1e3a30')
    for _ in range(130):
        x = R.uniform(0, 1200)
        y = 760 + abs(x - 600) * -.05 + R.uniform(0, 160)
        s = R.uniform(14, 34) * (y - 600) / 200
        p.poly([(x - s * .4, y), (x, y - s * 1.7), (x + s * .4, y)], R.choice(['#17382a', '#1f4a36', '#12301f']))
    # The bridge of stone, and the small red train on it.
    p.rect(0, 860, 1200, 340, p.down(860, 1200, '#234a38', '#0f241c'))
    p.curve([(540, 1200), (600, 1120), (560, 1040), (640, 960), (700, 1040), (700, 1120), (760, 1200)], '#4f86a4', fill=True)
    p.rect(0, 900, 1200, 40, p.down(900, 940, '#b8a68a', '#7a6a54'))
    for i in range(7):
        x = 60 + i * 180
        p.rect(x - 24, 930, 48, 270, p.across(x - 24, x + 24, '#a8967a', '#6a5a46'))
    p.c.save()
    for i in range(7):
        x = 150 + i * 180
        p.c.new_path()
        p.c.arc(x, 1010, 66, math.pi, TAU)
        p.c.line_to(x + 66, 940)
        p.c.line_to(x - 66, 940)
        p.c.close_path()
        p.fill('#8a7a62')
    p.c.restore()
    for i in range(4):
        x = 120 + i * 236
        p.rect(x, 800, 226, 92, p.down(800, 892, '#d8322a', '#9a1c18'), 12, '#4a0c0a', 3)
        p.rect(x + 4, 862, 218, 8, '#f4e8d0')
        for k in range(5):
            p.rect(x + 16 + k * 41, 818, 31, 34, p.down(818, 852, '#fff2c0', '#ffc25a'), 4, '#4a0c0a', 2)
        for k in (50, 176):
            p.oval(x + k, 896, 13, 13, '#1a1a1e', '#5a5a60', 3)
    p.glow(1066, 850, 90, '#fff2c0', .8)
    return p


def quito():
    p = P(1200)
    p.rect(0, 0, 1200, 1200, p.down(0, 700, '#2a5aa4', '#8ab4d4', '#f4dcb0'))
    for _ in range(26):
        x, y = R.uniform(0, 1200), R.uniform(80, 330)
        p.oval(x, y, R.uniform(60, 150), R.uniform(10, 26), ('#ffffff', .28))
    # A volcano like a perfect cone, with its snow.
    peak(p, [(120, 640), (420, 420), (560, 280), (600, 258), (650, 258), (690, 282), (840, 430), (1160, 640)], '#7a8aa8', '#5a7a74', None, 760)
    p.poly([(490, 350), (560, 280), (600, 258), (650, 258), (690, 282), (770, 362), (720, 350), (700, 390), (660, 350), (630, 410), (590, 352), (550, 392), (530, 350)], ('#ffffff', .96))
    peak(p, [(0, 600), (200, 560), (420, 640), (700, 600), (960, 650), (1200, 570)], '#4a7a4a', '#2f5a38', None, 900)
    for _ in range(150):
        x, y = R.uniform(0, 1200), R.uniform(630, 760)
        s = R.uniform(18, 34)
        p.rect(x, y, s, s * .7, R.choice(['#f0e2c4', '#e8c89a', '#d8e0dc', '#e4a878']))
        p.poly([(x - 3, y), (x + s / 2, y - s * .4), (x + s + 3, y)], '#a8502c')
    # White church with two towers.
    p.rect(440, 520, 320, 420, p.across(440, 760, '#d8ccb4', '#fbf4e4', '#d8ccb4'))
    for x in (400, 700):
        p.rect(x, 430, 100, 510, p.across(x, x + 100, '#cbbfa6', '#fffaf0', '#cbbfa6'), 0, ('#8a7a5a', .5), 2)
        for y in (460, 580):
            p.rect(x + 30, y, 40, 70, '#5a4a3a', 18)
        p.oval(x + 50, 430, 50, 46, p.across(x, x + 100, '#3a7a6a', '#7ac0a0', '#2a5a50'))
        p.line([(x + 50, 384), (x + 50, 346)], '#5a4a3a', 5)
        p.line([(x + 38, 360), (x + 62, 360)], '#5a4a3a', 5)
    p.poly([(490, 520), (600, 440), (710, 520)], '#f4ead4', ('#8a7a5a', .6), 2)
    p.rect(550, 740, 100, 200, '#5a3418', 46)
    p.oval(600, 610, 36, 36, '#3a5a7a', '#c9a24a', 6)
    # Houses with balconies round a square.
    for x, w, c in ((0, 210, '#d8a03c'), (200, 200, '#4a86a8'), (800, 200, '#c8603c'), (990, 210, '#e8dcc0')):
        p.rect(x, 640, w, 320, p.down(640, 960, c, c), 0, ('#3a2a1a', .5), 2)
        p.poly([(x - 8, 640), (x + 20, 600), (x + w - 20, 600), (x + w + 8, 640)], '#9a4424')
        for k in range(3):
            xx = x + 20 + k * (w - 30) / 3
            p.rect(xx, 680, 36, 80, '#3a2a20', 2)
            p.rect(xx - 6, 744, 48, 24, ('#2a1c14', .9), 2)
            p.rect(xx, 830, 36, 130, '#4a2c18', 16)
            p.oval(xx + 18, 742, 24, 8, R.choice(['#c2262e', '#d8642a', '#3a7d3e']))
    p.poly([(0, 950), (1200, 950), (1200, 1200), (0, 1200)], p.down(950, 1200, '#b8a68e', '#7a6a58'))
    for j in range(6):
        p.line([(0, 975 + j * j * 9), (1200, 975 + j * j * 9)], ('#4a3a2a', .35), 3)
    for i in range(-10, 11):
        p.line([(600 + i * 60, 950), (600 + i * 170, 1200)], ('#4a3a2a', .25), 3)
    # Stalls of the market.
    for x, c in ((90, '#c2262e'), (830, '#22549a')):
        p.rect(x, 1000, 290, 150, p.down(1000, 1150, '#8a5a2c', '#5a3416'), 4, '#2a1408', 3)
        for k in range(6):
            p.poly([(x - 14 + k * 53, 900), (x + 39 + k * 53, 900), (x + 39 + k * 53, 950), (x + 12 + k * 53, 966), (x - 14 + k * 53, 950)], c if k % 2 else '#f4ead4')
        p.line([(x + 4, 940), (x + 4, 1010)], '#4a2c14', 7)
        p.line([(x + 286, 940), (x + 286, 1010)], '#4a2c14', 7)
    put(p, 'quito', 'rose', 170, 1010, 120, -8)
    with p.at(230, 1016, 1.0, 10):
        i_rose(p)
    put(p, 'quito', 'cacao', 315, 1020, 110)
    put(p, 'quito', 'hat', 960, 1010, 140)
    put(p, 'quito', 'card', 640, 1120, 120, -14)
    put(p, 'quito', 'bird', 880, 520, 110, 0, False)
    put(p, 'quito', 'coins', 1060, 1125, 84)
    return p


def person(p, x, y, s, coat, hat=True, flip=1):
    with p.at(x, y, s):
        p.c.scale(flip, 1)
        p.curve([(-34, 0), (-38, -70), (-28, -104), (0, -108), (28, -104), (38, -70), (34, 0)], coat, fill=True)
        p.rect(-30, -6, 25, 74, '#22242c', 6)
        p.rect(4, -6, 25, 74, '#22242c', 6)
        p.oval(0, -128, 20, 24, '#a8704a')
        p.curve([(-18, -122), (-14, -100), (14, -100), (18, -122), (10, -112), (-10, -112), (-18, -122)], '#e8e4dc', fill=True)
        if hat:
            p.oval(0, -144, 36, 8, '#f4e8c8')
            p.rect(-20, -170, 40, 26, '#f4e8c8', 8)
            p.rect(-20, -151, 40, 7, '#22242c')


def sigsig():
    p = P(1200)
    p.rect(0, 0, 1200, 1200, p.down(0, 800, '#1b2c66', '#6a5a9a', '#f08a5a', '#ffd890'))
    stars(p, 120, 340)
    p.glow(840, 600, 420, '#ffe6a0', .9)
    peak(p, [(0, 560), (180, 440), (330, 520), (520, 380), (700, 540), (900, 430), (1200, 580)], '#6a5a8c', '#4a5a72', None, 900)
    peak(p, [(0, 700), (240, 600), (520, 700), (820, 610), (1200, 720)], '#3e6a48', '#22442e', None, 1000)
    for _ in range(70):
        x, y = R.uniform(0, 1200), R.uniform(680, 800)
        p.rect(x, y, 26, 18, '#f0e2c4')
        p.poly([(x - 3, y), (x + 13, y - 12), (x + 29, y)], '#a8502c')
        if R.random() < .6:
            p.rect(x + 9, y + 5, 7, 8, '#ffc25a')
    p.rect(0, 800, 1200, 400, p.down(800, 1200, '#4a6a3a', '#22381e'))
    # The house of the brothers.
    p.soft(110, 640, 620, 400, .5, 10, 30)
    p.rect(120, 560, 600, 420, p.across(120, 720, '#e8d8b4', '#fbf0d4', '#d4bf94'))
    p.rect(120, 900, 600, 80, '#3a6a94')
    p.poly([(70, 570), (160, 420), (680, 420), (770, 570)], p.down(420, 570, '#b85a30', '#7a3418'))
    for i in range(24):
        p.line([(160 + i * 22.6, 420), (70 + i * 30.4, 570)], ('#4a1c0c', .45), 4)
    p.rect(340, 680, 150, 300, '#3a2010', 4)
    p.rect(352, 692, 126, 288, p.down(692, 980, '#ffd88a', '#f0a03a'))
    for x in (170, 560):
        p.rect(x, 680, 120, 120, '#3a2010', 4)
        p.rect(x + 10, 690, 100, 100, p.down(690, 790, '#ffe2a0', '#f0a03a'))
        p.line([(x + 60, 690), (x + 60, 790)], '#3a2010', 6)
        p.line([(x + 10, 740), (x + 110, 740)], '#3a2010', 6)
    p.poly([(352, 980), (478, 980), (640, 1200), (230, 1200)], ('#ffc25a', .28))
    p.glow(415, 860, 330, '#ffc25a', .5)
    # Hats drying on a line, a tree, and two brothers.
    p.line([(740, 640), (1120, 600)], '#3a2a1a', 4)
    p.rect(1108, 470, 24, 560, '#3a2416')
    for i in range(3):
        with p.at(810 + i * 105, 660 - i * 11, .72):
            i_hat(p)
    for x, y, r in ((1120, 440, 120), (1040, 400, 90), (1190, 380, 110), (1110, 330, 100)):
        p.oval(x, y, r, r * .8, R.choice(['#2c5a34', '#24502e', '#336a3c']))
    person(p, 760, 1020, 1.55, '#2c4a7a')
    person(p, 885, 1024, 1.5, '#6a3a24', flip=-1)
    p.line([(808, 890), (838, 870), (858, 905)], '#2c4a7a', 22)
    p.line([(838, 918), (812, 930)], '#6a3a24', 20)
    with p.at(980, 1120, 1.3):
        p.rect(-60, -40, 120, 80, '#8a4c1e', 10, '#2c1606', 3)
        p.rect(-60, -12, 120, 8, '#5a3012')
        p.rect(-16, -54, 32, 16, ('#000000', 0), 6, '#2c1606', 5)
    return p


# ------------------------------------------------- pictures to choose from

def frame(p):
    p.rect(0, 0, p.w, p.h, '#f3eee2')
    p.c.rectangle(18, 18, p.w - 36, p.h - 60)
    p.c.clip()


def sky(p, *c):
    p.rect(0, 0, p.w, p.h, p.down(0, p.h, *c))


def sepia(p, name):
    a = p.array()[..., :3].astype(np.float32)
    g = a @ np.array([.114, .587, .299], np.float32)
    s = np.dstack([g * .72 + 8, g * .9 + 12, g * 1.02 + 18])
    a = np.clip(a * .6 + s * .4, 0, 255).astype(np.uint8)
    cv2.imwrite(str(OUT / f'{name}.webp'), a, [cv2.IMWRITE_WEBP_QUALITY, 84])


def bridges():
    for k in range(4):
        p = P(420)
        frame(p)
        sky(p, '#7a9ac0', '#e8d0a8', '#e8d0a8')
        ink = '#3a2e2a'
        if k == 0:    # a hanging bridge between two green shores, domes behind
            p.curve([(0, 270), (60, 200), (150, 210), (190, 250), (190, 280), (100, 290), (0, 290)], '#6a7a5a', fill=True)
            for x, r in ((70, 26), (110, 16)):
                p.oval(x, 214, r, r, '#5a4a4a')
                p.rect(x - r - 9, 160, 5, 60, '#5a4a4a')
                p.rect(x + r + 4, 160, 5, 60, '#5a4a4a')
            p.curve([(420, 270), (370, 220), (320, 230), (280, 270), (300, 290), (380, 290), (420, 290)], '#6a7a5a', fill=True)
            p.rect(0, 280, 420, 140, p.down(280, 380, '#6a8aa4', '#34506a'))
            p.line([(0, 236), (420, 236)], ink, 7)
            for x in (130, 310):
                p.rect(x - 9, 100, 7, 190, ink)
                p.rect(x + 3, 100, 7, 190, ink)
                for y in (120, 170):
                    p.line([(x - 6, y), (x + 6, y)], ink, 5)
            p.curve([(0, 220), (60, 190), (100, 140), (130, 102), (180, 250), (260, 250), (310, 102), (340, 140), (380, 190), (420, 220)], ink, 3.5)
            for x in range(145, 300, 12):
                t = (x - 220) / 90
                p.line([(x, 232), (x, 214 - 112 * (1 - t * t) + 112 * 0 + 2 * 0 + 0 if False else 102 + 111 * (1 - t * t))], ink, 1)
        elif k == 1:  # an arch of steel with two pairs of stone towers
            p.rect(0, 280, 420, 140, p.down(280, 380, '#6a8aa4', '#34506a'))
            for x in (60, 330):
                p.rect(x, 130, 30, 170, '#a08a6a')
                p.rect(x - 4, 124, 38, 10, '#8a745a')
            p.c.new_path()
            p.c.arc(210, 330, 190, math.pi * 1.13, math.pi * 1.87)
            p.src(ink)
            p.c.set_line_width(8)
            p.c.stroke()
            p.c.new_path()
            p.c.arc(210, 400, 230, math.pi * 1.24, math.pi * 1.76)
            p.c.stroke()
            for i in range(-8, 9):
                x = 210 + i * 17
                p.line([(x, 330 - math.sqrt(190 ** 2 - (x - 210) ** 2)), (x, 400 - math.sqrt(230 ** 2 - (x - 210) ** 2))], ink, 2)
            p.line([(0, 236), (420, 236)], ink, 7)
        elif k == 2:  # two towers like a castle, with a road that opens
            p.rect(0, 290, 420, 130, p.down(290, 390, '#7a8a90', '#3a4a54'))
            for x in (120, 270):
                p.rect(x, 110, 46, 200, '#b0a088')
                for d in (0, 38):
                    p.poly([(x + d - 2, 110), (x + d + 4, 80), (x + d + 10, 110)], '#5a6a7a')
                p.poly([(x + 6, 110), (x + 23, 60), (x + 40, 110)], '#5a6a7a')
                for y in (130, 170, 210):
                    p.rect(x + 14, y, 18, 24, '#5a5044', 6)
            p.rect(166, 150, 104, 12, '#8aa0b0')
            p.line([(166, 262), (212, 236)], ink, 8)
            p.line([(270, 262), (224, 236)], ink, 8)
            p.curve([(0, 220), (50, 240), (90, 200), (120, 150)], '#8aa0b0', 5)
            p.curve([(420, 220), (380, 240), (340, 200), (316, 150)], '#8aa0b0', 5)
            p.line([(0, 262), (120, 262)], ink, 8)
            p.line([(316, 262), (420, 262)], ink, 8)
        else:         # an old stone bridge with statues
            p.rect(0, 290, 420, 130, p.down(290, 390, '#7a8a90', '#3a4a54'))
            p.poly([(150, 220), (200, 180), (270, 176), (330, 220)], '#8a7a6a')
            for x in (230, 250):
                p.poly([(x - 6, 180), (x, 110), (x + 6, 180)], '#6a5a52')
            p.rect(0, 226, 420, 60, '#a08c70')
            for x in range(40, 420, 86):
                p.c.new_path()
                p.c.arc(x, 300, 32, math.pi, TAU)
                p.fill('#4a5a64')
                p.rect(x + 36, 200, 12, 28, '#5a4c40')
                p.oval(x + 42, 194, 6, 7, '#5a4c40')
            p.rect(0, 222, 420, 7, '#c0ac8c')
        sepia(p, f'bridge{k}')


def mountains():
    shapes = [
        [(20, 330), (110, 260), (160, 190), (196, 84), (214, 62), (232, 96), (256, 150), (310, 250), (400, 330)],                              # a horn
        [(20, 330), (90, 220), (130, 170), (166, 190), (206, 120), (246, 180), (290, 150), (340, 230), (400, 330)],                            # three heads
        [(20, 330), (80, 240), (120, 200), (150, 150), (290, 146), (320, 200), (350, 240), (400, 330)],                                        # a table
        [(20, 330), (100, 280), (150, 220), (190, 160), (212, 150), (234, 160), (274, 220), (320, 280), (400, 330)],                           # a cone
    ]
    for k, s in enumerate(shapes):
        p = P(420)
        frame(p)
        sky(p, '#f0a868', '#ffe0a0', '#ffe0a0')
        p.poly([(0, 330), *s, (420, 330), (420, 420), (0, 420)], '#26345a')
        p.poly([(0, 350), (140, 320), (260, 345), (420, 315), (420, 420), (0, 420)], '#16223c')
        p.save(f'mountain{k}')


def shadows():
    """A stick at noon, with its shadow: long to the right, to the left, short, none."""
    for k, (dx, dy) in enumerate(((0, 0), (120, 26), (-120, 26), (52, 12))):
        p = P(420)
        frame(p)
        sky(p, '#4f8fd0', '#cfe4ee', '#cfe4ee')
        p.poly([(0, 210), (420, 210), (420, 420), (0, 420)], p.down(210, 380, '#d8b878', '#b08a4c'))
        sx = 210 - dx * 1.1
        p.glow(sx, 70, 80, '#fff2b0', 1)
        p.oval(sx, 70, 24, 24, '#ffe680')
        p.line([(18, 322), (402, 322)], '#c2262e', 5)
        if dx:
            p.poly([(203, 322), (217, 322), (212 + dx, 322 + dy), (208 + dx, 322 + dy)], ('#3a2a18', .6))
        else:
            p.oval(210, 323, 13, 5, ('#3a2a18', .6))
        p.rect(203, 180, 14, 144, p.across(203, 217, '#8a5a2c', '#d09a5a', '#6a4018'))
        p.oval(210, 180, 9, 5, '#e0b47a')
        p.save(f'shadow{k}')


def churches():
    for k in range(4):
        p = P(420)
        frame(p)
        sky(p, '#7aa4cc', '#e8dcc0', '#e8dcc0')
        wall = p.across(80, 340, '#b08a68', '#d8b490', '#a07a5a')
        if k == 0:    # three sky blue domes
            p.rect(70, 220, 280, 160, wall)
            for x, r in ((130, 40), (210, 50), (290, 40)):
                p.rect(x - r * .9, 196, r * 1.8, 40, '#c8a480')
                p.oval(x, 196, r, r * 1.05, p.across(x - r, x + r, '#3f86c8', '#a4d4f0', '#2a66a4'), '#1f4a7a', 2)
                p.rect(x - 7, 196 - r * 1.3, 14, 18, '#f0e4cc')
                p.line([(x, 196 - r * 1.3), (x, 196 - r * 1.7)], '#3a2a1a', 3)
            for x in range(90, 340, 40):
                p.rect(x, 270, 20, 70, '#4a3626', 10)
        elif k == 1:  # two pointed towers
            p.rect(90, 230, 240, 150, wall)
            for x in (90, 260):
                p.rect(x, 140, 70, 240, wall)
                p.poly([(x - 4, 140), (x + 35, 40), (x + 74, 140)], '#7a6a5a')
                p.rect(x + 25, 170, 20, 50, '#4a3626', 10)
            p.oval(210, 270, 26, 26, '#4a6a8a', '#e8d8b8', 5)
            p.rect(192, 320, 36, 60, '#4a3626', 16)
        elif k == 2:  # one white dome above the sea
            p.rect(0, 300, 420, 120, '#3a6a94')
            p.oval(210, 210, 62, 62, '#2f6ab4')
            p.rect(130, 210, 160, 130, '#fbf8f0')
            p.rect(130, 208, 160, 10, '#fbf8f0')
            cross(p, 210, 128, 36, '#fbf8f0')
            p.rect(192, 270, 36, 70, '#2f6ab4', 16)
        else:         # five golden onions
            p.rect(100, 220, 220, 160, '#f4ead8')
            for x, y, r in ((130, 190, 22), (290, 190, 22), (170, 170, 24), (250, 170, 24), (210, 130, 32)):
                p.rect(x - r * .6, y, r * 1.2, 60, '#f4ead8', 0, ('#a89a80', .8), 1)
                p.curve([(x, y - r * 1.9), (x + r * .3, y - r), (x + r * 1.3, y - r * .7), (x + r * .6, y + 4), (x - r * .6, y + 4), (x - r * 1.3, y - r * .7), (x, y - r * 1.9)] if False else
                        [(x - r * .6, y + 4), (x - r * 1.5, y - r * .8), (x - r * .2, y - r * 1.1), (x, y - r * 1.9), (x + r * .2, y - r * 1.1), (x + r * 1.5, y - r * .8), (x + r * .6, y + 4)], '#d8a838', fill=True)
                cross(p, x, y - r * 2.4, r * 1.1, '#a87a1c')
        p.rect(0, 376, 420, 50, '#8a7a5a')
        sepia(p, f'church{k}')


# ------------------------------------------------ things to put together

def torn():
    p = P(1000, 620, '#f4efe2')
    p.rect(0, 0, 1000, 120, '#7a1e3a')
    plane(p, 90, 62, 1.1, '#f4efe2', -10)
    p.text('BOARDING PASS', 170, 80, 50, '#f4efe2')
    p.line([(690, 120), (690, 620)], ('#7a6236', .7), 4, [14, 12])
    p.text('MORA / ELIAS', 50, 200, 44, '#22304a')
    p.text('DOH', 46, 350, 114, '#22304a')
    p.poly([(368, 294), (420, 310), (368, 326), (378, 310)], '#22304a')
    p.text('IST', 444, 350, 120, '#22304a')
    p.text('KJ 239', 50, 440, 44, '#22304a', 'mono')
    p.text('12 MAR', 270, 440, 44, '#22304a', 'mono')
    p.text('07:40', 480, 440, 44, '#22304a', 'mono')
    p.text('14C', 730, 220, 80, '#22304a')
    for i in range(70):
        p.rect(50 + i * 8.6, 490, R.choice([2, 3, 5]), 90, '#22304a')
    for i in range(15):
        for j in range(15):
            if R.random() < .5 or (i < 4 and j < 4):
                p.rect(730 + i * 15, 290 + j * 15, 15, 15, '#22304a')
    p.save('pass', 4)

    p = P(1000, 1000, '#e8d5a4')
    for _ in range(500):
        x, y = R.uniform(0, 1000), R.uniform(0, 1000)
        p.oval(x, y, R.uniform(4, 60), R.uniform(4, 40), (R.choice(['#c8a868', '#f4e8c8', '#a8824a']), .06))
    p.rect(60, 60, 880, 330, '#22386e', 8, '#c9a24a', 8)
    for i in range(22):
        a = i / 22 * TAU
        p.line([(500, 225), (500 + 700 * math.cos(a), 225 + 700 * math.sin(a))] if False else [(500 + 90 * math.cos(a), 225 + 90 * math.sin(a)), (500 + 125 * math.cos(a), 225 + 125 * math.sin(a))], '#e2bd5c', 7)
    p.oval(500, 225, 82, 82, '#e2bd5c', '#8a6420', 4)
    cross(p, 500, 225, 120, '#5a0f14')
    for s in (-1, 1):
        x = 500
        p.curve([(x + s * 150, 340), (x + s * 230, 330), (x + s * 240, 120), (x + s * 330, 110)], '#4a9a5a', 9)
        for k in range(6):
            p.oval(x + s * (190 + k * 30), 330 - k * 42, 20, 13, '#4a9a5a')
        for k, c in ((0, '#c2262e'), (1, '#e09a2a'), (2, '#c2262e')):
            p.oval(x + s * (330 + k * 28), 110 + k * 60, 20, 20, c, '#f4e8c8', 4)
    p.rect(70, 430, 170, 200, '#8c1f1f', 6, '#c9a24a', 7)
    p.curve([(200, 470), (100, 440), (90, 610), (200, 600)], '#e2bd5c', 22)
    p.line([(110, 535), (170, 535)], '#e2bd5c', 18)
    for j in range(9):
        y = 465 + j * 58
        x = 280 if j < 3 else 80
        while x < 900:
            w = R.uniform(26, 90)
            p.curve([(x, y), (x + w * .2, y - 34), (x + w * .4, y + 20), (x + w * .5, y - 6), (x + w * .6, y - 30), (x + w * .8, y + 16), (x + w, y - 6)], '#33201a' if R.random() > .06 else '#8c1f1f', 6)
            x += w + 20
    p.save('page', 5, .12)

    p = P(1000, 760, '#f3eee2')
    p.rect(40, 40, 920, 640, p.down(40, 680, '#e4d2ac', '#c8a878'))
    p.poly([(40, 330), (200, 210), (330, 290), (520, 170), (720, 300), (960, 220), (960, 500), (40, 500)], '#a88a62')
    p.rect(40, 470, 920, 210, '#8a6e4a')
    p.rect(560, 250, 360, 290, '#e8d8b6')
    p.poly([(530, 260), (590, 170), (890, 170), (950, 260)], '#6a4a30')
    p.rect(690, 370, 90, 170, '#4a3220')
    person(p, 470, 590, 2.0, '#5a4632')                       # the father
    with p.at(290, 610, 1.35):
        person(p, 0, 0, 1, '#4a5a6a', False)
    with p.at(640, 612, 1.25):
        person(p, 0, 0, 1, '#7a5a3a', False)
    for x, y in ((290, 437), (640, 452)):                       # both boys are young
        p.oval(x, y, 27, 32, '#ecc8a0', '#5a3a20', 2)
        p.c.new_path()
        p.c.arc(x, y - 6, 29, math.pi, TAU)
        p.fill('#2c1c12')
    with p.at(470, 470, 1.1):
        i_book(p)
    a = p.array()[..., :3].astype(np.float32)
    g = a @ np.array([.114, .587, .299], np.float32)
    a = np.clip(np.dstack([g * .7, g * .88, g * 1.02 + 6]), 0, 255).astype(np.uint8)
    a[:40] = a[680:] = (226, 238, 243)
    a[:, :40] = a[:, 960:] = (226, 238, 243)
    cv2.imwrite(str(OUT / 'family.webp'), a, [cv2.IMWRITE_WEBP_QUALITY, 86])


def disc():
    """The round lid of a box: a ship under sun and moon. Its rings turn."""
    p = P(900)
    p.oval(450, 450, 448, 448, p.down(0, 900, '#7a4a1c', '#c9a24a', '#7a4a1c'))
    p.oval(450, 450, 436, 436, p.down(0, 900, '#1a2a62', '#3a6aa4', '#e8b070'))
    p.c.save()
    p.c.arc(450, 450, 436, 0, TAU)
    p.c.clip()
    for i in range(48):
        a = i / 48 * TAU
        p.oval(450 + 400 * math.cos(a), 450 + 400 * math.sin(a), 6, 6, '#f4e2a8')
    p.glow(690, 250, 160, '#fff2b0', .9)
    p.oval(690, 250, 58, 58, '#ffe07a', '#c98a1c', 5)
    p.curve([(196, 200), (130, 220), (140, 320), (226, 304), (180, 300), (164, 230), (196, 200)], '#e8ecf4', fill=True)
    stars(p, 60, 420)
    p.rect(0, 560, 900, 340, p.down(560, 900, '#1f6a8c', '#0f2f52'))
    for j in range(6):
        for i in range(12):
            x, y = i * 86 + (j % 2) * 43 - 30, 590 + j * 52
            p.curve([(x, y), (x + 14, y - 20), (x + 40, y - 20), (x + 50, y)], ('#bfe4ee', .8), 6)
    p.curve([(230, 520), (290, 640), (600, 650), (690, 500), (640, 540), (300, 560), (230, 520)], '#7a3a1c', fill=True)
    p.line([(455, 560), (455, 230)], '#4a2410', 14)
    p.curve([(300, 280), (380, 330), (530, 330), (620, 280), (600, 380), (610, 440), (630, 490), (530, 460), (390, 460), (290, 490), (330, 420), (320, 340), (300, 280)], '#f4e8cc', fill=True)
    cross(p, 458, 385, 130, '#8c1f1f')
    p.poly([(455, 230), (530, 206), (455, 186)], '#c2262e')
    p.c.restore()
    p.save('disc', alpha=True)


# -------------------------------------------------------------------- maps

def rings(topo, name):
    j = json.load(open(topo))
    s, t = j['transform']['scale'], j['transform']['translate']
    arcs = []
    for a in j['arcs']:
        x = y = 0
        l = []
        for d in a:
            x += d[0]
            y += d[1]
            l.append((x * s[0] + t[0], y * s[1] + t[1]))
        arcs.append(l)

    def ring(r):
        out = []
        for i in r:
            l = arcs[i] if i >= 0 else arcs[~i][::-1]
            out += l[1 if out else 0:]
        return out
    for g in j['objects'][name]['geometries']:
        ps = g['arcs'] if g['type'] == 'MultiPolygon' else [g['arcs']] if g['type'] == 'Polygon' else []
        yield g.get('properties', {}).get('name'), [ring(r) for q in ps for r in q]


def maps(topo):
    # The world as an old sheet: from 60 south to 78 north.
    w, hh = 2160, 828
    p = P(w, hh)
    p.rect(0, 0, w, hh, p.down(0, hh, '#7fa4b0', '#96b8bc', '#7a9eac'))
    for name, rs in rings(topo, 'countries'):
        c = R.choice(['#ead8ac', '#e2caa0', '#eedfba', '#dcc596', '#e6d2a2'])
        p.c.new_path()
        for r in rs:
            # Unrolled, so that a country over the date line stays in one piece.
            xs, off = [], 0
            for i, (x, _) in enumerate(r):
                if i and abs(x - r[i - 1][0]) > 180:
                    off += 360 if x < r[i - 1][0] else -360
                xs.append(x + off)
            for turn in (-360, 0, 360):
                for i, (_, y) in enumerate(r):
                    (p.c.line_to if i else p.c.move_to)((xs[i] + turn + 180) * 6, (78 - y) * 6)
                p.c.close_path()
        p.fill(c, ('#7a5a2e', .75), 1.3)
    for lat in (0,):
        p.line([(0, (78 - lat) * 6), (w, (78 - lat) * 6)], ('#c2262e', .6), 2, [10, 8])
    p.save('world', 6, 0, 80)
    # The south of Ecuador with six towns.
    x0, y0, k = -81.4, 1.6, 150     # 6.6 degrees each way
    p = P(1000)
    p.rect(0, 0, 1000, 1000, p.down(0, 1000, '#7fa4b0', '#96b8bc'))
    for name, rs in rings(topo.replace('50m', '10m'), 'countries'):
        if name not in ('Ecuador', 'Peru', 'Colombia', 'Brazil'):
            continue
        p.c.new_path()
        for r in rs:
            for i, (x, y) in enumerate(r):
                (p.c.line_to if i else p.c.move_to)((x - x0) * k, (y0 - y) * k)
            p.c.close_path()
        p.fill('#eedfba' if name == 'Ecuador' else '#cbb688', ('#7a5a2e', .9), 4)
    for i in range(46):                                          # the Andes
        t = i / 45
        lat = 1 - t * 5.8
        lon = -78.0 - 1.35 * t + .35 * math.sin(i * 2.4)
        x, y, s = (lon - x0) * k, (y0 - lat) * k, R.uniform(13, 22)
        p.poly([(x - s, y + s * .7), (x, y - s), (x + s, y + s * .7)], '#a8854e', ('#5a3e1c', .8), 2)
        p.poly([(x - s * .35, y - s * .4), (x, y - s), (x + s * .35, y - s * .4)], '#fbf6ea')
    p.line([(0, y0 * k), (1000, y0 * k)], ('#c2262e', .8), 5, [16, 12])
    p.oval((-79.0 - x0) * k, (y0 + 2.9) * k, 11, 11, '#c2262e', '#ffffff', 3)
    p.save('ecuador', 6, .1, 82)


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    for f, v in ((suitcase, .35), (street, .3), (library, .4), (swiss, .25), (quito, .2), (sigsig, .3)):
        f().save(f.__name__, 5, v)
    for f in (bridges, mountains, shadows, churches, torn, disc):
        f()
    sheet = P(200 * 6, 200 * 4)
    for i, (n, f) in enumerate(ITEMS.items()):
        with sheet.at(100 + i % 6 * 200, 100 + i // 6 * 200, 1.7):
            f(sheet)
    sheet.save('things', alpha=True, q=88)
    (OUT / 'spots.json').write_text(json.dumps({'things': list(ITEMS), **SPOTS}, separators=(',', ':')) + '\n')
    if len(sys.argv) > 1:
        maps(sys.argv[1])
