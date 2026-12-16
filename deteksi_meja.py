"""
deteksi_meja.py - menentukan meja KOSONG/TERISI dari CCTV (atau file video) dan mengirim statusnya ke backend.

Alur: frame -> YOLO (kelas person) -> irisan kotak orang dengan ROI tiap meja
      -> jendela voting -> jika status berubah, kirim ke backend (POST JSON).

Aturan status (jendela voting, tahan terhadap deteksi yang hilang-timbul):
  - TERISI : orang terdeteksi di ROI pada minimal MIN_TERISI dari JENDELA frame terakhir
  - KOSONG : jendela sudah penuh DAN orang terdeteksi pada paling banyak MAKS_KOSONG frame
  - selain itu: status tidak berubah

Pasang:  pip install ultralytics opencv-python shapely requests
Siapkan: rois_xxx.json dari roi_tool.py (nama meja, poligon, lantai, kursi)

Uji pada file video, tanpa backend (hanya cetak dan catat ke CSV):
  python deteksi_meja.py --sumber kamAindor.mp4.mp4 --roi rois_kamA.json --log hasil_indor.csv

Dengan model yang lebih sensitif:
  python deteksi_meja.py --sumber video.mp4 --roi rois_kamA.json --model yolov8s.pt --conf 0.25 --imgsz 1280 --log hasil.csv

Jika orang kecil sering tidak terdeteksi, deteksi per potongan ROI:
  python deteksi_meja.py --sumber video.mp4 --roi rois_kamA.json --model yolov8s.pt --potong-roi --imgsz 640 --log hasil.csv

Dari CCTV dan kirim ke backend:
  python deteksi_meja.py --sumber "rtsp://admin:merci123@192.168.18.250:554/Streaming/Channels/102" --roi rois_kamA.json \
      --api https://merci-cafe-backend-production.up.railway.app/api/okupansi/update --api-key RAHASIA

Password dan API key sebaiknya lewat variabel lingkungan (SUMBER, API_KEY), jangan ditulis di kode yang dibagikan.
"""
import argparse
import csv
import json
import os
import time
from collections import deque
from datetime import datetime, timezone

import requests
from shapely.affinity import scale as skala_geom
from shapely.geometry import Polygon, box as shapely_box
from shapely.ops import unary_union
from shapely.validation import explain_validity, make_valid

TERISI, KOSONG = "TERISI", "KOSONG"


def sekarang():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def rasio_irisan(kotak, poligon):
    """Luas irisan kotak orang dengan ROI, dibagi luas kotak orang (0.0 - 1.0)."""
    k = shapely_box(*kotak)
    if k.area == 0:
        return 0.0
    return k.intersection(poligon).area / k.area


def rapikan(poly, nama):
    """Perbaiki poligon ROI yang garisnya saling menyilang (klik titik tidak berurutan)."""
    if poly.is_valid:
        return poly
    print(f"PERINGATAN: ROI {nama} tidak valid ({explain_validity(poly)}): garisnya saling menyilang. "
          "Diperbaiki otomatis, tapi sebaiknya gambar ulang dengan titik berurutan mengelilingi meja.")
    p = make_valid(poly)
    bagian = [g for g in getattr(p, "geoms", [p]) if g.geom_type in ("Polygon", "MultiPolygon")]
    return unary_union(bagian) if bagian else poly.convex_hull


# ------------------------------------------------------------------ data meja
class Meja:
    def __init__(self, nama, poligon, lantai=None, kursi=None):
        self.nama = nama
        self.poligon = poligon
        self.lantai = lantai
        self.kursi = kursi
        self.riwayat = deque()      # hasil deteksi (True/False) frame-frame terakhir
        self.ada = False            # ada orang pada frame terakhir
        self.rasio_maks = 0.0       # irisan terbesar antara kotak orang mana pun dan ROI pada frame terakhir
        self.hits = 0               # jumlah True di jendela
        self.status = None          # belum diketahui sampai ambang tercapai
        self.berubah_pada = None    # waktu status terakhir berubah (untuk durasi di aplikasi)


