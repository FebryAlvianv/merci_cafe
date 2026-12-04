import 'package:flutter_test/flutter_test.dart';
import 'package:merci_monitor/algorithms/strongest_rssi.dart';
import 'package:merci_monitor/models/iot_reading.dart';

void main() {
  group('StrongestRssi.calculate', () {
    final now = DateTime(2026, 12, 4, 9);

    IotReading reading(DateTime? timestamp, int rssi) => IotReading(
          espName: 'L-LT1',
          bleName: 'AA20',
          rssi: rssi,
          timestamp: timestamp,
        );

    test('ignores readings older than the 60-second detection window', () {
      final result = StrongestRssi.calculate(
        [reading(now.subtract(const Duration(seconds: 61)), -40)],
        now: now,
      );

      expect(result, isEmpty);
    });

    test(
        'includes readings at the freshness boundary and excludes unknown time',
        () {
      final result = StrongestRssi.calculate(
        [
          reading(now.subtract(const Duration(seconds: 60)), -70),
          reading(null, -40),
        ],
        now: now,
      );

      expect(result['AA20']?.rssi, -70);
    });
  });
}
