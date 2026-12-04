
import '../models/iot_reading.dart';

class StrongestRssi {
  static const freshnessWindow = Duration(seconds: 60);

  static const espNames = [
    'L-LT1',
    'R-LT1',
    'L-LT2',
    'R-LT2',
  ];

  static const bleNames = [
    'AA20',
    'AA25',
    'BB10',
  ];

  static bool isFresh(IotReading reading, {DateTime? now}) {
    final timestamp = reading.timestamp;
    return timestamp != null &&
        (now ?? DateTime.now()).difference(timestamp) <= freshnessWindow;
  }

  static Map<String, IotReading> calculate(
    List<IotReading> readings, {
    DateTime? now,
  }) {
    final Map<String, IotReading> result = {};
    final checkedAt = now ?? DateTime.now();

    for (final reading in readings) {
      if (!isFresh(reading, now: checkedAt)) continue;

      final previous = result[reading.bleName];

      if (previous == null || reading.rssi > previous.rssi) {
        result[reading.bleName] = reading;
      }
    }

    return result;
  }
}
