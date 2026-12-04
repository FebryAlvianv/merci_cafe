
import '../api.dart';
import '../models/iot_reading.dart';

class IotReceiverService {
  final Repo repo;
  IotReceiverService(this.repo);

  Future<List<IotReading>> fetchReadings() async {
    final lokasi = await repo.lokasi();
    return [
      for (final e in lokasi)
        if (!e.tidakTerdeteksi)
          IotReading(
            espName: e.readerId,
            bleName: e.nomor,
            rssi: e.rssi,
            timestamp: e.diperbarui,
          ),
    ];
  }
}
