
class IotReading {
  final String espName;
  final String bleName;
  final int rssi;
  final double? distance;
  final DateTime? timestamp;

  const IotReading({
    required this.espName,
    required this.bleName,
    required this.rssi,
    this.distance,
    this.timestamp,
  });

  factory IotReading.fromJson(Map<String, dynamic> json) {
    return IotReading(
      espName: (json['esp_name'] ?? json['esp'] ?? '').toString(),
      bleName: (json['ble_name'] ?? json['tag'] ?? '').toString(),
      rssi: (json['rssi'] as num).toInt(),
      distance: json['distance'] == null
          ? null
          : (json['distance'] as num).toDouble(),
      timestamp: json['timestamp'] == null
          ? null
          : DateTime.tryParse(json['timestamp'].toString()),
    );
  }
}