def muat_meja(path):
    """Baca rois.json. Beberapa poligon bernama meja sama digabung jadi satu ROI."""
    if not os.path.isfile(path):
        ada = sorted(f for f in os.listdir(".") if f.lower().endswith(".json"))
        raise SystemExit(
            f"File ROI tidak ditemukan: {path}\n"
            f"Folder saat ini: {os.getcwd()}\n"
            f"File .json di folder ini: {', '.join(ada) if ada else '(tidak ada)'}\n"
            "Cek nama file persis (huruf besar-kecil), atau buat dulu dengan: "
            "python roi_tool.py draw FRAME.jpg NAMA_ROI.json --kamera NAMA")
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    kelompok = {}
    for r in data["rois"]:
        item = kelompok.setdefault(r["meja"], {"poly": [], "lantai": None, "kursi": None})
        item["poly"].append(Polygon(r["polygon"]))
        item["lantai"] = r.get("lantai", item["lantai"])
        item["kursi"] = r.get("kursi", item["kursi"])
    meja = [Meja(n, rapikan(unary_union([rapikan(p, n) for p in v["poly"]]), n), v["lantai"], v["kursi"])
            for n, v in kelompok.items()]
    ukuran = tuple(data["ukuran_gambar"]) if data.get("ukuran_gambar") else None
    return data.get("kamera", "CAM1"), meja, ukuran


def sesuaikan_skala(meja, ukuran_roi, ukuran_frame):
    """Skalakan ROI jika resolusi frame berbeda dari gambar tempat ROI digambar."""
    if not ukuran_roi or tuple(ukuran_roi) == tuple(ukuran_frame):
        return
    sx = ukuran_frame[0] / ukuran_roi[0]
    sy = ukuran_frame[1] / ukuran_roi[1]
    if abs(sx - sy) / max(sx, sy) > 0.02:
        print(f"PERINGATAN: rasio gambar berbeda (ROI {ukuran_roi}, frame {tuple(ukuran_frame)}). "
              "ROI mungkin tidak pas, gambar ulang pada frame beresolusi sama.")
    for m in meja:
        m.poligon = skala_geom(m.poligon, xfact=sx, yfact=sy, origin=(0, 0))
    print(f"ROI diskalakan dari {tuple(ukuran_roi)} ke {tuple(ukuran_frame)}")


class PelacakMeja:
    """Menentukan status tiap meja dari kotak orang per frame, dengan jendela voting."""

    def __init__(self, daftar_meja, ambang_irisan=0.30, jendela=10, min_terisi=5, maks_kosong=1):
        self.meja = daftar_meja
        self.ambang = ambang_irisan
        self.jendela = jendela
        self.min_terisi = min_terisi
        self.maks_kosong = maks_kosong
        for m in self.meja:
            m.riwayat = deque(maxlen=jendela)

    def perbarui(self, kotak_orang):
        """kotak_orang: list (x1, y1, x2, y2). Mengembalikan daftar Meja yang statusnya berubah."""
        berubah = []
        for m in self.meja:
            m.rasio_maks = max((rasio_irisan(k, m.poligon) for k in kotak_orang), default=0.0)
            m.ada = m.rasio_maks >= self.ambang
            m.riwayat.append(m.ada)
            m.hits = sum(m.riwayat)
            baru = m.status
            if m.hits >= self.min_terisi:
                baru = TERISI
            elif len(m.riwayat) == self.jendela and m.hits <= self.maks_kosong:
                baru = KOSONG
            if baru != m.status:
                m.status = baru
                m.berubah_pada = sekarang()
                berubah.append(m)
        return berubah


# ------------------------------------------------------------------ pengiriman dan pencatatan
def buat_payload(m, kamera):
    return {
        "meja": m.nama,
        "status": m.status,
        "lantai": m.lantai,
        "kursi": m.kursi,
        "kamera": kamera,
        "berubah_pada": m.berubah_pada,
        "dikirim_pada": sekarang(),
    }


class Pengirim:
    """Kirim JSON ke backend. Jika gagal, simpan di antrean dan coba lagi (urutan dijaga)."""

    def __init__(self, url, api_key=None, maks_antrean=500, jeda_coba=5):
        self.url = url
        self.headers = {"X-API-Key": api_key} if api_key else {}
        self.maks = maks_antrean
        self.jeda = jeda_coba
        self.antrean = []
        self.gagal_terakhir = 0.0

    def kirim(self, data):
        self.antrean.append(data)
        self.kuras()

    def kuras(self):
        if not self.antrean or time.time() - self.gagal_terakhir < self.jeda:
            return
        sisa = []
        for i, d in enumerate(self.antrean):
            try:
                r = requests.post(self.url, json=d, headers=self.headers, timeout=3)
                r.raise_for_status()
            except requests.RequestException as e:
                print(f"[kirim gagal] {e} - {len(self.antrean) - i} data menunggu")
                self.gagal_terakhir = time.time()
                sisa = self.antrean[i:]
                break
        self.antrean = sisa[-self.maks:]


