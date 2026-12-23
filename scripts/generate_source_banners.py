#!/usr/bin/env python3
"""Generate 800x250 dark-slate manga/halftone illustrated source banners.

Left ~42% remains clean dark #0F111A so Flutter overlays bold condensed uppercase
titles and colored accent underline bars cleanly. Right ~58% holds high-contrast
B&W ink & Ben-Day halftone silhouettes illuminated by vibrant theme energy streaks.
"""

from __future__ import annotations

import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 800, 250
BG_RGB = (15, 17, 26)  # #0F111A

# (id, motif, accent_rgb, secondary_rgb, seed)
BANNERS = [
    ("qidian", "dragon", (0, 229, 255), (34, 211, 238), 101),
    ("wuxiaclick", "katana", (225, 29, 72), (251, 113, 133), 114),
    ("royalroad", "pagoda", (16, 185, 129), (56, 225, 169), 702),
    ("scribblehub", "mountain_compass", (99, 102, 241), (139, 142, 255), 703),
    ("wtrlab", "punch", (56, 189, 248), (96, 229, 255), 704),
    ("novelbuddy", "katana", (52, 211, 153), (92, 251, 193), 705),
    ("allnovel", "grimoire", (56, 189, 248), (125, 211, 252), 102),
    ("novelfull", "scroll", (59, 130, 246), (147, 197, 253), 103),
    ("readnovelfull", "grimoire", (99, 102, 241), (165, 180, 252), 104),
    ("novlove", "blossom", (244, 114, 182), (251, 207, 232), 105),
    ("freewebnovel", "mountain_compass", (16, 185, 129), (110, 231, 183), 106),
    ("libread", "cinema", (14, 165, 233), (54, 205, 255), 711),
    ("fanmtl", "dragon", (20, 184, 166), (45, 212, 191), 107),
    ("wuxiabox", "pagoda", (245, 158, 11), (251, 191, 36), 108),
    ("mtlnovelme", "scroll", (6, 182, 212), (103, 232, 249), 109),
    ("mtlbooks", "crest", (34, 211, 238), (74, 251, 255), 715),
    ("lnmtl", "cup", (148, 163, 184), (188, 203, 224), 716),
    ("fenrirealm", "dragon", (167, 139, 250), (207, 179, 255), 717),
    ("fucknovelpia", "portal", (251, 113, 133), (255, 153, 173), 718),
    ("indowebnovel", "pagoda", (74, 222, 128), (114, 255, 168), 719),
    ("pawread", "mountain_compass", (251, 191, 36), (255, 231, 76), 720),
    ("readonlinefreebook", "punch", (96, 165, 250), (136, 205, 255), 721),
    ("skynovels", "katana", (56, 189, 248), (96, 229, 255), 722),
    ("hiraeth", "phoenix", (236, 72, 153), (249, 168, 212), 110),
    ("sonicmtl", "portal", (139, 92, 246), (196, 181, 253), 111),
    ("lightnovelstranslations", "grimoire", (34, 197, 94), (134, 239, 172), 112),
    ("nobadnovel", "mountain_compass", (251, 146, 60), (253, 186, 116), 113),
    ("meionovels", "eye", (129, 140, 248), (169, 180, 255), 727),
    ("sakuranovel", "cinema", (249, 168, 212), (255, 208, 252), 728),
    ("asurascans", "portal", (168, 85, 247), (216, 180, 254), 201),
    ("weebcentral", "portal", (56, 189, 248), (99, 102, 241), 202),
    ("flamecomics", "phoenix", (249, 115, 22), (253, 186, 116), 203),
    ("mangakatana", "katana", (225, 29, 72), (251, 113, 133), 204),
    ("mangahere", "punch", (239, 68, 68), (252, 165, 165), 205),
    ("mangaread", "eye", (14, 165, 233), (125, 211, 252), 206),
    ("manhwatop", "tower", (217, 70, 239), (244, 114, 182), 207),
    ("toonily", "blossom", (244, 63, 94), (253, 164, 175), 208),
    ("arenascan", "punch", (250, 204, 21), (253, 224, 71), 209),
    ("thunderscans", "tower", (59, 130, 246), (56, 189, 248), 210),
    ("kiryuu", "dragon", (16, 185, 129), (52, 211, 153), 211),
    ("animexin", "pagoda", (239, 68, 68), (252, 165, 165), 301),
    ("donghuastream", "dragon", (34, 211, 238), (96, 165, 250), 302),
    ("anilist_donghua", "dragon", (6, 182, 212), (251, 191, 36), 303),
    ("anilist_anime", "eye", (96, 165, 250), (191, 219, 254), 304),
    ("naruldonghua", "eye", (0, 229, 255), (40, 255, 255), 744),
    ("chikianimation", "cinema", (245, 158, 11), (255, 198, 51), 745),
    ("donghua4k", "blossom", (56, 189, 248), (96, 229, 255), 746),
    ("anime4i", "studio_mic", (168, 85, 247), (208, 125, 255), 747),
    ("luciferdonghua", "tv", (220, 38, 38), (255, 78, 78), 748),
    ("lmanime", "crest", (20, 184, 166), (60, 224, 206), 749),
    ("wowtopix", "cup", (236, 72, 153), (255, 112, 193), 750),
    ("mydonghua", "dragon", (45, 212, 191), (85, 252, 231), 751),
    ("animekill", "portal", (244, 63, 94), (255, 103, 134), 752),
    ("donghuanation", "pagoda", (52, 211, 153), (92, 251, 193), 753),
    ("animecube", "mountain_compass", (129, 140, 248), (169, 180, 255), 754),
    ("donghuaworld", "punch", (20, 184, 166), (60, 224, 206), 755),
    ("animekhor", "katana", (251, 146, 60), (255, 186, 100), 756),
    ("kisskh", "cinema", (125, 211, 252), (56, 189, 248), 401),
    ("dramahq", "scroll", (244, 114, 182), (255, 154, 222), 758),
    ("kissasia", "grimoire", (56, 189, 248), (96, 229, 255), 759),
    ("kissbae", "phoenix", (251, 113, 133), (255, 153, 173), 760),
    ("asianc", "eye", (52, 211, 153), (92, 251, 193), 761),
    ("kshow123", "cinema", (251, 191, 36), (255, 231, 76), 762),
    ("dramanice", "blossom", (168, 85, 247), (208, 125, 255), 763),
    ("animeloads", "studio_mic", (96, 165, 250), (136, 205, 255), 764),
    ("myasiantv", "tv", (236, 72, 153), (255, 112, 193), 765),
    ("onlykdrama", "crest", (244, 63, 94), (255, 103, 134), 766),
    ("mkvdrama", "cup", (34, 197, 94), (74, 237, 134), 767),
    ("dramaday", "dragon", (56, 189, 248), (96, 229, 255), 768),
    ("onetouchtv", "portal", (6, 182, 212), (46, 222, 252), 769),
    ("dramadex", "pagoda", (139, 92, 246), (179, 132, 255), 770),
    ("youtube", "studio_mic", (245, 158, 11), (253, 224, 71), 501),
    ("dailymotion", "studio_mic", (251, 191, 36), (249, 115, 22), 502),
    ("bilibili", "tv", (34, 211, 238), (244, 114, 182), 503),
    ("patreon", "crest", (245, 158, 11), (251, 146, 60), 504),
    ("buymeacoffee", "cup", (250, 204, 21), (245, 158, 11), 505),
    ("kofi", "cup", (251, 113, 133), (251, 191, 36), 506),
]


