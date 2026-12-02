import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'models.dart';
import 'state.dart';
import 'theme.dart';

class NomorTile extends StatelessWidget {
  final LokasiNomor e;
  const NomorTile(this.e, {super.key});
  @override
  Widget build(BuildContext c) => Kartu(
        padding: const EdgeInsets.all(12),
        onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => DetailScreen(e))),
        child: Row(children: [
          Container(
            width: 52, height: 52, alignment: Alignment.center,
            decoration: BoxDecoration(color: e.tidakTerdeteksi ? Colors.grey.shade300 : karamel.withValues(alpha: .25), borderRadius: BorderRadius.circular(14)),
            child: Text(e.nomor, style: const TextStyle(fontWeight: FontWeight.bold, color: gelap)),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Lantai ${e.lantai} • ${e.zona}', style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(e.tidakTerdeteksi ? 'Terakhir terlihat ${jam(e.diperbarui)}' : 'Sinyal ${kualitas(e.rssi)} • ${lama(e.diperbarui)} lalu', style: const TextStyle(color: Colors.grey, fontSize: 12)),
          ])),
          if (e.tidakTerdeteksi) const Pil('Hilang', merah) else const Icon(Icons.chevron_right, color: Colors.grey),
        ]),
      );
}

class LokasiTab extends StatefulWidget {
  const LokasiTab({super.key});
  @override
  State<LokasiTab> createState() => _LokasiState();
}

class _LokasiState extends State<LokasiTab> {
  String q = '';
  int? lantai;
  @override
  Widget build(BuildContext c) {
    final data = c.watch<AppState>().lokasi;
    final floors = (data.map((e) => e.lantai).toSet().toList()..sort());
    final f = lantai ?? (floors.isEmpty ? 1 : floors.first);
    final hasil = q.isEmpty ? null : data.where((e) => e.nomor.toLowerCase().contains(q.toLowerCase())).toList();
    final zona = <String, List<LokasiNomor>>{};
    for (final e in data.where((e) => e.lantai == f)) {
      zona.putIfAbsent(e.zona, () => []).add(e);
    }
    return ListView(padding: const EdgeInsets.all(16), children: [
      TextField(decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Cari nomor meja, mis. A20'), onChanged: (v) => setState(() => q = v)),
      const SizedBox(height: 12),
      if (hasil != null) ...[
        if (hasil.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Nomor tidak ditemukan'))),
        ...hasil.map((e) => NomorTile(e)),
      ] else ...[
        Wrap(spacing: 8, children: [for (final x in floors) ChoiceChip(label: Text('Lantai $x'), selected: x == f, selectedColor: karamel.withValues(alpha: .4), onSelected: (_) => setState(() => lantai = x))]),
        const SizedBox(height: 12),
        ...zona.entries.map((z) => Kartu(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const Icon(Icons.location_on, color: kopi), const SizedBox(width: 6),
                  Expanded(child: Text(z.key, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: gelap))),
                  Pil('${z.value.length} nomor', kopi),
                ]),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final e in z.value)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => DetailScreen(e))),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(color: e.tidakTerdeteksi ? Colors.grey.shade300 : karamel.withValues(alpha: .25), borderRadius: BorderRadius.circular(12)),
                        child: Text(e.nomor, style: const TextStyle(fontWeight: FontWeight.bold, color: gelap)),
                      ),
                    ),
                ]),
              ]),
            )),
        if (zona.isEmpty) const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('Belum ada nomor di lantai ini'))),
      ],
    ]);
  }
}

class DetailScreen extends StatelessWidget {
  final LokasiNomor e;
  const DetailScreen(this.e, {super.key});
  @override
  Widget build(BuildContext c) => Scaffold(
        appBar: AppBar(title: const Text('Detail nomor meja')),
        body: FutureBuilder<List<RiwayatLokasi>>(
          future: c.read<AppState>().repo.riwayat(e.nomor),
          builder: (c, snap) {
            final r = snap.data ?? <RiwayatLokasi>[];
            return ListView(padding: const EdgeInsets.all(16), children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(gradient: heroGrad, borderRadius: BorderRadius.circular(24)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.nomor, style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.bold)),
                  Text('Lantai ${e.lantai} • ${e.zona}', style: const TextStyle(color: Colors.white, fontSize: 16)),
                  const SizedBox(height: 12),
                  Pil(e.tidakTerdeteksi ? 'Tidak terdeteksi' : 'Terdeteksi', e.tidakTerdeteksi ? Colors.orange.shade200 : Colors.green.shade200),
                  const SizedBox(height: 8),
                  Text('Sinyal ${kualitas(e.rssi)} (${e.rssi} dBm) • diperbarui ${jam(e.diperbarui)}', style: const TextStyle(color: Colors.white70)),
                ]),
              ),
              const Judul('Linimasa perpindahan'),
              if (snap.connectionState != ConnectionState.done) const Center(child: CircularProgressIndicator()),
              if (snap.hasError) Text('Gagal memuat riwayat: ${snap.error}'),
              for (var i = 0; i < r.length; i++)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Column(children: [
                    Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, color: i == 0 ? karamel : Colors.grey.shade400)),
                    if (i < r.length - 1) Container(width: 2, height: 44, color: Colors.grey.shade300),
                  ]),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Lantai ${r[i].lantai} • ${r[i].zona}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${jam(r[i].waktu)} • RSSI ${r[i].rssi} dBm', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                  ])),
                ]),
            ]);
          },
        ),
      );
}
