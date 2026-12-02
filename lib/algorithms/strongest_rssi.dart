
import '../models/iot_reading.dart';

class StrongestRssi {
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

  static Map<String, IotReading> calculate(
    List<IotReading> readings,
  ) {
    final Map<String, IotReading> result = {};

    for (final reading in readings) {
      if (!espNames.contains(reading.espName) ||
          !bleNames.contains(reading.bleName)) {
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
