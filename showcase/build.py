#!/usr/bin/env python3
"""Build the one-page "Again" showcase (a scroll-driven story) from the newest CI screenshots.

Usage:
  python build.py               # fetch newest successful build.yml run on main, rebuild site/
  python build.py --if-changed  # exit 3 (and do nothing) if state.json already has that run id
  python build.py --local DIR   # build from a folder of PNGs instead of GitHub (testing only;
                                # state.json is not touched)

Output: site/index.html + site/img/*.webp, and state.json (run id, short sha, date).
The load drawings on the page are original SVG recreations in the app's style (proportions and
colours from Tally/LoadGraphics.swift); screenshots sit beside them so people see the real app.
Adding a scene later: write an svg_*() drawing (150 x 100 box) and either call load_scene() (one
full-screen staged drawing, driven by FX.load through data-k / data-xs attributes) or duo_scene()
(two compact cells; add a KIND.<name> function in the page script that maps progress 0..1 to the
drawing and returns [number text, beats-last-time]). Scenes are appended in render() in page order;
a new section id only needs adding to the list below. The playable demo at the end is the DEMO
markup plus the last <script> in TEMPLATE (EX = demo data, DRAW = drawings, Tape = ruler physics).
Debug aid for headless check screenshots: index.html#solo=barbell:0.45 shows only that section,
unpinned, frozen at scroll progress 0.45 (ids: top, fast, dial, intro, barbell, dumbbell, stack, kettle, body,
cardio, more, hist, shots, try, end).
"""
import argparse
import html
import json
import math
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

REPO = "shepherd2047/again"
WORKFLOW = "build.yml"
ARTIFACT = "screenshots"
ROOT = Path(__file__).resolve().parent
SITE = ROOT / "site"
STATE = ROOT / "state.json"
IMG_W = 600
MAX_BYTES = 120 * 1024

# Equipment kinds of the live-* screenshots, in display order -> Chinese label.
KINDS = {"barbell": "杠铃", "dumbbell": "哑铃", "machine": "器械", "cable": "拉索",
         "kettlebell": "壶铃", "weighted": "负重", "assisted": "助力", "reps": "自重", "bodyweight": "自重",
         "duration": "计时", "timed": "计时", "distance": "距离"}

E = html.escape


def gh(*args):
    return subprocess.run(["gh", *args], check=True, capture_output=True, text=True,
                          encoding="utf-8").stdout


def find_run():
    runs = json.loads(gh("run", "list", "-R", REPO, "--workflow", WORKFLOW, "--branch", "main",
                         "--status", "success", "-L", "20",
                         "--json", "databaseId,headSha,createdAt"))
    runs.sort(key=lambda r: r["createdAt"], reverse=True)
    for r in runs:
        arts = json.loads(gh("api", f"repos/{REPO}/actions/runs/{r['databaseId']}/artifacts"))
        if any(a["name"] == ARTIFACT and not a.get("expired") for a in arts.get("artifacts", [])):
            return {"run_id": r["databaseId"], "sha": r["headSha"][:7], "date": r["createdAt"][:10]}
    sys.exit("No successful build.yml run on main with a 'screenshots' artifact.")


def convert(src: Path, dst: Path):
    with Image.open(src) as im:
        im = im.convert("RGB")
        im = im.resize((IMG_W, round(im.height * IMG_W / im.width)), Image.LANCZOS)
        q = 82
        while True:
            im.save(dst, "WEBP", quality=q, method=6)
            if dst.stat().st_size <= MAX_BYTES or q <= 40:
                return
            q -= 8


def load_shots(names):
    """{kind: stem} for live-* screenshots, in KINDS order then unknown. Dark variants only: the
    page is dark first, and a light screenshot in the middle of it glares."""
    found = {}
    for n in names:
        if n != "live" and not n.startswith("live-"):
            continue
        parts = n.split("-")[1:]
        variant = parts.pop() if parts and parts[-1] in ("dark", "light") else "dark"
        kind = "-".join(parts) or "barbell"
        if variant == "dark":
            found[kind] = n
    order = list(KINDS) + sorted(k for k in found if k not in KINDS)
    return {k: found[k] for k in order if k in found}


def label(kind):
    return KINDS.get(kind) or kind.replace("-", " ").title()


# ---------------------------------------------------------------- SVG drawings (150 x 100 box)

def f(x):
    return f"{x:g}"


def plate(x, y, w, h, fin, extra=""):
    return (f'<g{extra}><rect x="{f(x)}" y="{f(y)}" width="{f(w)}" height="{f(h)}" rx="{f(min(3.5, w / 2))}" '
            f'fill="url(#pf-{fin})"/><rect x="{f(x + 1.5)}" y="{f(y + 3)}" width="{f(min(2, w * .2))}" '
            f'height="{f(h - 6)}" rx="1" fill="#fff" fill-opacity=".28"/></g>')


def ghost(rects, cls):
    return f'<g class="{cls}">' + "".join(
        f'<rect x="{f(x)}" y="{f(y)}" width="{f(w)}" height="{f(h)}" rx="{f(min(3.5, w / 2))}"/>'
        for x, y, w, h in rects) + "</g>"


def mover(attr, values, shape, axis="x"):
    """An element that moves stage by stage; its markup carries the final position as default."""
    last = values[-1]
    tr = f"translate({f(last)}px,0)" if axis == "x" else f"translate(0,{f(last)}px)"
    data = "data-xs" if axis == "x" else "data-ys"
    return f'<g {data}="{",".join(f(v) for v in values)}" style="transform:{tr}">{shape}</g>'


def steel(x, y, w, h, r=1):
    return f'<rect x="{f(x)}" y="{f(y)}" width="{f(w)}" height="{f(h)}" rx="{f(r)}" fill="url(#steel)"/>'


def svg_barbell():
    # last time 120 kg (25+20+5 per side); now 70 -> 110 -> 120 -> 125 kg.
    specs = [(25, 22, 98, "red"), (20, 20, 90, "blue"), (5, 12, 50, "white"), (2.5, 9, 38, "steel")]
    x, placed, collar = 56, [], [56]
    for _, w, h, fin in specs:
        placed.append((x, 50 - h / 2, w, h, fin))
        x += w + 3
        collar.append(x)
    gh_rects = [(p[0], p[1], p[2], p[3]) for p in placed[:3]]
    body = ('<rect x="0" y="46.5" width="44" height="7" fill="url(#shaft)"/>' + steel(44, 40, 9, 20) +
            steel(53, 44, 96, 12))
    for k, (px, py, w, h, fin) in enumerate(placed):
        body += plate(px, py, w, h, fin, "" if k == 0 else f' data-k="{k}" data-dx="24" data-fade')
    body += mover("x", collar[1:], steel(0, 37, 12, 26, 3))
    return art(ghost(gh_rects, "gh") + f'<g filter="url(#sh)">{body}</g>' + ghost(gh_rects, "gA"))


def svg_dumbbell():
    # handle 2 kg; last time 17 (5+2.5 per end); now 2 -> 12 -> 17 -> 21 kg.
    specs = [(9, 70, "white"), (7, 56, "steel"), (6.5, 50, "steel")]
    x, placed, nut = 98.5, [], [98.5]
    for w, h, fin in specs:
        placed.append((x, 50 - h / 2, w, h, fin))
        x += w + 1.5
        nut.append(x)
    body = (steel(8, 47, 134, 6, 3) + steel(58, 44.5, 34, 11, 3) + steel(53, 38, 5, 24) + steel(92, 38, 5, 24))
    gh_rects = []
    for k, (px, py, w, h, fin) in enumerate(placed, 1):
        lx = 150 - px - w
        body += plate(px, py, w, h, fin, f' data-k="{k}" data-dx="16" data-fade')
        body += plate(lx, py, w, h, fin, f' data-k="{k}" data-dx="-16" data-fade')
        if k <= 2:
            gh_rects += [(px, py, w, h), (lx, py, w, h)]
    body += mover("x", nut, steel(0, 42, 5, 16, 1.5))
    body += mover("x", [150 - n - 5 for n in nut], steel(0, 42, 5, 16, 1.5))
    return art(ghost(gh_rects, "gh") + f'<g filter="url(#sh)">{body}</g>' + ghost(gh_rects, "gA"))


def svg_stack():
    # 5 kg plates; last time pin at 7 (35 kg); now pin 3 -> 8 (15 -> 40 kg).
    def yu(n):  # unlifted top of plate n
        return 13 + (n - 1) * 7.5
    pins = list(range(3, 9))
    body = steel(34, 2, 3, 98, 1.5) + steel(113, 2, 3, 98, 1.5)
    sy = [yu(n) - 3 + 5.5 - 1 for n in pins]
    body += (f'<rect class="rod" x="73.5" y="1" width="3" height="1" fill="#5E5D5B" data-sy="{",".join(f(v) for v in sy)}" '
             f'style="transform:scale(1,{f(sy[-1])})"/>')
    body += steel(39, 1, 72, 7, 2)
    for n in range(1, 12):
        if n <= 3:
            body += f'<rect x="41" y="{f(yu(n) - 3)}" width="68" height="5.5" rx="1.5" fill="url(#lit)"/>'
        elif n <= 8:
            k = n - 3
            body += (f'<g data-k="{k}" data-dy="3"><rect x="41" y="{f(yu(n) - 3)}" width="68" height="5.5" rx="1.5" '
                     f'fill="url(#dim)"/><rect x="41" y="{f(yu(n) - 3)}" width="68" height="5.5" rx="1.5" '
                     f'fill="url(#lit)" data-k="{k}" data-fade/></g>')
        else:
            body += f'<rect x="41" y="{f(yu(n))}" width="68" height="5.5" rx="1.5" fill="url(#dim)"/>'
    body += mover("y", [yu(n) - 3 + 2.75 for n in pins],
                  '<rect x="104" y="-1.25" width="12" height="2.5" rx="1.25" class="acc"/>'
                  '<circle cx="117.5" cy="0" r="3.5" class="acc"/>', axis="y")
    my = yu(7) + 2.75 - 1
    mark = f'<rect x="20" y="{f(my)}" width="10" height="2" rx="1"/>'
    return art(f'<g filter="url(#sh)">{body}</g><g class="ghm">{mark}</g><g class="gA gAf">{mark}</g>')



# ---- compact scenes (two per screen): kettlebell, dip belt, assist stack, rep ticks, ring, track

def rrect(x, y, w, h, r):
    return (f"M{f(x + r)} {f(y)}H{f(x + w - r)}A{f(r)} {f(r)} 0 0 1 {f(x + w)} {f(y + r)}V{f(y + h - r)}"
            f"A{f(r)} {f(r)} 0 0 1 {f(x + w - r)} {f(y + h)}H{f(x + r)}A{f(r)} {f(r)} 0 0 1 {f(x)} {f(y + h - r)}"
            f"V{f(y + r)}A{f(r)} {f(r)} 0 0 1 {f(x + r)} {f(y)}Z")


def r2(x):
    return round(x, 2)


# Competition colours of the bells the scene steps through (KettlebellLoad.bells).
KB_BELLS = [(8, "F3A6C2", "C65A82"), (16, "FFD84D", "C9951A"), (24, "4FD071", "1E8A3D"), (32, "FF5A3A", "C21F12")]
KB_LAST = 24


def kb_diameter(kg):
    return min(70.0, max(36.0, 70.0 * (max(kg, 1) / 48) ** (1 / 3)))


def kb_geo():
    """Full-size (70) kettlebell: body and handle paths, highlight arc, gradient anchors."""
    d, cx, bottom = 70.0, 75.0, 97.0
    cy = bottom - d * 0.43
    hx = (d * d / 4 - (bottom - cy) ** 2) ** 0.5
    body = f"M{f(r2(cx - hx))} {f(bottom)}A{f(d / 2)} {f(d / 2)} 0 1 1 {f(r2(cx + hx))} {f(bottom)}Z"
    hw, t, top = d * 0.74, d * 0.12, cy - d * 0.92
    rad = hw * 0.42
    handle = (rrect(r2(cx - hw / 2), r2(top), r2(hw), r2(d * 0.84), r2(rad)) +
              rrect(r2(cx - hw / 2 + t), r2(top + t), r2(hw - 2 * t), r2(d * 0.84 - 2 * t), r2(rad - t)))
    rr = d / 2 - 3.5
    pa = [(cx + rr * math.cos(math.radians(a)), cy + rr * math.sin(math.radians(a))) for a in (200, 250)]
    hi = f"M{f(r2(pa[0][0]))} {f(r2(pa[0][1]))}A{f(rr)} {f(rr)} 0 0 1 {f(r2(pa[1][0]))} {f(r2(pa[1][1]))}"
    return {"body": body, "handle": handle, "hi": hi, "top": r2(top), "cy": r2(cy),
            "gx": r2(cx - d * .2), "gy": r2(cy - d * .22), "gr": r2(d * .82)}


def svg_kettlebell():
    d, cx, bottom = 70.0, 75.0, 97.0
    g = kb_geo()
    body, handle, top, cy = g["body"], g["handle"], g["top"], g["cy"]
    defs = ('<mask id="kbm" maskUnits="userSpaceOnUse" x="0" y="-20" width="150" height="130">'
            '<rect x="0" y="-20" width="150" height="130" fill="#fff"/>'
            f'<path d="{body}"/><path d="{handle}" fill-rule="evenodd"/></mask>')
    layers = ""
    for i, (_, a, b) in enumerate(KB_BELLS):
        defs += (f'<linearGradient id="kbh{i}" gradientUnits="userSpaceOnUse" x1="0" y1="{f(r2(top))}" x2="0" y2="{f(r2(cy))}">'
                 f'<stop offset="0" stop-color="#{a}"/><stop offset="1" stop-color="#{b}"/></linearGradient>'
                 f'<radialGradient id="kbb{i}" gradientUnits="userSpaceOnUse" cx="{f(r2(cx - d * .2))}" cy="{f(r2(cy - d * .22))}" r="{f(r2(d * .82))}">'
                 f'<stop offset="0" stop-color="#{a}"/><stop offset="1" stop-color="#{b}"/></radialGradient>')
        layers += (f'<g class="kl"><path d="{handle}" fill-rule="evenodd" fill="url(#kbh{i})"/>'
                   f'<path d="{body}" fill="url(#kbb{i})"/></g>')
    hi = f'<path d="{g["hi"]}" fill="none" stroke="#fff" stroke-opacity=".3" stroke-width="2" stroke-linecap="round"/>'
    gs = kb_diameter(KB_LAST) / d
    org = f"transform-origin:{f(cx)}px {f(bottom)}px"

    def ghost(cls, w):
        return (f'<g class="{cls}" style="{org};transform:scale({gs:.4f})" stroke-width="{f(r2(2 * w / gs))}">'
                f'<g mask="url(#kbm)"><path d="{body}"/><path d="{handle}"/></g></g>')
    fs = kb_diameter(KB_BELLS[-1][0]) / d
    return art(f'<defs>{defs}</defs>' + ghost("gq", 1) +
               f'<g filter="url(#sh)"><g class="kb" style="{org};transform:scale({fs:.4f})">{layers}{hi}</g></g>' +
               ghost("gq gA", 1.5),
               data=",".join(f"{kb_diameter(k):.2f}" for k, _, _ in KB_BELLS))


def plate_face(cx, cy, d, fin, cls, style=""):
    hub = max(7, d * 0.26)
    c = f'cx="{f(cx)}" cy="{f(cy)}"'
    st = f' style="{style}"' if style else ""
    return (f'<g class="{cls}"{st}><circle {c} r="{f(d / 2)}" fill="url(#pf-{fin})"/>'
            f'<circle {c} r="{f(r2(d * .39 - .5))}" fill="none" stroke="#000" stroke-opacity=".14"/>'
            f'<circle {c} r="{f(r2(d * .39 - 1.5))}" fill="none" stroke="#fff" stroke-opacity=".22"/>'
            f'<circle {c} r="{f(r2(hub / 2))}" fill="url(#steel)"/><circle {c} r="{f(r2(hub * .21))}" fill="#1C1A18"/></g>')