def _speedlines(draw: ImageDraw.ImageDraw, cx: int, cy: int, rng: random.Random, color: tuple[int, int, int, int], count: int = 64, min_r: int = 45, max_r: int = 460) -> None:
    for _ in range(count):
        ang = rng.uniform(0, math.tau)
        r0 = rng.uniform(min_r, min_r + 90)
        r1 = rng.uniform(r0 + 80, max_r)
        w = rng.randint(1, 5)
        x0, y0 = cx + math.cos(ang) * r0, cy + math.sin(ang) * r0
        x1, y1 = cx + math.cos(ang) * r1, cy + math.sin(ang) * r1
        draw.line([(x0, y0), (x1, y1)], fill=color, width=w)


def _draw_dragon(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 640, 125, rng, (*accent, 110), count=56, min_r=60, max_r=420)
    # Swirling qi ribbons behind
    for i in range(5):
        y_off = 30 + i * 44
        pts = [(330 + t * 28, y_off + math.sin(t * 0.65 + i) * 38) for t in range(20)]
        glow.line(pts, fill=(*sec, 130 - i * 16), width=9 - i)
    # Bold ink serpentine dragon neck & head silhouette
    body = [(360, 260), (450, 195), (520, 115), (605, 85), (665, 118), (620, 155), (545, 175), (495, 250)]
    art.polygon(body, fill=(235, 238, 245))
    art.line(body + [body[0]], fill=(12, 14, 22), width=6)
    # Scales / ink hatches
    for k in range(6):
        hx = 435 + k * 28
        hy = 195 - k * 14
        art.arc((hx - 20, hy - 18, hx + 20, hy + 18), 210, 350, fill=(20, 24, 34), width=4)
    # Glowing sword blade streak behind dragon head
    glow.polygon([(390, 235), (785, 20), (795, 34), (402, 248)], fill=(*accent, 210))
    art.line([(420, 230), (778, 28)], fill=(255, 255, 255), width=3)
    # Dragon horns, snout, jaw
    art.polygon([(575, 86), (525, 18), (595, 64)], fill=(248, 250, 255), outline=(12, 14, 22), width=4)
    art.polygon([(605, 82), (578, 12), (632, 68)], fill=(242, 245, 252), outline=(12, 14, 22), width=4)
    head = [(565, 92), (655, 64), (755, 76), (775, 108), (685, 126), (748, 160), (658, 168), (590, 148)]
    art.polygon(head, fill=(248, 250, 255), outline=(10, 12, 20), width=5)
    # Glowing eye
    glow.ellipse((634, 88, 660, 108), fill=(*accent, 255))
    art.ellipse((640, 92, 654, 104), fill=(255, 255, 255))


