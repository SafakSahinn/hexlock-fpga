"""Draws the HexLock block diagram as SVG (English and Turkish).

Usage: python scripts/draw_architecture.py   (from the repository root)
Writes docs/architecture.svg and docs/architecture_tr.svg.
"""

TEXT = {
    "en": {
        "top": "hexlock_top.v · top level (paper Fig. 2)",
        "gate_t": "Lockout and write gating",
        "gate_1": "go = E and not locked out",
        "gate_2": "splits write / verify window",
        "gate_3": "WRITE_PROTECT: key change",
        "gate_4": "only after a successful unlock",
        "ctrl_t": "Control unit",
        "ctrl_1": "2-bit counter S1:S0",
        "ctrl_2": "selects nibble K0 → K3",
        "ctrl_f": "hexlock_ctrl.v · Sec. III-B.2",
        "bank_t": "Register bank",
        "bank_1": "one-hot load L0–L3, 4:1 MUX",
        "bank_2": "shadow register, atomic write",
        "bank_f": "hexlock_regbank.v · Sec. III-B.1",
        "verf_t": "Verification block",
        "verf_1": "bitwise XNOR → match S_i",
        "verf_2": "e0 = 1,  e(i+1) = e(i) · S(i)",
        "verf_3": "unlock when e4 = 1  (Eq. 3)",
        "verf_4": "constant-time compare",
        "verf_f": "hexlock_verify.v · Sec. III-B.3",
        "gated": "gated domain (verf_pwr)",
        "fail_t": "False-attempt counter",
        "fail_1": "2-bit counter",
        "fail_2": "ALERT on 3rd consecutive fail",
        "fail_f": "hexlock_failcnt.v · Sec. III-B.4",
        "w_go": "go",
        "w_we": "write window",
        "w_vact": "verify window",
        "w_sel": "S1:S0",
        "w_fl": "first / last",
        "w_k": "K_i",
        "w_pf": "pass / fail",
        "w_lock": "locked out (ALERT)",
        "o_out": "OUTPUT (unlock)",
        "i_admin": "admin_clr",
        "leg_h": "HARDENED=1 only",
        "leg_g": "power-gated region in the paper (clock enable on FPGA)",
        "note": "clk and rst_n go to every block (not drawn)",
    },
    "tr": {
        "top": "hexlock_top.v · üst modül (makalede Şekil 2)",
        "gate_t": "Kilit ve yazma denetimi",
        "gate_1": "go = E ve kilitli değil",
        "gate_2": "yazma / doğrulama penceresi",
        "gate_3": "WRITE_PROTECT: anahtar yalnız",
        "gate_4": "başarılı açılıştan sonra değişir",
        "ctrl_t": "Kontrol birimi",
        "ctrl_1": "2 bitlik sayaç S1:S0",
        "ctrl_2": "K0 → K3 hanesini seçer",
        "ctrl_f": "hexlock_ctrl.v · Bölüm III-B.2",
        "bank_t": "Yazmaç bankası",
        "bank_1": "tek-sıcak yükleme L0–L3, 4:1 MUX",
        "bank_2": "gölge yazmaç, atomik yazma",
        "bank_f": "hexlock_regbank.v · Bölüm III-B.1",
        "verf_t": "Doğrulama bloğu",
        "verf_1": "bit bit XNOR → eşleşme S_i",
        "verf_2": "e0 = 1,  e(i+1) = e(i) · S(i)",
        "verf_3": "e4 = 1 ise açılır  (Denklem 3)",
        "verf_4": "sabit süreli karşılaştırma",
        "verf_f": "hexlock_verify.v · Bölüm III-B.3",
        "gated": "kapılı alan (verf_pwr)",
        "fail_t": "Hatalı deneme sayacı",
        "fail_1": "2 bitlik sayaç",
        "fail_2": "art arda 3. hatada ALERT",
        "fail_f": "hexlock_failcnt.v · Bölüm III-B.4",
        "w_go": "go",
        "w_we": "yazma penceresi",
        "w_vact": "doğrulama penceresi",
        "w_sel": "S1:S0",
        "w_fl": "first / last",
        "w_k": "K_i",
        "w_pf": "pass / fail",
        "w_lock": "kilitli (ALERT)",
        "o_out": "OUTPUT (açılış)",
        "i_admin": "admin_clr",
        "leg_h": "yalnız HARDENED=1",
        "leg_g": "makalede güç kapılı alan (FPGA'da saat etkinleştirme)",
        "note": "clk ve rst_n tüm bloklara gider (çizilmedi)",
    },
}

