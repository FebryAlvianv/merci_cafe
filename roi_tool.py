"""
Alat ROI meja untuk sistem monitoring okupansi (CCTV + YOLO).

Pasang:   pip install opencv-python shapely numpy

Pakai:
  1) Gambar ROI pada satu frame referensi (ambil dari kamera yang SUDAH terpasang tetap):
       python roi_tool.py draw frame_referensi.jpg rois.json --kamera CAM1
     - Klik kiri   : tambah titik sudut poligon
     - u           : batalkan titik terakhir
     - n           : selesaikan poligon (lalu ketik nama meja di terminal, mis. M1)
     - q           : simpan ke rois.json dan keluar
     Gambar beresolusi besar otomatis diperkecil agar muat di layar (koordinat tersimpan tetap ukuran asli).
     Jika masih terlalu besar/kecil: tambahkan --maks-lebar 1100 --maks-tinggi 600

  2) Lihat hasilnya (hanya membuat gambar pratinjau, tidak perlu jendela):
       python roi_tool.py preview frame_referensi.jpg rois.json pratinjau.jpg
     (nama file hasil boleh dikosongkan: otomatis menjadi pratinjau_frame_referensi.jpg)

  3) Gambar ulang SATU meja tanpa menghapus yang lain:
       python roi_tool.py edit frame_referensi.jpg rois.json --meja L1-M0005
     Simpan hasil ke file BARU supaya file lama tidak berubah sama sekali:
       python roi_tool.py edit frame_referensi.jpg rois.json --meja L1-M0005 --keluaran rois_v2.json
     Setiap kali sebuah file akan ditimpa, isi lamanya dicadangkan otomatis sebagai <file>.bak-<tanggal-jam>.

  3b) Periksa apakah ROI sejajar dengan VIDEO yang akan diuji (tanpa YOLO):
       python roi_tool.py cekvideo video.mp4 rois.json --detik 5

  4) Periksa apakah ada poligon yang garisnya menyilang:
       python roi_tool.py cek rois.json

Di kode inferensi, impor fungsi di bawah:
       from roi_tool import muat_roi, rasio_irisan, ada_orang_di_roi
"""
import argparse
import json
import os
import shutil
import sys
import time

import cv2
import numpy as np
from shapely.geometry import Polygon, box as shapely_box


