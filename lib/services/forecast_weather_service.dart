import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/location.dart';

class ForecastWeatherService {
  static const String _apiKey = 'ceaf64165098c31663741fdb87a26310';

  Future<List<dynamic>> getForecast(Location location) async {
    final url =
        'https://api.openweathermap.org/data/2.5/forecast'
        '?lat=${location.lat}'
        '&lon=${location.lon}'
        '&appid=$_apiKey'
        '&units=metric'
        '&lang=vi';

    final response = await http.get(Uri.parse(url));

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['list'];
    } else {
      throw Exception('Lỗi lấy dự báo thời tiết');
    }
  }
}
