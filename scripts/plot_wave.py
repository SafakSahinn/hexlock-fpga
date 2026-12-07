"""Plot the T0 scenario from an xsim VCD file (paper Fig. 5 equivalent).

Usage: python scripts/plot_wave.py sim/wave_paper.vcd docs/wave_paper.png "title"
"""
import sys
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

SIGNALS = [  # (scope suffix, name, label)
    ("tb_hexlock", "clk", "CLK"),
    ("tb_hexlock", "en", "E"),
    ("tb_hexlock", "wr", "WRITE"),
    ("tb_hexlock", "key_in", "KEY_IN"),
    ("u_ctrl", "sel", "S1:S0"),
    ("u_bank", "load", "L3..L0"),
    ("u_verf", "match_nib", "BIT MATCH"),
    ("tb_hexlock", "verf_pwr", "VERF PWR"),
    ("tb_hexlock", "fail_cnt", "FAIL CNT"),
    ("tb_hexlock", "alert", "ALERT"),
    ("tb_hexlock", "unlock", "OUTPUT"),
    ("tb_hexlock", "admin_clr", "ADMIN CLR"),
]


def parse_vcd(path):
    ids, width, scope = {}, {}, []
    changes = {}
    t = 0
    unit = 1
    with open(path, encoding="utf8", errors="replace") as f:
        in_defs = True
        for line in f:
            tok = line.split()
            if not tok:
                continue
            if in_defs:
                if tok[0] == "$scope":
                    scope.append(tok[2].split("(")[0])
                elif tok[0] == "$upscope":
                    scope.pop()
                elif tok[0] == "$var":
                    w, code, name = int(tok[2]), tok[3], tok[4]
                    ids.setdefault(code, []).append((scope[-1], name))
                    width[code] = w
                elif tok[0] == "$enddefinitions":
                    in_defs = False
                elif any(x in ("1ps", "ps") for x in tok):
                    unit = 1000   # dump in ps, plot in ns
                continue
            s = tok[0]
            if s[0] == "#":
                t = int(s[1:]) // unit
            elif s[0] in "bB":
                code = tok[1]
                v = s[1:]
                changes.setdefault(code, []).append((t, int(v, 2) if set(v) <= {"0", "1"} else None))
            elif s[0] in "01xXzZ":
                code = s[1:]
                changes.setdefault(code, []).append((t, int(s[0]) if s[0] in "01" else None))
            elif s.startswith("$dumpoff"):
                break
    return ids, width, changes


def main(vcd, png, title):
    ids, width, changes = parse_vcd(vcd)
    lookup = {}
    for code, names in ids.items():
        for sc, nm in names:
            lookup.setdefault((sc, nm), code)
    tracks = []
    for sc, nm, label in SIGNALS:
        code = lookup.get((sc, nm))
        if code and code in changes:
            tracks.append((label, width[code], changes[code]))
    t_end = max(ch[-1][0] for _, _, ch in tracks) + 100
    fig, ax = plt.subplots(figsize=(15, 0.55 * len(tracks) + 1))
    for row, (label, w, ch) in enumerate(tracks):
        y0 = (len(tracks) - 1 - row) * 1.5
        pts = ch + [(t_end, ch[-1][1])]
        if w == 1:
            xs, ys = [], []
            for (ta, va), (tb, _) in zip(pts, pts[1:]):
                v = 0 if va is None else va
                xs += [ta, tb]
                ys += [y0 + v, y0 + v]
            color = "#1F3F73" if label != "CLK" else "#888888"
            if label in ("ALERT",):
                color = "#C0392B"
            if label in ("OUTPUT",):
                color = "#1E8449"
            ax.plot(xs, ys, color=color, lw=1.4)
        else:
            for (ta, va), (tb, _) in zip(pts, pts[1:]):
                if tb <= ta:
                    continue
                ax.fill_between([ta + 4, tb - 4], y0 + 0.05, y0 + 0.95, color="#E8EEF7", lw=0)
                ax.plot([ta + 4, tb - 4], [y0 + 0.05] * 2, color="#1F3F73", lw=0.8)
                ax.plot([ta + 4, tb - 4], [y0 + 0.95] * 2, color="#1F3F73", lw=0.8)
                if tb - ta >= 20:
                    txt = "x" if va is None else (format(va, "04b") if label == "L3..L0" else format(va, "X"))
                    ax.text((ta + tb) / 2, y0 + 0.5, txt, ha="center", va="center", fontsize=7)
        ax.text(-30, y0 + 0.5, label, ha="right", va="center", fontsize=9, family="Arial")
    ax.set_xlim(-10, t_end)
    ax.set_ylim(-0.5, len(tracks) * 1.5)
    ax.set_yticks([])
    ax.set_xlabel("time (ns), clock 20 MHz")
    ax.set_title(title, fontsize=11, family="Arial")
    for sp in ("top", "right", "left"):
        ax.spines[sp].set_visible(False)
    fig.tight_layout()
    fig.savefig(png, dpi=160)
    print("wrote", png)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else "")