def svg_belt():
    # +0 -> +10 (green) -> +20 (blue, last time) -> +22.5 (blue with a 2.5 in front), as BeltLoad lays out.
    body = ('<path d="M12 5Q75 23 138 5" fill="none" stroke="url(#strap)" stroke-width="10" stroke-linecap="round"/>'
            '<path d="M12 5Q75 23 138 5" fill="none" stroke="#fff" stroke-opacity=".18" stroke-width=".8" stroke-dasharray="2.5 2"/>'
            '<circle cx="75" cy="20" r="4" fill="none" stroke="url(#steel)" stroke-width="2"/>')
    for y in (23, 34, 45, 56, 67):
        body += f'<ellipse cx="75" cy="{f(y + 3.75)}" rx="2.5" ry="3.75" fill="none" stroke="#8E8D8B" stroke-width="1.4"/>'
    for y in (28.5, 39.5, 50.5, 61.5):
        body += f'<rect x="74.2" y="{f(y - .5)}" width="1.6" height="8.5" rx=".8" fill="#8E8D8B"/>'
    body += plate_face(75, 77.2, 39.6, "green", "b1", "opacity:0")
    body += plate_face(75, 70, 54, "blue", "b2", "transform:translate(3px,0)")
    body += plate_face(75, 71.5, 22.8, "steel", "b3")
    body += ('<rect class="blk" x="72.5" y="-8" width="5" height="9" rx="2.5" fill="none" stroke="#8E8D8B" '
             'stroke-width="1.4" style="transform:translate(0,71.5px)"/>')
    return art('<g class="gq"><circle cx="75" cy="70" r="26.5"/></g>'
               f'<g filter="url(#sh)">{body}</g>'
               '<g class="gq gA"><circle cx="75" cy="70" r="26.25"/></g>')


def svg_assist():
    # Assistance 40 -> 20 kg in 5 kg plates (pin 8 -> 4); last time 30 (pin 6). Less is better.
    def yu(n):
        return 13 + (n - 1) * 7.5
    body = steel(34, 2, 3, 98, 1.5) + steel(113, 2, 3, 98, 1.5)
    body += (f'<rect class="rod" x="73.5" y="1" width="3" height="1" fill="#5E5D5B" '
             f'style="transform:scale(1,{f(yu(4) + 1.5)})"/>')
    body += steel(39, 1, 72, 7, 2)
    for n in range(1, 12):
        if n <= 4:
            body += f'<rect x="41" y="{f(yu(n) - 3)}" width="68" height="5.5" rx="1.5" fill="url(#lit)"/>'
        elif n <= 8:
            body += (f'<g class="ap"><rect x="41" y="{f(yu(n))}" width="68" height="5.5" rx="1.5" fill="url(#dim)"/>'
                     f'<rect x="41" y="{f(yu(n))}" width="68" height="5.5" rx="1.5" fill="url(#lit)" style="opacity:0"/></g>')
        else:
            body += f'<rect x="41" y="{f(yu(n))}" width="68" height="5.5" rx="1.5" fill="url(#dim)"/>'
    body += (f'<g class="apin" style="transform:translate(0,{f(yu(4) - .25)}px)">'
             '<rect x="104" y="-1.25" width="12" height="2.5" rx="1.25" class="acc"/>'
             '<circle cx="117.5" cy="0" r="3.5" class="acc"/></g>')
    y = yu(6) + 2.75
    mark = f'<path d="M31 {f(y - 3.5)}L39.5 {f(y)}L31 {f(y + 3.5)}Z"/>'
    return art(f'<g filter="url(#sh)">{body}</g><g class="amk gm">{mark}</g><g class="amk gm gA">{mark}</g>')


REPS_N, REPS_LAST = 12, 8