NAVY = "#1f3a68"
FILL = "#eef2f8"
WIRE = "#34495e"
GREEN = "#2e8b57"
ORANGE = "#d35400"


def box(x, y, w, h, title, lines, foot, hardened=None):
    s = [f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="8" fill="{FILL}" stroke="{NAVY}" stroke-width="2"/>',
         f'<text x="{x + w / 2}" y="{y + 24}" class="t">{title}</text>']
    ty = y + 48
    for ln in lines:
        s.append(f'<text x="{x + w / 2}" y="{ty}" class="b">{ln}</text>')
        ty += 20
    if hardened:
        s.append(f'<rect x="{x + 12}" y="{ty - 14}" width="{w - 24}" height="20" rx="4" fill="#fdf0e6" stroke="{ORANGE}"/>')
        s.append(f'<text x="{x + w / 2}" y="{ty + 1}" class="h">{hardened}</text>')
    s.append(f'<text x="{x + w / 2}" y="{y + h - 10}" class="f">{foot}</text>')
    return "\n".join(s)


def wire(points, label=None, lx=None, ly=None, anchor="middle", color=WIRE):
    d = " ".join(f"{p[0]},{p[1]}" for p in points)
    s = f'<polyline points="{d}" fill="none" stroke="{color}" stroke-width="2" marker-end="url(#arr)"/>'
    if label:
        s += f'\n<text x="{lx}" y="{ly}" class="w" text-anchor="{anchor}">{label}</text>'
    return s


