import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/location.dart';

class CurrentWeatherService {
  static const String _apiKey = 'ceaf64165098c31663741fdb87a26310';

  Future<Map<String, dynamic>> getCurrentWeather(Location location) async {
    final url =
        'https://api.openweathermap.org/data/2.5/weather'
        '?lat=${location.lat}'
        '&lon=${location.lon}'
        '&appid=$_apiKey'
        '&units=metric'
        '&lang=vi';

    final response = await http.get(Uri.parse(url));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Lỗi lấy thời tiết hiện tại');
    }
  }
}