def _draw_portal(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    cx, cy = 620, 130
    _speedlines(glow, cx, cy, rng, (*accent, 125), count=72, min_r=70, max_r=430)
    # Dimensional arch & concentric glowing rings
    for r, w, col in [(138, 14, (*accent, 115)), (112, 8, (*sec, 185)), (86, 6, (*accent, 235)), (60, 4, (255, 255, 255, 220))]:
        glow.ellipse((cx - r, cy - r, cx + r, cy + r), outline=col, width=w)
    art.ellipse((cx - 102, cy - 102, cx + 102, cy + 102), fill=(238, 240, 250), outline=(15, 17, 26), width=5)
    art.ellipse((cx - 64, cy - 64, cx + 64, cy + 64), fill=(28, 22, 48), outline=(255, 255, 255), width=4)
    # Floating rock shards
    shards = [((410, 62), (446, 48), (434, 108)), ((742, 46), (782, 72), (754, 116)), ((438, 168), (470, 148), (464, 210))]
    for sh in shards:
        art.polygon(sh, fill=(210, 214, 226), outline=(12, 14, 22), width=3)
    # Lone cloaked swordsman silhouette stepping into portal
    art.polygon([(590, 250), (602, 152), (620, 132), (640, 152), (656, 250)], fill=(12, 14, 22))
    art.ellipse((609, 110, 631, 132), fill=(12, 14, 22))
    art.polygon([(596, 156), (540, 212), (594, 228)], fill=(18, 20, 32))
    art.line([(632, 185), (710, 112)], fill=(255, 255, 255), width=4)


def _draw_pagoda(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(art, 560, 110, rng, (38, 42, 56, 170), count=40, min_r=90, max_r=380)
    # Crimson sun behind pagoda
    glow.ellipse((460, 14, 650, 204), fill=(*accent, 235))
    art.ellipse((475, 28, 635, 188), fill=accent)
    # Cloud bands
    for y in [186, 212]:
        art.rounded_rectangle((350, y, 810, y + 34), radius=16, fill=(225, 228, 238))
    # Tiered pagoda silhouette
    cx = 645
    tiers = [(205, 146, 22), (168, 124, 20), (132, 102, 18), (98, 82, 17), (66, 62, 16)]
    for y, bw, bh in tiers:
        roof = [(cx - bw // 2 - 22, y + 8), (cx - bw // 2 + 12, y - 10), (cx + bw // 2 - 12, y - 10), (cx + bw // 2 + 22, y + 8)]
        art.polygon(roof, fill=(14, 16, 24), outline=(245, 247, 252), width=2)
        art.rectangle((cx - bw // 2 + 18, y + 8, cx + bw // 2 - 18, y + bh + 18), fill=(26, 30, 42), outline=(245, 247, 252), width=2)
        # Warm glowing windows
        glow.rectangle((cx - 8, y + 12, cx + 8, y + bh + 10), fill=(*sec, 190))
    # Spire
    art.line([(cx, 56), (cx, 12)], fill=(250, 252, 255), width=4)


def _draw_mountain_compass(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    # Layered ink mountain peaks
    glow.polygon([(350, 250), (490, 62), (610, 250)], fill=(*accent, 110))
    art.polygon([(340, 250), (470, 74), (585, 250)], fill=(230, 236, 234), outline=(12, 14, 22), width=4)
    art.polygon([(470, 74), (528, 160), (496, 250), (410, 250)], fill=(42, 48, 56))
    art.polygon([(475, 250), (615, 42), (765, 250)], fill=(242, 246, 244), outline=(12, 14, 22), width=4)
    art.polygon([(615, 42), (692, 152), (640, 250), (545, 250)], fill=(28, 34, 42))
    # Ornate compass rose
    cx, cy, r = 640, 142, 82
    glow.ellipse((cx - r - 12, cy - r - 12, cx + r + 12, cy + r + 12), outline=(*accent, 185), width=10)
    art.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(245, 248, 246), outline=(12, 14, 22), width=5)
    art.ellipse((cx - r + 14, cy - r + 14, cx + r - 14, cy + r - 14), outline=(28, 34, 42), width=3)
    for ang_deg in range(0, 360, 45):
        ang = math.radians(ang_deg)
        tip = r - 6 if ang_deg % 90 == 0 else r - 24
        perp = ang + math.pi / 2
        pts = [
            (cx + math.cos(ang) * tip, cy + math.sin(ang) * tip),
            (cx + math.cos(perp) * 12, cy + math.sin(perp) * 12),
            (cx - math.cos(ang) * 12, cy - math.sin(ang) * 12),
            (cx - math.cos(perp) * 12, cy - math.sin(perp) * 12),
        ]
        art.polygon(pts, fill=accent if ang_deg % 90 == 0 else (26, 30, 40), outline=(12, 14, 22), width=2)
    art.ellipse((cx - 10, cy - 10, cx + 10, cy + 10), fill=sec, outline=(12, 14, 22), width=3)


def _draw_punch(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 610, 125, rng, (*accent, 190), count=82, min_r=40, max_r=430)
    _speedlines(art, 610, 125, rng, (255, 255, 255, 200), count=30, min_r=70, max_r=420)
    # Stylized wrapped manga fist coming forward
    art.polygon([(475, 250), (505, 86), (595, 36), (722, 54), (768, 128), (748, 222), (620, 250)], fill=(246, 248, 252), outline=(10, 12, 18), width=6)
    # Knuckle bandages & ink lines
    for y_band in [88, 130, 174]:
        art.line([(505, y_band), (745, y_band + 18)], fill=(22, 24, 34), width=5)
    for x_kn in [575, 628, 682]:
        art.arc((x_kn - 22, 62, x_kn + 22, 142), 200, 355, fill=(14, 16, 24), width=6)
    glow.ellipse((550, 96, 675, 165), outline=(*sec, 180), width=6)


def _draw_katana(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    # Big crimson moon
    glow.ellipse((495, 12, 705, 222), fill=(*accent, 210))
    art.ellipse((510, 26, 690, 206), fill=accent)
    # Sweeping white/glow katana slash arc
    glow.arc((270, -60, 880, 290), 10, 170, fill=(*sec, 225), width=20)
    art.arc((280, -52, 870, 282), 14, 168, fill=(255, 255, 255), width=9)
    # Katana blade diagonally across moon
    art.polygon([(410, 220), (775, 28), (784, 38), (425, 232)], fill=(248, 250, 255), outline=(12, 14, 22), width=4)
    art.rectangle((425, 200, 444, 240), fill=(18, 20, 30), outline=(255, 255, 255), width=2)
    # Falling petals/sparks
    for _ in range(18):
        px, py = rng.randint(420, 770), rng.randint(20, 225)
        art.ellipse((px, py, px + 7, py + 4), fill=(255, 255, 255))


def _draw_tower(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 620, 160, rng, (*accent, 140), count=48, min_r=60, max_r=400)
    # Monolithic neon towers with floating shards
    towers = [(460, 120, 520, 250), (545, 58, 625, 250), (640, 22, 718, 250), (732, 92, 790, 250)]
    for x0, y0, x1, y1 in towers:
        art.rectangle((x0, y0, x1, y1), fill=(240, 242, 250), outline=(12, 14, 22), width=4)
        glow.line([(x0 + 10, y0 + 12), (x0 + 10, y1)], fill=(*accent, 210), width=5)
        for wy in range(y0 + 26, 238, 22):
            art.rectangle((x0 + 22, wy, x1 - 12, wy + 8), fill=(24, 28, 42))
    for sx, sy in [(415, 72), (508, 40), (755, 42)]:
        glow.polygon([(sx, sy), (sx + 26, sy - 16), (sx + 18, sy + 24)], fill=(*sec, 220))


def _draw_scroll(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 620, 125, rng, (*accent, 100), count=44, min_r=70, max_r=380)
    # Unrolled ancient scroll
    art.rounded_rectangle((435, 52, 735, 198), radius=14, fill=(244, 246, 252), outline=(12, 14, 22), width=5)
    art.rounded_rectangle((416, 36, 452, 214), radius=12, fill=(34, 42, 58), outline=(255, 255, 255), width=3)
    art.rounded_rectangle((720, 36, 756, 214), radius=12, fill=(34, 42, 58), outline=(255, 255, 255), width=3)
    # Glowing glyph lines
    for i, w in enumerate([190, 155, 210, 130]):
        yy = 82 + i * 26
        art.line([(472, yy), (472 + w, yy)], fill=(26, 32, 46), width=8)
        if i % 2 == 0:
            glow.line([(472, yy), (472 + w // 2, yy)], fill=(*accent, 230), width=4)
    # Glowing rune circle floating top-right
    glow.ellipse((635, 18, 725, 108), outline=(*sec, 220), width=6)


def _draw_grimoire(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 610, 135, rng, (*accent, 130), count=54, min_r=65, max_r=400)
    # Open spellbook perspective
    left_p = [(430, 82), (595, 108), (595, 216), (416, 192)]
    right_p = [(595, 108), (758, 76), (772, 188), (595, 216)]
    art.polygon(left_p, fill=(244, 246, 252), outline=(12, 14, 22), width=5)
    art.polygon(right_p, fill=(230, 236, 250), outline=(12, 14, 22), width=5)
    art.line([(595, 108), (595, 218)], fill=(12, 14, 22), width=8)
    # Rising magic sparks & quill
    for _ in range(28):
        px, py = rng.randint(460, 740), rng.randint(18, 125)
        r = rng.randint(2, 6)
        glow.ellipse((px - r, py - r, px + r, py + r), fill=(*sec, 220))
    art.polygon([(635, 142), (720, 22), (738, 36), (652, 148)], fill=(255, 255, 255), outline=(12, 14, 22), width=3)


def _draw_phoenix(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 615, 125, rng, (*accent, 165), count=64, min_r=50, max_r=420)
    # Radiant fire rings + swept wings
    glow.ellipse((525, 36, 705, 216), fill=(*sec, 120))
    wing_l = [(595, 136), (445, 36), (478, 118), (412, 140), (535, 178)]
    wing_r = [(615, 136), (765, 24), (725, 114), (792, 132), (668, 182)]
    art.polygon(wing_l, fill=(246, 248, 252), outline=(12, 14, 22), width=4)
    art.polygon(wing_r, fill=(246, 248, 252), outline=(12, 14, 22), width=4)
    glow.polygon([(575, 165), (605, 42), (638, 165), (605, 218)], fill=(*accent, 235))
    art.polygon([(588, 160), (605, 68), (624, 160), (605, 200)], fill=(255, 255, 255))


def _draw_eye(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 615, 125, rng, (*accent, 120), count=56, min_r=60, max_r=410)
    # Dramatic close-up anime eye
    eye_outline = [(415, 130), (515, 62), (675, 58), (775, 122), (685, 186), (520, 192)]
    art.polygon(eye_outline, fill=(248, 250, 255), outline=(12, 14, 22), width=6)
    art.line([(405, 126), (515, 56), (678, 52), (780, 114)], fill=(12, 14, 22), width=16)
    glow.ellipse((538, 66, 668, 186), fill=(*accent, 235))
    art.ellipse((548, 74, 658, 178), fill=(36, 48, 86), outline=(12, 14, 22), width=4)
    art.ellipse((576, 102, 630, 150), fill=(12, 14, 22))
    art.ellipse((556, 86, 588, 116), fill=(255, 255, 255))
    glow.ellipse((620, 138, 644, 162), fill=(*sec, 255))


def _draw_cinema(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    # Spotlight beams
    glow.polygon([(460, 0), (720, 0), (800, 250), (380, 250)], fill=(*accent, 80))
    # Tilted cinema filmstrip + play frame
    art.rounded_rectangle((432, 34, 756, 214), radius=14, fill=(242, 246, 252), outline=(12, 14, 22), width=6)
    art.rectangle((464, 68, 724, 180), fill=(22, 26, 40), outline=(12, 14, 22), width=3)
    for sx in range(446, 746, 36):
        art.rectangle((sx, 44, sx + 18, 58), fill=(20, 24, 34))
        art.rectangle((sx, 190, sx + 18, 204), fill=(20, 24, 34))
    glow.polygon([(568, 92), (568, 158), (636, 125)], fill=(*sec, 250))
    art.polygon([(574, 98), (574, 152), (626, 125)], fill=(255, 255, 255))


def _draw_blossom(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    # Soft glowing moon + sakura branch silhouettes & petals
    glow.ellipse((505, 16, 715, 226), fill=(*accent, 140))
    art.ellipse((525, 36, 695, 206), fill=(248, 244, 250), outline=(12, 14, 22), width=4)
    art.line([(360, 205), (560, 122), (760, 44)], fill=(14, 16, 24), width=14)
    art.line([(530, 134), (665, 154), (770, 192)], fill=(14, 16, 24), width=9)
    for bx, by, br in [(480, 155, 22), (555, 118, 28), (635, 92, 24), (710, 62, 20), (655, 156, 22)]:
        for p_idx in range(5):
            a = p_idx * math.tau / 5
            px, py = bx + math.cos(a) * br * 0.65, by + math.sin(a) * br * 0.65
            glow.ellipse((px - 10, py - 10, px + 10, py + 10), fill=(*accent, 210))
            art.ellipse((px - 8, py - 8, px + 8, py + 8), fill=(255, 242, 248))
        art.ellipse((bx - 6, by - 6, bx + 6, by + 6), fill=accent)


def _draw_studio_mic(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    # Golden audio waveform bars behind mic
    for i in range(28):
        bx = 370 + i * 16
        bh = int(18 + abs(math.sin(i * 0.55)) * 78 + rng.randint(0, 32))
        glow.rounded_rectangle((bx, 125 - bh, bx + 9, 125 + bh), radius=4, fill=(*accent, 185))
        art.rounded_rectangle((bx + 2, 125 - bh + 8, bx + 7, 125 + bh - 8), radius=2, fill=(255, 255, 255))
    # Studio condenser mic silhouette
    cx = 610
    art.rounded_rectangle((cx - 38, 36, cx + 38, 152), radius=36, fill=(244, 246, 252), outline=(12, 14, 22), width=6)
    for gy in range(62, 130, 14):
        art.line([(cx - 30, gy), (cx + 30, gy)], fill=(18, 22, 32), width=4)
    art.arc((cx - 56, 82, cx + 56, 178), 0, 180, fill=(255, 255, 255), width=8)
    art.line([(cx, 178), (cx, 232)], fill=(255, 255, 255), width=9)
    art.rounded_rectangle((cx - 42, 226, cx + 42, 242), radius=6, fill=(255, 255, 255))


def _draw_tv(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 610, 130, rng, (*sec, 120), count=46, min_r=65, max_r=380)
    # Retro anime TV monitor with rabbit-ear antennas
    art.line([(570, 62), (518, 16)], fill=(255, 255, 255), width=8)
    art.line([(650, 62), (702, 16)], fill=(255, 255, 255), width=8)
    glow.rounded_rectangle((476, 56, 744, 214), radius=26, outline=(*accent, 235), width=10)
    art.rounded_rectangle((482, 62, 738, 208), radius=22, fill=(242, 246, 252), outline=(12, 14, 22), width=6)
    art.rounded_rectangle((508, 86, 712, 184), radius=14, fill=(20, 24, 38))
    art.line([(552, 120), (578, 140)], fill=accent, width=10)
    art.line([(668, 120), (642, 140)], fill=sec, width=10)
    art.arc((590, 134, 630, 162), 0, 180, fill=(255, 255, 255), width=5)


def _draw_crest(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 615, 125, rng, (*accent, 150), count=58, min_r=60, max_r=400)
    # Royal shield crest + radiating rings
    glow.ellipse((505, 16, 725, 236), outline=(*sec, 190), width=10)
    shield = [(615, 28), (710, 62), (696, 156), (615, 224), (534, 156), (520, 62)]
    art.polygon(shield, fill=(248, 250, 255), outline=(12, 14, 22), width=6)
    inner = [(615, 50), (686, 76), (674, 148), (615, 198), (556, 148), (544, 76)]
    art.polygon(inner, fill=(22, 26, 40), outline=accent, width=5)
    # Crown emblem inside crest
    crown = [(576, 146), (566, 98), (596, 118), (615, 84), (634, 118), (664, 98), (654, 146)]
    glow.polygon(crown, fill=(*accent, 255))
    art.polygon(crown, fill=(255, 255, 255), outline=(12, 14, 22), width=3)


def _draw_cup(art: ImageDraw.ImageDraw, glow: ImageDraw.ImageDraw, accent: tuple[int, int, int], sec: tuple[int, int, int], rng: random.Random) -> None:
    _speedlines(glow, 615, 130, rng, (*accent, 135), count=52, min_r=60, max_r=380)
    # Steaming mug with glowing heart/burst
    for sx in [570, 608, 646]:
        pts = [(sx + math.sin(t * 0.9) * 10, 86 - t * 14) for t in range(5)]
        glow.line(pts, fill=(*sec, 220), width=7)
    art.arc((672, 112, 742, 186), 265, 95, fill=(255, 255, 255), width=14)
    art.rounded_rectangle((534, 96, 686, 206), radius=22, fill=(248, 250, 255), outline=(12, 14, 22), width=6)
    art.rounded_rectangle((514, 202, 706, 224), radius=11, fill=(242, 245, 252), outline=(12, 14, 22), width=4)
    # Heart/badge accent on mug
    hx, hy = 610, 150
    glow.ellipse((hx - 24, hy - 20, hx + 2, hy + 6), fill=(*accent, 255))
    glow.ellipse((hx - 2, hy - 20, hx + 24, hy + 6), fill=(*accent, 255))
    glow.polygon([(hx - 23, hy - 4), (hx + 23, hy - 4), (hx, hy + 24)], fill=(*accent, 255))


MOTIF_FN = {
    "dragon": _draw_dragon,
    "portal": _draw_portal,
    "pagoda": _draw_pagoda,
    "mountain_compass": _draw_mountain_compass,
    "punch": _draw_punch,
    "katana": _draw_katana,
    "tower": _draw_tower,
    "scroll": _draw_scroll,
    "grimoire": _draw_grimoire,
    "phoenix": _draw_phoenix,
    "eye": _draw_eye,
    "cinema": _draw_cinema,
    "blossom": _draw_blossom,
    "studio_mic": _draw_studio_mic,
    "tv": _draw_tv,
    "crest": _draw_crest,
    "cup": _draw_cup,
}


def _apply_halftone(art_img: Image.Image) -> Image.Image:
    """Convert monochrome artwork layer into crisp high-contrast manga halftone."""
    arr = np.array(art_img.convert("L"), dtype=np.float32) / 255.0
    yy, xx = np.mgrid[0:H, 0:W]
    # Rotated 45-degree Ben-Day screen grid (spacing ~6px)
    rot_u = (xx * 0.707 + yy * 0.707) / 5.5
    rot_v = (-xx * 0.707 + yy * 0.707) / 5.5
    screen = 0.5 + 0.25 * (np.cos(rot_u * math.tau) + np.cos(rot_v * math.tau))
    # Preserve pure whites/blacks, apply halftone dots on midtones
    halftone = np.where(arr > 0.78, 1.0, np.where(arr < 0.16, 0.0, (arr > screen * 0.92).astype(np.float32)))
    out_val = (halftone * 246).astype(np.uint8)
    rgb = np.stack([
        np.clip(out_val * 0.96, 15, 250).astype(np.uint8),
        np.clip(out_val * 0.97, 17, 252).astype(np.uint8),
        np.clip(out_val * 1.0, 26, 255).astype(np.uint8),
    ], axis=-1)
    return Image.fromarray(rgb, mode="RGB")


def render_banner(banner_id: str, motif: str, accent: tuple[int, int, int], sec: tuple[int, int, int], seed: int, out_dir: Path) -> None:
    rng = random.Random(seed)
    art = Image.new("RGBA", (W, H), (*BG_RGB, 255))
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ad = ImageDraw.Draw(art)
    gd = ImageDraw.Draw(glow)

    MOTIF_FN[motif](ad, gd, accent, sec, rng)

    # Apply manga Ben-Day halftone to ink artwork, then composite soft colored energy glow
    halftoned = _apply_halftone(art).convert("RGBA")
    glow_soft = glow.filter(ImageFilter.GaussianBlur(radius=9))
    combined = Image.alpha_composite(halftoned, glow_soft)
    combined = Image.alpha_composite(combined, glow)

    # Smooth left-to-right S-curve fade mask so left ~42% stays clean dark #0F111A
    x_norm = np.linspace(0.0, 1.0, W, dtype=np.float32)[None, :]
    t = np.clip((x_norm - 0.30) / 0.28, 0.0, 1.0)
    mask_arr = (t * t * (3.0 - 2.0 * t)) * 255.0
    mask = Image.fromarray(np.repeat(mask_arr, H, axis=0).astype(np.uint8), mode="L")

    bg = Image.new("RGBA", (W, H), (*BG_RGB, 255))
    bg.paste(combined, (0, 0), mask)

    # Subtle bottom-edge vignette for crisp card framing
    draw_bg = ImageDraw.Draw(bg)
    draw_bg.rectangle((0, 0, W - 1, H - 1), outline=(*accent, 42), width=2)

    out_path = out_dir / f"{banner_id}.png"
    bg.convert("RGB").save(out_path, optimize=True)


def main() -> None:
    repo_root = Path(__file__).resolve().parent.parent
    out_dir = repo_root / "assets" / "source_banners"
    out_dir.mkdir(parents=True, exist_ok=True)
    for b_id, motif, acc, sec, seed in BANNERS:
        render_banner(b_id, motif, acc, sec, seed, out_dir)
    print(f"Generated {len(BANNERS)} halftone banners in {out_dir}")


if __name__ == "__main__":
    main()
