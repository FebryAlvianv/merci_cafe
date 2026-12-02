import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'state.dart';
import 'theme.dart';

class MejaTab extends StatefulWidget {
  const MejaTab({super.key});
  @override
  State<MejaTab> createState() => _MejaState();
}

class _MejaState extends State<MejaTab> {
  String f = 'Semua';
  @override
  Widget build(BuildContext c) {
    final all = c.watch<AppState>().meja;
    final floors = (all.map((e) => e.lantai).toSet().toList()..sort());
    final chips = ['Semua', for (final x in floors) 'Lantai $x', 'Kosong', 'Terisi'];
    final m = all.where((e) => f == 'Semua' || (f == 'Kosong' && !e.terisi) || (f == 'Terisi' && e.terisi) || f == 'Lantai ${e.lantai}').toList();
    return Column(children: [
      SizedBox(
        height: 56,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.all(12), children: [
          for (final x in chips) Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(label: Text(x), selected: f == x, selectedColor: karamel.withValues(alpha: .4), onSelected: (_) => setState(() => f = x))),
        ]),
      ),
      Expanded(
        child: m.isEmpty
            ? const Center(child: Text('Tidak ada meja'))
            : GridView.builder(
                padding: const EdgeInsets.all(16),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 0, childAspectRatio: 1.05),
                itemCount: m.length,
                itemBuilder: (_, i) {
                  final e = m[i];
                  final col = e.terisi ? merah : hijau;
                  return Kartu(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [Icon(Icons.table_restaurant, color: col, size: 30), const Spacer(), Pil(e.terisi ? 'TERISI' : 'KOSONG', col)]),
                      const Spacer(),
                      Text(e.nama, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: gelap)),
                      Text('Lantai ${e.lantai} • ${e.kapasitas} kursi', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                      Text('${e.terisi ? "Terisi" : "Kosong"} ${lama(e.diperbarui)}', style: TextStyle(color: col, fontSize: 12, fontWeight: FontWeight.w600)),
                    ]),
                  );
                },
              ),
      ),
    ]);
  }
}

class _TrenPainter extends CustomPainter {
  final List<int> d;
  final int maks;
  _TrenPainter(this.d, this.maks);
  @override
  void paint(Canvas cv, Size s) {
    if (d.isEmpty || maks == 0) return;
    final w = s.width / d.length;
    for (var i = 0; i < d.length; i++) {
      final h = d[i] / maks * s.height;
      cv.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(i * w + 2, s.height - h, w - 4, h), const Radius.circular(4)), Paint()..color = i == d.length - 1 ? kopi : karamel);
    }
  }
  @override
  bool shouldRepaint(_TrenPainter o) => true;
}

class RekapTab extends StatelessWidget {
  const RekapTab({super.key});
  @override
  Widget build(BuildContext c) {
    final s = c.watch<AppState>();
    final m = s.meja;
    final terisi = m.where((e) => e.terisi).toList()..sort((a, b) => a.diperbarui.compareTo(b.diperbarui));
    final pct = m.isEmpty ? 0 : (terisi.length * 100 / m.length).round();
    final floors = (m.map((e) => e.lantai).toSet().toList()..sort());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(gradient: heroGrad, borderRadius: BorderRadius.circular(24)),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Okupansi saat ini', style: TextStyle(color: Colors.white70)),
            Text('$pct%', style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.bold)),
          ])),
          Text('${terisi.length}/${m.length}\nmeja terisi', textAlign: TextAlign.right, style: const TextStyle(color: Colors.white70)),
        ]),
      ),
      const Judul('Tren sesi ini'),
      Kartu(child: Column(children: [
        SizedBox(height: 120, width: double.infinity, child: CustomPaint(painter: _TrenPainter(s.tren, m.length))),
        const SizedBox(height: 8),
        const Text('Setiap batang = jumlah meja terisi pada satu pembaruan', style: TextStyle(color: Colors.grey, fontSize: 12)),
      ])),
      const Judul('Per lantai'),
      for (final x in floors)
        Builder(builder: (_) {
          final mm = m.where((e) => e.lantai == x), t = mm.where((e) => e.terisi).length;
          return Kartu(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Lantai $x • $t/${mm.length} terisi', style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            LinearProgressIndicator(value: mm.isEmpty ? 0 : t / mm.length, minHeight: 8, color: karamel, backgroundColor: cream, borderRadius: BorderRadius.circular(8)),
          ]));
        }),
      const Judul('Meja terisi terlama'),
      for (final e in terisi) Kartu(padding: const EdgeInsets.all(12), child: Row(children: [const Icon(Icons.timer, color: merah), const SizedBox(width: 12), Expanded(child: Text('${e.nama} • Lantai ${e.lantai}')), Text(lama(e.diperbarui), style: const TextStyle(fontWeight: FontWeight.bold))])),
    ]);
  }
}