class CatatanCSV:
    """Catat kondisi tiap meja pada setiap frame yang diproses (untuk dibandingkan dengan pengamatan manual)."""

    def __init__(self, path):
        try:
            self.f = open(path, "w", newline="", encoding="utf-8")
        except PermissionError:
            raise SystemExit(f"Tidak bisa menulis {path}. Tutup dulu file itu kalau sedang dibuka di Excel, "
                             "atau pakai nama --log yang lain.")
        self.w = csv.writer(self.f)
        self.w.writerow(["frame", "detik", "meja", "ada_orang", "hits_jendela", "status", "rasio_maks"])

    def tulis(self, nomor, detik, meja):
        for m in meja:
            self.w.writerow([nomor, f"{detik:.1f}", m.nama, int(m.ada), m.hits, m.status or "", f"{m.rasio_maks:.2f}"])
        self.f.flush()

    def tutup(self):
        self.f.close()


# ------------------------------------------------------------------ program utama
def buat_overlay(cv2, frame, meja, kotak, maks_lebar=1280, maks_tinggi=650, detik=None):
    """Gambar beranotasi (ROI berwarna, kotak orang, waktu), diperkecil agar muat di layar.
    Deteksi tetap memakai frame beresolusi asli."""
    import numpy as np
    tinggi, lebar = frame.shape[:2]
    skala = min(1.0, maks_lebar / lebar, maks_tinggi / tinggi)
    if skala < 1.0:
        frame = cv2.resize(frame, (int(lebar * skala), int(tinggi * skala)), interpolation=cv2.INTER_AREA)
    for m in meja:
        warna = (0, 160, 0) if m.status == KOSONG else (0, 0, 200) if m.status == TERISI else (160, 160, 160)
        bagian = list(m.poligon.geoms) if hasattr(m.poligon, "geoms") else [m.poligon]
        for g in bagian:
            if g.geom_type != "Polygon":
                continue
            pts = (np.array(g.exterior.coords) * skala).astype(np.int32)
            cv2.polylines(frame, [pts], True, warna, 2)
            cv2.putText(frame, f"{m.nama} {m.status or '?'} ({m.hits})", tuple(pts[0]),
                        cv2.FONT_HERSHEY_SIMPLEX, 0.5, warna, 2)
    for x1, y1, x2, y2 in kotak:
        cv2.rectangle(frame, (int(x1 * skala), int(y1 * skala)), (int(x2 * skala), int(y2 * skala)), (255, 120, 0), 2)
    if detik is not None:
        cv2.putText(frame, f"t={detik:.1f} dtk", (10, 24), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 255, 255), 2)
    return frame


def buat_detektor_yolo(a):
    from ultralytics import YOLO
    model = YOLO(a.model)

    def deteksi(frame):
        hasil = model.predict(frame, classes=[0], conf=a.conf, imgsz=a.imgsz, verbose=False)[0]
        return hasil.boxes.xyxy.cpu().numpy().tolist()
    return deteksi


def buat_detektor_potong(a, meja, model):
    """Deteksi orang pada potongan tiap ROI (diperbesar), lalu petakan kotak kembali ke koordinat frame penuh."""

    def deteksi(frame):
        import cv2
        tinggi, lebar = frame.shape[:2]
        potongan, asal = [], []
        for m in meja:
            x1, y1, x2, y2 = m.poligon.bounds
            mx, my = (x2 - x1) * a.margin_roi, (y2 - y1) * a.margin_roi
            cx1, cy1 = max(0, int(x1 - mx)), max(0, int(y1 - my))
            cx2, cy2 = min(lebar, int(x2 + mx)), min(tinggi, int(y2 + my))
            if cx2 - cx1 < 8 or cy2 - cy1 < 8:
                continue
            crop = frame[cy1:cy2, cx1:cx2]
            skala = a.imgsz / max(crop.shape[:2])
            if skala > 1:
                crop = cv2.resize(crop, None, fx=skala, fy=skala, interpolation=cv2.INTER_CUBIC)
            else:
                skala = 1.0
            potongan.append(crop)
            asal.append((cx1, cy1, skala))
        if not potongan:
            return []
        hasil = model.predict(potongan, classes=[0], conf=a.conf, imgsz=a.imgsz, verbose=False)
        kotak = []
        for r, (ox, oy, skala) in zip(hasil, asal):
            for x1, y1, x2, y2 in r.boxes.xyxy.cpu().numpy().tolist():
                kotak.append((ox + x1 / skala, oy + y1 / skala, ox + x2 / skala, oy + y2 / skala))
        return kotak
    return deteksi


