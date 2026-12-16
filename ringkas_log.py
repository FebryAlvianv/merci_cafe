"""
ringkas_log.py - meringkas log hasil deteksi_meja.py per meja, untuk mencari tahu kenapa suatu meja tidak berubah status.

Pakai:
  python ringkas_log.py hasil_hd.csv

Setelah tabel ringkasan, dicetak juga selang waktu yang mencurigakan per meja, supaya kamu bisa langsung
memutar video beranotasi pada detik-detik itu dan melihat apa yang sebenarnya terjadi.

Cara membaca hasilnya:
  - 'orang%' kecil sekali (mendekati 0) padahal ada orang duduk  -> orang tidak terdeteksi atau tidak menyentuh ROI
  - 'orang%' besar tapi status tetap KOSONG/belum pasti          -> aturan jendela terlalu ketat (turunkan --min-terisi atau --jendela)
  - 'orang%' besar dan status TERISI, tapi di video sebenarnya kosong -> deteksi palsu (naikkan --conf atau --ambang-irisan)
  - 'orang%' 0 dan di video memang tidak ada orang di meja itu     -> sistem benar
"""
import csv
import sys
from collections import defaultdict


def main(path):
    with open(path, encoding="utf-8-sig", newline="") as f:
        baris = [b for b in f.read().splitlines() if b.strip()]
    pemisah = ";" if baris[0].count(";") > baris[0].count(",") else ","
    rows = list(csv.reader(baris, delimiter=pemisah))
    kepala = [h.strip(" ;,\t").lower() for h in rows[0]]
    i_detik, i_meja = kepala.index("detik"), kepala.index("meja")
    i_ada, i_status = kepala.index("ada_orang"), kepala.index("status")

    i_rasio = kepala.index("rasio_maks") if "rasio_maks" in kepala else None
    per = defaultdict(list)
    for r in rows[1:]:
        try:
            detik = float(r[i_detik].replace(",", "."))
            ada = int(float(r[i_ada].strip(" ;,\t") or 0))
        except (ValueError, IndexError):
            continue
        status = r[i_status].strip(" ;,\t").upper() if len(r) > i_status else ""
        rasio = 0.0
        if i_rasio is not None and len(r) > i_rasio:
            try:
                rasio = float(r[i_rasio].replace(",", "."))
            except ValueError:
                pass
        per[r[i_meja].strip()].append((detik, ada, status, rasio))

    print(f"{'meja':<11}{'frame':>6}{'ada orang':>11}{'orang%':>8}  {'status akhir':<12} perubahan status")
    for meja in sorted(per):
        data = sorted(per[meja], key=lambda x: x[0])
        total = len(data)
        berorang = sum(d[1] for d in data)
        persen = berorang / total * 100 if total else 0
        akhir = data[-1][2] or "belum pasti"
        perubahan, sebelum = [], ""
        for detik, _ada, st, _rasio in data:
            if st and st != sebelum:
                perubahan.append(f"{detik:.0f}s:{st}")
                sebelum = st
        print(f"{meja:<11}{total:>6}{berorang:>11}{persen:>7.1f}%  {akhir:<12} {' -> '.join(perubahan) or '-'}")
    cetak_curiga(per, i_rasio is not None)


def rentang(data, kondisi, minimal_frame=2):
    """Selang waktu (mulai, akhir, maks_rasio) saat 'kondisi' terpenuhi berturut-turut pada minimal beberapa frame."""
    hasil, mulai, akhir, n, rmaks = [], None, None, 0, 0.0
    for detik, ada, st, rasio in data:
        if kondisi(ada, st, rasio):
            if mulai is None:
                mulai, n, rmaks = detik, 0, 0.0
            akhir, n, rmaks = detik, n + 1, max(rmaks, rasio)
        elif mulai is not None:
            if n >= minimal_frame:
                hasil.append((mulai, akhir, rmaks))
            mulai = None
    if mulai is not None and n >= minimal_frame:
        hasil.append((mulai, akhir, rmaks))
    return hasil


def cetak_curiga(per, punya_rasio):
    print("\nSelang waktu yang perlu dicek di video (tonton detik-detik ini lalu bandingkan dengan kenyataan):")
    ada_isi = False
    for meja in sorted(per):
        data = sorted(per[meja], key=lambda x: x[0])
        a = rentang(data, lambda ada, st, r: st == "TERISI" and not ada)
        b = rentang(data, lambda ada, st, r: ada and st == "KOSONG")
        c = rentang(data, lambda ada, st, r: ada and r < 0.5 and st != "TERISI", minimal_frame=3) if punya_rasio else []
        d = rentang(data, lambda ada, st, r: ada and r < 0.5 and st == "TERISI", minimal_frame=3) if punya_rasio else []
        if not (a or b or c or d):
            continue
        ada_isi = True
        print(f"  {meja}")
        if a:
            print("    TERISI padahal tidak ada orang di ROI (status tertinggal): "
                  + ", ".join(f"{m:.0f}-{z:.0f} dtk" for m, z, _ in a[:6]))
        if b:
            print("    Ada orang di ROI tetapi status KOSONG (belum cukup frame, atau jendela terlalu ketat): "
                  + ", ".join(f"{m:.0f}-{z:.0f} dtk" for m, z, _ in b[:6]))
        if d:
            print("    TERISI hanya karena irisan kecil (di bawah 50%): kemungkinan orang lewat, orang di meja sebelah, "
                  "atau deteksi palsu di tepi ROI: "
                  + ", ".join(f"{m:.0f}-{z:.0f} dtk (irisan maks {rm:.2f})" for m, z, rm in d[:6]))
        if c:
            print("    Irisan orang dengan ROI kecil (di bawah 50%) dan status belum TERISI (ROI terlalu sempit atau orang di perbatasan): "
                  + ", ".join(f"{m:.0f}-{z:.0f} dtk (irisan maks {rm:.2f})" for m, z, rm in c[:6]))
    if not ada_isi:
        print("  Tidak ada selang yang mencurigakan.")
    print("\nCatatan: 'ada orang di ROI' dihitung dari deteksi AI. Kalau pada selang itu di video meja ternyata kosong,"
          " berarti ada deteksi palsu atau orang lewat yang menyentuh ROI.")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Pakai: python ringkas_log.py hasil.csv")
    main(sys.argv[1])
