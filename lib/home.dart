
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'admin.dart';
import 'api.dart';
import 'lokasi.dart';
import 'meja.dart';
import 'models.dart';
import 'state.dart';
import 'theme.dart';
import 'services/screens/iot_monitoring_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginState();
}

class _LoginState extends State<LoginScreen> {
  final u = TextEditingController(text: 'karyawan');
  final p = TextEditingController(text: 'demo');
  final url = TextEditingController(
    text: 'http://192.168.1.10:8000',
  );

  bool demo = true, busy = false;
  String? err;

  Future<void> _go() async {
    setState(() {
      busy = true;
      err = null;
    });

    final e = await context.read<AppState>().login(
      u.text.trim(),
      p.text,
      demo: demo,
      url: url.text.trim(),
    );

    if (mounted) {
      setState(() {
        busy = false;
        err = e;
      });
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    body: SingleChildScrollView(
      child: Column(
        children: [
          Container(
            height: 280,
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: heroGrad,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(40),
              ),
            ),
            child: const SafeArea(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.coffee, size: 72, color: karamel),
                  SizedBox(height: 8),
                  Text(
                    'Merci Cafe',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Monitoring meja & nomor meja',
                    style: TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                TextField(
                  controller: u,
                  decoration: const InputDecoration(
                    labelText: 'Pengguna',
                    prefixIcon: Icon(Icons.person),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: p,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Kata sandi',
                    prefixIcon: Icon(Icons.lock),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: kopi,
                  title: const Text('Mode demo'),
                  subtitle: const Text(
                    'karyawan / admin • sandi: demo',
                  ),
                  value: demo,
                  onChanged: (v) => setState(() => demo = v),
                ),
                if (!demo)
                  TextField(
                    controller: url,
                    decoration: const InputDecoration(
                      labelText: 'URL backend',
                      prefixIcon: Icon(Icons.dns),
                    ),
                  ),
                if (err != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      err!,
                      style: const TextStyle(color: merah),
                    ),
                  ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: busy ? null : _go,
                    child: Text(
                      busy ? 'Memproses...' : 'Masuk',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeState();
}

class _HomeState extends State<HomeScreen> {
  int i = 0;

  @override
  Widget build(BuildContext c) {
    final s = c.watch<AppState>();

    final tabs = <(String, IconData, Widget)>[
      ('Beranda', Icons.home_rounded, const BerandaTab()),
      ('Lokasi', Icons.place_rounded, const LokasiTab()),
      ('Meja', Icons.table_restaurant_rounded, const MejaTab()),
      ('IoT', Icons.sensors_rounded, const IotMonitoringScreen()),
      ('Rekap', Icons.bar_chart_rounded, const RekapTab()),
      if (s.role == Role.admin)
        ('Admin', Icons.settings_rounded, const AdminTab()),
    ];

    if (i >= tabs.length) i = 0;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.coffee, color: kopi),
            SizedBox(width: 8),
            Text(
              'Merci Cafe',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          Pil(
            s.repo is MockRepo ? 'Demo' : 'Database',
            s.repo is MockRepo ? karamel : kopi,
          ),
          const SizedBox(width: 6),
          Pil(
            s.online ? '● Live' : '● Terputus',
            s.online ? hijau : merah,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: s.refresh,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: s.logout,
          ),
        ],
      ),
      body: Column(
        children: [
          if (s.error != null)
            MaterialBanner(
              content: Text(s.error!),
              actions: [
                TextButton(
                  onPressed: s.refresh,
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          Expanded(child: tabs[i].$3),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: i,
        onDestinationSelected: (v) {
          setState(() => i = v);
        },
        destinations: [
          for (final t in tabs)
            NavigationDestination(
              icon: Icon(t.$2),
              label: t.$1,
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String l, v;
  final IconData ic;
  final Color col;

  const _Stat(this.l, this.v, this.ic, this.col);

  @override
  Widget build(BuildContext c) => Kartu(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(ic, color: col),
        const SizedBox(height: 8),
        Text(
          v,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: gelap,
          ),
        ),
        Text(
          l,
          style: const TextStyle(
            fontSize: 12,
            color: Colors.grey,
          ),
        ),
      ],
    ),
  );
}

class BerandaTab extends StatelessWidget {
  const BerandaTab({super.key});

  @override
  Widget build(BuildContext c) {
    final s = c.watch<AppState>();

    final total = s.meja.length;
    final terisi = s.meja.where((e) => e.terisi).length;
    final pct = total == 0 ? 0 : (terisi * 100 / total).round();

    final hilang = s.lokasi.where((e) => e.tidakTerdeteksi).toList();

    final baru = ([...s.lokasi]
      ..sort((a, b) => b.diperbarui.compareTo(a.diperbarui)))
      .take(4);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Halo, ${s.user} ☕ (${s.admin ? "Admin" : "Karyawan"})',
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: gelap,
          ),
        ),
        const Text(
          'Ringkasan kondisi cafe saat ini',
          style: TextStyle(color: Colors.grey),
        ),
        const SizedBox(height: 16),

        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: heroGrad,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Okupansi meja',
                style: TextStyle(color: Colors.white70),
              ),
              Text(
                '$pct%',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                ),
              ),
              LinearProgressIndicator(
                value: pct / 100,
                minHeight: 8,
                backgroundColor: Colors.white24,
                color: karamel,
                borderRadius: BorderRadius.circular(8),
              ),
              const SizedBox(height: 8),
              Text(
                '$terisi dari $total meja terisi',
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: _Stat(
                'Meja kosong',
                '${total - terisi}',
                Icons.event_seat,
                hijau,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Stat(
                'Nomor terlacak',
                '${s.lokasi.length}',
                Icons.sell,
                karamel,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _Stat(
                'Tidak terdeteksi',
                '${hilang.length}',
                Icons.signal_wifi_off,
                merah,
              ),
            ),
          ],
        ),

        const Judul('Perlu perhatian'),

        if (hilang.isEmpty)
          const Kartu(
            child: Text('Semua nomor meja terdeteksi 👍'),
          )
        else
          ...hilang.map((e) => NomorTile(e)),

        const Judul('Aktivitas terbaru'),

        ...baru.map((e) => NomorTile(e)),
      ],
    );
  }
}