def jalankan(a, detektor=None):
    import cv2

    kamera, meja, ukuran_roi = muat_meja(a.roi)
    print(f"{len(meja)} meja dimuat dari {a.roi}: {', '.join(m.nama for m in meja)}")
    adalah_file = os.path.isfile(a.sumber)
    if not adalah_file and "://" not in a.sumber:
        raise SystemExit(
            f"File video tidak ditemukan: {a.sumber}\n"
            "Cek nama file persis seperti di perintah 'dir' (termasuk ekstensi ganda seperti .mp4.mp4) "
            "dan pastikan perintah dijalankan di folder tempat video berada.")
    if detektor is None:
        if a.potong_roi:
            from ultralytics import YOLO
            detektor = buat_detektor_potong(a, meja, YOLO(a.model))
            print(f"Mode potong ROI aktif (margin {a.margin_roi:.0%}).")
        else:
            detektor = buat_detektor_yolo(a)
    pelacak = PelacakMeja(meja, a.ambang_irisan, a.jendela, a.min_terisi, a.maks_kosong)
    pengirim = Pengirim(a.api, a.api_key) if a.api else None
    catatan = CatatanCSV(a.log) if a.log else None
    if not pengirim:
        print("Mode uji: --api tidak diisi, status hanya dicetak (tidak dikirim).")

    cap = cv2.VideoCapture(a.sumber)
    if adalah_file and not cap.isOpened():
        raise SystemExit(f"Video tidak bisa dibuka: {a.sumber}. Coba ekspor ulang atau konversi ke MP4 (H.264).")
    fps = cap.get(cv2.CAP_PROP_FPS) or 25
    lompat = max(1, int(fps * a.interval))
    n_frame = n_proses = 0
    waktu_deteksi, penulis = 0.0, None
    terakhir_proses, mulai = 0.0, time.time()
    terakhir_sinkron = time.time()
    skala_beres = False

    try:
        while True:
            if not cap.grab():
                if adalah_file:
                    break
                print("Stream putus, mencoba lagi dalam 5 detik...")
                cap.release()
                time.sleep(5)
                cap = cv2.VideoCapture(a.sumber)
                continue
            n_frame += 1
            if adalah_file:
                if n_frame % lompat:
                    continue
            else:
                if time.time() - terakhir_proses < a.interval:
                    continue
                terakhir_proses = time.time()
            ok, frame = cap.retrieve()
            if not ok:
                continue
            if not skala_beres:
                h, w = frame.shape[:2]
                sesuaikan_skala(meja, ukuran_roi, (w, h))
                skala_beres = True

            t_mulai = time.time()
            kotak = detektor(frame)
            waktu_deteksi += time.time() - t_mulai
            berubah = pelacak.perbarui(kotak)
            n_proses += 1
            detik = n_frame / fps if adalah_file else time.time() - mulai

            for m in berubah:
                print(f"[{detik:7.1f} dtk] {m.nama}: {m.status}")
                if pengirim:
                    pengirim.kirim(buat_payload(m, kamera))
            if pengirim:
                pengirim.kuras()
            if catatan:
                catatan.tulis(n_proses, detik, meja)

            # kirim ulang semua status secara berkala (tanda sistem hidup dan penyembuh data hilang)
            if (pengirim and a.sinkron > 0 and time.time() - terakhir_sinkron >= a.sinkron
                    and not pengirim.antrean):
                terakhir_sinkron = time.time()
                for m in meja:
                    if m.status:
                        pengirim.kirim(buat_payload(m, kamera))

            if a.tampil or a.simpan_video:
                gambar = buat_overlay(cv2, frame, meja, kotak, a.maks_lebar, a.maks_tinggi, detik)
                if a.simpan_video:
                    if penulis is None:
                        h_, w_ = gambar.shape[:2]
                        penulis = cv2.VideoWriter(a.simpan_video, cv2.VideoWriter_fourcc(*"mp4v"), a.fps_video, (w_, h_))
                    penulis.write(gambar)
                if a.tampil:
                    cv2.imshow("Deteksi meja", gambar)
                    if cv2.waitKey(1) & 0xFF == ord("q"):
                        break

            if a.durasi > 0 and detik >= a.durasi:
                print(f"Batas durasi {a.durasi:g} dtk tercapai, berhenti.")
                break
    except KeyboardInterrupt:
        print("\nDihentikan oleh pengguna (Ctrl+C). Menyimpan hasil...")

    cap.release()
    if penulis:
        penulis.release()
        print(f"Video beranotasi tersimpan di {a.simpan_video} (tiap gambar = {a.interval:g} dtk video asli, "
              f"diputar {a.fps_video:g} gambar/detik; waktu video asli tertulis di pojok kiri atas).")
    if catatan:
        catatan.tutup()
    if n_proses:
        rata = waktu_deteksi / n_proses
        print(f"Rata-rata waktu deteksi: {rata:.2f} dtk per frame (interval pengambilan: {a.interval:g} dtk).")
        if not adalah_file and rata > a.interval:
            print("PERINGATAN: deteksi lebih lambat dari interval, jadi pada stream langsung status akan tertinggal. "
                  "Perbesar --interval, turunkan --imgsz, atau pakai model yang lebih ringan (yolov8n.pt).")
    print(f"Selesai: {n_proses} frame diproses. Status akhir:")
    for m in meja:
        print(f"  {m.nama}: {m.status or 'belum pasti'} (terdeteksi {m.hits} dari {len(m.riwayat)} frame terakhir)")


