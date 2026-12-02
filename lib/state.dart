import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api.dart';
import 'models.dart';

class ReaderCfg { String id, zona; int lantai; ReaderCfg(this.id, this.lantai, this.zona); }
class KameraCfg { int? id; String nama, rtsp; int lantai; KameraCfg(this.nama, this.lantai, this.rtsp); }
class UserCfg { int? id; String nama, peran; UserCfg(this.nama, this.peran); }

class AppState extends ChangeNotifier {
  Repo repo = MockRepo();
  Role? role;
  String user = '';
  List<LokasiNomor> lokasi = [];
  List<MejaFisik> meja = [];
  final List<int> tren = []; // jumlah meja terisi tiap pembaruan
  bool online = false;
  String? error;
  StreamSubscription? _sub;

  // Konfigurasi admin (tersimpan lokal; sinkron ke /api/admin/* perlu endpoint backend)
  final readers = [ReaderCfg('R-L1-JENDELA', 1, 'Dekat Jendela'), ReaderCfg('R-L1-KASIR', 1, 'Dekat Kasir'), ReaderCfg('R-L2-KIRI', 2, 'Sudut Kiri'), ReaderCfg('R-L2-KANAN', 2, 'Sudut Kanan')];
  final kameras = [KameraCfg('CCTV Lantai 1', 1, 'rtsp://user:pass@192.168.1.20/stream'), KameraCfg('CCTV Lantai 2', 2, 'rtsp://user:pass@192.168.1.21/stream')];
  final users = [UserCfg('staff', 'staff'), UserCfg('owner', 'owner'), UserCfg('admin', 'admin')];
  final Map<String, List<Offset>> roi = {};
  void ubah(VoidCallback f) { f(); notifyListeners(); _simpan(); }

  Future<String?> login(String u, String p, {required bool demo, String url = ''}) async {
    try {
      repo = demo ? MockRepo() : ApiRepo(url.replaceAll(RegExp(r'/+$'), ''));
      role = await repo.login(u, p);
      user = u;
      if (repo is MockRepo) await _muatLokal();
      await refresh();
      await muatAdmin();
      _listen();
      notifyListeners();
      return null;
    } catch (e) {
      role = null;
      return 'Gagal masuk: $e';
    }
  }

  Future<void> refresh() async {
    try {
      lokasi = await repo.lokasi();
      meja = await repo.okupansi();
      tren.add(meja.where((e) => e.terisi).length);
      if (tren.length > 30) tren.removeAt(0);
      error = null;
    } catch (e) {
      error = 'Gagal memuat data: $e';
    }
    notifyListeners();
  }

  void _listen() {
    _sub?.cancel();
    online = true;
    void retry() {
      online = false;
      notifyListeners();
      Future.delayed(const Duration(seconds: 5), () { if (role != null) _listen(); });
    }
    _sub = repo.events().listen((_) { online = true; refresh(); }, onError: (_) => retry(), onDone: retry);
  }

  bool get admin => role == Role.admin;

  /// Mode demo: konfigurasi admin disimpan di penyimpanan lokal HP (bukan database server).
  Future<void> _simpan() async {
    if (repo is! MockRepo) return;
    final p = await SharedPreferences.getInstance();
    await p.setString('cfg_admin', jsonEncode({
      'r': [for (final e in readers) [e.id, e.lantai, e.zona]],
      'k': [for (final e in kameras) [e.nama, e.lantai, e.rtsp]],
      'u': [for (final e in users) [e.nama, e.peran]],
      'o': roi.map((k, v) => MapEntry(k, [for (final o in v) [o.dx, o.dy]])),
    }));
  }

  Future<void> _muatLokal() async {
    final s = (await SharedPreferences.getInstance()).getString('cfg_admin');
    if (s == null) return;
    final j = jsonDecode(s);
    readers..clear()..addAll([for (final e in j['r']) ReaderCfg(e[0], e[1], e[2])]);
    kameras..clear()..addAll([for (final e in j['k']) KameraCfg(e[0], e[1], e[2])]);
    users..clear()..addAll([for (final e in j['u']) UserCfg(e[0], e[1])]);
    roi.clear();
    (j['o'] as Map).forEach((k, v) => roi[k] = [for (final t in v) Offset((t[0] as num).toDouble(), (t[1] as num).toDouble())]);
  }

  /// Memuat konfigurasi admin dari database backend (hanya akun admin).
  Future<void> muatAdmin() async {
    if (!admin || repo is! ApiRepo) return;
    try {
      final r = await repo.kirim('GET', '/api/admin/reader') as List;
      final k = await repo.kirim('GET', '/api/admin/kamera') as List;
      final p = await repo.kirim('GET', '/api/admin/pengguna') as List;
      final o = await repo.kirim('GET', '/api/admin/roi') as List;
      readers..clear()..addAll([for (final e in r) ReaderCfg(e['id_reader'], e['lantai'], e['zona'])]);
      kameras..clear()..addAll([for (final e in k) KameraCfg(e['nama'], e['lantai'], '')..id = e['id_kamera']]);
      users..clear()..addAll([for (final e in p) UserCfg(e['nama'], e['peran'])..id = e['id_pengguna']]);
      roi.clear();
      for (final e in o) {
        roi['${e['id_meja']}'] = [for (final t in e['titik']) Offset((t[0] as num).toDouble(), (t[1] as num).toDouble())];
      }
      notifyListeners();
    } catch (e) {
      error = 'Gagal memuat data admin: $e';
      notifyListeners();
    }
  }

  /// Kirim perubahan CRUD ke backend lalu muat ulang agar sama dengan database.
  Future<void> sinkron(String m, String p, [Object? b]) async {
    try {
      await repo.kirim(m, p, b);
      await muatAdmin();
    } catch (e) {
      await muatAdmin();
      error = '$e';
      notifyListeners();
    }
  }

  void logout() {
    _sub?.cancel();
    role = null;
    lokasi = [];
    meja = [];
    tren.clear();
    notifyListeners();
  }
}
