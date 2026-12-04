
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/iot_reading.dart';
import '../../state.dart';
import '../iot_receiver_service.dart';
import '../../algorithms/strongest_rssi.dart';

class IotMonitoringScreen extends StatefulWidget {
  const IotMonitoringScreen({super.key});

  @override
  State<IotMonitoringScreen> createState() =>
      _IotMonitoringScreenState();
}

class _IotMonitoringScreenState
    extends State<IotMonitoringScreen> {
  Timer? timer;
  bool loading = true;
  bool fetching = false;
  String? error;
  DateTime? lastUpdated;

  List<IotReading> readings = [];

  Map<String, IotReading> strongest = {};

  @override
  void initState() {
    super.initState();
    loadData();

    timer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => loadData(),
    );
  }

  Future<void> loadData() async {
    if (fetching) return;

    fetching = true;

    try {
      final service = IotReceiverService(context.read<AppState>().repo);
      final data = await service.fetchReadings();

      if (!mounted) return;

      setState(() {
        readings = data;
        strongest = StrongestRssi.calculate(data);
        error = null;
        lastUpdated = DateTime.now();
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;

      final now = DateTime.now();
      setState(() {
        readings = readings
            .where((reading) => StrongestRssi.isFresh(reading, now: now))
            .toList();
        strongest = StrongestRssi.calculate(readings, now: now);
        error = e.toString();
        loading = false;
      });
    } finally {
      fetching = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Widget buildTagCard(String tag) {
    final result = strongest[tag];

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.bluetooth,
                  color: Colors.blue,
                ),
                const SizedBox(width: 10),
                Text(
                  tag,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Icon(
                  result == null
                      ? Icons.signal_wifi_off
                      : Icons.check_circle,
                  color: result == null
                      ? Colors.red
                      : Colors.green,
                ),
              ],
            ),
            const Divider(height: 24),

            if (result == null) ...[
              const Text(
                'BELUM TERDETEKSI',
                style: TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              const Text('Lokasi: Tidak diketahui'),
            ] else ...[
              Text(
                'ESP32 Terkuat: ${result.espName}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text('RSSI: ${result.rssi} dBm'),
              const SizedBox(height: 8),
              Text(
                'Estimasi Jarak: ${result.distance == null ? "Tidak tersedia" : "${result.distance!.toStringAsFixed(2)} meter"}',
              ),
              const SizedBox(height: 8),
              const Text(
                'TERDETEKSI',
                style: TextStyle(
                  color: Colors.green,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('IoT BLE Monitoring'),
        actions: [
          IconButton(
            onPressed: loadData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: loading
          ? const Center(
              child: CircularProgressIndicator(),
            )
          : RefreshIndicator(
              onRefresh: loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Card(
                    color: Colors.blue.shade50,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'MERCI CAFE',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            error == null
                                ? 'Koneksi server aktif'
                                : 'Koneksi server bermasalah',
                          ),

                          Text(
                            strongest.isEmpty
                                ? 'Tidak ada pembacaan BLE dalam 60 detik terakhir'
                                : 'Pembacaan BLE terbaru: ${strongest.length} tag',
                          ),
                          if (lastUpdated != null)
                            Text(
                              'Update: ${lastUpdated!.hour.toString().padLeft(2, '0')}:${lastUpdated!.minute.toString().padLeft(2, '0')}:${lastUpdated!.second.toString().padLeft(2, '0')}',
                            ),
                          if (error != null)
                            Text(
                              error!,
                              style: const TextStyle(
                                color: Colors.red,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  const Text(
                    'STRONGEST RSSI DETECTION',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 12),

                  ...<String>{
                    ...StrongestRssi.bleNames,
                    ...strongest.keys,
                  }.map(
                    (tag) => buildTagCard(tag),
                  ),

                  const SizedBox(height: 12),

                  Text(
                    'Total pembacaan: ${readings.length}',
                  ),
                  Text('Reader: ${StrongestRssi.espNames.join(", ")}'),
                ],
              ),
            ),
    );
  }
}
