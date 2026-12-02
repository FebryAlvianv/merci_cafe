
import 'dart:convert';
import 'package:http/http.dart' as http;

import '../models/iot_reading.dart';

class IotReceiverService {
  static const String baseUrl = String.fromEnvironment(
    'IOT_API_URL',
    defaultValue: 'https://GANTI-DENGAN-DOMAIN-RAILWAY',
  );

  static const String endpoint = '/GANTI-ENDPOINT-GET';

  Future<List<IotReading>> fetchReadings() async {
    final uri = Uri.parse('$baseUrl$endpoint');

    final response = await http.get(
      uri,
      headers: {
        'Accept': 'application/json',
      },
    ).timeout(const Duration(seconds: 10));

    if (response.statusCode != 200) {
      throw Exception(
        'Server error: HTTP ${response.statusCode}',
      );
    }

    final decoded = jsonDecode(response.body);

    final List<dynamic> data = decoded is List
        ? decoded
        : decoded['readings'] as List<dynamic>;

    return data
        .whereType<Map<String, dynamic>>()
        .map(IotReading.fromJson)
        .toList();
  }
}
