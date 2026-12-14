# HexLock'un FPGA gerçeklemesi: RTL ve güvenlik incelemesi

[English](README.md)

Bu repo şu makalenin Verilog RTL olarak yeniden gerçeklenmesidir:

> B. L. Das, W. Jiang, A. Majumder, "Compact ASIC Design of a Secure Hexadecimal Digital Lock for Consumer Electronics", *IEEE Internet of Things Journal*, c. 13, s. 15, ss. 34056–34066, Ağu. 2026. doi:10.1109/JIOT.2026.3697699

Makale 180 nm'de tam özel (full-custom) bir ASIC tasarlıyor. Burada aynı blok mimarisi (makaledeki Şekil 2) sentezlenebilir RTL olarak yazıldı. Tasarım kendini denetleyen bir testbench ile doğrulandı ve PYNQ-Z2 FPGA'sı (Zynq-7020) için gerçeklendi.

Tasarım iki yapılandırmayla çalışıyor:

| Parametre | `HARDENED=0`: makale | `HARDENED=1`: güçlendirilmiş |
|---|---|---|
| `EARLY_TERM` | ilk uyuşmazlıkta erken sonlandırma | sabit süreli doğrulama (4 nibble'ın hepsi karşılaştırılır) |
| `ADMIN_CLEAR` | kilitlenme, E yeniden verilince kalkar (Bölüm IV-D, Olay D) | kilitlenme yalnız `admin_clr` girişi ya da reset ile kalkar |
| `WRITE_PROTECT` | WRITE pinini sürebilen herkes anahtarı değiştirebilir | yeniden yazmak için önce başarılı bir açılış gerekir; yazma bölünmez (atomik) |

## Blok yapısı

| Dosya | Makaledeki bölüm |
|---|---|
| `rtl/hexlock_ctrl.v` | III-B.2 kontrol birimi (2 bitlik S1:S0 sayacı) |
| `rtl/hexlock_regbank.v` | III-B.1 giriş ve yazmaç bankası (L0–L3, yazmaç MUX'u) |
| `rtl/hexlock_verify.v` | III-B.3 doğrulama bloğu, Denklem (1)–(3) |
| `rtl/hexlock_failcnt.v` | III-B.4 hatalı deneme sayacı |
| `rtl/hexlock_top.v` | Şekil 2'deki üst modül ve yapılandırma parametreleri |

**Kullanım biçimi.** Bir deneme, E'nin 4 saat çevrimi boyunca yüksek tutulmasıdır. Bu sürede KEY_IN girişinden sırayla K0, K1, K2, K3 nibble'ları verilir; makaledeki örnek anahtar `AB9E` için bu `A, B, 9, E` demektir. WRITE=1 ise pencere anahtarı kaydeder, WRITE=0 ise doğrular. Anahtar eşleşirse OUTPUT, 4. saat kenarından sonra yükselir.

FPGA'da makaledeki güç kapılama birebir yapılamıyor. Bu yüzden Denklem (1)'deki kapılı alanın etkinleştirme sinyali `verf_pwr`, saat etkinleştirme (clock enable) olarak kullanılıyor. Simülasyonda bu sinyal güç izinin yerine de geçiyor.

## Makaleyle ilgili bulgular

1. **Algoritma 1 yazıldığı haliyle kilidi hiç açmıyor.** Açılma koşulu `CorrectCount = 3`. Oysa doğru bir 4 nibble'lık anahtar `CorrectCount = 4` verir; herhangi bir uyuşmazlıkta da algoritma doğrudan `NextAttempt`'e atlar. Algoritmanın birebir modeli 65 536 anahtarın hiçbirinde kilidi açmıyor (T5 testi). RTL bunun yerine Denklem (3)'ü (`V_match = e4`) uyguluyor.
2. **Erken sonlandırma anahtarı güç izi üzerinden sızdırıyor.** Doğrulama alanı, eşleşen önek uzunluğunun 1 fazlası kadar çevrim açık kalıyor. Saldırgan her denemede bu sayıyı okuyarak anahtarı nibble nibble bulabiliyor. T9 testinde `5F2A` anahtarı **36 denemede** bulundu. Kör deneme-yanılmada ortalama 32 768 deneme gerekirdi (bu saldırıda en kötü durum 64).
3. **Kilitlenme atlatılabiliyor.** Makalede kilitlenme E yeniden verilince kalkıyor (Bölüm IV-D, Olay D). Bunu saldırgan da yapabilir: T9'daki saldırı sırasında kilitlenme 11 kez bu yolla aşıldı. Kilitlenme ancak E sürekli yüksek tutulursa işe yarıyor.
4. **WRITE pini korumasız.** Eski anahtarı bilmeyen biri de yeni anahtar kaydedebiliyor (T7). Ayrıca yazma sırasında E düşerse saklanan anahtar eski ve yeni nibble'ların karışımına dönüşüyor (T8: `AB9E` → `129E`).
5. **Makaledeki sayılar birbiriyle tutarsız.** Boşta güç bir yerde 4,76 µW (özet ve sonuç), başka yerlerde 5,86 µW (Bölüm V-B.4) ve 5,87 µW (Bölüm VI-C.1). Aktif güç de farklı yerlerde 0,15, 0,189 ve 0,49 mW olarak geçiyor.

Güçlendirilmiş yapılandırma 2., 3. ve 4. maddeleri kapatıyor. Bunun bir bedeli var: Rastgele yanlış anahtarlarda makaledeki tasarım doğrulama alanını ortalama 1,07 çevrim açık tutarken, güçlendirilmiş sürüm her zaman 4 çevrim açık tutuyor. Yani doğrulama alanının etkinliği yaklaşık **3,75 katına** çıkıyor. Karşılığında saldırgan yalnız 3 deneme hakkı elde ediyor ve güç izinden hiçbir bilgi alamıyor.

Testbench'in yakaladığı bir gerçekleme ayrıntısı: E yeniden verilip kilitlenme kalktığı çevrimde K0 da uyuşmuyorsa, sayacın "temizle" komutu "artır" komutunu eziyordu ve o hatalı deneme sayılmıyordu. `hexlock_failcnt.v` artık bu denemeyi de sayıyor.

## Doğrulama sonuçları

| Test | Neyi denetliyor | makale | güçlendirilmiş |
|---|---|---|---|
| T0 | dalga formu senaryosu (makaledeki Şekil 5) | geçti | geçti |
| T1 | `AB9E` kaydı, doğru anahtarla açılma, 4 aktif çevrim | geçti | geçti |
| T2 | her konumda yanlış nibble ve aktif çevrim sayısı | 1/2/3/4 | 4/4/4/4 |
| T3 | 3 hatadan sonra kilitlenme ve nasıl kalktığı | E ile kalkıyor | yalnız `admin_clr` ile |
| T4 | ardışık olmayan hatalar kilitlemiyor | geçti | geçti |
| T5 | Algoritma 1'in birebir modeli | 65 536 anahtarda 0 açılma | 65 536 anahtarda 0 açılma |
| T6 | 65 536 anahtarın tamamı, referans modelle karşılaştırma | geçti | geçti |
| T7 | yetkisiz anahtar değiştirme | başarılı | engellendi |
| T8 | 2 nibble'dan sonra yarıda kalan yazma | anahtar bozuluyor | eski anahtar korunuyor |
| T9 | güç yan kanalı saldırısı | anahtar 36 denemede bulundu | 3 denemede durdu, sızıntı yok |
| **Toplam** | | **196 637 kontrol, 0 hata** | **196 641 kontrol, 0 hata** |

![makale modu](docs/wave_paper.png)
![güçlendirilmiş mod](docs/wave_hardened.png)

## FPGA gerçeklemesi (xc7z020clg400-1, Vivado 2026.1, bağlamdan bağımsız sentez)

| | makale | güçlendirilmiş | makaledeki ASIC (SCL 180 nm) |
|---|---|---|---|
| LUT / FF | 26 / 23 | 25 / 36 | tam özel tasarım, 0,35 mm² çekirdek |
| Fmax | 295,6 MHz | 291,4 MHz | 83,3 MHz |
| 20 MHz'de dinamik güç | < 1 mW | < 1 mW | aktif 0,15–0,49 mW |
| Statik güç | 103 mW (tüm Zynq yongası) | 103 mW | boşta 4,76–5,87 µW |

Notlar:

- Fmax, G/Ç gecikmeleri hesaba katılmadan yalnız mantık için ölçüldü (bağlamdan bağımsız sentez).
- Vivado 1 mW'ın altındaki dinamik gücü sayı olarak göstermiyor.
- FPGA'nın statik gücü, ASIC'in boşta gücünün yaklaşık 20 000 katı. Bu sonuç makalenin temel iddiasını destekliyor: Sürekli açık duran bir kilitte ASIC, FPGA'dan çok daha verimli. FPGA burada prototip ve doğrulama ortamı olarak işe yarıyor.

![xc7z020 üzerindeki yerleşim](docs/device_placement.png)

Yerleştirme ve yönlendirme sonrası tasarım, 13 300 slice'ın 10'unu (makale) / 13'ünü (güçlendirilmiş) kullanıyor. Vivado Zynq çiplerinde `write_device_image` komutunu desteklemiyor. Bu yüzden `syn/images.tcl` yerleşimi CSV'ye döküyor, `scripts/plot_device.py` de bu veriden haritayı çiziyor. Aynı betik sentez sonrası şemaları da dışa aktarıyor: `docs/schematic_paper.png`, `docs/schematic_hardened.png`.

## Açık kaynak araçlarla çapraz doğrulama

Sonuçların tek bir üreticinin aracına bağlı olmadığını göstermek için aynı RTL ve testbench, birbirinden bağımsız üç açık kaynak araçla da çalıştırıldı (`scripts/run_sim_oss.sh`, WSL 2 / Ubuntu üzerinde).

| Kontrol | Araç | makale | güçlendirilmiş |
|---|---|---|---|
| Kendi kendini denetleyen testbench (T0–T9) | Icarus Verilog 12.0 | 196 637 kontrol, 0 hata | 196 641 kontrol, 0 hata |
| Aynı testbench | Vivado xsim 2026.1 | 196 637 kontrol, 0 hata | 196 641 kontrol, 0 hata |
| Tüm uyarılar açık lint (`-Wall`) | Verilator 5.032 | 0 uyarı | 0 uyarı |
| Flip-flop (7-serisi) | Yosys 0.52 `synth_xilinx` / Vivado | 23 / 23 | 36 / 36 |
| LUT (7-serisi) | Yosys 0.52 `synth_xilinx` / Vivado | 32 / 26 | 40 / 25 |
| Genel kapı + FF | Yosys 0.52 `synth` + `abc -g simple` | 106 hücre | 148 hücre |

- İki simülatör de aynı kontrol sayılarını, ölçümleri ve saldırı sonuçlarını veriyor. Yani doğrulama sonucu xsim'e özgü değil.
- Verilator ilk çalıştırmada iki sinyali işaretledi (`load`, `match_nib`). Bunlar dalga formu için dışarı çıkarılan, üst modülde kullanılmayan gözlem sinyalleri. Artık `rtl/hexlock_top.v` içinde açıkça muaf tutuluyorlar; mantık değişmedi.
- Yazmaç sayıları birebir tutuyor. Yosys'in 7-serisi eşlemesi Vivado'nunki kadar sıkı olmadığı için daha çok LUT kullanıyor; başvuru değeri Vivado sayıları.

## ASIC gerçeklemesi (açık kaynak akış, SkyWater SKY130A)

Aynı RTL, OpenLane (Yosys, OpenROAD, Magic, Netgen) ve açık SKY130A 130 nm süreç kitiyle RTL'den GDS'e kadar da götürüldü, WSL 2 üzerinde (`asic/run_openlane.sh`, `asic/config.json`). Saat 50 ns (20 MHz, makalenin simülasyon saati), kalıp 110 × 110 µm.

| | makale | güçlendirilmiş |
|---|---|---|
| Standart hücre (sentez sonrası) | 94 | 142 |
| Hücre alanı | 1 245 µm² | 1 831 µm² |
| Magic DRC / Netgen LVS / anten | 0 / 0 / 0 | 0 / 0 / 0 |
| 20 MHz'te zamanlama | karşılanıyor | karşılanıyor |
| 20 MHz'te toplam güç (OpenSTA, varsayılan etkinlik) | 86,9 µW | 100 µW |
| Sızıntı | 1,4 nW | 1,9 nW |

![SKY130 yerleşimi, güçlendirilmiş](docs/asic_layout_hardened.png)

- Makaledeki çip 180 nm tam özel tasarım; bu ise 130 nm standart hücre. Bu yüzden alan ve güç doğrudan kıyaslanamaz, yalnız ölçek hakkında fikir verir.
- GDS dosyaları `asic/gds/` içinde; `asic/render_gds.py` bunları KLayout ile görüntüye çeviriyor.

## Rapor

IEEE bildiri biçiminde kısa bir rapor `report/` klasöründe. Raporda amaç, mimari, makaleye göre gerçeklerken karşılaşılan hatalar ve çözümleri, doğrulama, FPGA sonuçları ve makaledeki 180 nm tam özel çip ile bizim SKY130 ASIC'imizin karşılaştırması var:

- Türkçe: [`report/hexlock_rapor.pdf`](report/hexlock_rapor.pdf)
- İngilizce: [`report/hexlock_report.pdf`](report/hexlock_report.pdf)

Derlemek için `report/` içinde `pdflatex` çalıştırılır.

## Çalıştırma

```bat
scripts\run_sim.bat                              :: iki yapılandırmada simülasyon
python scripts\plot_wave.py sim\wave_paper.vcd docs\wave_paper.png "başlık"
cd syn && vivado -mode batch -source build.tcl   :: sentez, yerleşim ve raporlar
```

Açık kaynak çapraz doğrulama (`iverilog`, `verilator`, `yosys` kurulu Linux ya da WSL):

```sh
bash scripts/run_sim_oss.sh
```