def svg_reps():
    pitch, th, tw = 26.0, 16.12, 3.5
    x0, top = (150 - (9 * 12 + 6 + tw)) / 2, (100 - (pitch + th)) / 2
    ticks, flash = "", ""
    for i in range(REPS_N):
        c = i % 10
        x, y = x0 + c * 12 + (6 if c >= 5 else 0), top + (i // 10) * pitch
        r = f'x="{f(r2(x))}" y="{f(r2(y))}" width="{f(tw)}" height="{f(th)}" rx="1.5"'
        if i < REPS_LAST:
            ticks += (f'<rect class="tg" x="{f(r2(x + .5))}" y="{f(r2(y + .5))}" width="{f(tw - 1)}" height="{f(th - 1)}" rx="1"/>'
                      f'<rect class="tf tq" {r}/>')
            flash += f'<rect x="{f(r2(x - .5))}" y="{f(r2(y - .5))}" width="{f(tw + 1)}" height="{f(th + 1)}" rx="2"/>'
        else:
            ticks += f'<g class="tf"><rect class="ti" {r}/><rect class="ta acc" {r}{' style="opacity:0"' if i < REPS_N - 1 else ""}/></g>'
    return art(f'<g class="rw">{ticks}<g class="gq gA">{flash}</g></g>')


DUR_BEST, DUR_LAP, DUR_END = 90, 120, 105


def svg_ring():
    c = 2 * 3.14159265 * 36
    fin = DUR_END / DUR_LAP
    out = ('<path d="M75 7V4M75 93V96" stroke="var(--tickm)" stroke-width="1.2" fill="none"/>'
           '<circle cx="75" cy="50" r="36" fill="none" stroke="url(#well)" stroke-width="9"/>'
           '<circle cx="75" cy="50" r="40.5" fill="none" stroke="var(--line)" stroke-width="1"/>'
           '<circle cx="75" cy="50" r="31.5" fill="none" stroke="var(--line)" stroke-width="1"/>')
    best = '<path d="M75 11A39 39 0 1 1 36 50A3 3 0 0 1 42 50A33 33 0 1 0 75 17A3 3 0 0 1 75 11Z"/>'
    notch = '<path d="M44 50H31" stroke-linecap="round" stroke-width="2"/>'
    out += f'<g class="gq">{best}</g>'
    out += (f'<circle class="darc" cx="75" cy="50" r="36" fill="none" stroke="var(--ink)" stroke-width="6" stroke-linecap="round" '
            f'transform="rotate(-90 75 50)" data-c="{c:.2f}" stroke-dasharray="{fin * c:.2f} {c:.2f}"/>')
    out += f'<g class="gn">{notch}</g><g class="gn gA">{notch}</g><g class="gq gA">{best}</g>'
    out += (f'<circle class="ddot acc" cx="75" cy="14" r="2.5" style="transform-origin:75px 50px;transform:rotate({fin * 360:.1f}deg)"/>')
    return art(out)


DIST_LAST, DIST_SCALE, DIST_END = 5.0, 6.5, 5.6


def svg_track():
    def x(d):
        return r2(8 + 134 * d / DIST_SCALE)
    y = 62
    marks = "".join(f"M{f(x(d))} {y + 8}V{y + 12}" for d in range(0, int(DIST_SCALE) + 1))
    fx, vx = x(DIST_LAST), x(DIST_END)
    flag = (f'<rect x="{f(fx - .75)}" y="{y - 34}" width="1.5" height="36"/>'
            f'<path class="fl" d="M{f(fx + .75)} {y - 34}L{f(fx + 15)} {y - 29}L{f(fx + .75)} {y - 24}Z"/>')
    return art(f'<path d="{marks}" stroke="var(--tickm)" stroke-width="1.2" fill="none"/>'
               f'<rect x="8" y="{y - 3.5}" width="134" height="7" rx="3.5" fill="url(#well)" stroke="var(--line)"/>'
               f'<rect class="tfill" x="8" y="{y - 3.5}" width="{f(vx - 8)}" height="7" rx="3.5" fill="var(--ink)"/>'
               f'<g class="gm">{flag}</g><g class="gm gA">{flag}</g>'
               f'<g class="tknob" style="transform:translate({f(vx)}px,0)" filter="url(#shs)">'
               f'<circle cx="0" cy="{y}" r="7" fill="url(#knob)" stroke="var(--tickm)"/>'
               f'<circle class="acc kdot" cx="0" cy="{y}" r="2.5"/></g>',
               data=f"{DIST_SCALE:g}")


def art(inner, data=None):
    d = f' data-d="{data}"' if data else ""
    return f'<svg class="art" viewBox="0 0 150 100" aria-hidden="true"{d}>{inner}</svg>'


DEFS = """<svg width="0" height="0" style="position:absolute" aria-hidden="true"><defs>
<linearGradient id="steel" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8E8D8B"/><stop offset=".45" stop-color="#E9E7E4"/><stop offset="1" stop-color="#5E5D5B"/></linearGradient>
<linearGradient id="shaft"><stop offset="0" stop-color="#8E8D8B" stop-opacity="0"/><stop offset="1" stop-color="#8E8D8B"/></linearGradient>
<linearGradient id="pf-red"><stop offset="0" stop-color="#FF5A3A"/><stop offset="1" stop-color="#C21F12"/></linearGradient>
<linearGradient id="pf-blue"><stop offset="0" stop-color="#4C8EFF"/><stop offset="1" stop-color="#1C4CB4"/></linearGradient>
<linearGradient id="pf-green"><stop offset="0" stop-color="#4FD071"/><stop offset="1" stop-color="#1E8A3D"/></linearGradient>
<linearGradient id="strap" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="22"><stop offset="0" stop-color="#4A433E"/><stop offset="1" stop-color="#2C2724"/></linearGradient>
<linearGradient id="knob" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--knob1)"/><stop offset="1" style="stop-color:var(--knob2)"/></linearGradient>
<filter id="shs" x="-50%" y="-50%" width="200%" height="220%"><feDropShadow dx="0" dy="2" stdDeviation="1.5" style="flood-color:var(--shc)"/></filter>
<linearGradient id="pf-white"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#CFCAC3"/></linearGradient>
<linearGradient id="pf-steel"><stop offset="0" style="stop-color:var(--ps1)"/><stop offset="1" style="stop-color:var(--ps2)"/></linearGradient>
<linearGradient id="lit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--lit1)"/><stop offset="1" style="stop-color:var(--lit2)"/></linearGradient>
<linearGradient id="dim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--dim1)"/><stop offset="1" style="stop-color:var(--dim2)"/></linearGradient>
<linearGradient id="well" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--well1)"/><stop offset="1" style="stop-color:var(--well2)"/></linearGradient>
<linearGradient id="cwell" x1="0" y1="0" x2="0" y2="1"><stop offset="0" style="stop-color:var(--cw1)"/><stop offset="1" style="stop-color:var(--cw2)"/></linearGradient>
<filter id="sh" x="-20%" y="-20%" width="140%" height="160%"><feDropShadow dx="0" dy="6" stdDeviation="3.5" style="flood-color:var(--shc)"/></filter>
<linearGradient id="d-steel"><stop offset="0" stop-color="#F4F2EF"/><stop offset="1" stop-color="#A9A6A2"/></linearGradient>
<linearGradient id="d-yellow"><stop offset="0" stop-color="#FFD84D"/><stop offset="1" stop-color="#C9951A"/></linearGradient>
<linearGradient id="d-lit" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F4F2EF"/><stop offset="1" stop-color="#BDB8B1"/></linearGradient>
<linearGradient id="d-dim" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#2E2A27"/><stop offset="1" stop-color="#1E1C1A"/></linearGradient>
<filter id="d-sh" x="-20%" y="-20%" width="140%" height="160%"><feDropShadow dx="0" dy="6" stdDeviation="3.5" flood-color="#000" flood-opacity=".55"/></filter>
<clipPath id="wellclip"><rect x="0" y="0" width="600" height="110" rx="26"/></clipPath>
</defs></svg>"""


def svg_ruler(cold):
    """The weight ruler in a recessed well (600 x 110); tape at 6 px per kg, 50..170 kg."""
    tick, tickm, needle, well = (("var(--ctick)", "var(--ctickm)", "var(--cneedle)", "url(#cwell)") if cold else
                                 ("var(--tickc)", "var(--tickm)", "var(--accent)", "url(#well)"))
    tape = ""
    v = 50.0
    while v <= 170:
        x = (v - 50) * 6
        major = v % 5 == 0
        tape += f'<rect x="{f(x - 1.25)}" y="{28 if major else 42}" width="2.5" height="{36 if major else 22}" rx="1.25" fill="{tick if major else tickm}"/>'
        if v % 10 == 0:
            tape += f'<text x="{f(x)}" y="92" text-anchor="middle" fill="{tickm if cold else "var(--sub)"}">{int(v)}</text>'
        v += 2.5
    tape += f'<circle cx="{f((105 - 50) * 6)}" cy="17" r="5" fill="none" stroke="{tick}" stroke-width="2"/>'
    x0 = 300 - (110 - 50) * 6
    return (f'<svg class="ruler{" cold" if cold else ""}" viewBox="0 0 600 110" aria-hidden="true">'
            f'<rect width="600" height="110" rx="26" fill="{well}"/>'
            f'<g clip-path="url(#wellclip)"><g class="tape" style="transform:translateX({x0}px)">{tape}</g></g>'
            f'<rect x=".5" y=".5" width="599" height="109" rx="26" fill="none" stroke="rgba(0,0,0,.35)"/>'
            f'<path d="M293 6h14l-7 9z" fill="{needle}"/><rect x="298.75" y="14" width="2.5" height="56" rx="1.25" fill="{needle}"/>'
            f'</svg>')


def calendar():
    trained = [2, 4, 6, 9, 11, 13, 16, 18, 20, 23, 25, 27]
    cells = ""
    for i in range(35):
        d = i - 1
        if d < 1 or d > 30:
            cells += "<span></span>"
        elif d in trained:
            t = 0.04 + trained.index(d) * 0.035
            cells += f'<span>{d}<i class="kn" data-t="{t:.3f}">{d}</i></span>'
        elif d == 28:
            cells += f'<span class="today">{d}<i class="ring" data-t="0.5"></i></span>'
        else:
            cells += f"<span>{d}</span>"
    return f'<div class="cal" aria-hidden="true">{cells}</div>'


CHART = ('<svg class="chart" viewBox="0 0 320 160" aria-hidden="true">'
         '<path d="M0 40H320M0 90H320M0 140H320" stroke="var(--line)" stroke-width="1"/>'
         '<path class="line" d="M10 132 L40 125 L70 127 L100 113 L130 108 L160 111 L190 96 L220 89 L250 84 L280 70 L306 56" '
         'fill="none" stroke="var(--ink)" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/>'
         '<circle class="pt" cx="306" cy="56" r="6" fill="var(--accent)"/></svg>')


def phone(stem, alt, cls="phone"):
    return (f'<div class="{cls}"><img src="img/{E(stem)}.webp" alt="{E(alt)}" width="600" height="1304" '
            f'loading="lazy"></div>')


def load_scene(sid, kind_zh, svg, values, last, caps, delta_up, delta_last, shot):
    ph = phone(shot, f"{kind_zh}：App 截图", "phone side") if shot else ""
    return f"""
<section class="scene load" id="{sid}" data-fx="load" data-v="{",".join(f(v) for v in values)}" data-last="{f(last)}" data-caps="{E("|".join(caps))}" style="--len:3">
 <div class="pin"><div class="lg{" nophone" if not shot else ""}">
  <div class="lt"><h3>{E(kind_zh)}</h3><div class="num"><b class="n">{f(values[-1])}</b><span>kg</span></div>
   <p class="delta"><span class="up"><em>&uarr;</em> <b>{E(delta_up)}</b> more than last time</span><span class="was">{E(delta_last)}</span></p></div>
  <div class="la shake">{svg}<p class="cap">{E(caps[-1])}</p></div>
  {ph}
 </div></div>
</section>"""


DEMO = """<section class="try" id="try">
 <h2 class="rv">试试看</h2>
 <div class="dphone rv"><div class="demo" id="demo" data-mode="live">
  <div class="d-head"><b>Leg day</b><span>14:02</span><i>Finish</i></div>
  <div class="d-tabs" role="tablist" aria-label="Exercises"></div>
  <div class="d-chips"></div>
  <p class="d-best" hidden></p>
  <div class="d-live">
   <div class="d-hero">
    <div class="d-left"><div class="d-num"><b class="d-int">110</b><span class="d-ucol"><i class="d-frac"></i><u class="d-unit">kg</u></span></div>
     <p class="d-last"></p></div>
    <div class="d-load"><svg class="d-art" viewBox="0 0 150 100" width="150" height="100" aria-hidden="true"></svg><p class="d-cap"></p></div>
   </div>
   <div class="d-ruler" role="slider" tabindex="0" aria-label="Weight"><div class="d-mask"><div class="d-tape"></div></div>
    <svg class="d-needle" viewBox="0 0 10 46" width="10" height="46" aria-hidden="true"><path d="M0 0H10L5 6Z"/><rect x="4" y="6" width="2" height="40" rx="1"/></svg></div>
   <div class="d-lab"><span>REPS</span><i>Note</i><i>RPE</i></div>
   <div class="d-reps" role="slider" tabindex="0" aria-label="Reps"><div class="d-knob"></div><div class="d-rtape"></div></div>
  </div>
  <div class="d-rest" hidden>
   <div class="d-clockrow"><b class="d-clock">1:30</b><span><em>REST</em><br><u class="d-of">of 1:30</u></span></div>
   <div class="d-ticks"></div>
   <div class="d-rbtns"><button type="button" data-a="minus">&minus;15 s</button><button type="button" data-a="pause">Pause</button><button type="button" data-a="plus">+15 s</button></div>
  </div>
  <div class="d-done" hidden><i><svg viewBox="0 0 12 12"><path d="M1.5 6.5l3 3 6-7"/></svg></i><b>All sets done</b><p></p></div>
  <div class="d-grow"></div>
  <p class="d-next" hidden></p>
  <button type="button" class="d-cta">Log set 3</button>
 </div></div>
</section>
<script type="application/json" id="demodata">{{KBGEO}}</script>"""


def duo_scene(sid, cells, shot):
    """Two compact drawings on one pinned screen; the second animates after the first."""
    ph = phone(shot, "App 截图", "phone side") if shot else ""
    out = ""
    for kind, zh, svg, num, unit, arrow in cells:
        u = f"<span>{E(unit)}</span>" if unit else ""
        out += (f'<div class="cell" data-kind="{kind}"><h3>{E(zh)}</h3>'
                f'<div class="num"><b class="n">{E(num)}</b>{u}<i class="arr">{arrow}</i></div>'
                f'<div class="ca shake">{svg}</div></div>')
    return f"""
<section class="scene duo" id="{sid}" data-fx="duo" style="--len:2.8">
 <div class="pin"><div class="dg{" nophone" if not shot else ""}">{out}{ph}</div></div>
</section>"""


def render(names, meta):
    have = set(names)
    loads = load_shots(names)
    used = set()

    def use(stem):
        if stem and stem in have:
            used.add(stem)
            return stem
        return None

    hero = [(k, use(s)) for k, s in loads.items()] or [(None, use(names[0]))]
    stage = "\n".join(
        f'<img src="img/{E(s)}.webp" alt="{E(label(k) + "：App 截图" if k else "App 截图")}" width="600" height="1304"'
        f'{" class=on" if i == 0 else ""}>' for i, (k, s) in enumerate(hero))
    tabs = ""
    if len(hero) > 1:
        tabs = '<div class="kinds" role="group" aria-label="器械">' + "".join(
            f'<button type="button" data-i="{i}" aria-pressed="{"true" if i == 0 else "false"}">{E(label(k))}</button>'
            for i, (k, _) in enumerate(hero)) + "</div>"

    stack_kind = "machine" if "machine" in loads else ("cable" if "cable" in loads else None)
    scenes = load_scene("barbell", "杠铃", svg_barbell(), [70, 110, 120, 125], 120,
                        ["25 per side", "25 + 20 per side", "25 + 20 + 5 per side", "25 + 20 + 5 + 2.5 per side"],
                        "5 kg", "Last time 120 × 5", use(loads.get("barbell")))
    scenes += load_scene("dumbbell", "哑铃", svg_dumbbell(), [2, 12, 17, 21], 17,
                         ["2 kg each", "12 kg each", "17 kg each", "21 kg each"],
                         "4 kg", "Last time 17 × 10", use(loads.get("dumbbell")))
    scenes += load_scene("stack", "配重片", svg_stack(), [15, 20, 25, 30, 35, 40], 35,
                         [f"Pin at {v} kg" for v in (15, 20, 25, 30, 35, 40)],
                         "5 kg", "Last time 35 × 12", use(loads.get(stack_kind)) if stack_kind else None)
    up, down = "&uarr;", "&darr;"
    scenes += duo_scene("kettle", [("kb", "壶铃", svg_kettlebell(), "32", "kg", up),
                                   ("belt", "负重", svg_belt(), "+22.5", "kg", up)], use(loads.get("kettlebell")))
    scenes += duo_scene("body", [("assist", "助力", svg_assist(), "\u221220", "kg", down),
                                 ("reps", "自重", svg_reps(), str(REPS_N), "reps", up)], use(loads.get("assisted")))
    scenes += duo_scene("cardio", [("ring", "计时", svg_ring(), "1:45", "", up),
                                   ("track", "距离", svg_track(), f"{DIST_END:g}", "km", up)], use(loads.get("duration")))
    in_duo = ("kettlebell", "assisted", "duration")  # beside their scene on wide screens, in the row below on phones
    extra = [(k, s) for k, s in loads.items() if k not in ("barbell", "dumbbell", stack_kind)]
    more = ""
    if extra:
        more = '<div class="more" id="more">' + "".join(
            f'<figure class="rv{" mob" if k in in_duo else ""}">{phone(use(s), label(k) + "：App 截图")}'
            f'<figcaption>{E(label(k))}</figcaption></figure>'
            for k, s in extra) + "</div>"

    fast_shot = use("rest-dark")
    hist = "".join(phone(use(s), a) for s, a in (("history-dark", "历史：App 截图"), ("progress-dark", "进度：App 截图"))
                   if s in have)

    foot = f"截图来自 main 分支 {meta['sha']} · {meta['date']}，演示数据"
    rep = {"DEFS": DEFS, "STAGE": stage, "TABS": tabs, "SCENES": scenes, "MORE": more,
           "FASTPHONE": phone(fast_shot, "休息页：App 截图", "phone side") if fast_shot else "",
           "RULERCOLD": svg_ruler(True), "RULER": svg_ruler(False), "CAL": calendar(), "CHART": CHART,
           "HISTSHOTS": f'<div class="shots rv" id="shots">{hist}</div>' if hist else "", "FOOT": E(foot),
           "FONTFACE": meta.get("fontface", ""),
           "DEMO": DEMO.replace("{{KBGEO}}", json.dumps(kb_geo()))}
    page = TEMPLATE
    for key, val in rep.items():
        page = page.replace("{{" + key + "}}", val)
    return page, used


TEMPLATE = r"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Again</title>
<style>
{{FONTFACE}}:root {
  --bg:#151312; --bg2:#1B1917; --ink:#F7F3EC; --sub:#A59F96; --accent:#FF4B2B; --line:rgba(247,243,236,.1);
  --raised1:#2B2825; --raised2:#1D1B19; --knob1:#FFFCF6; --knob2:#DED6CA; --knobink:#151312;
  --well1:#080707; --well2:#141211; --tickc:rgba(247,243,236,.72); --tickm:rgba(247,243,236,.3);
  --ps1:#F4F2EF; --ps2:#A9A6A2; --lit1:#F4F2EF; --lit2:#BDB8B1; --dim1:#3A3633; --dim2:#262321;
  --shc:rgba(0,0,0,.55); --num1:#FFFFFF; --num2:#CFC7BB; --cta1:#FFFDF8; --cta2:#E4DCCF; --ctaink:#151312;
  --cbg:#191C20; --cw1:#0B0E11; --cw2:#171B1F; --ctick:rgba(196,206,216,.7); --ctickm:rgba(196,206,216,.28); --cneedle:#A9B2BB;
  color-scheme:dark;
}
@media (prefers-color-scheme: light) { :root:not([data-theme="dark"]) {
  --bg:#F6F1E8; --bg2:#EEE8DD; --ink:#1A1715; --sub:#6B655E; --accent:#E63B1C; --line:rgba(26,23,21,.12);
  --raised1:#FFFFFF; --raised2:#F8F7F4; --knob1:#FFFFFF; --knob2:#F3F2EE; --knobink:#1A1715;
  --well1:#DED6C9; --well2:#EAE3D8; --tickc:rgba(26,23,21,.72); --tickm:rgba(26,23,21,.3);
  --ps1:#4A4541; --ps2:#1F1C1A; --lit1:#5A544F; --lit2:#2A2623; --dim1:#D3CCC1; --dim2:#BFB7AB;
  --shc:rgba(60,40,10,.28); --num1:#3D3833; --num2:#14110F; --cta1:#3A3531; --cta2:#151210; --ctaink:#FBF7F0;
  --cbg:#E2E6EA; --cw1:#CBD2D8; --cw2:#DFE4E8; --ctick:rgba(40,50,60,.7); --ctickm:rgba(40,50,60,.3); --cneedle:#69737D;
  color-scheme:light; } }
:root[data-theme="light"] {
  --bg:#F6F1E8; --bg2:#EEE8DD; --ink:#1A1715; --sub:#6B655E; --accent:#E63B1C; --line:rgba(26,23,21,.12);
  --raised1:#FFFFFF; --raised2:#F8F7F4; --knob1:#FFFFFF; --knob2:#F3F2EE; --knobink:#1A1715;
  --well1:#DED6C9; --well2:#EAE3D8; --tickc:rgba(26,23,21,.72); --tickm:rgba(26,23,21,.3);
  --ps1:#4A4541; --ps2:#1F1C1A; --lit1:#5A544F; --lit2:#2A2623; --dim1:#D3CCC1; --dim2:#BFB7AB;
  --shc:rgba(60,40,10,.28); --num1:#3D3833; --num2:#14110F; --cta1:#3A3531; --cta2:#151210; --ctaink:#FBF7F0;
  --cbg:#E2E6EA; --cw1:#CBD2D8; --cw2:#DFE4E8; --ctick:rgba(40,50,60,.7); --ctickm:rgba(40,50,60,.3); --cneedle:#69737D;
  color-scheme:light;
}
* { box-sizing:border-box; }
html { background:var(--bg); }
body { margin:0; color:var(--ink); background:var(--bg); overflow-x:clip;
  font:16px/1.5 "Funnel Sans","PingFang SC","Noto Sans SC","Microsoft YaHei",system-ui,sans-serif; -webkit-font-smoothing:antialiased; }
h1,h2,h3 { font-family:"Funnel Display","PingFang SC","Noto Sans SC","Microsoft YaHei",sans-serif; font-weight:700;
  letter-spacing:-.02em; line-height:1.1; margin:0; }
p { margin:0; }
.sub { color:var(--sub); }
.phone { aspect-ratio:600/1304; border-radius:13%/6%; padding:3.2%; background:#0C0B0A;
  box-shadow:0 0 0 1px #3A3531, 0 24px 50px rgba(0,0,0,.35); }
.phone img { display:block; width:100%; height:100%; border-radius:10%/4.7%; object-fit:cover; }
.big { background:linear-gradient(var(--num1) 25%, var(--num2)); -webkit-background-clip:text; background-clip:text; color:transparent; }
button { font:inherit; color:var(--sub); background:linear-gradient(var(--raised1),var(--raised2)); border:1px solid var(--line);
  border-radius:999px; cursor:pointer; padding:5px 14px; font-size:14px; }
button[aria-pressed="true"] { color:var(--ink); font-weight:600; }
button[aria-pressed="true"]::before { content:""; display:inline-block; width:6px; height:6px; border-radius:50%;
  background:var(--accent); margin-right:7px; vertical-align:middle; }
button:focus-visible { outline:2px solid var(--ink); outline-offset:3px; }

/* hero */
.hero { min-height:100svh; display:grid; grid-template-columns:1fr auto; align-items:center; gap:48px;
  max-width:1120px; margin:0 auto; padding:56px 24px; }
.hero h1 { font-size:clamp(72px,14vw,168px); font-weight:500; letter-spacing:-.02em; }
.hero p { font-size:clamp(18px,2.2vw,22px); margin-top:14px; }
.stagebox { width:min(320px,34vh); }
.stage .scr { position:relative; height:100%; }
.stage img { position:absolute; inset:0; opacity:0; transition:opacity 1.6s cubic-bezier(.45,0,.2,1); }
.stage img.on { opacity:1; }
.kinds { display:flex; flex-wrap:wrap; justify-content:center; gap:8px; margin-top:18px; }

/* scroll scenes: a tall section with a sticky, full-height stage */
.scene { position:relative; height:calc(var(--len,2.4) * 100svh); }
.pin { position:sticky; top:0; height:100svh; overflow:hidden; display:grid; place-items:center; padding:24px; }
.head { text-align:center; }
.head h2 { font-size:clamp(34px,5vw,56px); }
.head p { color:var(--sub); font-size:18px; margin-top:10px; }
.rv { transition:opacity .8s ease-out, transform .8s cubic-bezier(.2,.8,.2,1); }
html.js .rv:not(.in) { opacity:0; transform:translateY(18px); }

/* 1 log fast */
.fastgrid { display:flex; align-items:center; gap:64px; }
.logcard { width:330px; padding:24px 22px; border-radius:28px; background:linear-gradient(var(--raised1),var(--raised2));
  border:1px solid var(--line); box-shadow:0 20px 50px rgba(0,0,0,.25); margin-top:32px; }
.rail { display:flex; gap:8px; margin:-4px -22px 4px 0; overflow:hidden;
  -webkit-mask-image:linear-gradient(90deg,#000 78%,transparent); mask-image:linear-gradient(90deg,#000 78%,transparent); }
.rc { flex:0 0 auto; height:52px; padding:0 13px; border-radius:16px; display:flex; flex-direction:column; justify-content:center; gap:7px;
  background:linear-gradient(var(--raised1),var(--raised2)); border:1px solid var(--line); }
.rc.on { background:linear-gradient(var(--knob1),var(--knob2)); color:var(--knobink); border-color:transparent; box-shadow:0 4px 10px rgba(0,0,0,.25); }
.rc b { font-weight:600; font-size:14px; line-height:1; white-space:nowrap; display:flex; align-items:center; gap:6px; }
.rc b i { width:6px; height:6px; border-radius:50%; background:var(--accent); }
.rc s { text-decoration:none; display:flex; align-items:center; gap:3px; font-weight:600; font-size:11px; line-height:1; color:var(--sub); font-variant-numeric:tabular-nums; }
.rc u { position:relative; width:8px; height:4px; border-radius:2px; background:currentColor; opacity:.4; }
.rc.on s { color:rgba(21,19,18,.6); }
.rc.on u { opacity:1; background:rgba(21,19,18,.22); }
.rc q { position:absolute; inset:0; border-radius:2px; background:var(--knobink); }
.rc q::before, .rc q::after { content:none; }
.rc span { margin-left:4px; }
.rc em { font-style:normal; font-weight:700; color:var(--ink); margin-left:4px; }
.lc-num { margin:10px 0 16px; font-family:"Funnel Display",sans-serif; font-weight:700; font-size:88px; line-height:1; letter-spacing:-.05em; }
.lc-num span, .num span { font-size:.24em; color:var(--sub); letter-spacing:0; margin-left:6px; -webkit-text-fill-color:var(--sub); }
.chips { display:flex; gap:8px; height:38px; margin-bottom:22px; }
.chip { flex:0 0 auto; height:38px; padding:0 13px; display:flex; align-items:center; gap:6px; border-radius:19px;
  font-weight:600; font-size:15px; background:linear-gradient(var(--raised1),var(--raised2)); border:1px solid var(--line);
  box-shadow:0 4px 10px rgba(0,0,0,.2); }
.chip em { color:var(--accent); font-style:normal; font-size:12px; font-weight:700; }
.chip s { text-decoration:none; color:var(--sub); }
.cta { position:relative; overflow:hidden; height:58px; border-radius:29px; display:grid; place-items:center;
  background:linear-gradient(var(--cta1),var(--cta2)); color:var(--ctaink); font-weight:700; font-size:20px;
  box-shadow:0 8px 18px rgba(0,0,0,.3); }
.rip { position:absolute; left:50%; top:50%; width:360px; height:360px; margin:-180px 0 0 -180px; border-radius:50%;
  background:currentColor; opacity:0; pointer-events:none; }
.fastgrid .side { width:min(260px,30vh); }
.cta .cap { color:inherit; font-size:20px; font-weight:700; margin:0; position:relative; }

/* 2 instrument */
.inst { position:relative; width:100%; height:100%; display:grid; place-items:center; }
.coldbg { position:absolute; inset:0; background:var(--cbg); }
.instin { position:relative; width:min(680px,100%); text-align:center; }
.instin .num { font-family:"Funnel Display",sans-serif; font-weight:700; font-size:clamp(88px,15vw,150px); line-height:1;
  letter-spacing:-.05em; margin:28px 0 22px; }
.rulers { position:relative; aspect-ratio:600/110; }
.ruler { position:absolute; inset:0; width:100%; height:100%; font:600 13px "Funnel Sans",sans-serif; }

/* 3 load drawings */
.intro { min-height:80svh; display:grid; place-items:center; padding:80px 24px; }
.intro h2 { font-size:clamp(44px,8vw,96px); }
.intro p { font-size:clamp(18px,2.4vw,24px); }
.lg { width:min(1120px,100%); display:grid; grid-template-columns:1fr auto; grid-template-areas:"t p" "a p";
  column-gap:56px; align-items:center; }
.lg.nophone { grid-template-areas:"t" "a"; grid-template-columns:1fr; }
.lt { grid-area:t; }
.lt h3 { font-size:22px; color:var(--sub); font-weight:600; }
.num { font-family:"Funnel Display",sans-serif; font-weight:700; letter-spacing:-.05em; line-height:1; }
.lt .num { font-size:clamp(84px,11vw,150px); margin-top:6px; }
.num b { font-weight:700; background:linear-gradient(var(--num1) 25%, var(--num2)); -webkit-background-clip:text; background-clip:text; color:transparent; }
.delta { position:relative; height:24px; margin-top:8px; font-size:16px; color:var(--sub); }
.delta span { position:absolute; left:0; top:0; white-space:nowrap; transition:opacity .35s ease-out, transform .35s ease-out; }
.delta b { color:var(--ink); font-weight:600; }
.delta em { color:var(--accent); font-style:normal; font-weight:700; }
.delta .up { opacity:0; transform:translateY(6px); }
.over .delta .up { opacity:1; transform:none; }
.over .delta .was { opacity:0; transform:translateY(-6px); }
.la { grid-area:a; width:min(600px,100%); margin-top:18px; }
.art { display:block; width:100%; height:auto; overflow:visible; }
.cap { color:var(--sub); font-size:15px; font-weight:500; text-align:center; margin-top:10px; font-variant-numeric:tabular-nums; }
.gh rect, .gA rect { fill:none; stroke-width:1.5; vector-effect:non-scaling-stroke; }
.gh rect { stroke:var(--sub); stroke-opacity:.55; }
.gA rect { stroke:var(--accent); }
.ghm rect { fill:var(--sub); fill-opacity:.7; }
.gAf rect { fill:var(--accent); stroke:none; }
.gA { opacity:0; }
.acc { fill:var(--accent); }
.rod { transform-box:fill-box; transform-origin:50% 0; }
.lg .side { grid-area:p; width:min(270px,30vh); }
.buzz .shake { animation:shake .38s cubic-bezier(.36,.07,.19,.97); }
.buzz .gA { animation:flash 1.4s ease-out; }
@keyframes shake { 20%{transform:translateX(-3px)} 40%{transform:translateX(3px)} 60%{transform:translateX(-2px)} 80%{transform:translateX(1px)} }
@keyframes flash { 0%{opacity:0} 12%{opacity:1} 55%{opacity:1} 100%{opacity:0} }
/* compact scenes: two drawings per screen */
.dg { width:min(1120px,100%); display:grid; grid-template-columns:1fr 1fr auto; column-gap:56px; align-items:center; }
.dg.nophone { grid-template-columns:1fr 1fr; }
.dg .side { width:min(240px,28vh); }
.cell h3 { font-size:22px; color:var(--sub); font-weight:600; }
.cell .num { font-size:clamp(60px,7.4vw,104px); margin-top:6px; white-space:nowrap; font-variant-numeric:tabular-nums; }
.arr { display:inline-block; font:700 .26em "Funnel Sans",sans-serif; letter-spacing:0; color:var(--accent); margin-left:.5em;
  opacity:0; transform:translateY(.35em); transition:opacity .3s ease-out, transform .3s ease-out; }
.over .arr { opacity:1; transform:none; }
.ca { width:min(100%,48svh); margin-top:36px; }
.gq * { fill:none; stroke:var(--sub); stroke-opacity:.55; }
.gq:not([stroke-width]) * { stroke-width:1; }
.gq.gA * { stroke:var(--accent); stroke-opacity:1; }
.gq.gA:not([stroke-width]) * { stroke-width:1.5; }
.gm * { fill:var(--sub); }
.gm .fl { fill-opacity:.35; }
.gm.gA * { fill:var(--accent); fill-opacity:1; }
.gn * { stroke:var(--sub); fill:none; }
.gn.gA * { stroke:var(--accent); }
.tg { fill:none; stroke:var(--sub); stroke-opacity:.55; stroke-width:1; }
.tq { fill:var(--sub); fill-opacity:.8; }
.ti { fill:var(--ink); }
.tf { transform-box:fill-box; transform-origin:50% 50%; }
.more { display:flex; flex-wrap:wrap; justify-content:center; gap:40px; padding:40px 24px 80px; }
.more figure { margin:0; width:min(240px,42vw); text-align:center; }
.more figcaption { color:var(--sub); margin-top:12px; }

/* playable demo of the live screen (always dark, sizes in iPhone points) */
.try { display:grid; grid-template-columns:minmax(0,1fr); justify-items:center; gap:30px; padding:96px 24px 40px; }
.try h2 { font-size:clamp(34px,5vw,56px); }
.dphone { width:413px; max-width:100%; padding:10px; border-radius:58px; background:#0C0B0A;
  box-shadow:0 0 0 1px #3A3531, 0 30px 70px rgba(0,0,0,.45); }
.demo { --ink:#F7F3EC; --sub:#A59F96; --accent:#FF4B2B; --onknob:#151312;
  --raised:linear-gradient(#2B2825,#1D1B19); --wellbg:linear-gradient(#080707,#141211); --knobbg:linear-gradient(#FFFCF6,#DED6CA);
  position:relative; height:clamp(690px,calc(100svh - 60px),800px); border-radius:48px; overflow:hidden; display:flex; flex-direction:column;
  background:linear-gradient(#2B2723,#151312 30%,#0E0D0C); color:var(--ink); color-scheme:dark;
  font:500 15px/1.2 "Funnel Sans","PingFang SC","Noto Sans SC","Microsoft YaHei",system-ui,sans-serif;
  -webkit-user-select:none; user-select:none; -webkit-tap-highlight-color:transparent; font-variant-numeric:tabular-nums; }
.demo p { margin:0; }
.demo button { all:unset; box-sizing:border-box; cursor:pointer; text-align:center; transition:transform .12s ease-out, opacity .12s ease-out; }
.demo button::before { content:none !important; }
.demo button:active { transform:scale(.97); opacity:.75; }
.demo button:focus-visible, .demo [role=slider]:focus-visible { outline:2px solid var(--ink); outline-offset:-2px; }
.demo [hidden] { display:none !important; }
.demo .d-rs { background:var(--raised); box-shadow:inset 0 1px 0 rgba(255,255,255,.09), 0 1px 1px rgba(0,0,0,.5), 0 6px 8px rgba(0,0,0,.3); }
.demo .d-wl { background:var(--wellbg); box-shadow:inset 0 3px 7px rgba(0,0,0,.85), inset 0 -1px 0 rgba(255,255,255,.07), inset 0 0 0 1px rgba(247,243,236,.04); }
.d-head { display:flex; align-items:center; gap:10px; padding:22px 24px 8px; }
.d-head b { font:600 20px "Funnel Display","PingFang SC",sans-serif; }
.d-head span { color:var(--sub); font-size:14px; flex:1; }
.d-head i { font-style:normal; font-weight:600; font-size:14px; padding:9px 15px; border-radius:99px; background:var(--raised);
  box-shadow:inset 0 1px 0 rgba(255,255,255,.09), 0 6px 8px rgba(0,0,0,.3); }
.d-tabs, .d-chips { display:flex; overflow-x:auto; scrollbar-width:none; flex:0 0 auto; }
.d-tabs::-webkit-scrollbar, .d-chips::-webkit-scrollbar { display:none; }
.d-tabs { gap:10px; padding:6px 24px 14px; }
.demo .d-tab { flex:0 0 auto; min-width:92px; max-width:200px; height:58px; padding:0 14px; border-radius:18px; text-align:left;
  display:flex; flex-direction:column; justify-content:center; gap:7px; color:var(--ink); }
.d-tab b { font-weight:600; font-size:15px; white-space:nowrap; display:flex; align-items:center; gap:6px; }
.d-tab s { text-decoration:none; display:flex; align-items:center; gap:6px; font-weight:600; font-size:12px; color:var(--sub); }
.d-tab s i { width:8px; height:4px; border-radius:2px; background:var(--sub); opacity:.35; margin-right:-3px; }
.d-tab s i.on { background:var(--ink); opacity:1; }
.d-tab s i:last-of-type { margin-right:0; }
.demo .d-tab.sel { background:var(--knobbg); color:var(--onknob); box-shadow:inset 0 1px 0 rgba(255,255,255,.14), 0 2px 2px rgba(0,0,0,.6), 0 8px 9px rgba(0,0,0,.5); }
.d-tab.sel b::before { content:""; width:6px; height:6px; border-radius:50%; background:var(--accent); }
.d-tab.sel s { color:rgba(21,19,18,.6); }
.d-tab.sel s i { background:rgba(21,19,18,.6); }
.d-tab.sel s i.on { background:var(--onknob); }
.d-tab s em { font-style:normal; font-weight:700; color:var(--ink); }
.d-tab.sel s em { color:var(--onknob); }
.d-tab s svg { width:10px; height:10px; stroke:currentColor; fill:none; stroke-width:2.2; stroke-linecap:round; stroke-linejoin:round; }
.d-done { display:grid; justify-items:center; gap:10px; padding:44px 24px 0; text-align:center; }
.d-done i { width:64px; height:64px; border-radius:50%; display:grid; place-items:center; background:var(--wellbg);
  box-shadow:inset 0 3px 7px rgba(0,0,0,.85), inset 0 -1px 0 rgba(255,255,255,.07); }
.d-done svg { width:26px; height:26px; stroke:var(--sub); fill:none; stroke-width:1.6; stroke-linecap:round; stroke-linejoin:round; }
.d-done b { font:500 24px "Funnel Display",sans-serif; }
.d-done p { color:var(--sub); }
.d-chips { gap:8px; padding:8px 24px; }
.demo .d-chip { flex:0 0 auto; height:38px; border-radius:19px; display:flex; align-items:center; gap:7px; padding:0 16px; font-weight:600; white-space:nowrap; }
.demo .d-chip.done { padding:0 14px 0 12px; }
.d-chip.done svg { width:11px; height:11px; stroke:var(--sub); fill:none; stroke-width:2.2; stroke-linecap:round; stroke-linejoin:round; }
.d-chip em { font-style:normal; font-weight:700; font-size:12px; letter-spacing:.5px; color:var(--accent); }
.d-chip.cur { box-shadow:inset 0 0 0 1.5px var(--accent); }
.d-chip.todo { color:var(--sub); font-weight:500; }
.d-chip.new { animation:dpop .35s cubic-bezier(.2,1.4,.4,1); }
.demo .d-chip.plus { width:38px; padding:0; justify-content:center; color:var(--sub); font-weight:700; }
.d-best { padding:8px 24px 0; font-size:14px; color:var(--sub); white-space:nowrap; }
.d-best b { color:var(--ink); font-weight:700; margin:0 8px 0 6px; font-size:15px; }
.d-best em, .d-last em { color:var(--accent); font-style:normal; font-weight:700; }
.d-hero { display:flex; align-items:center; gap:8px; padding:14px 12px 0 24px; min-height:150px; }
.d-left { flex:1; min-width:0; }
.d-num { display:flex; align-items:baseline; font-family:"Funnel Display",sans-serif; font-weight:700; white-space:nowrap; }
.d-int { font-size:min(92px,23.4vw); line-height:.86; letter-spacing:-.05em; min-width:2.85ch; text-align:right; font-weight:700;
  background:linear-gradient(#fff 20%,#CFC7BB); -webkit-background-clip:text; background-clip:text; color:transparent; padding-right:.05em; }
.d-num.r .d-int { min-width:0; }
.d-ucol { position:relative; margin-left:3px; }
.d-unit { text-decoration:none; font:600 20px "Funnel Sans",sans-serif; color:var(--sub); }
.d-frac { position:absolute; left:0; bottom:1.05em; font-style:normal; font-size:30px; letter-spacing:-.03em; color:var(--ink); }
.d-last { margin-top:18px; height:18px; font-size:14px; color:var(--sub); white-space:nowrap; }
.d-last b { color:var(--ink); font-weight:600; margin:0 6px; }
.d-load { flex:0 0 156px; text-align:center; }
.d-art { display:block; margin:0 auto; overflow:visible; }
.d-cap { font-size:12px; color:var(--sub); height:15px; margin-top:4px; white-space:nowrap; }
.d-art .mv { transition:transform .34s cubic-bezier(.3,1.5,.5,1), opacity .2s; }
.d-art .din { animation:din .34s cubic-bezier(.3,1.4,.5,1) backwards; }
.d-art .dg rect, .d-art .dg path, .d-art .dg circle { fill:none; stroke:var(--sub); stroke-opacity:.55; }
.d-art .dg rect, .d-art .dg circle { stroke-width:1; }
.d-art .dgA { opacity:0; }
.d-art .dgA rect, .d-art .dgA path, .d-art .dgA circle { stroke:var(--accent); stroke-opacity:1; }
.d-art .dgA rect, .d-art .dgA circle { stroke-width:1.5; }
.d-art .dm { fill:var(--sub); }
.d-art.fl .dgA { animation:flash 1.2s ease-out; }
.d-art.fl .dm { animation:dmark 1.2s ease-out; }
.d-art text { font:600 9px "Funnel Sans",sans-serif; }
@keyframes din { from { opacity:0; transform:translate(var(--dx,0px),var(--dy,0px)); } }
@keyframes dpop { from { opacity:0; transform:scale(.7) translateY(8px); } }
@keyframes dmark { 12%,55% { fill:var(--accent); } }
.d-ruler, .d-reps { position:relative; overflow:hidden; touch-action:pan-y; cursor:grab; flex:0 0 auto;
  background:var(--wellbg); box-shadow:inset 0 3px 7px rgba(0,0,0,.85), inset 0 -1px 0 rgba(255,255,255,.07), inset 0 0 0 1px rgba(247,243,236,.04); }
.d-ruler:active, .d-reps:active { cursor:grabbing; }
.d-ruler { height:80px; margin:20px 16px 0; border-radius:24px; }
.d-mask { position:absolute; inset:0; -webkit-mask-image:linear-gradient(90deg,transparent,#000 20%,#000 80%,transparent);
  mask-image:linear-gradient(90deg,transparent,#000 20%,#000 80%,transparent); }
.d-tape, .d-rtape { position:absolute; left:0; top:0; height:100%; will-change:transform; }
.d-tape svg { display:block; overflow:visible; }
.d-tape text { font:600 11px "Funnel Sans",sans-serif; fill:var(--sub); text-anchor:middle; }
.d-needle { position:absolute; left:50%; top:8px; margin-left:-5px; fill:var(--accent); pointer-events:none; }
.d-lab { display:flex; align-items:center; gap:22px; height:36px; margin-top:14px; padding:0 24px; color:var(--sub); font-size:14px; }
.d-lab span { flex:1; font-weight:700; font-size:12px; letter-spacing:1px; }
.d-lab i { font-style:normal; }
.d-reps { height:64px; margin:0 16px; border-radius:32px; }
.d-knob { position:absolute; left:50%; top:6px; width:52px; height:52px; margin-left:-26px; border-radius:50%; background:var(--knobbg);
  box-shadow:inset 0 1px 0 rgba(255,255,255,.14), 0 2px 2px rgba(0,0,0,.6), 0 8px 9px rgba(0,0,0,.5); }
.d-rtape { display:flex; margin-left:-18px; }
.d-rtape span { flex:0 0 36px; height:64px; display:grid; place-items:center; font:500 19px "Funnel Display",sans-serif; }
.d-rtape span.s { font-size:27px; font-weight:700; color:var(--onknob); }
.d-grow { flex:1; min-height:10px; }
.demo .d-cta { flex:0 0 auto; height:60px; margin:0 16px 20px; border-radius:30px; font:700 20px "Funnel Display",sans-serif; color:#151312;
  background:linear-gradient(#FFFDF8,#E4DCCF); box-shadow:inset 0 1px 0 rgba(255,255,255,.6), 0 6px 8px rgba(0,0,0,.5); }
.demo[data-mode="rest"] .d-cta { color:var(--ink); background:var(--raised); box-shadow:inset 0 1px 0 rgba(255,255,255,.09), 0 6px 8px rgba(0,0,0,.3); }
.d-clockrow { display:flex; align-items:baseline; padding:22px 24px 0 18px; }
.d-clock { flex:1; font:700 min(128px,32vw)/.9 "Funnel Display",sans-serif; letter-spacing:-.05em;
  background:linear-gradient(#fff 20%,#CFC7BB); -webkit-background-clip:text; background-clip:text; color:transparent; }
.d-clockrow span { text-align:right; line-height:1.5; }
.d-clockrow em { font-style:normal; font-weight:700; font-size:12px; letter-spacing:1px; color:var(--accent); }
.d-of { text-decoration:none; font-size:14px; color:var(--sub); }
.d-ticks { display:flex; align-items:center; height:64px; margin:26px 16px 0; padding:0 16px; border-radius:24px;
  background:var(--wellbg); box-shadow:inset 0 3px 7px rgba(0,0,0,.85), inset 0 -1px 0 rgba(255,255,255,.07); }
.d-ticks i { flex:1; display:grid; place-items:center; }
.d-ticks i::after { content:""; width:2.5px; height:12px; border-radius:2px; background:rgba(247,243,236,.3); transition:height .25s, background .25s; }
.d-ticks i.on::after { height:28px; background:var(--accent); }
.d-rbtns { display:flex; gap:8px; margin:16px 16px 0; }
.demo .d-rbtns button { flex:1; height:50px; border-radius:25px; font-weight:600; font-size:16px; color:var(--ink);
  background:var(--raised); box-shadow:inset 0 1px 0 rgba(255,255,255,.09), 0 6px 8px rgba(0,0,0,.3); }
.d-next { height:44px; display:flex; align-items:center; padding:0 24px; font-size:14px; color:var(--sub); white-space:nowrap; }
.d-next b { color:var(--ink); font-weight:600; margin-left:8px; }

/* 4 history */
.histgrid { display:flex; align-items:center; justify-content:center; gap:48px; margin-top:36px; flex-wrap:wrap; }
.cal { display:grid; grid-template-columns:repeat(7,40px); gap:4px; font-size:14px; color:var(--sub); font-variant-numeric:tabular-nums; }
.cal span { position:relative; height:40px; display:grid; place-items:center; }
.kn, .ring { position:absolute; inset:4px; border-radius:50%; display:grid; place-items:center; font-style:normal; }
.kn { background:linear-gradient(var(--knob1),var(--knob2)); color:var(--knobink); font-weight:600; box-shadow:0 3px 8px rgba(0,0,0,.25); }
.ring { border:2px solid var(--accent); }
.chart { width:min(360px,86vw); height:auto; overflow:visible; }
.pt { transform-box:fill-box; transform-origin:center; }
.shots { display:flex; justify-content:center; gap:32px; padding:24px 24px 40px; }
.shots .phone { width:min(240px,42vw); }

/* end */
.end { min-height:80svh; display:grid; place-items:center; align-content:center; gap:28px; text-align:center; padding:80px 24px 40px; }
.end h2 { font-size:clamp(64px,12vw,140px); font-weight:500; letter-spacing:-.02em; }
footer { color:var(--sub); font-size:13px; text-align:center; padding:0 24px 40px; }

@media (max-width: 760px) {
  .hero { grid-template-columns:1fr; gap:28px; padding-top:64px; text-align:center; }
  .stagebox { width:min(60vw,260px,30svh); margin:0 auto; }
  .kinds { gap:6px; margin-top:14px; }
  .kinds button { font-size:13px; padding:4px 11px; }
  .fastgrid .side { display:none; }
  .logcard { width:min(330px,100%); }
  .lg { grid-template-columns:1fr auto; grid-template-areas:"t p" "a a"; column-gap:16px; }
  .lg .side { width:min(30vw,130px); }
  .lt .num { font-size:clamp(64px,19vw,96px); }
  .delta { font-size:14px; }
  .delta span { white-space:normal; width:min(56vw,230px); }
  .la { width:100%; margin-top:28px; }
  .dg, .dg.nophone { grid-template-columns:1fr; row-gap:26px; }
  .dg .side { display:none; }
  .cell h3 { font-size:19px; }
  .cell .num { font-size:clamp(48px,14vw,64px); margin-top:2px; }
  .ca { width:min(100%,42svh); margin:8px auto 0; }
  .try { padding:72px 0 24px; }
  .dphone { width:100%; max-width:430px; padding:0; border-radius:0; background:none; box-shadow:none; }
  .demo { border-radius:36px; height:clamp(650px,calc(100svh - 16px),780px); box-shadow:0 0 0 1px #3A3531; }
  .histgrid { gap:24px; margin-top:24px; }
  .cal { grid-template-columns:repeat(7,36px); }
  .cal span { height:34px; }
}
@media (min-width: 761px) { .more .mob { display:none; } }
html.solo header:not(.soloOn), html.solo main > :not(.soloOn), html.solo body > section:not(.soloOn) { display:none; }
html.solo footer:not(#end.soloOn ~ footer) { display:none; }
html.solo .scene.soloOn { height:auto; }
html.solo .soloOn .pin { position:relative; }
@media (prefers-reduced-motion: reduce) {
  .scene { height:auto; }
  .pin { position:relative; height:auto; min-height:100svh; padding:72px 24px; }
  .stage img, .rv, .delta span { transition:none; }
  .buzz .shake, .buzz .gA { animation:none; }
  .arr { transition:none; }
}
</style>
</head>
<body>
{{DEFS}}
<header class="hero" id="top">
  <div><h1>Again</h1><p class="sub">极简的训练记录</p></div>
  <div class="stagebox"><div class="phone stage"><div class="scr" id="stage">
{{STAGE}}
  </div></div>{{TABS}}</div>
</header>
<main>
<section class="scene" id="fast" data-fx="load" data-v="100,105,110,110" data-caps="Log set 1|Log set 2|Log set 3|Log set 4" data-b=".8" style="--len:2.4">
 <div class="pin"><div class="fastgrid">
  <div><div class="head"><h2>记录要快</h2><p>一下，记一组。</p></div>
   <div class="logcard" aria-hidden="true">
    <div class="rail">
     <div class="rc on"><b><i></i>Squat</b><s><u><q data-k="1" data-fade></q></u><u><q data-k="2" data-fade></q></u><u><q data-k="3" data-fade></q></u><u></u><span data-txt="0/4|1/4|2/4|3/4">3/4</span></s></div>
     <div class="rc"><b>Romanian deadlift</b><s><u></u><u></u><u></u><span>0/3</span><em>Next</em></s></div>
     <div class="rc"><b>Calf raise</b><s><u></u><u></u><u></u><span>0/3</span></s></div>
    </div>
    <div class="lc-num"><b class="n big">110</b><span>kg</span></div>
    <div class="chips">
     <span class="chip" data-k="1" data-sc=".7" data-dy="10" data-fade><s>&#10003;</s>100 × 5</span>
     <span class="chip" data-k="2" data-sc=".7" data-dy="10" data-fade><s>&#10003;</s>105 × 5</span>
     <span class="chip" data-k="3" data-sc=".7" data-dy="10" data-fade><em>PR</em>110 × 5</span>
    </div>
    <div class="cta"><span class="cap">Log set 4</span><i class="rip" data-k="1" data-rip></i><i class="rip" data-k="2" data-rip></i><i class="rip" data-k="3" data-rip></i></div>
   </div></div>
  {{FASTPHONE}}
 </div></div>
</section>

<section class="scene" id="dial" data-fx="dial" style="--len:2.2">
 <div class="pin" style="padding:0"><div class="inst"><div class="coldbg" style="opacity:0"></div>
  <div class="instin" style="padding:0 20px">
   <div class="head"><h2>像一件仪器</h2><p>刻度、指针、暖色。</p></div>
   <div class="num"><b class="n">110</b><span>kg</span></div>
   <div class="rulers">{{RULER}}<div class="coldw" style="opacity:0;position:absolute;inset:0">{{RULERCOLD}}</div></div>
  </div></div></div>
</section>

<section class="intro" id="intro"><div class="head rv"><h2>看得见的重量</h2><p>超过上次，轻轻一震。</p></div></section>
{{SCENES}}
{{MORE}}

<section class="scene" id="hist" data-fx="hist" style="--len:2.2">
 <div class="pin"><div>
  <div class="head"><h2>历史与进度</h2><p>每一次都算数。</p></div>
  <div class="histgrid">{{CAL}}{{CHART}}</div>
 </div></div>
</section>
{{HISTSHOTS}}
</main>
{{DEMO}}
<section class="end" id="end"><h2 class="big">Again</h2></section>
<footer>{{FOOT}}</footer>
<script>
(function () {
  document.documentElement.classList.add("js");
  var R = window.matchMedia && matchMedia("(prefers-reduced-motion: reduce)").matches;
  function cl(x) { return x < 0 ? 0 : x > 1 ? 1 : x; }
  function seg(p, a, b) { return cl((p - a) / (b - a)); }
  function eo(t) { return 1 - Math.pow(1 - t, 3); }
  function sp(t) { return t <= 0 ? 0 : t >= 1 ? 1 : 1 - Math.exp(-6.5 * t) * Math.cos(7.5 * t); }
  function nums(s) { return s ? s.split(",").map(Number) : null; }
  function fmt(v) { return String(Math.round(v * 2) / 2); }

  // hero: slow crossfade through the load screens; labels switch and stop the cycle
  var imgs = document.querySelectorAll("#stage img"), tabs = document.querySelectorAll(".kinds button"), cur = 0, timer = null;
  function show(i) {
    imgs[cur].classList.remove("on"); if (tabs[cur]) tabs[cur].setAttribute("aria-pressed", "false");
    cur = (i + imgs.length) % imgs.length;
    imgs[cur].classList.add("on"); if (tabs[cur]) tabs[cur].setAttribute("aria-pressed", "true");
  }
  tabs.forEach(function (b) { b.addEventListener("click", function () { clearInterval(timer); show(+b.dataset.i); }); });
  if (imgs.length > 1 && !R) timer = setInterval(function () { show(cur + 1); }, 4200);

  var FX = {};
  // staged scenes: each stage k eases the value V[k-1] -> V[k] and springs in its [data-k] parts
  FX.load = function (el) {
    var V = nums(el.dataset.v), N = V.length - 1, caps = (el.dataset.caps || "").split("|");
    var last = el.dataset.last ? +el.dataset.last : null, a0 = 0.1, a1 = +(el.dataset.b || 0.82), L = (a1 - a0) / N;
    var parts = [].map.call(el.querySelectorAll("[data-k]"), function (e) {
      var d = e.dataset;
      return { e: e, k: +d.k, dx: +(d.dx || 0), dy: +(d.dy || 0), sc: d.sc ? +d.sc : null,
        fade: "fade" in d, rip: "rip" in d };
    });
    var movers = [].map.call(el.querySelectorAll("[data-xs],[data-ys],[data-sy]"), function (e) {
      return { e: e, xs: nums(e.dataset.xs), ys: nums(e.dataset.ys), sy: nums(e.dataset.sy) };
    });
    var nEl = el.querySelector(".n"), cEl = el.querySelector(".cap"), over = null;
    var txts = [].map.call(el.querySelectorAll("[data-txt]"), function (e) { return { e: e, t: e.dataset.txt.split("|") }; });
    function path(a, T) { var v = a[0]; for (var k = 1; k < a.length; k++) v += (a[k] - a[k - 1]) * sp(T[k]); return v; }
    return function (p, live) {
      var T = [1], val = V[0], done = 0;
      for (var k = 1; k <= N; k++) {
        var s = a0 + (k - 1) * L, t = seg(p, s, s + L * 0.75);
        T.push(t); val += (V[k] - V[k - 1]) * eo(t); if (t >= 0.5) done = k;
      }
      parts.forEach(function (q) {
        var t = T[q.k];
        if (q.rip) {
          q.e.style.opacity = t > 0 && t < 1 ? (0.22 * (1 - t)).toFixed(3) : 0;
          q.e.style.transform = "scale(" + (0.15 + 0.85 * eo(t)).toFixed(3) + ")"; return;
        }
        var e = sp(t), tr = "";
        if (q.dx || q.dy) tr += "translate(" + (q.dx * (1 - e)).toFixed(2) + "px," + (q.dy * (1 - e)).toFixed(2) + "px)";
        if (q.sc !== null) tr += " scale(" + (q.sc + (1 - q.sc) * e).toFixed(3) + ")";
        if (tr) q.e.style.transform = tr;
        if (q.fade) q.e.style.opacity = cl(t * 2.5).toFixed(3);
      });
      movers.forEach(function (m) {
        if (m.xs) m.e.style.transform = "translate(" + path(m.xs, T).toFixed(2) + "px,0)";
        if (m.ys) m.e.style.transform = "translate(0," + path(m.ys, T).toFixed(2) + "px)";
        if (m.sy) m.e.style.transform = "scale(1," + path(m.sy, T).toFixed(2) + ")";
      });
      if (nEl) nEl.textContent = fmt(val);
      if (cEl && caps[done]) cEl.textContent = caps[done];
      txts.forEach(function (x) { if (x.t[done]) x.e.textContent = x.t[done]; });
      if (last !== null) {
        var o = val > last + 0.01;
        if (o !== over) {
          el.classList.toggle("over", o);
          if (o && over === false && live && !R) { el.classList.remove("buzz"); void el.offsetWidth; el.classList.add("buzz"); }
          over = o;
        }
      }
    };
  };
  // compact scenes: each cell has its own drawing code; it returns [number text, beats last time]
  function ss(t) { return t * t * (3 - 2 * t); }
  function stg(V, t) {
    var N = V.length - 1, T = [1], val = V[0];
    for (var k = 1; k <= N; k++) { var s = (k - 1) / N, x = seg(t, s, s + 0.8 / N); T.push(x); val += (V[k] - V[k - 1]) * eo(x); }
    return { T: T, val: val };
  }
  function pth(a, T) { var v = a[0]; for (var k = 1; k < a.length; k++) v += (a[k] - a[k - 1]) * sp(T[k]); return v; }
  var KIND = {
    kb: function (c) {
      var g = c.querySelector(".kb"), L = c.querySelectorAll(".kl"), D = nums(c.querySelector(".art").dataset.d);
      return function (t) {
        var s = stg([8, 16, 24, 32], t);
        g.style.transform = "scale(" + (pth(D, s.T) / 70).toFixed(4) + ")";
        for (var i = 1; i < L.length; i++) L[i].style.opacity = cl(s.T[i] * 2.5).toFixed(3);
        return [Math.round(s.val), s.val > 24.01];
      };
    },
    belt: function (c) {
      var b1 = c.querySelector(".b1"), b2 = c.querySelector(".b2"), b3 = c.querySelector(".b3"), lk = c.querySelector(".blk");
      function drop(e, t, x) {
        e.style.opacity = cl(t * 2.5).toFixed(3);
        e.style.transform = "translate(" + x.toFixed(2) + "px," + (-14 * (1 - sp(t))).toFixed(2) + "px)";
      }
      return function (t) {
        var s = stg([0, 10, 20, 22.5], t), T = s.T;
        drop(b1, T[1], 0); if (T[2] > 0) b1.style.opacity = (1 - cl(T[2] * 2.5)).toFixed(3);
        drop(b2, T[2], 3 * sp(T[3])); drop(b3, T[3], 0);
        lk.style.opacity = cl(T[1] * 4).toFixed(3);
        lk.style.transform = "translate(0," + (pth([77.2, 77.2, 70, 71.5], T) - 14 * (1 - sp(T[1]))).toFixed(2) + "px)";
        return [(s.val > 0.2 ? "+" : "") + fmt(s.val), s.val > 20.01];
      };
    },
    assist: function (c) {
      var P = c.querySelectorAll(".ap"), rod = c.querySelector(".rod"), pin = c.querySelector(".apin"), mk = c.querySelectorAll(".amk");
      function yu(n) { return 13 + (n - 1) * 7.5; }
      var py = [8, 7, 6, 5, 4].map(function (n) { return yu(n) - 0.25; });
      return function (t) {
        var s = stg([40, 35, 30, 25, 20], t), T = s.T;
        for (var k = 1; k <= 4; k++) {   // stage k lets plate 9 - k back down
          var g = P[4 - k], up = -3 * (1 - sp(T[k]));
          g.style.transform = "translate(0," + up.toFixed(2) + "px)";
          g.lastChild.style.opacity = (1 - cl(T[k] * 2.5)).toFixed(3);
          if (k === 3) mk.forEach(function (m) { m.style.transform = "translate(0," + up.toFixed(2) + "px)"; });
        }
        var y = pth(py, T);
        pin.style.transform = "translate(0," + y.toFixed(2) + "px)";
        rod.style.transform = "scale(1," + (y + 1.75).toFixed(2) + ")";
        return ["\u2212" + fmt(s.val), s.val < 29.99];
      };
    },
    reps: function (c) {
      var F = c.querySelectorAll(".tf"), A = c.querySelectorAll(".ta"), rw = c.querySelector(".rw"), N = F.length, last = N - A.length;
      return function (t) {
        var r = t * (N + 0.5), n = 0, a = [];
        for (var i = 0; i <= N; i++) a.push(i < N ? cl((r - i - 0.3) / 0.5) : 0);
        for (i = 0; i < N; i++) {
          if (a[i] >= 0.5) n++;
          F[i].style.opacity = cl(a[i] * 2).toFixed(3);
          F[i].style.transform = "scale(1," + (0.35 + 0.65 * sp(a[i])).toFixed(3) + ")";
          if (i >= last) A[i - last].style.opacity = (1 - a[i + 1]).toFixed(3);
        }
        rw.style.transform = "translate(0," + (13 * (1 - sp(seg(r, 10.1, 11.1)))).toFixed(2) + "px)";
        return [n, n > last];
      };
    },
    ring: function (c) {
      var arc = c.querySelector(".darc"), dot = c.querySelector(".ddot"), C = +arc.dataset.c;
      return function (t) {
        var s = 105 * ss(t), f = s / 120, sec = Math.round(s);
        arc.style.strokeDasharray = (f * C).toFixed(2) + " " + C;
        arc.style.opacity = s > 0.3 ? 1 : 0;
        dot.style.transform = "rotate(" + (f * 360).toFixed(2) + "deg)";
        dot.style.opacity = cl((s - 90) / 3).toFixed(3);
        return [Math.floor(sec / 60) + ":" + ("0" + sec % 60).slice(-2), s > 90.01];
      };
    },
    track: function (c) {
      var fill = c.querySelector(".tfill"), knob = c.querySelector(".tknob"), dot = c.querySelector(".kdot");
      var S = +c.querySelector(".art").dataset.d;
      return function (t) {
        var v = 5.6 * ss(t), x = 8 + 134 * v / S;
        fill.setAttribute("width", Math.max(7, x - 8).toFixed(2));
        knob.style.transform = "translate(" + x.toFixed(2) + "px,0)";
        dot.style.opacity = cl((v - 5) / 0.12).toFixed(3);
        return [v.toFixed(1), v > 5.001];
      };
    }
  };
  FX.duo = function (el) {
    var cells = [].map.call(el.querySelectorAll(".cell"), function (c, i) {
      return { c: c, fn: KIND[c.dataset.kind](c), n: c.querySelector(".n"), a: 0.06 + i * 0.4, over: null };
    });
    return function (p, live) {
      cells.forEach(function (q) {
        var r = q.fn(seg(p, q.a, q.a + 0.44)), o = !!r[1];
        q.n.textContent = r[0];
        if (o !== q.over) {
          q.c.classList.toggle("over", o);
          if (o && q.over === false && live && !R) { q.c.classList.remove("buzz"); void q.c.offsetWidth; q.c.classList.add("buzz"); }
          q.over = o;
        }
      });
    };
  };
  // instrument: the tape sweeps to 110 and settles while cold grey warms up
  FX.dial = function (el) {
    var tapes = el.querySelectorAll(".tape"), colds = el.querySelectorAll(".coldbg,.coldw"), n = el.querySelector(".n");
    return function (p) {
      var v = 80 + 30 * sp(seg(p, 0.12, 0.72)), x = 300 - (v - 50) * 6, c = 1 - eo(seg(p, 0.15, 0.8));
      tapes.forEach(function (g) { g.style.transform = "translateX(" + x.toFixed(2) + "px)"; });
      colds.forEach(function (g) { g.style.opacity = c.toFixed(3); });
      n.textContent = Math.round(v);
    };
  };
  // history: trained days fill in, the progress line draws itself, the latest point lands
  FX.hist = function (el) {
    var knobs = el.querySelectorAll("[data-t]"), line = el.querySelector(".line"), pt = el.querySelector(".pt");
    var len = line.getTotalLength(); line.style.strokeDasharray = len;
    return function (p) {
      knobs.forEach(function (k) {
        var s = +k.dataset.t, t = seg(p, s * 1.1, s * 1.1 + 0.14);
        k.style.transform = "scale(" + sp(t).toFixed(3) + ")"; k.style.opacity = cl(t * 3).toFixed(3);
      });
      line.style.strokeDashoffset = (len * (1 - eo(seg(p, 0.25, 0.8)))).toFixed(1);
      pt.style.transform = "scale(" + sp(seg(p, 0.78, 0.92)).toFixed(3) + ")";
    };
  };

  var scenes = [].map.call(document.querySelectorAll(".scene"), function (el) {
    return { el: el, fn: FX[el.dataset.fx](el), on: false, p: -1 };
  });
  function prog(s) {
    if (R) return 1;
    if (soloEl) return s.el === soloEl ? +(solo[2] || 1) : 1;
    var r = s.el.getBoundingClientRect(), h = r.height - innerHeight;
    return h > 0 ? cl(-r.top / h) : (r.top < innerHeight / 2 ? 1 : 0);
  }
  var ticking = false;
  function frame(all, live) {
    ticking = false;
    scenes.forEach(function (s) {
      if (!all && !s.on) return;
      var p = prog(s);
      if (p !== s.p) { s.p = p; s.fn(p, live); }
    });
  }
  function kick() { if (!ticking) { ticking = true; requestAnimationFrame(function () { frame(false, true); }); } }
  var solo = /^#solo=([a-z]+)(?::([\d.]+))?$/.exec(location.hash), soloEl = solo && document.getElementById(solo[1]);
  if (soloEl) { document.documentElement.classList.add("solo"); soloEl.classList.add("soloOn"); }
  frame(true, false);
  if ("IntersectionObserver" in window) {
    var io = new IntersectionObserver(function (es) {
      es.forEach(function (e) { scenes.forEach(function (s) { if (s.el === e.target) s.on = e.isIntersecting; }); });
      kick();
    }, { rootMargin: "200px 0px" });
    scenes.forEach(function (s) { io.observe(s.el); });
    var rv = new IntersectionObserver(function (es) {
      es.forEach(function (e) { if (e.isIntersecting) { e.target.classList.add("in"); rv.unobserve(e.target); } });
    }, { threshold: 0.2 });
    document.querySelectorAll(".rv").forEach(function (e) { rv.observe(e); });
  } else {
    scenes.forEach(function (s) { s.on = true; });
    document.querySelectorAll(".rv").forEach(function (e) { e.classList.add("in"); });
  }
  addEventListener("scroll", kick, { passive: true });
  addEventListener("resize", function () { frame(true, false); });
})();
</script>
<script>
/* Playable demo of the live workout screen. Demo data, state in memory only. Plate maths, layout
   and colours follow Tally/LoadGraphics.swift and Tally/WorkoutView.swift. */
(function () {
  var root = document.getElementById("demo"); if (!root) return;
  var KB = JSON.parse(document.getElementById("demodata").textContent);
  function $(s) { return root.querySelector(s); }
  function nf(v) { return String(Math.round(v * 100) / 100); }
  function clock(t) { var s = Math.max(0, Math.ceil(t)); return Math.floor(s / 60) + ":" + ("0" + s % 60).slice(-2); }
  function buzz(ms) { try { if (navigator.vibrate) navigator.vibrate(ms); } catch (e) {} }
  var STEP = 2.5, CHECK = '<svg viewBox="0 0 12 12"><path d="M1.5 6.5l3 3 6-7"/></svg>';

  var EX = [
    { name: "Squat", kind: "barbell", last: [[105, 5], [105, 5], [105, 5]],
      sets: [{ w: 105, r: 5, done: 1 }, { w: 110, r: 5, done: 1, pr: 1 }, { w: 110, r: 5 }] },
    { name: "Incline dumbbell press", kind: "dumbbell", last: [[17.5, 10], [17.5, 10], [17.5, 9]], sets: [{ w: 20, r: 10 }, {}, {}] },
    { name: "Lat pulldown", kind: "cable", last: [[50, 12], [50, 12], [50, 10]], sets: [{ w: 55, r: 12 }, {}, {}] },
    { name: "Kettlebell swing", kind: "kettlebell", last: [[20, 15], [20, 15], [20, 15]], sets: [{ w: 24, r: 15 }, {}, {}] },
    { name: "Pull-up", kind: "reps", last: [[0, 8], [0, 7], [0, 6]], sets: [{ r: 8 }, {}, {}] }
  ];
  var sel = 0, rest = null;
  function ex() { return EX[sel]; }
  function curIdx(e) { for (var i = 0; i < e.sets.length; i++) if (!e.sets[i].done) return i; return -1; }
  function cur() {   // the set being edited (null when all are logged), filled in from the set before or last time
    var e = ex(), i = curIdx(e);
    if (i < 0) return null;
    var s = e.sets[i], prev = e.sets[i - 1], l = e.last[i] || e.last[e.last.length - 1];
    if (s.r == null) s.r = prev ? prev.r : l[1];
    if (s.w == null) s.w = e.kind === "reps" ? 0 : (prev ? prev.w : l[0]);
    return s;
  }
  function lastOf(e, i) { return e.last[i] || null; }
  function doneCount(e) { return e.sets.filter(function (s) { return s.done; }).length; }
  // The exercise the rail marks "Next" (WorkoutView.upNext): of the others with sets left, the started
  // one that is furthest behind; with none started, the next in order. Wraps round.
  function upNext() {
    var others = [], started, i;
    for (i = 1; i < EX.length; i++) { var e = EX[(sel + i) % EX.length]; if (curIdx(e) >= 0) others.push(e); }
    started = others.filter(function (e) { return doneCount(e) > 0; });
    if (started.length) return started.reduce(function (a, b) { return doneCount(b) < doneCount(a) ? b : a; });
    return others[0] || null;
  }
  function setText(e, s) { return e.kind === "reps" ? s.r + " reps" : nf(s.w) + " × " + s.r; }
  function lastText(e, l) { return e.kind === "reps" ? l[1] + " reps" : nf(l[0]) + " × " + l[1]; }

  // ---- load drawings: DRAW[kind](svg, last) builds the fixed parts and returns update(value) -> caption
  var KG = [[25, 22, 98, "pf-red"], [20, 20, 90, "pf-blue"], [15, 18, 80, "d-yellow"], [10, 16, 66, "pf-green"],
            [5, 12, 50, "pf-white"], [2.5, 9, 38, "d-steel"], [1.25, 7, 30, "d-steel"], [0.5, 5, 24, "d-steel"]];
  var DBP = [[5, 9, 70, "pf-white"], [2.5, 7, 56, "d-steel"], [2, 6.5, 50, "d-steel"], [1.25, 6, 44, "d-steel"], [0.5, 4, 34, "d-steel"]];
  function st(x, y, w, h, r, extra) {
    return '<rect x="' + x + '" y="' + y + '" width="' + w + '" height="' + h + '" rx="' + (r || 2) + '" fill="url(#steel)"' + (extra || "") + "/>";
  }
  function plate(p, isNew, dx) {
    var r = Math.min(3.5, p.w / 2), out = "<g" + (isNew ? ' class="din" style="--dx:' + dx + 'px"' : "") + '><rect x="' + p.x.toFixed(2) +
      '" y="' + p.y + '" width="' + p.w.toFixed(2) + '" height="' + p.h + '" rx="' + r.toFixed(2) + '" fill="url(#' + p.f + ')"/>';
    if (p.w >= 5) out += '<rect x="' + (p.x + Math.min(1.5, p.w * 0.15)).toFixed(2) + '" y="' + (p.y + 3) + '" width="' + Math.min(2, p.w * 0.2).toFixed(2) +
      '" height="' + (p.h - 6) + '" rx="1" fill="#fff" fill-opacity=".28"/>';
    return out + "</g>";
  }
  function ghost(ps) {
    return ps.map(function (p) {
      return '<rect x="' + (p.x + 0.5).toFixed(2) + '" y="' + (p.y + 0.5) + '" width="' + Math.max(0.5, p.w - 1).toFixed(2) + '" height="' + (p.h - 1) +
        '" rx="' + Math.min(3, p.w / 2).toFixed(2) + '"/>';
    }).join("");
  }
  function grouped(ws) {
    var parts = [], i = 0;
    while (i < ws.length) { var n = 1; while (i + n < ws.length && ws[i + n] === ws[i]) n++; parts.push(n > 1 ? n + " × " + nf(ws[i]) : nf(ws[i])); i += n; }
    return parts.join(" + ");
  }
  function keyed(g, ps, first, dxOf) {   // rebuild the plates; ones that were not there before slide in
    var old = g._k || {}, now = {};
    g.innerHTML = ps.map(function (p) { now[p.k] = 1; return plate(p, !first && !old[p.k], dxOf(p)); }).join("");
    g._k = now;
  }
  function barSide(kg) {
    var side = (kg - 20) / 2, out = []; if (side < -0.001) return null;
    KG.forEach(function (p) { while (side >= p[0] - 0.001 && out.length < 16) { out.push(p); side -= p[0]; } });
    return out;
  }
  function barLayout(ps) {
    var gap = 3, need = 12, x = 56, out = [];
    ps.forEach(function (p) { need += p[1] + gap; });
    var sq = Math.min(1, 91 / Math.max(need, 1));
    ps.forEach(function (p, i) { var w = p[1] * sq; out.push({ k: i + "-" + p[0], x: x, y: 50 - p[2] / 2, w: w, h: p[2], f: p[3] }); x += w + gap * sq; });
    return { p: out, cx: x, cw: 12 * Math.max(sq, 0.6) };
  }
  function dbSide(kg) {   // the nearest load, then the fewest plates (DumbbellLoad.perSide)
    var q = 0.25, goal = Math.min(Math.round(Math.max(0, (kg - 2) / 2) / q), 2000), sizes = DBP.map(function (p) { return Math.round(p[0] / q); });
    var limit = goal + 20, few = [0], pick = [-1], a, i;
    for (a = 1; a <= limit; a++) {
      few[a] = 1e9; pick[a] = -1;
      for (i = 0; i < sizes.length; i++) if (sizes[i] <= a && few[a - sizes[i]] + 1 < few[a]) { few[a] = few[a - sizes[i]] + 1; pick[a] = i; }
    }
    var ch = 0;
    for (a = 0; a <= limit; a++) if (few[a] < 1e9) {
      var d = Math.abs(a - goal), b = Math.abs(ch - goal);
      if (d < b || (d === b && few[a] < few[ch])) ch = a;
    }
    var out = [];
    for (a = ch; a > 0 && pick[a] >= 0; a -= sizes[pick[a]]) out.push(DBP[pick[a]]);
    return out.sort(function (x, y) { return y[0] - x[0]; });
  }
  function dbLayout(ps) {
    var gap = 1.5, need = 0, x = 98.5, out = [];
    ps.forEach(function (p) { need += p[1] + gap; });
    var sq = Math.min(1, 34 / Math.max(need, 1));
    ps.forEach(function (p, i) {
      var w = p[1] * sq, y = 50 - p[2] / 2;
      out.push({ k: "r" + i + "-" + p[0], x: x, y: y, w: w, h: p[2], f: p[3] });
      out.push({ k: "l" + i + "-" + p[0], x: 150 - x - w, y: y, w: w, h: p[2], f: p[3] });
      x += w + gap * sq;
    });
    return { p: out, nut: x };
  }
  var BELLS = [[8, "F3A6C2", "C65A82"], [12, "4C8EFF", "1C4CB4"], [16, "FFD84D", "C9951A"], [20, "A67CDF", "5E3796"], [24, "4FD071", "1E8A3D"],
    [28, "FF9D47", "C65F12"], [32, "FF5A3A", "C21F12"], [36, "B5B1AB", "6D6964"], [40, "FFFFFF", "CFCAC3"], [44, "EDEBE8", "8E8D8B"], [48, "F2CF66", "A9811E"]];
  function kbD(kg) { return Math.min(70, Math.max(36, 70 * Math.pow(Math.max(kg, 1) / 48, 1 / 3))); }

  var DRAW = {
    barbell: function (svg, last) {
      var gl = last != null && barSide(last) ? ghost(barLayout(barSide(last)).p) : "";
      svg.innerHTML = '<g class="dg">' + gl + '</g><g filter="url(#d-sh)"><rect x="0" y="46.5" width="44" height="7" fill="url(#shaft)"/>' +
        st(44, 40, 9, 20) + st(53, 44, 96, 12) + '<g class="pl"></g>' + st(0, 37, 12, 26, 3, ' class="mv col"') + '</g><g class="dg dgA">' + gl + "</g>";
      var pl = svg.querySelector(".pl"), col = svg.querySelector(".col"), first = true;
      return function (kg) {
        var side = barSide(kg); svg.style.visibility = side ? "" : "hidden"; if (!side) return "";
        var L = barLayout(side);
        keyed(pl, L.p, first, function () { return 24; }); first = false;
        col.setAttribute("width", L.cw.toFixed(2)); col.style.transform = "translate(" + L.cx.toFixed(2) + "px,0)";
        return side.length ? grouped(side.map(function (p) { return p[0]; })) + " per side" : "Empty bar";
      };
    },
    dumbbell: function (svg, last) {
      var gl = last != null ? ghost(dbLayout(dbSide(last)).p) : "";
      svg.innerHTML = '<g class="dg">' + gl + '</g><g filter="url(#d-sh)">' + st(8, 47, 134, 6, 3) + st(58, 44.5, 34, 11, 3) + st(53, 38, 5, 24) + st(92, 38, 5, 24) +
        '<g class="pl"></g>' + st(0, 42, 5, 16, 1.5, ' class="mv n1"') + st(0, 42, 5, 16, 1.5, ' class="mv n2"') + '</g><g class="dg dgA">' + gl + "</g>";
      var pl = svg.querySelector(".pl"), n1 = svg.querySelector(".n1"), n2 = svg.querySelector(".n2"), first = true;
      return function (kg) {
        var L = dbLayout(dbSide(kg));
        keyed(pl, L.p, first, function (p) { return p.k.charAt(0) === "r" ? 16 : -16; }); first = false;
        n1.style.transform = "translate(" + L.nut.toFixed(2) + "px,0)"; n2.style.transform = "translate(" + (145 - L.nut).toFixed(2) + "px,0)";
        return nf(kg) + " kg each";
      };
    },
    cable: function (svg, last) {
      var VIS = 9, TOP = 24, h = "", j;
      function pin(kg) { return Math.max(0, Math.floor((kg + 0.001) / 5)); }
      h += st(34, TOP - 2, 3, 102 - TOP, 1.5) + st(113, TOP - 2, 3, 102 - TOP, 1.5) +
        '<path d="M75 ' + (TOP + 2) + 'V11M75 1.5H10" stroke="#A59F96" stroke-width="1.5" stroke-linecap="round" fill="none"/>' +
        '<circle cx="75" cy="11" r="10" fill="url(#steel)"/><circle cx="75" cy="11" r="3" fill="#3A3633"/>' + st(5, -1.5, 6, 6, 3) +
        '<rect class="mv rod" x="73.5" y="' + TOP + '" width="3" height="1" fill="#5E5D5B" style="transform-box:fill-box;transform-origin:50% 0"/>' +
        '<g class="mv hd">' + st(39, TOP, 72, 7, 2) + "</g>";
      for (j = 0; j < VIS; j++) {
        var y = TOP + 9 + j * 7.5;
        h += '<g class="mv sl"><rect x="41" y="' + y + '" width="68" height="5.5" rx="1.5" fill="url(#d-dim)" stroke="rgba(255,255,255,.06)" stroke-width=".75"/>' +
          '<rect class="mv" x="41" y="' + y + '" width="68" height="5.5" rx="1.5" fill="url(#d-lit)"/></g>';
      }
      h += '<g class="mv pn"><rect x="104" y="-1.25" width="12" height="2.5" rx="1.25" fill="#FF4B2B"/><circle cx="117.5" cy="0" r="3.5" fill="#FF4B2B"/></g>';
      svg.innerHTML = '<g filter="url(#d-sh)">' + h + '</g><g class="mv lm dm"><path d="M31 -3.5L39.5 0L31 3.5Z"/><text x="28" y="3" text-anchor="end">last</text></g>';
      var sl = svg.querySelectorAll(".sl"), rod = svg.querySelector(".rod"), hd = svg.querySelector(".hd"), pn = svg.querySelector(".pn"), lm = svg.querySelector(".lm");
      var lp = last != null ? pin(last) : 0;
      return function (kg) {
        var p = pin(kg), start = p <= VIS - 3 ? 1 : p - (VIS - 4), up = p > 0 ? -3 : 0;
        function py(n) { return TOP + 9 + (n - start) * 7.5 - (n <= p ? 3 : 0); }
        for (var j = 0; j < VIS; j++) {
          var n = start + j;
          sl[j].style.transform = "translate(0," + (n <= p ? -3 : 0) + "px)"; sl[j].lastChild.style.opacity = n <= p ? 1 : 0;
        }
        hd.style.transform = "translate(0," + up + "px)";
        rod.style.transform = "translate(0," + up + "px) scale(1," + (p > 0 ? py(p) + 5.5 - TOP - up : 0.01).toFixed(2) + ")";
        pn.style.opacity = p > 0 ? 1 : 0; pn.style.transform = "translate(0," + (p > 0 ? py(p) + 2.75 : TOP + 6) + "px)";
        var showL = lp > 0 && lp >= start && lp < start + VIS;
        lm.style.opacity = showL ? 1 : 0; if (showL) lm.style.transform = "translate(0," + (py(lp) + 2.75) + "px)";
        var extra = kg - p * 5;
        return p === 0 ? (kg > 0.001 ? nf(kg) + " kg" : "No plates") : "Pin at " + nf(p * 5) + " kg" + (extra > 0.01 ? " + " + nf(extra) : "");
      };
    },
    kettlebell: function (svg, last) {
      var org = "transform-origin:75px 97px;", shape = '<path d="' + KB.body + '"/><path d="' + KB.handle + '"/>';
      function gh(w) {
        if (last == null) return "";
        var gs = kbD(last) / 70;
        return '<g style="' + org + "transform:scale(" + gs.toFixed(4) + ')"><g mask="url(#d-kbm)" stroke-width="' + (2 * w / gs).toFixed(2) + '">' + shape + "</g></g>";
      }
      svg.innerHTML = '<defs><mask id="d-kbm" maskUnits="userSpaceOnUse" x="0" y="-20" width="150" height="130"><rect x="0" y="-20" width="150" height="130" fill="#fff"/>' +
        '<path d="' + KB.body + '"/><path d="' + KB.handle + '" fill-rule="evenodd"/></mask>' +
        '<linearGradient id="d-kbh" gradientUnits="userSpaceOnUse" x1="0" y1="' + KB.top + '" x2="0" y2="' + KB.cy + '"><stop offset="0"/><stop offset="1"/></linearGradient>' +
        '<radialGradient id="d-kbb" gradientUnits="userSpaceOnUse" cx="' + KB.gx + '" cy="' + KB.gy + '" r="' + KB.gr + '"><stop offset="0"/><stop offset="1"/></radialGradient></defs>' +
        '<g class="dg">' + gh(1) + '</g><g filter="url(#d-sh)"><g class="mv bell" style="' + org + '"><path d="' + KB.handle + '" fill-rule="evenodd" fill="url(#d-kbh)"/>' +
        '<path d="' + KB.body + '" fill="url(#d-kbb)"/><path d="' + KB.hi + '" fill="none" stroke="#fff" stroke-opacity=".3" stroke-width="2" stroke-linecap="round"/></g></g>' +
        '<g class="dg dgA">' + gh(1.5) + "</g>";
      var bell = svg.querySelector(".bell"), stops = svg.querySelectorAll("stop");
      return function (kg) {
        var b = BELLS[0]; BELLS.forEach(function (x) { if (Math.abs(x[0] - kg) < Math.abs(b[0] - kg)) b = x; });
        for (var i = 0; i < 4; i++) stops[i].setAttribute("stop-color", "#" + b[1 + i % 2]);
        bell.style.transform = "scale(" + (kbD(kg) / 70).toFixed(4) + ")";
        return nf(kg) + " kg";
      };
    },
    reps: function (svg, last) {
      return function (reps) {
        var total = Math.min(100, Math.max(reps, last || 0, 1)), rows = Math.ceil(total / 10), pitch = Math.min(26, 98 / rows), th = pitch * 0.62;
        var x0 = (150 - 117.5) / 2, top = (100 - ((rows - 1) * pitch + th)) / 2, h = "", fl = "";
        for (var i = 0; i < total; i++) {
          var c = i % 10, x = x0 + c * 12 + (c >= 5 ? 6 : 0), y = top + Math.floor(i / 10) * pitch;
          if (i < reps) {
            h += '<rect x="' + x + '" y="' + y.toFixed(2) + '" width="3.5" height="' + th.toFixed(2) + '" rx="1.5" fill="' +
              (last == null ? "#F7F3EC" : i < last ? "#A59F96" : i === reps - 1 ? "#FF4B2B" : "#F7F3EC") + '"' + (last != null && i < last ? ' fill-opacity=".8"' : "") + "/>";
          } else {
            h += '<rect x="' + (x + 0.5) + '" y="' + (y + 0.5).toFixed(2) + '" width="2.5" height="' + (th - 1).toFixed(2) + '" rx="1" fill="none" stroke="#A59F96" stroke-opacity=".55"/>';
          }
          if (last && i < last) fl += '<rect x="' + (x - 0.5) + '" y="' + (y - 0.5).toFixed(2) + '" width="4.5" height="' + (th + 1).toFixed(2) + '" rx="2"/>';
        }
        svg.innerHTML = h + '<g class="dg dgA">' + fl + "</g>";
        return reps + (reps === 1 ? " rep" : " reps") + (last != null ? " · last " + last : "");
      };
    }
  };

  // ---- a draggable tape under a fixed centre mark: inertia, snapping, tap to jump, arrow keys
  function Tape(el, tape, pitch, count, onIdx) {
    var x = 0, idx = -1, tgt = null, raf = 0, lt = 0, drag = null, quiet = false;
    function half() { return el.clientWidth / 2; }
    function lim(i) { return Math.max(0, Math.min(count - 1, i)); }
    function apply() {
      tape.style.transform = "translate3d(" + (half() - x).toFixed(2) + "px,0,0)";
      var i = lim(Math.round(x / pitch));
      if (i !== idx) { idx = i; onIdx(i, !quiet); }
    }
    function tick(t) {
      raf = 0; if (tgt === null) return;
      var dt = Math.max(0, Math.min(48, t - lt)); lt = t;
      x += (tgt - x) * (1 - Math.exp(-dt / 95));
      if (Math.abs(tgt - x) < 0.25) { x = tgt; tgt = null; }
      apply();
      if (tgt !== null) raf = requestAnimationFrame(tick);
    }
    function go(i, anim) {
      i = lim(i);
      if (!anim) { tgt = null; quiet = true; x = i * pitch; apply(); quiet = false; return; }
      tgt = i * pitch; lt = performance.now(); if (!raf) raf = requestAnimationFrame(tick);
    }
    el.addEventListener("pointerdown", function (e) {
      if (e.button) return;
      drag = { id: e.pointerId, x0: e.clientX, s: x, moved: false, pts: [[e.timeStamp, e.clientX]] };
      tgt = null;
      try { el.setPointerCapture(e.pointerId); } catch (err) {}
    });
    el.addEventListener("pointermove", function (e) {
      if (!drag || e.pointerId !== drag.id) return;
      var dx = e.clientX - drag.x0, max = (count - 1) * pitch, nx = drag.s - dx;
      if (Math.abs(dx) > 4) drag.moved = true;
      if (!drag.moved) return;
      x = nx < 0 ? nx * 0.35 : nx > max ? max + (nx - max) * 0.35 : nx;
      drag.pts.push([e.timeStamp, e.clientX]); if (drag.pts.length > 6) drag.pts.shift();
      apply();
    });
    function end(e) {
      if (!drag || e.pointerId !== drag.id) return;
      var d = drag; drag = null;
      if (!d.moved) {
        if (e.type === "pointerup") go(Math.round((x + e.clientX - el.getBoundingClientRect().left - half()) / pitch), true);
        else go(Math.round(x / pitch), true);
        return;
      }
      var a = d.pts[0], b = d.pts[d.pts.length - 1], v = 0;
      for (var i = 0; i < d.pts.length; i++) if (b[0] - d.pts[i][0] <= 90) { a = d.pts[i]; break; }
      if (b[0] > a[0] && e.timeStamp - b[0] < 80) v = (b[1] - a[1]) / (b[0] - a[0]);
      go(Math.round((x - v * 230) / pitch), true);
    }
    el.addEventListener("pointerup", end);
    el.addEventListener("pointercancel", end);
    el.addEventListener("keydown", function (e) {
      var d = e.key === "ArrowRight" || e.key === "ArrowUp" ? 1 : e.key === "ArrowLeft" || e.key === "ArrowDown" ? -1 : 0;
      if (d) { e.preventDefault(); go((tgt !== null ? Math.round(tgt / pitch) : idx) + d, true); }
    });
    addEventListener("resize", function () { if (!drag) tape.style.transform = "translate3d(" + (half() - x).toFixed(2) + "px,0,0)"; });
    return { go: go };
  }

  // ---- screen
  var elTabs = $(".d-tabs"), elChips = $(".d-chips"), elInt = $(".d-int"), elFrac = $(".d-frac"), elUnit = $(".d-unit"), elNum = $(".d-num");
  var elLast = $(".d-last"), elArt = $(".d-art"), elCap = $(".d-cap"), elRuler = $(".d-ruler"), elTape = $(".d-tape");
  var elRt = $(".d-rtape"), elCta = $(".d-cta"), elBest = $(".d-best"), elNext = $(".d-next"), elTicks = $(".d-ticks"), elClock = $(".d-clock");
  var draw = null, shown = null, ready = false, h = "", n;

  for (n = 1; n <= 40; n++) h += "<span>" + n + "</span>";
  elRt.innerHTML = h;
  var repEls = elRt.children, FADE = [0.8, 0.55, 0.32, 0.14];
  for (h = "", n = 0; n < 44; n++) h += "<i></i>";
  elTicks.innerHTML = h;

  function buildTape(last) {
    var W = 200 * 13, t = '<svg width="' + (W + 80) + '" height="80" viewBox="-40 0 ' + (W + 80) + ' 80" style="margin-left:-40px">';
    for (var i = 0; i <= 200; i++) {
      var x = i * 13, major = i % 2 === 0;
      t += major ? '<rect x="' + (x - 1) + '" y="17" width="2" height="26" rx="1" fill="rgba(247,243,236,.72)"/>'
                 : '<rect x="' + (x - 0.75) + '" y="29" width="1.5" height="14" rx=".75" fill="rgba(247,243,236,.3)"/>';
      if (i % 4 === 0) t += '<text x="' + x + '" y="64">' + nf(i * STEP) + "</text>";
    }
    if (last != null) t += '<circle cx="' + Math.round(last / STEP) * 13 + '" cy="10" r="3.75" fill="none" stroke="#A59F96" stroke-width="1.5"/>';
    elTape.innerHTML = t + "</svg>";
  }
  var ruler = Tape(elRuler, elTape, 13, 201, function (i, user) {
    if (!ready || ex().kind === "reps") return;
    var s = cur(), old = s.w; s.w = i * STEP;
    if (user && old !== s.w) buzz(4);
    value(old);
  });
  var dial = Tape($(".d-reps"), elRt, 36, 40, function (i, user) {
    for (var k = 0; k < repEls.length; k++) {
      var d = Math.abs(k - i);
      repEls[k].className = d ? "" : "s"; repEls[k].style.opacity = d ? FADE[Math.min(d - 1, 3)] : 1;
    }
    if (!ready) return;
    var s = cur(), old = s.r; s.r = i + 1;
    if (user && old !== s.r) buzz(4);
    value(ex().kind === "reps" ? old : undefined);
  });

  function value(old) {   // number, last-time line, drawing; `old` is given when the hero value just changed
    var e = ex(), i = curIdx(e), s = cur(); if (!s) return;
    var l = lastOf(e, i), isR = e.kind === "reps", v = isR ? s.r : s.w, lv = l ? (isR ? l[1] : l[0]) : null;
    var whole = Math.floor(v + 1e-6), fr = Math.round((v - whole) * 100) / 100;
    elInt.textContent = whole; elFrac.textContent = fr ? String(fr).slice(1) : "";
    elCap.textContent = draw(v);
    elRuler.setAttribute("aria-valuenow", v); elRuler.setAttribute("aria-valuetext", nf(v) + " kg");
    if (l && !isR && v - lv > 0.001) elLast.innerHTML = "<em>↑</em><b>" + nf(v - lv) + " kg</b>more than last time";
    else elLast.textContent = l ? "Last time " + lastText(e, l) : "";
    if (old !== undefined && lv != null && old <= lv + 0.001 && v > lv + 0.001) {
      elArt.classList.remove("fl"); void elArt.getBoundingClientRect(); elArt.classList.add("fl"); buzz(14);
    }
    root.dataset.value = nf(v); root.dataset.reps = s.r;
    if (!rest) elCta.textContent = "Log set " + (i + 1);
  }
  function tabs() {
    var next = upNext();
    elTabs.innerHTML = EX.map(function (e, i) {
      var done = doneCount(e), total = e.sets.length, pips = "";
      for (var k = 0; k < total && total <= 8; k++) pips += "<i" + (k < done ? ' class="on"' : "") + "></i>";
      var sub = total > 0 && done === total ? CHECK + "<span>Done</span>" : pips + "<span>" + done + "/" + total + "</span>" + (e === next ? "<em>Next</em>" : "");
      return '<button type="button" role="tab" class="d-tab' + (i === sel ? " sel" : " d-rs") + '" aria-selected="' + (i === sel) + '" data-i="' + i + '"' +
        (e === next ? ' data-next="1"' : "") + "><b>" + e.name + "</b><s>" + sub + "</s></button>";
    }).join("");
  }
  function chips(newIdx) {
    var e = ex(), c = rest ? -1 : curIdx(e);
    elChips.innerHTML = e.sets.map(function (s, i) {
      if (s.done) return '<span class="d-chip done d-rs' + (i === newIdx ? " new" : "") + '">' + (s.pr ? "<em>PR</em>" : CHECK) + setText(e, s) + "</span>";
      return '<span class="d-chip ' + (i === c ? "cur" : "todo d-wl") + '">Set ' + (i + 1) + "</span>";
    }).join("") + '<button type="button" class="d-chip plus d-rs" aria-label="Add a set">+</button>';
    var a = elChips.querySelector(".cur") || elChips.querySelector(".new");
    if (a) elChips.scrollLeft = Math.max(0, a.offsetLeft - elChips.clientWidth / 2);
  }
  function show() {   // everything for the selected exercise and its current set
    var e = ex(), s = cur(), i = curIdx(e), l = lastOf(e, i), isR = e.kind === "reps", key = sel + ":" + i;
    root.dataset.ex = e.name; root.dataset.kind = e.kind; root.dataset.mode = rest ? "rest" : s ? "live" : "done";
    var keep = elTabs.scrollLeft; tabs(); elTabs.scrollLeft = keep; chips();
    $(".d-live").hidden = !!rest || !s; $(".d-rest").hidden = !rest; elNext.hidden = !rest; elBest.hidden = !(rest && rest.best);
    $(".d-done").hidden = !!rest || !!s;
    if (!s) {   // all sets logged: the app offers the next exercise, or one more set
      var nx = upNext();
      $(".d-done p").textContent = nx ? "Up next: " + nx.name : "Add a set, or finish when you are ready.";
      if (!rest) elCta.textContent = nx ? "Next: " + nx.name : "Add a set";
      ready = false; return;
    }
    elRuler.hidden = isR; elNum.className = "d-num" + (isR ? " r" : ""); elUnit.textContent = isR ? "reps" : "kg";
    if (key !== shown) {
      shown = key; elArt.classList.remove("fl"); elArt.style.visibility = "";
      draw = DRAW[e.kind](elArt, l ? (isR ? l[1] : l[0]) : null);
      if (!isR) buildTape(l ? l[0] : null);
    }
    ready = false;
    if (!isR) ruler.go(Math.round(s.w / STEP), false);
    dial.go(s.r - 1, false);
    ready = true;
    value();
  }
  function select(i) {
    stopRest(); sel = i; show();
    var t = elTabs.children[sel];
    elTabs.scrollTo({ left: Math.max(0, t.offsetLeft - (elTabs.clientWidth - t.offsetWidth) / 2), behavior: "smooth" });
  }
  elTabs.addEventListener("click", function (ev) {
    var b = ev.target.closest(".d-tab"); if (b) select(+b.dataset.i);
  });
  elChips.addEventListener("click", function (ev) {
    if (!ev.target.closest(".plus")) return;
    ex().sets.push({}); show(); if (curIdx(ex()) < ex().sets.length - 1) elChips.scrollLeft = 1e4;
  });

  // ---- logging and rest
  function stopRest() { if (rest) { clearInterval(rest.iv); rest = null; } }
  function restPaint() {
    var rem = rest.paused != null ? rest.paused : (rest.end - Date.now()) / 1000;
    if (rem <= 0) { buzz([30, 60, 30]); stopRest(); show(); return; }
    elClock.textContent = clock(rem); root.dataset.rest = clock(rem);
    var lit = Math.ceil(44 * rem / rest.total), t = elTicks.children;
    for (var i = 0; i < 44; i++) t[i].className = i < lit ? "on" : "";
  }
  elCta.addEventListener("click", function () {
    if (rest) { stopRest(); show(); return; }
    var e = ex(), i = curIdx(e), s = cur(), l = lastOf(e, i);
    if (!s) { var to = upNext(); if (to) select(EX.indexOf(to)); else { e.sets.push({}); show(); } return; }
    s.done = 1;
    s.pr = l && (e.kind === "reps" ? s.r > l[1] : s.w > l[0] + 0.001 || (Math.abs(s.w - l[0]) < 0.001 && s.r > l[1])) ? 1 : 0;
    buzz(18);
    var nx = cur(), ni = curIdx(e);
    rest = { total: 90, end: Date.now() + 90000, paused: null, best: s.pr, iv: setInterval(restPaint, 100) };
    show(); chips(i);
    elBest.innerHTML = s.pr ? "<em>↑</em><b>New best</b>" + setText(e, s) + " beats " + lastText(e, l) : "";
    var ne = upNext();
    elNext.innerHTML = nx ? "Up next<b>Set " + (ni + 1) + " · " + setText(e, nx) + "</b>" : ne ? "Up next<b>" + ne.name + "</b>" : "Last set of the workout logged";
    elCta.textContent = "Skip rest"; $(".d-of").textContent = "of " + clock(rest.total);
    $('[data-a="pause"]').textContent = "Pause";
    restPaint();
  });
  $(".d-rbtns").addEventListener("click", function (ev) {
    var b = ev.target.closest("button"); if (!b || !rest) return;
    var a = b.dataset.a, rem = rest.paused != null ? rest.paused : (rest.end - Date.now()) / 1000;
    if (a === "pause") {
      if (rest.paused != null) { rest.end = Date.now() + rest.paused * 1000; rest.paused = null; } else rest.paused = rem;
      b.textContent = rest.paused != null ? "Resume" : "Pause";
    } else {
      rem += a === "plus" ? 15 : -15; if (a === "plus") rest.total = Math.max(rest.total, rem);
      if (rest.paused != null) rest.paused = rem; else rest.end = Date.now() + rem * 1000;
      $(".d-of").textContent = "of " + clock(rest.total);
    }
    restPaint();
  });
  show();
})();
</script>
</body>
</html>
"""


FONTS = {"Funnel Display": "FunnelDisplay-Variable.ttf", "Funnel Sans": "FunnelSans-Variable.ttf"}
# Latin text, digits and the few symbols the page uses; Chinese falls back to system fonts.
FONT_TEXT = "".join(chr(c) for c in range(0x20, 0x7F)) + "×·−–—‘’“”…"


def build_fonts(dst: Path):
    """Subset the app's own Funnel fonts (SIL OFL) to small woff2 files in site/fonts, so the page
    makes no outside request. Returns the @font-face CSS, or "" (system fonts) if that is not possible."""
    try:
        from fontTools import subset
        from fontTools.ttLib import TTFont
        import brotli  # noqa: F401  (woff2 needs it)
    except ImportError:
        print("fonts: fontTools + brotli not installed, the page will use system fonts")
        return ""
    css = ""
    with tempfile.TemporaryDirectory() as tmp:
        for family, name in FONTS.items():
            src = ROOT.parent / "again" / "Tally" / "Fonts" / name
            if not src.exists():
                src = Path(tmp) / name
                try:
                    raw = subprocess.run(["gh", "api", f"repos/{REPO}/contents/Tally/Fonts/{name}",
                                          "-H", "Accept: application/vnd.github.raw"], check=True, capture_output=True).stdout
                except (subprocess.CalledProcessError, OSError):
                    print(f"fonts: {name} not found, the page will use system fonts")
                    return ""
                src.write_bytes(raw)
            font = TTFont(src)
            opts = subset.Options()
            opts.flavor = "woff2"
            opts.layout_features = ["kern", "liga", "tnum", "calt"]
            sub = subset.Subsetter(opts)
            sub.populate(text=FONT_TEXT)
            sub.subset(font)
            out = dst / (name.split("-")[0] + ".woff2")
            dst.mkdir(parents=True, exist_ok=True)
            font.flavor = "woff2"
            font.save(out)
            css += (f'@font-face {{ font-family:"{family}"; src:url(fonts/{out.name}) format("woff2"); '
                    f'font-weight:300 800; font-display:swap; }}' + chr(10))
    return css


def build(src_dir: Path, meta):
    pngs = {}
    for p in sorted(src_dir.rglob("*.png")):
        if re.fullmatch(r"[a-z0-9-]+", p.stem):
            pngs.setdefault(p.stem, p)
    if not pngs:
        sys.exit(f"No usable PNGs in {src_dir}")
    if SITE.exists():
        shutil.rmtree(SITE)
    (SITE / "img").mkdir(parents=True)
    page, used = render(sorted(pngs), dict(meta, fontface=build_fonts(SITE / "fonts")))
    for stem in sorted(used):
        convert(pngs[stem], SITE / "img" / f"{stem}.webp")
    (SITE / "index.html").write_text(page, encoding="utf-8")
    files = [x for x in SITE.rglob("*") if x.is_file()]
    print(f"site: {len(files)} files, {sum(x.stat().st_size for x in files) / 1024:.0f} KB -> {SITE}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--if-changed", action="store_true")
    ap.add_argument("--local", help="build from a folder of PNGs (testing; state.json untouched)")
    a = ap.parse_args()
    if a.local:
        build(Path(a.local), {"run_id": 0, "sha": "local", "date": "local"})
        return
    meta = find_run()
    print(f"run {meta['run_id']}  sha {meta['sha']}  date {meta['date']}")
    if a.if_changed and STATE.exists():
        try:
            if json.loads(STATE.read_text(encoding="utf-8")).get("run_id") == meta["run_id"]:
                print("unchanged")
                sys.exit(3)
        except ValueError:
            pass
    with tempfile.TemporaryDirectory() as tmp:
        dl = Path(tmp) / "dl"
        dl.mkdir()
        gh("run", "download", str(meta["run_id"]), "-R", REPO, "-n", ARTIFACT, "-D", str(dl))
        build(dl, meta)
    STATE.write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(meta))


if __name__ == "__main__":
    main()
