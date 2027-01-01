"""Create a dimensioned cutting diagram and compare the actual sewn fits."""
import argparse
import json
from pathlib import Path
from xml.etree.ElementTree import Element, SubElement, tostring

import matplotlib.pyplot as plt
from matplotlib.collections import LineCollection
from matplotlib.font_manager import FontProperties
import numpy as np
from PIL import Image, ImageDraw, ImageFont


FONT = "/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc"
SEAM_COLOR = "#307396"
FOLD_COLOR = "#554b75"
OPEN_COLOR = "#ad4857"


def segments(data):
    points = np.asarray(data["mm"])
    names = data["names"]
    marks = {}
    for item in data["marks"]:
        name = item["name"]
        if name in ("SodeyamaL", "SodeguchiL", "FuriL"):
            marks.setdefault(name, []).append(points[item["ids"]])
    for item in data["seams"]:
        name = item["name"]
        if name in ("SodetsukeL", "CuffBelowL", "SodeshitaL"):
            marks[name] = [points[item[k]] for k in ("a", "b") if names[item[k][0]] == "SodeL"]
    return points, marks


def pattern_diagram(out):
    reference = json.loads((out/"reference"/"pattern.json").read_text())
    fitted = json.loads((out/"cut"/"pattern.json").read_text())
    old, old_lines = segments(reference)
    new, lines = segments(fitted)
    fig, (full, detail) = plt.subplots(1, 2, figsize=(10.4, 7.1), width_ratios=[1, 1.5])
    font = FontProperties(fname=FONT)
    figure_legend = [
        ("袖山（折り線）", FOLD_COLOR, "--"),
        ("袖付け・袖口下・袖底の縫い線", SEAM_COLOR, "-"),
        ("袖口と振り（開ける）", OPEN_COLOR, "-"),
    ]
    faces = [q for q in fitted["faces"] if fitted["names"][q[0]] == "SodeL"]
    rows = np.asarray(fitted["grid"], dtype=object)
    for ax in (full, detail):
        ax.set_aspect("equal")
        ax.set_facecolor("#faf6f0")
        ax.grid(alpha=.2)
        ax.add_collection(LineCollection([new[q+q[:1]] for q in faces], colors="#cfc3be", linewidths=.7))
        for name, paths in lines.items():
            index = 0 if name == "SodeyamaL" else (2 if name in ("FuriL", "SodeguchiL") else 1)
            for path in paths:
                ax.plot(*path.T, figure_legend[index][2], color=figure_legend[index][1], lw=1.7)
        ax.set_xlabel("Across bolt (mm)")
        ax.set_ylabel("Along grain (mm)")
    for edge in old_lines["SodeshitaL"]:
        full.plot(*edge.T, ":", color="#b77b40")
    for row in (4, -4):
        mask = (rows[:, 0] == "SodeL") & (rows[:, 2].astype(int) == row)
        detail.fill_between(new[mask, 0], new[mask, 1], old[mask, 1], color="#e9b27e", alpha=.8)
    full.set(xlim=(-16, 400), ylim=(-18, 1195))
    full.set_title("一枚の平面型紙　縫い線の寸法（左袖）", fontproperties=font)
    detail.set(xlim=(-15, 400), ylim=(370, 807))
    detail.set_title("袖山の前後から最大36 mmずつ詰める", fontproperties=font)
    detail.text(190, 731, "前後の布を袖山で折る", fontproperties=font, ha="center")
    detail.text(190, 631, "袖山 380 mm", fontproperties=font, ha="center")
    detail.text(190, 388, "袖付けと袖口の寸法を維持", fontproperties=font, ha="center")
    for label, color, style in figure_legend:
        full.plot([], [], style, color=color, label=label)
    full.legend(prop=font, loc="upper center", bbox_to_anchor=(.50, -.12))
    fig.tight_layout()
    fig.savefig(out/"Traveler-Tanmono-Outer-pattern.png", dpi=155)
    plt.close(fig)

    # A physical-size vector sewing-line template. Print at actual size.
    svg = Element("svg", xmlns="http://www.w3.org/2000/svg", width="400mm", height="1196mm",
                  viewBox="-10 -10 400 1196")
    SubElement(svg, "title").text = "Traveler one-piece left sleeve — sewing lines in mm"
    SubElement(svg, "desc").text = "Draw seam allowances outwards before cutting. Mirror for the other sleeve."
    for label, paths in lines.items():
        for path in paths:
            points = " ".join(f"{x:.4f},{1176-y:.4f}" for x, y in path)
            color = FOLD_COLOR if label == "SodeyamaL" else (
                OPEN_COLOR if label in ("FuriL", "SodeguchiL") else SEAM_COLOR)
            polyline = SubElement(svg, "polyline", points=points, fill="none", stroke=color)
            polyline.set("stroke-width", ".75")
            if label == "SodeyamaL":
                polyline.set("stroke-dasharray", "3 2")
    SubElement(svg, "path", d="M 320 610 h 50", fill="none", stroke="black")
    SubElement(svg, "text", x="321", y="623", **{"font-size":"6"}).text = "50 mm"
    (out/"Traveler-Tanmono-Outer-sewing.svg").write_bytes(tostring(svg, encoding="utf-8"))


def sewn_board(out):
    data = json.loads((out/"profiles.json").read_text())
    images = {name: Image.open(out/f"{name}.jpg").convert("RGB") for name in (
        "reference-1-front", "cut-1-front", "reference-1-side", "cut-1-side",
        "reference-169-front", "cut-169-front", "reference-1-back", "cut-1-back",
    )}
    for frame, target in ((1, 1210), (169, 800)):
        photo = images[f"cut-{frame}-front"]
        draw = ImageDraw.Draw(photo)
        scale = photo.width / 1340
        for side, sign in (("L", 1), ("R", -1)):
            trace = data[str(frame)][side]
            for key, color in (("body", "#25e2ca"), ("reference", "#ff9a4b"), ("cut", "#d679ff")):
                previous = None
                for x, z in zip(trace[key], trace["z_mm"]):
                    point = None if x is None else (photo.width/2+x*scale*sign, photo.height/2+(target-z)*scale)
                    if point is not None and previous is not None:
                        draw.line((previous, point), fill=color, width=3)
                    previous = point

    board = Image.new("RGB", (1310, 915), "#142330")
    draw = ImageDraw.Draw(board)
    def text(x, y, label, size):
        draw.text((x, y), label, fill="#f0f3f6", font=ImageFont.truetype(FONT, size))

    text(22, 15, "反物から裁断・縫合した袖の試着比較", 32)
    text(22, 66, "青緑：人体　橙：調整前の布　紫：試作の布", 21)
    for i, (frame, view, label) in enumerate((
        (1, "front", "立位・正面"), (1, "side", "立位・側面"),
        (169, "front", "着座・肘曲げ"), (1, "back", "立位・背面"),
    )):
        x = 20+(i % 2)*649
        y = 112+(i // 2)*404
        text(x, y, label, 24)
        for j, (name, caption) in enumerate((("reference", "調整前の型紙"), ("cut", "試作の型紙"))):
            photo = images[f"{name}-{frame}-{view}"]
            photo.thumbnail((316, 555), Image.Resampling.LANCZOS)
            board.paste(photo, (x+j*320, y+43))
            text(x+j*320, y+351, caption, 19)
    board.save(out/"Traveler-Tanmono-Outer-fitting.jpg", quality=94, subsampling=0)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("workspace", type=Path)
    parser.add_argument("--pattern-only", action="store_true")
    args = parser.parse_args()
    pattern_diagram(args.workspace)
    if not args.pattern_only:
        sewn_board(args.workspace)
