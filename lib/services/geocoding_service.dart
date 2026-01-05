import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/location.dart';

class GeocodingService {
  static const String _apiKey = 'ceaf64165098c31663741fdb87a26310';

  Future<Location> getLocationByCity(String city) async {
    final url =
        'https://api.openweathermap.org/geo/1.0/direct'
        '?q=$city&limit=1&appid=$_apiKey';

    final response = await http.get(Uri.parse(url));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as List;
      if (data.isEmpty) {
        throw Exception('Không tìm thấy thành phố');
      }

      return Location(
        lat: data[0]['lat'],
        lon: data[0]['lon'],
        city: data[0]['name'],
      );
    } else {
      throw Exception('Lỗi lấy tọa độ');
    }
  }
}