# ------------------------------------------------------------------ logika inferensi
def muat_roi(path):
    """Baca rois.json -> dict {nama_meja: Polygon}."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    return {r["meja"]: Polygon(r["polygon"]) for r in data["rois"]}


def rasio_irisan(kotak, poligon):
    """
    kotak   : (x1, y1, x2, y2) kotak pembatas orang dari YOLO (piksel)
    poligon : shapely Polygon ROI meja
    Mengembalikan luas irisan dibagi luas KOTAK ORANG (0.0 - 1.0).
    """
    k = shapely_box(*kotak)
    if k.area == 0:
        return 0.0
    return k.intersection(poligon).area / k.area


def ada_orang_di_roi(daftar_kotak, poligon, ambang=0.30):
    """True jika ada kotak orang yang irisannya >= ambang dengan ROI."""
    return any(rasio_irisan(k, poligon) >= ambang for k in daftar_kotak)


def cadangkan(path):
    """Jika file sudah ada, salin dulu ke <file>.bak-<tanggal-jam> sebelum ditimpa. Mengembalikan nama cadangan."""
    if not os.path.isfile(path):
        return None
    dasar = f"{path}.bak-{time.strftime('%Y%m%d-%H%M%S')}"
    nama, n = dasar, 1
    while os.path.exists(nama):          # jangan pernah menimpa cadangan yang sudah ada
        n += 1
        nama = f"{dasar}-{n}"
    shutil.copyfile(path, nama)
    return nama


# ------------------------------------------------------------------ tampilan yang muat di layar
class Kanvas:
    """Menampilkan gambar yang diperkecil agar muat di layar. Koordinat yang disimpan tetap dalam piksel asli."""

    def __init__(self, img, maks_lebar=1280, maks_tinggi=650):
        tinggi, lebar = img.shape[:2]
        self.skala = min(1.0, maks_lebar / lebar, maks_tinggi / tinggi)
        if self.skala < 1.0:
            self.dasar = cv2.resize(img, (int(lebar * self.skala), int(tinggi * self.skala)),
                                    interpolation=cv2.INTER_AREA)
        else:
            self.dasar = img.copy()

    def ke_layar(self, p):
        return (int(round(p[0] * self.skala)), int(round(p[1] * self.skala)))

    def ke_asli(self, x, y):
        return (int(round(x / self.skala)), int(round(y / self.skala)))

    def arr(self, pts):
        return np.array([self.ke_layar(p) for p in pts], np.int32)


# ------------------------------------------------------------------ menggambar ROI
def mode_draw(gambar, keluaran, kamera, maks_lebar=1280, maks_tinggi=650):
    img = cv2.imread(gambar)
    if img is None:
        sys.exit(f"Tidak bisa membuka gambar: {gambar}")
    tinggi, lebar = img.shape[:2]
    kv = Kanvas(img, maks_lebar, maks_tinggi)
    if kv.skala < 1.0:
        print(f"Gambar {lebar}x{tinggi} ditampilkan dengan skala {kv.skala:.0%} agar muat di layar. "
              "Koordinat tersimpan tetap dalam ukuran asli.")

    selesai = []          # poligon yang sudah jadi: [(nama, [(x, y), ...])]
    titik = []            # titik poligon yang sedang digambar

    def gambar_ulang():
        tampil = kv.dasar.copy()
        for nama, pts, _lantai, _kursi in selesai:
            arr = kv.arr(pts)
            cv2.polylines(tampil, [arr], True, (0, 200, 0), 2)
            cv2.putText(tampil, nama, tuple(arr[0]), cv2.FONT_HERSHEY_SIMPLEX,
                        0.8, (0, 200, 0), 2)
        for i, p in enumerate(titik):
            cv2.circle(tampil, kv.ke_layar(p), 4, (0, 0, 255), -1)
            if i > 0:
                cv2.line(tampil, kv.ke_layar(titik[i - 1]), kv.ke_layar(p), (0, 0, 255), 2)
        cv2.imshow("Gambar ROI", tampil)

    def klik(event, x, y, flags, param):
        if event == cv2.EVENT_LBUTTONDOWN:
            titik.append(kv.ke_asli(x, y))
            gambar_ulang()

    cv2.namedWindow("Gambar ROI")
    cv2.setMouseCallback("Gambar ROI", klik)
    gambar_ulang()
    print("Klik titik sudut ROI. n=selesai poligon, u=undo, q=simpan dan keluar.")

    while True:
        tombol = cv2.waitKey(30) & 0xFF
        if tombol == ord("u") and titik:
            titik.pop()
            gambar_ulang()
        elif tombol == ord("n"):
            if len(titik) < 3:
                print("Minimal 3 titik.")
                continue
            if not Polygon(titik).is_valid:
                print("Garis poligon saling menyilang, jadi belum bisa disimpan. Tekan u untuk membatalkan titik "
                      "terakhir, lalu klik titik-titik secara berurutan mengelilingi meja (searah atau berlawanan jarum jam).")
                continue
            nama = input("Nama meja untuk poligon ini (mis. L1-M01): ").strip() or f"M{len(selesai) + 1}"
            lantai = input("Lantai (angka, kosongkan jika tidak perlu): ").strip()
            kursi = input("Jumlah kursi (angka, kosongkan jika tidak perlu): ").strip()
            selesai.append((nama, list(titik),
                            int(lantai) if lantai.isdigit() else None,
                            int(kursi) if kursi.isdigit() else None))
            titik.clear()
            gambar_ulang()
        elif tombol == ord("q"):
            break

    cv2.destroyAllWindows()
    data = {
        "kamera": kamera,
        "ukuran_gambar": [lebar, tinggi],
        "rois": [{"meja": n, "polygon": [list(p) for p in pts], "lantai": l, "kursi": k}
                 for n, pts, l, k in selesai],
    }
    cad = cadangkan(keluaran)
    with open(keluaran, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    print(f"Tersimpan {len(selesai)} ROI ke {keluaran}")
    if cad:
        print(f"PERHATIAN: file lama ditimpa. Isi sebelumnya dicadangkan di {cad}")


# ------------------------------------------------------------------ pratinjau
def mode_preview(gambar, rois_json, keluaran):
    img = cv2.imread(gambar)
    if img is None:
        sys.exit(f"Tidak bisa membuka gambar: {gambar}")
    with open(rois_json, encoding="utf-8") as f:
        data = json.load(f)
    for r in data["rois"]:
        arr = np.array(r["polygon"], np.int32)
        cv2.polylines(img, [arr], True, (0, 200, 0), 2)
        cv2.putText(img, r["meja"], tuple(arr[0]), cv2.FONT_HERSHEY_SIMPLEX,
                    0.8, (0, 200, 0), 2)
    cv2.imwrite(keluaran, img)
    print(f"Pratinjau disimpan ke {keluaran}")


# ------------------------------------------------------------------ edit (ganti/tambah sebagian meja)
def mode_edit(gambar, rois_json, target, maks_lebar=1280, maks_tinggi=650, keluaran=None):
    import shutil
    img = cv2.imread(gambar)
    if img is None:
        sys.exit(f"Tidak bisa membuka gambar: {gambar}")
    tinggi, lebar = img.shape[:2]
    kv = Kanvas(img, maks_lebar, maks_tinggi)
    if kv.skala < 1.0:
        print(f"Gambar {lebar}x{tinggi} ditampilkan dengan skala {kv.skala:.0%} agar muat di layar. "
              "Koordinat tersimpan tetap dalam ukuran asli.")
    with open(rois_json, encoding="utf-8") as f:
        data = json.load(f)
    ukuran = data.get("ukuran_gambar")
    if ukuran and list(ukuran) != [lebar, tinggi]:
        sys.exit(f"Ukuran gambar {lebar}x{tinggi} berbeda dari ukuran saat ROI digambar ({ukuran[0]}x{ukuran[1]}). "
                 "Pakai gambar referensi yang sama (frame dengan resolusi yang sama).")
    lama = {r["meja"]: r for r in data["rois"]}
    if target and target not in lama:
        print(f"Catatan: {target} belum ada di file, akan ditambahkan.")

    baru = []      # [(nama, titik, lantai, kursi)]
    titik = []

    def tanya(label, bawaan):
        isi = input(f"{label} [{'' if bawaan is None else bawaan}]: ").strip()
        return int(isi) if isi.isdigit() else bawaan

    def gambar_ulang():
        tampil = kv.dasar.copy()
        diganti = {target} if target else {b[0] for b in baru}
        for r in data["rois"]:
            if r["meja"] in diganti:
                continue
            arr = kv.arr(r["polygon"])
            cv2.polylines(tampil, [arr], True, (0, 200, 0), 2)
            cv2.putText(tampil, r["meja"], tuple(arr[0]), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 200, 0), 2)
        for nama, pts, _l, _k in baru:
            arr = kv.arr(pts)
            cv2.polylines(tampil, [arr], True, (255, 160, 0), 2)
            cv2.putText(tampil, nama, tuple(arr[0]), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 160, 0), 2)
        for i, p in enumerate(titik):
            cv2.circle(tampil, kv.ke_layar(p), 4, (0, 0, 255), -1)
            if i > 0:
                cv2.line(tampil, kv.ke_layar(titik[i - 1]), kv.ke_layar(p), (0, 0, 255), 2)
        cv2.imshow("Edit ROI", tampil)

    def klik(event, x, y, flags, param):
        if event == cv2.EVENT_LBUTTONDOWN:
            titik.append(kv.ke_asli(x, y))
            gambar_ulang()

    cv2.namedWindow("Edit ROI")
    cv2.setMouseCallback("Edit ROI", klik)
    gambar_ulang()
    if target:
        print(f"Gambar ulang {target}: klik titik-titik berurutan mengelilingi meja, lalu tekan n. u=undo, q=batal.")
    else:
        print("Gambar meja yang mau diganti atau ditambah. n=selesai satu meja, u=undo, q=simpan dan keluar.")

    while True:
        tombol = cv2.waitKey(30) & 0xFF
        if tombol == ord("u") and titik:
            titik.pop()
            gambar_ulang()
        elif tombol == ord("n"):
            if len(titik) < 3:
                print("Minimal 3 titik.")
                continue
            if not Polygon(titik).is_valid:
                print("Garis poligon saling menyilang, jadi belum bisa disimpan. Tekan u untuk membatalkan titik "
                      "terakhir, lalu klik titik-titik secara berurutan mengelilingi meja.")
                continue
            nama = target or input("Nama meja (sama dengan yang lama = diganti): ").strip() or f"M{len(baru) + 1}"
            asal = lama.get(nama, {})
            lantai = tanya("Lantai", asal.get("lantai"))
            kursi = tanya("Jumlah kursi", asal.get("kursi"))
            baru.append((nama, list(titik), lantai, kursi))
            titik.clear()
            gambar_ulang()
            if target:
                break
        elif tombol == ord("q"):
            break

    cv2.destroyAllWindows()
    if not baru:
        print("Tidak ada perubahan, file tidak diubah.")
        return
    diganti = {b[0] for b in baru}
    hasil = [r for r in data["rois"] if r["meja"] not in diganti]
    hasil += [{"meja": n, "polygon": [list(p) for p in pts], "lantai": l, "kursi": k} for n, pts, l, k in baru]
    tujuan = keluaran or rois_json
    cad = cadangkan(tujuan)
    data["rois"] = hasil
    with open(tujuan, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    print(f"Tersimpan: {', '.join(sorted(diganti))} diganti/ditambah, hasilnya di {tujuan}.")
    if keluaran and keluaran != rois_json:
        print(f"File asal {rois_json} tidak diubah.")
    if cad:
        print(f"File lama {tujuan} dicadangkan di {cad}")


# ------------------------------------------------------------------ cek ROI pada frame dari VIDEO
def mode_cekvideo(video, rois_json, detik, keluaran):
    """Gambar ROI di atas satu frame dari video (tanpa YOLO) untuk memeriksa apakah ROI sejajar dengan videonya."""
    cap = cv2.VideoCapture(video)
    if not cap.isOpened():
        sys.exit(f"Video tidak bisa dibuka: {video}")
    fps = cap.get(cv2.CAP_PROP_FPS) or 25
    cap.set(cv2.CAP_PROP_POS_FRAMES, int(detik * fps))
    ok, frame = cap.read()
    cap.release()
    if not ok:
        sys.exit(f"Tidak bisa membaca frame pada detik {detik:g}. Coba --detik yang lebih kecil.")
    tinggi, lebar = frame.shape[:2]
    with open(rois_json, encoding="utf-8") as f:
        data = json.load(f)
    ukuran = data.get("ukuran_gambar")
    sx = sy = 1.0
    print(f"Ukuran frame video : {lebar}x{tinggi} (rasio {lebar / tinggi:.3f})")
    if ukuran:
        sx, sy = lebar / ukuran[0], tinggi / ukuran[1]
        print(f"ROI digambar pada  : {ukuran[0]}x{ukuran[1]} (rasio {ukuran[0] / ukuran[1]:.3f})")
        if abs(sx - sy) / max(sx, sy) > 0.02:
            print("PERINGATAN: rasio gambar berbeda. Bidang pandang video ini tidak sama dengan gambar tempat ROI digambar "
                  "(video dipotong, di-zoom, atau diekspor dengan pengaturan lain), jadi ROI akan meleset. "
                  "Ambil frame referensi dari video yang sama dengan yang diuji, lalu gambar ulang ROI.")
        elif (sx, sy) != (1.0, 1.0):
            print(f"Rasio sama, ROI akan diskalakan {sx:.2f}x otomatis saat deteksi.")
        else:
            print("Ukuran sama persis.")
    tebal = max(2, lebar // 640)
    for r in data["rois"]:
        arr = np.array([[p[0] * sx, p[1] * sy] for p in r["polygon"]], np.int32)
        cv2.polylines(frame, [arr], True, (0, 200, 0), tebal)
        cv2.putText(frame, r["meja"], tuple(arr[0]), cv2.FONT_HERSHEY_SIMPLEX, max(0.6, lebar / 1600), (0, 200, 0), tebal)
    cv2.imwrite(keluaran, frame)
    print(f"Tersimpan di {keluaran}. Buka gambar itu dan cek apakah poligon pas di mejanya.")


# ------------------------------------------------------------------ cek validitas
def mode_cek(rois_json):
    from shapely.validation import explain_validity
    with open(rois_json, encoding="utf-8") as f:
        data = json.load(f)
    ada_masalah = False
    for r in data["rois"]:
        poly = Polygon(r["polygon"])
        if poly.is_valid:
            print(f"OK       {r['meja']}")
        else:
            ada_masalah = True
            print(f"TIDAK VALID  {r['meja']}: {explain_validity(poly)}  -> gambar ulang dengan titik berurutan")
    if not ada_masalah:
        print("Semua ROI valid.")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="mode", required=True)
    d = sub.add_parser("draw")
    d.add_argument("gambar")
    d.add_argument("keluaran")
    d.add_argument("--kamera", default="CAM1")
    d.add_argument("--maks-lebar", type=int, default=1280, help="lebar maksimum jendela (piksel layar)")
    d.add_argument("--maks-tinggi", type=int, default=650, help="tinggi maksimum jendela (piksel layar)")
    p = sub.add_parser("preview")
    p.add_argument("gambar")
    p.add_argument("rois_json")
    p.add_argument("keluaran", nargs="?", default=None,
                   help="nama file gambar hasil (boleh dikosongkan: otomatis pratinjau_<nama gambar>)")
    e = sub.add_parser("edit")
    e.add_argument("gambar")
    e.add_argument("rois_json")
    e.add_argument("--meja", default=None, help="nama meja yang digambar ulang (kosongkan untuk menggambar beberapa)")
    e.add_argument("--keluaran", default=None,
                   help="simpan hasil ke file BARU ini; file asal tidak diubah (mis. rois_v2.json)")
    e.add_argument("--maks-lebar", type=int, default=1280, help="lebar maksimum jendela (piksel layar)")
    e.add_argument("--maks-tinggi", type=int, default=650, help="tinggi maksimum jendela (piksel layar)")
    v = sub.add_parser("cekvideo")
    v.add_argument("video")
    v.add_argument("rois_json")
    v.add_argument("keluaran", nargs="?", default=None, help="gambar hasil (boleh dikosongkan)")
    v.add_argument("--detik", type=float, default=5, help="detik video yang dipakai (default 5)")
    c = sub.add_parser("cek")
    c.add_argument("rois_json")
    a = ap.parse_args()
    if a.mode == "cek":
        mode_cek(a.rois_json)
    elif a.mode == "cekvideo":
        mode_cekvideo(a.video, a.rois_json, a.detik,
                      a.keluaran or "cekvideo_" + os.path.splitext(os.path.basename(a.video))[0] + ".jpg")
    elif a.mode == "edit":
        mode_edit(a.gambar, a.rois_json, a.meja, a.maks_lebar, a.maks_tinggi, a.keluaran)
    elif a.mode == "draw":
        mode_draw(a.gambar, a.keluaran, a.kamera, a.maks_lebar, a.maks_tinggi)
    else:
        keluaran = a.keluaran or "pratinjau_" + os.path.basename(a.gambar)
        mode_preview(a.gambar, a.rois_json, keluaran)
