enum Role { karyawan, admin }

DateTime _t(dynamic s) => DateTime.fromMillisecondsSinceEpoch((s as int) * 1000);

class LokasiNomor {
  final String nomor, readerId, zona;
  final int lantai, rssi;
  final DateTime diperbarui;
  LokasiNomor({required this.nomor, required this.readerId, required this.zona, required this.lantai, required this.rssi, required this.diperbarui});
  factory LokasiNomor.fromJson(Map<String, dynamic> j) => LokasiNomor(
      nomor: j['nomor'], readerId: j['id_reader'] ?? '', zona: j['zona'], lantai: j['lantai'], rssi: j['rssi'], diperbarui: _t(j['diperbarui_pada']));
  /// Aturan 4.1 poin 8: tidak terdengar > 60 detik = tidak terdeteksi (lokasi terakhir tetap ditampilkan).
  bool get tidakTerdeteksi => DateTime.now().difference(diperbarui).inSeconds > 60;

  int get lantaiEfektif {
    final reader = readerId.toUpperCase().replaceAll('_', '-');
    if (reader.startsWith('R-') ||
        reader.startsWith('RLT') ||
        reader.startsWith('RT')) {
      return 1;
    }
    if (reader.startsWith('L-') ||
        reader.startsWith('LLT')) {
      return 2;
    }
    return lantai;
  }
}

class RiwayatLokasi {
  final int lantai, rssi;
  final String zona;
  final DateTime waktu;
  RiwayatLokasi({required this.lantai, required this.zona, required this.rssi, required this.waktu});
  factory RiwayatLokasi.fromJson(Map<String, dynamic> j) =>
      RiwayatLokasi(lantai: j['lantai'], zona: j['zona'], rssi: j['rssi'], waktu: _t(j['waktu']));
}

class MejaFisik {
  final String id, nama;
  final int lantai, kapasitas;
  final bool terisi;
  final DateTime diperbarui;
  MejaFisik({required this.id, required this.nama, required this.lantai, required this.kapasitas, required this.terisi, required this.diperbarui});
  factory MejaFisik.fromJson(Map<String, dynamic> j) => MejaFisik(
      id: '${j['id_meja']}', nama: j['nama_meja'], lantai: j['lantai'], kapasitas: j['kapasitas'] ?? 0,
      terisi: j['status'] == 'TERISI', diperbarui: _t(j['diperbarui_pada']));
}
