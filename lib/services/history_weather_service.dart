import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/location.dart';

class HistoryWeatherService {
  Future<Map<String, dynamic>> getHistoryWeather({
    required Location location,
    required String startDate,
    required String endDate,
  }) async {
    final url =
        'https://archive-api.open-meteo.com/v1/archive'
        '?latitude=${location.lat}'
        '&longitude=${location.lon}'
        '&start_date=$startDate'
        '&end_date=$endDate'
        '&hourly=temperature_2m,relativehumidity_2m,weathercode'
        '&timezone=Asia/Bangkok';

    final response = await http.get(Uri.parse(url));

    if (response.statusCode == 200) {
      return jsonDecode(response.body);
    } else {
      throw Exception('Lỗi lấy thời tiết quá khứ');
    }
  }
}