def svg(t):
    W, H = 1220, 700
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" width="{W}" height="{H}" '
           f'font-family="Segoe UI, Helvetica, Arial, sans-serif">',
           '<defs><marker id="arr" viewBox="0 0 10 10" refX="9" refY="5" markerWidth="7" markerHeight="7" '
           f'orient="auto-start-reverse"><path d="M0,0 L10,5 L0,10 z" fill="{WIRE}"/></marker></defs>',
           '<style>'
           f'.t{{font-size:17px;font-weight:700;fill:{NAVY};text-anchor:middle}}'
           '.b{font-size:14px;fill:#222;text-anchor:middle}'
           f'.h{{font-size:13px;fill:{ORANGE};text-anchor:middle;font-weight:600}}'
           '.f{font-size:11.5px;fill:#555;text-anchor:middle;font-family:Consolas, monospace}'
           '.w{font-size:13px;fill:#34495e;font-style:italic}'
           '.io{font-size:15px;font-weight:700;fill:#111}'
           '.top{font-size:14px;fill:#1f3a68;font-weight:600;font-family:Consolas, monospace}'
           '.lg{font-size:13px;fill:#333}'
           '</style>',
           f'<rect width="{W}" height="{H}" fill="white"/>',
           # top-level frame
           f'<rect x="150" y="20" width="860" height="600" rx="12" fill="none" stroke="{NAVY}" '
           'stroke-width="1.5" stroke-dasharray="8 5"/>',
           f'<text x="170" y="44" class="top">{t["top"]}</text>']

    # blocks
    out.append(box(180, 70, 230, 150, t["gate_t"], [t["gate_1"], t["gate_2"]], "hexlock_top.v",
                   hardened=None))
    out.append(f'<rect x="192" y="146" width="206" height="40" rx="4" fill="#fdf0e6" stroke="{ORANGE}"/>'
               f'<text x="295" y="162" class="h">{t["gate_3"]}</text>'
               f'<text x="295" y="179" class="h">{t["gate_4"]}</text>')
    out.append(box(480, 70, 230, 120, t["ctrl_t"], [t["ctrl_1"], t["ctrl_2"]], t["ctrl_f"]))
    out.append(box(480, 270, 230, 170, t["bank_t"], [], t["bank_f"]))
    # K0..K3 cells inside the register bank
    for i in range(4):
        cx = 502 + i * 48
        out.append(f'<rect x="{cx}" y="305" width="42" height="28" rx="3" fill="white" stroke="{NAVY}"/>'
                   f'<text x="{cx + 21}" y="324" class="b">K{i}</text>')
    out.append(f'<text x="595" y="358" class="b">{t["bank_1"]}</text>')
    out.append(f'<rect x="492" y="372" width="206" height="20" rx="4" fill="#fdf0e6" stroke="{ORANGE}"/>'
               f'<text x="595" y="387" class="h">{t["bank_2"]}</text>')

    # verification block inside the gated domain
    out.append(f'<rect x="760" y="245" width="230" height="225" rx="10" fill="#eaf6ef" stroke="{GREEN}" '
               'stroke-width="2" stroke-dasharray="6 4"/>')
    out.append(f'<text x="875" y="463" class="w" text-anchor="middle" fill="{GREEN}" '
               f'style="fill:{GREEN};font-weight:600">{t["gated"]}</text>')
    out.append(box(770, 255, 210, 190, t["verf_t"], [], t["verf_f"]))
    vy = 300
    for ln in (t["verf_1"], t["verf_2"], t["verf_3"]):
        out.append(f'<text x="875" y="{vy}" class="b">{ln}</text>')
        vy += 22
    out.append(f'<rect x="785" y="{vy - 15}" width="180" height="20" rx="4" fill="#fdf0e6" stroke="{ORANGE}"/>'
               f'<text x="875" y="{vy}" class="h">{t["verf_4"]}</text>')

    out.append(box(765, 500, 225, 110, t["fail_t"], [t["fail_1"], t["fail_2"]], t["fail_f"]))

    # inputs
    out.append(f'<text x="20" y="114" class="io">E</text>')
    out.append(wire([(60, 109), (180, 109)]))
    out.append(f'<text x="20" y="164" class="io">WRITE</text>')
    out.append(wire([(80, 159), (180, 159)]))
    out.append(f'<text x="20" y="364" class="io">KEY_IN[3:0]</text>')
    out.append(wire([(120, 359), (480, 359)]))
    out.append(f'<circle cx="440" cy="359" r="4" fill="{WIRE}"/>')
    out.append(wire([(440, 359), (440, 465), (740, 465), (740, 405), (770, 405)], "D_i", 450, 455, "start"))
    out.append(f'<text x="20" y="585" class="io">{t["i_admin"]}</text>')
    out.append(wire([(110, 580), (765, 580)]))
    out.append(f'<rect x="300" y="586" width="140" height="20" rx="4" fill="#fdf0e6" stroke="{ORANGE}"/>'
               f'<text x="370" y="601" class="h">{t["leg_h"]}</text>')

    # internal wires
    out.append(wire([(410, 110), (480, 110)], t["w_go"], 445, 102))
    out.append(wire([(270, 220), (270, 300), (480, 300)], t["w_we"], 280, 292, "start"))
    out.append(wire([(410, 205), (450, 205), (450, 240), (820, 240), (820, 255)], t["w_vact"], 740, 233))
    out.append(wire([(595, 190), (595, 270)], t["w_sel"], 603, 215, "start"))
    out.append(wire([(710, 110), (950, 110), (950, 255)], t["w_fl"], 830, 102))
    out.append(wire([(710, 320), (770, 320)], t["w_k"], 740, 312))
    out.append(wire([(875, 470), (875, 500)], t["w_pf"], 883, 492, "start"))
    out.append(wire([(765, 540), (330, 540), (330, 220)], t["w_lock"], 340, 532, "start"))

    # outputs
    for y, x0, name in ((290, 980, t["o_out"]), (400, 990, "verf_pwr"), (535, 990, "ALERT"),
                        (580, 990, "fail_cnt")):
        out.append(wire([(x0, y), (1060, y)]))
        out.append(f'<text x="1068" y="{y + 5}" class="io">{name}</text>')

    # legend
    out.append(f'<rect x="160" y="640" width="26" height="16" rx="3" fill="#fdf0e6" stroke="{ORANGE}"/>'
               f'<text x="194" y="653" class="lg">{t["leg_h"]}</text>')
    out.append(f'<rect x="380" y="640" width="26" height="16" rx="3" fill="#eaf6ef" stroke="{GREEN}" '
               'stroke-dasharray="4 3"/>'
               f'<text x="414" y="653" class="lg">{t["leg_g"]}</text>')
    out.append(f'<text x="160" y="684" class="lg" style="fill:#777">{t["note"]}</text>')
    out.append("</svg>")
    return "\n".join(out)


for lang, name in (("en", "docs/architecture.svg"), ("tr", "docs/architecture_tr.svg")):
    with open(name, "w", encoding="utf-8") as f:
        f.write(svg(TEXT[lang]))
    print("wrote", name)