def buat_parser():
    ap = argparse.ArgumentParser(description="Deteksi meja kosong/terisi dari CCTV atau file video")
    ap.add_argument("--sumber", default=os.environ.get("SUMBER"), help="URL RTSP atau file video")
    ap.add_argument("--roi", required=True, help="rois.json dari roi_tool.py")
    ap.add_argument("--api", default=None, help="URL endpoint backend; kosongkan untuk mode uji")
    ap.add_argument("--api-key", default=os.environ.get("API_KEY"))
    ap.add_argument("--model", default="yolov8n.pt")
    ap.add_argument("--conf", type=float, default=0.4, help="ambang keyakinan deteksi")
    ap.add_argument("--imgsz", type=int, default=640, help="ukuran gambar untuk YOLO (mis. 1280 untuk orang kecil)")
    ap.add_argument("--potong-roi", action="store_true",
                    help="deteksi pada potongan tiap ROI yang diperbesar (membantu orang yang kecil di gambar)")
    ap.add_argument("--margin-roi", type=float, default=0.3, help="margin potongan di luar ROI (0.3 = 30%%)")
    ap.add_argument("--interval", type=float, default=1.5, help="detik antar frame yang diproses")
    ap.add_argument("--ambang-irisan", type=float, default=0.30)
    ap.add_argument("--jendela", type=int, default=10, help="jumlah frame terakhir yang dihitung")
    ap.add_argument("--min-terisi", type=int, default=5, help="minimal frame berorang dalam jendela untuk TERISI")
    ap.add_argument("--maks-kosong", type=int, default=1, help="maksimal frame berorang dalam jendela untuk KOSONG")
    ap.add_argument("--sinkron", type=float, default=60, help="kirim ulang semua status tiap N detik (0 = mati)")
    ap.add_argument("--log", default=None, help="simpan hasil per frame ke file CSV")
    ap.add_argument("--durasi", type=float, default=0,
                    help="berhenti otomatis setelah N detik (0 = tanpa batas); berguna untuk uji pada stream langsung")
    ap.add_argument("--tampil", action="store_true", help="tampilkan jendela pratinjau (tekan q untuk keluar)")
    ap.add_argument("--simpan-video", default=None,
                    help="simpan video beranotasi (ROI, kotak orang, waktu) untuk ditinjau dengan tenang")
    ap.add_argument("--fps-video", type=float, default=5, help="kecepatan putar video beranotasi (gambar per detik)")
    ap.add_argument("--maks-lebar", type=int, default=1280, help="lebar maksimum jendela pratinjau (piksel layar)")
    ap.add_argument("--maks-tinggi", type=int, default=650, help="tinggi maksimum jendela pratinjau (piksel layar)")
    return ap


if __name__ == "__main__":
    ap = buat_parser()
    args = ap.parse_args()
    if not args.sumber:
        ap.error("--sumber wajib diisi (atau set variabel lingkungan SUMBER)")
    if not (0 <= args.maks_kosong < args.min_terisi <= args.jendela):
        ap.error("syarat: 0 <= maks-kosong < min-terisi <= jendela")
    jalankan(args)
