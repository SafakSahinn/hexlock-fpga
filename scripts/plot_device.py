"""Draws the placed design on the xc7z020 fabric from the CSV written by syn/images.tcl.

Usage: python scripts/plot_device.py [en]   (from the repository root)
Writes docs/device_placement.png (Turkish titles) or, with "en", docs/device_placement_en.png
(English titles): full chip (left) and a close-up of the used region (right) for both
configurations.
"""
import csv
import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from matplotlib.patches import Rectangle


EN = len(sys.argv) > 1 and sys.argv[1] == "en"
T_FULL = "{}: full device (xc7z020, 13 300 slices)" if EN else "{}: tüm çip (xc7z020, 13 300 slice)"
T_ZOOM = "{}: close-up, {} slices used (red)" if EN else "{}: yakın plan, kullanılan {} slice (kırmızı)"
OUT = "docs/device_placement_en.png" if EN else "docs/device_placement.png"


def load(name):
    with open(f"syn/reports/placement_{name}.csv", newline="") as f:
        return [(int(r["x"]), int(r["y"]), r["type"], int(r["used"])) for r in csv.DictReader(f)]


fig, axes = plt.subplots(2, 2, figsize=(14, 9.6), gridspec_kw={"width_ratios": [1, 1.25]})
for row, (name, label) in enumerate([("paper", "PAPER"), ("hardened", "HARDENED")]):
    s = load(name)
    used = [p for p in s if p[3]]
    free = [p for p in s if not p[3]]
    ux = [p[0] for p in used]
    uy = [p[1] for p in used]
    x0, x1, y0, y1 = min(ux) - 8, max(ux) + 8, min(uy) - 8, max(uy) + 8

    ax = axes[row][0]
    ax.scatter([p[0] for p in free], [p[1] for p in free], s=2.2, c="#b4bcc8", marker="s", linewidths=0)
    ax.scatter(ux, uy, s=14, c="#c0392b", marker="s", linewidths=0)
    ax.add_patch(Rectangle((x0, y0), x1 - x0, y1 - y0, fill=False, ec="#1f3a68", lw=1.5))
    ax.set_title(T_FULL.format(label), fontsize=13, loc="left")

    ax = axes[row][1]
    inside = [p for p in free if x0 <= p[0] <= x1 and y0 <= p[1] <= y1]
    ax.scatter([p[0] for p in inside], [p[1] for p in inside], s=70, c="#e3e6eb", marker="s", linewidths=0)
    ax.scatter(ux, uy, s=70, c="#c0392b", marker="s", linewidths=0)
    ax.set_xlim(x0, x1)
    ax.set_ylim(y0, y1)
    ax.set_title(T_ZOOM.format(label, len(used)), fontsize=13, loc="left")

for ax in axes.flat:
    ax.set_aspect("equal")
    ax.set_xticks([])
    ax.set_yticks([])
    for sp in ax.spines.values():
        sp.set_color("#9aa3af")
fig.tight_layout()
fig.savefig(OUT, dpi=110)
print("used slices:", {n: sum(p[3] for p in load(n)) for n in ("paper", "hardened")})
