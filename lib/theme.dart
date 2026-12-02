import 'package:flutter/material.dart';

const cream = Color(0xFFFAF3E8), kopi = Color(0xFF6F4E37), gelap = Color(0xFF3E2A1E), karamel = Color(0xFFC68B59), hijau = Color(0xFF4F8A5B), merah = Color(0xFFC0504D);
const heroGrad = LinearGradient(colors: [gelap, kopi], begin: Alignment.topLeft, end: Alignment.bottomRight);

String _p(int n) => n.toString().padLeft(2, '0');
String jam(DateTime t) => '${_p(t.hour)}:${_p(t.minute)}:${_p(t.second)}';
String lama(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return '${d.inSeconds} dtk';
  if (d.inHours < 1) return '${d.inMinutes} mnt';
  return '${d.inHours} j ${d.inMinutes % 60} mnt';
}

String kualitas(int r) => r > -65 ? 'Kuat' : (r > -75 ? 'Sedang' : 'Lemah');

class Kartu extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  const Kartu({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(16)});
  @override
  Widget build(BuildContext c) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: kopi.withValues(alpha: .08), blurRadius: 12, offset: const Offset(0, 4))]),
        child: Material(color: Colors.transparent, child: InkWell(borderRadius: BorderRadius.circular(20), onTap: onTap, child: Padding(padding: padding, child: child))),
      );
}

class Pil extends StatelessWidget {
  final String t;
  final Color c;
  const Pil(this.t, this.c, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: c.withValues(alpha: .15), borderRadius: BorderRadius.circular(20)),
        child: Text(t, style: TextStyle(color: c, fontWeight: FontWeight.bold, fontSize: 12)),
      );
}

class Judul extends StatelessWidget {
  final String t;
  final Widget? aksi;
  const Judul(this.t, {super.key, this.aksi});
  @override
  Widget build(BuildContext c) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 8),
        child: Row(children: [Expanded(child: Text(t, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: gelap))), if (aksi != null) aksi!]),
      );
}
