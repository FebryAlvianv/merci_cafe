import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'api.dart';
import 'state.dart';
import 'theme.dart';

Future<List<String>?> _form(BuildContext c, String judul, List<String> label, [List<String>? awal]) {
  final cs = [for (var i = 0; i < label.length; i++) TextEditingController(text: awal != null && i < awal.length ? awal[i] : '')];
  return showDialog<List<String>>(
    context: c,
    builder: (d) => AlertDialog(
      title: Text(judul),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [for (var i = 0; i < label.length; i++) Padding(padding: const EdgeInsets.only(top: 8), child: TextField(controller: cs[i], decoration: InputDecoration(labelText: label[i])))])),
      actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')), FilledButton(onPressed: () => Navigator.pop(d, [for (final x in cs) x.text.trim()]), child: const Text('Simpan'))],
    ),
  );
}

class _Daftar extends StatelessWidget {
  final String judul;
  final int n;
  final String Function(int) nama, sub;
  final VoidCallback onAdd;
  final void Function(int) onDel;
  final Widget? Function(int)? aksi;
  final void Function(int)? onEdit;
  const _Daftar({required this.judul, required this.n, required this.nama, required this.sub, required this.onAdd, required this.onDel, this.aksi, this.onEdit});
  @override
  Widget build(BuildContext c) => ListView(padding: const EdgeInsets.all(16), children: [
        Judul(judul, aksi: FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: const Text('Tambah'), style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8)))),
        for (var i = 0; i < n; i++)
          Kartu(padding: const EdgeInsets.all(12), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(nama(i), style: const TextStyle(fontWeight: FontWeight.bold)), Text(sub(i), style: const TextStyle(color: Colors.grey, fontSize: 12))])),
            if (aksi?.call(i) != null) aksi!(i)!,
            if (onEdit != null) IconButton(icon: const Icon(Icons.edit_outlined, color: kopi), onPressed: () => onEdit!(i)),
            IconButton(icon: const Icon(Icons.delete_outline, color: merah), onPressed: () => onDel(i)),
          ])),
      ]);
}

class AdminTab extends StatelessWidget {
  const AdminTab({super.key});
  @override
  Widget build(BuildContext c) {
    final s = c.watch<AppState>();
    int lt(String x) => int.tryParse(x) ?? 1;
    return DefaultTabController(
      length: 3,
      child: Column(children: [
        if (s.repo is MockRepo)
          Container(
            width: double.infinity, margin: const EdgeInsets.fromLTRB(16, 12, 16, 0), padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: karamel.withValues(alpha: .2), borderRadius: BorderRadius.circular(12)),
            child: const Text('Mode demo: perubahan hanya tersimpan di HP ini, bukan di database server. Keluar lalu masuk tanpa Mode demo (isi URL backend) untuk memakai database.', style: TextStyle(fontSize: 12)),
          ),
        const TabBar(labelColor: kopi, indicatorColor: kopi, tabs: [Tab(text: 'Reader'), Tab(text: 'Kamera & ROI'), Tab(text: 'Pengguna')]),
        Expanded(child: TabBarView(children: [
          _Daftar(
            judul: 'Reader & zona', n: s.readers.length, nama: (i) => s.readers[i].id, sub: (i) => 'Lantai ${s.readers[i].lantai} • ${s.readers[i].zona}',
            onAdd: () async {
              final v = await _form(c, 'Tambah reader', ['ID reader', 'Lantai', 'Nama zona']);
              if (v != null && v[0].isNotEmpty) {
                s.ubah(() => s.readers.add(ReaderCfg(v[0], lt(v[1]), v[2])));
                s.sinkron('POST', '/api/admin/reader', {'id_reader': v[0], 'nama': v[0], 'lantai': lt(v[1]), 'zona': v[2]});
              }
            },
            onDel: (i) { final id = s.readers[i].id; s.ubah(() => s.readers.removeAt(i)); s.sinkron('DELETE', '/api/admin/reader/$id'); },
            onEdit: (i) async {
              final r = s.readers[i];
              final v = await _form(c, 'Ubah ${r.id}', ['Lantai', 'Nama zona'], ['${r.lantai}', r.zona]);
              if (v != null) {
                s.ubah(() { r.lantai = lt(v[0]); r.zona = v[1]; });
                s.sinkron('PUT', '/api/admin/reader/${r.id}', {'lantai': lt(v[0]), 'zona': v[1]});
              }
            },
          ),
          _Daftar(
            judul: 'Kamera CCTV', n: s.kameras.length, nama: (i) => s.kameras[i].nama, sub: (i) => 'Lantai ${s.kameras[i].lantai} • rtsp://••••••••',
            onAdd: () async {
              final v = await _form(c, 'Tambah kamera', ['Nama kamera', 'Lantai', 'Alamat RTSP']);
              if (v != null && v[0].isNotEmpty) {
                s.ubah(() => s.kameras.add(KameraCfg(v[0], lt(v[1]), v[2])));
                s.sinkron('POST', '/api/admin/kamera', {'nama': v[0], 'lantai': lt(v[1]), 'alamat_rtsp': v[2]});
              }
            },
            onDel: (i) { final id = s.kameras[i].id; s.ubah(() => s.kameras.removeAt(i)); s.sinkron('DELETE', '/api/admin/kamera/$id'); },
            onEdit: (i) async {
              final k = s.kameras[i];
              final v = await _form(c, 'Ubah kamera', ['Nama kamera', 'Lantai', 'Alamat RTSP baru (kosongkan jika tetap)'], [k.nama, '${k.lantai}', '']);
              if (v != null && v[0].isNotEmpty) {
                s.ubah(() { k.nama = v[0]; k.lantai = lt(v[1]); if (v[2].isNotEmpty) k.rtsp = v[2]; });
                s.sinkron('PUT', '/api/admin/kamera/${k.id}', {'nama': v[0], 'lantai': lt(v[1]), if (v[2].isNotEmpty) 'alamat_rtsp': v[2]});
              }
            },
            aksi: (i) => TextButton(onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => RoiScreen(s.kameras[i]))), child: const Text('Atur ROI')),
          ),
          _Daftar(
            judul: 'Pengguna', n: s.users.length, nama: (i) => s.users[i].nama, sub: (i) => 'Peran: ${s.users[i].peran}',
            onAdd: () async {
              final v = await _form(c, 'Tambah pengguna', ['Nama', 'Peran (karyawan/admin)', 'Kata sandi']);
              if (v != null && v[0].isNotEmpty) {
                final peran = ['karyawan', 'admin'].contains(v[1]) ? v[1] : 'karyawan';
                s.ubah(() => s.users.add(UserCfg(v[0], peran)));
                s.sinkron('POST', '/api/admin/pengguna', {'nama': v[0], 'peran': peran, 'kata_sandi': v[2]});
              }
            },
            onDel: (i) { final id = s.users[i].id; s.ubah(() => s.users.removeAt(i)); s.sinkron('DELETE', '/api/admin/pengguna/$id'); },
            onEdit: (i) async {
              final u = s.users[i];
              final v = await _form(c, 'Ubah pengguna', ['Nama', 'Peran (karyawan/admin)', 'Kata sandi baru (opsional)'], [u.nama, u.peran, '']);
              if (v != null && v[0].isNotEmpty) {
                final peran = ['karyawan', 'admin'].contains(v[1]) ? v[1] : u.peran;
                s.ubah(() { u.nama = v[0]; u.peran = peran; });
                s.sinkron('PUT', '/api/admin/pengguna/${u.id}', {'nama': v[0], 'peran': peran, if (v[2].isNotEmpty) 'kata_sandi': v[2]});
              }
            },
          ),
        ])),
      ]),
    );
  }
}

