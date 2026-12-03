
import '../models/iot_reading.dart';

class StrongestRssi {
  static const espNames = [
    'R-L1-JENDELA',
    'R-L1-KASIR',
    'R-L2-KIRI',
    'R-L2-KANAN',
  ];

  static const bleNames = [
    'A20',
    'A21',
    'A22',
    'A25',
    'A28',
    'A30',
    'A31',
    'A32',
    'A33',
  ];

  static Map<String, IotReading> calculate(
    List<IotReading> readings,
  ) {
    final Map<String, IotReading> result = {};

    for (final reading in readings) {
      if (!bleNames.contains(reading.bleName)) {
        continue;
      }

      final previous = result[reading.bleName];

      if (previous == null || reading.rssi > previous.rssi) {
        result[reading.bleName] = reading;
      }
    }

    return result;
  }
}
