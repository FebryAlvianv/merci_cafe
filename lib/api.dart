import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'models.dart';

abstract class Repo {
  Future<Role> login(String user, String pass);
  Future<List<LokasiNomor>> lokasi();
  Future<List<RiwayatLokasi>> riwayat(String nomor);
  Future<List<MejaFisik>> okupansi();
  Stream<void> events(); // SSE /api/stream
  Future<dynamic> kirim(String metode, String path, [Object? body]); // CRUD admin
}

/// Backend sungguhan sesuai bab 7 (GET /api/lokasi, /api/lokasi/{nomor}/riwayat, /api/okupansi, /api/stream).
class ApiRepo implements Repo {
  final String base;
  String? _token;
  ApiRepo(this.base);
  Map<String, String> get _h => {'Content-Type': 'application/json', if (_token != null) 'Authorization': 'Bearer $_token'};

  Future<dynamic> _get(String p) async {
    final r = await http.get(Uri.parse('$base$p'), headers: _h).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) throw Exception('HTTP ${r.statusCode}');
    return jsonDecode(r.body);
  }

  @override
  Future<Role> login(String user, String pass) async {
    // Asumsi: POST /api/login -> {"token": "...", "peran": "staff|owner|admin"}
    final r = await http.post(Uri.parse('$base/api/login'), headers: _h, body: jsonEncode({'username': user, 'password': pass}));
    if (r.statusCode != 200) throw Exception('Login ditolak (${r.statusCode})');
    final j = jsonDecode(r.body);
    _token = j['token'];
    return Role.values.firstWhere((e) => e.name == j['peran'], orElse: () => Role.karyawan);
  }

  @override
  Future<List<LokasiNomor>> lokasi() async => [for (final e in await _get('/api/lokasi')) LokasiNomor.fromJson(e)];
  @override
  Future<List<RiwayatLokasi>> riwayat(String n) async => [for (final e in await _get('/api/lokasi/$n/riwayat')) RiwayatLokasi.fromJson(e)];
  @override
  Future<List<MejaFisik>> okupansi() async => [for (final e in await _get('/api/okupansi')) MejaFisik.fromJson(e)];

  @override
  Future<dynamic> kirim(String m, String p, [Object? body]) async {
    final req = http.Request(m, Uri.parse('$base$p'))..headers.addAll(_h);
    if (body != null) req.body = jsonEncode(body);
    final r = await http.Response.fromStream(await req.send());
    if (r.statusCode == 403) throw Exception('Akses ditolak: hanya admin');
    if (r.statusCode >= 300) throw Exception('HTTP ${r.statusCode}: ${r.body}');
    return r.body.isEmpty ? null : jsonDecode(r.body);
  }

  @override
  Stream<void> events() async* {
    final c = http.Client();
    try {
      final req = http.Request('GET', Uri.parse('$base/api/stream'))..headers.addAll({..._h, 'Accept': 'text/event-stream'});
      final res = await c.send(req);
      await for (final line in res.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (line.startsWith('data:')) yield null;
      }
    } finally {
      c.close();
    }
  }
}

/// Mode demo: simulasi reader & CCTV agar aplikasi bisa dicoba tanpa backend.
class MockRepo implements Repo {
  final _rnd = Random();
  final _ctl = StreamController<void>.broadcast();
  static const _zona = [('R-L1-JENDELA', 1, 'Dekat Jendela'), ('R-L1-KASIR', 1, 'Dekat Kasir'), ('R-L2-KIRI', 2, 'Sudut Kiri'), ('R-L2-KANAN', 2, 'Sudut Kanan')];
  final Map<String, LokasiNomor> _lok = {};
  final Map<String, List<RiwayatLokasi>> _riw = {};
  final List<MejaFisik> _meja = [];

  MockRepo() {
    const nomor = ['A20', 'A21', 'A22', 'A25', 'A28', 'A30', 'A31', 'A32', 'A33'];
    for (var i = 0; i < nomor.length; i++) {
      _pindah(nomor[i], _zona[i % 4]);
    }
    for (var i = 1; i <= 8; i++) {
      _meja.add(MejaFisik(id: 'M$i', nama: 'Meja $i', lantai: i <= 4 ? 1 : 2, kapasitas: i.isEven ? 4 : 2,
          terisi: _rnd.nextBool(), diperbarui: DateTime.now().subtract(Duration(minutes: _rnd.nextInt(90)))));
    }
    Timer.periodic(const Duration(seconds: 5), (_) {
      if (_rnd.nextBool()) {
        final n = _lok.keys.elementAt(_rnd.nextInt(_lok.length));
        _pindah(n, _zona[_rnd.nextInt(_zona.length)]);
      } else {
        final i = _rnd.nextInt(_meja.length), m = _meja[i];
        _meja[i] = MejaFisik(id: m.id, nama: m.nama, lantai: m.lantai, kapasitas: m.kapasitas, terisi: !m.terisi, diperbarui: DateTime.now());
      }
      _ctl.add(null);
    });
  }

  void _pindah(String n, (String, int, String) z) {
    final rssi = -(55 + _rnd.nextInt(25));
    final now = DateTime.now();
    _lok[n] = LokasiNomor(nomor: n, readerId: z.$1, zona: z.$3, lantai: z.$2, rssi: rssi, diperbarui: now);
    (_riw[n] ??= []).insert(0, RiwayatLokasi(lantai: z.$2, zona: z.$3, rssi: rssi, waktu: now));
  }

  @override
  Future<Role> login(String u, String p) async {
    if (p != 'demo') throw Exception('Kata sandi demo: demo');
    return Role.values.firstWhere((e) => e.name == u, orElse: () => throw Exception('Gunakan user: karyawan / admin'));
  }

  @override
  Future<List<LokasiNomor>> lokasi() async => _lok.values.toList();
  @override
  Future<List<RiwayatLokasi>> riwayat(String n) async => _riw[n] ?? [];
  @override
  Future<List<MejaFisik>> okupansi() async => List.of(_meja);
  @override
  Stream<void> events() => _ctl.stream;
  @override
  Future<dynamic> kirim(String m, String p, [Object? body]) async => null;
}