class _RoiPainter extends CustomPainter {
  final List<Offset> pts;
  final Iterable<List<Offset>> lain;
  _RoiPainter(this.pts, this.lain);
  Path _path(List<Offset> p, Size s) => Path()..addPolygon([for (final o in p) Offset(o.dx * s.width, o.dy * s.height)], true);
  @override
  void paint(Canvas cv, Size s) {
    for (final p in lain) {
      if (p.length > 2) cv.drawPath(_path(p, s), Paint()..color = Colors.white54..style = PaintingStyle.stroke..strokeWidth = 1.5);
    }
    if (pts.length > 2) {
      cv.drawPath(_path(pts, s), Paint()..color = karamel.withValues(alpha: .4));
      cv.drawPath(_path(pts, s), Paint()..color = karamel..style = PaintingStyle.stroke..strokeWidth = 2);
    }
    for (final o in pts) {
      cv.drawCircle(Offset(o.dx * s.width, o.dy * s.height), 5, Paint()..color = Colors.white);
    }
  }
  @override
  bool shouldRepaint(_RoiPainter o) => true;
}

class RoiScreen extends StatefulWidget {
  final KameraCfg k;
  const RoiScreen(this.k, {super.key});
  @override
  State<RoiScreen> createState() => _RoiState();
}

class _RoiState extends State<RoiScreen> {
  String? id;
  List<Offset> pts = [];
  bool init = false;
  @override
  Widget build(BuildContext c) {
    final s = c.watch<AppState>();
    final meja = s.meja.where((e) => e.lantai == widget.k.lantai).toList();
    if (!init && meja.isNotEmpty) { id = meja.first.id; pts = [...?s.roi[id]]; init = true; }
    return Scaffold(
      appBar: AppBar(title: Text('ROI • ${widget.k.nama}')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        DropdownButtonFormField<String>(
          initialValue: id, decoration: const InputDecoration(labelText: 'Meja yang digambar'),
          items: [for (final e in meja) DropdownMenuItem(value: e.id, child: Text(e.nama))],
          onChanged: (v) => setState(() { id = v; pts = [...?s.roi[v]]; }),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: LayoutBuilder(builder: (_, b) => GestureDetector(
              onTapDown: (d) => setState(() => pts.add(Offset(d.localPosition.dx / b.maxWidth, d.localPosition.dy / b.maxHeight))),
              child: CustomPaint(
                foregroundPainter: _RoiPainter(pts, s.roi.entries.where((e) => e.key != id).map((e) => e.value)),
                child: Container(color: const Color(0xFF2B2B2B), alignment: Alignment.center, child: const Text('Cuplikan kamera (placeholder)\nKetuk untuk menaruh titik poligon', textAlign: TextAlign.center, style: TextStyle(color: Colors.white38))),
              ),
            )),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: pts.isEmpty ? null : () => setState(() => pts.removeLast()), child: const Text('Urungkan'))), const SizedBox(width: 8),
          Expanded(child: OutlinedButton(onPressed: () => setState(() => pts = []), child: const Text('Reset'))), const SizedBox(width: 8),
          Expanded(child: FilledButton(onPressed: id == null || pts.length < 3 ? null : () { s.ubah(() => s.roi[id!] = [...pts]); s.sinkron('PUT', '/api/admin/roi/$id', {'id_kamera': widget.k.id, 'titik': [for (final o in pts) [o.dx, o.dy]]}); ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: Text('ROI tersimpan'))); }, child: const Text('Simpan'))),
        ]),
        const SizedBox(height: 8),
        const Text('Minimal 3 titik. ROI tersimpan lokal di aplikasi; pengiriman ke backend memerlukan endpoint /api/admin/roi.', style: TextStyle(color: Colors.grey, fontSize: 12)),
      ]),
    );
  }
}
