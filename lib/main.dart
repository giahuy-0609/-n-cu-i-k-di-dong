import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'services/geocoding_service.dart';
import 'services/current_weather_service.dart';
import 'services/forecast_weather_service.dart';

void main() {
  runApp(const WeatherApp());
}

class WeatherApp extends StatefulWidget {
  const WeatherApp({super.key});

  @override
  State<WeatherApp> createState() => _WeatherAppState();
}

class _WeatherAppState extends State<WeatherApp> {
  bool isDarkMode = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _buildLightTheme(),
      darkTheme: _buildDarkTheme(),
      themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: HomeScreen(
        onThemeToggle: () {
          setState(() => isDarkMode = !isDarkMode);
        },
        isDarkMode: isDarkMode,
      ),
    );
  }

  ThemeData _buildLightTheme() {
    return ThemeData(
      scaffoldBackgroundColor: const Color(0xfff8faff),
      brightness: Brightness.light,
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xff2c3e50),
        elevation: 2,
        shadowColor: Colors.black26,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          letterSpacing: 0.5,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
    );
  }

  ThemeData _buildDarkTheme() {
    return ThemeData(
      scaffoldBackgroundColor: const Color(0xff1a1f36),
      brightness: Brightness.dark,
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xff0f1419),
        elevation: 2,
        shadowColor: Colors.black87,
        centerTitle: true,
        titleTextStyle: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: Colors.white,
          letterSpacing: 0.5,
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
    );
  }
}

class HomeScreen extends StatefulWidget {
  final VoidCallback onThemeToggle;
  final bool isDarkMode;

  const HomeScreen({
    super.key,
    required this.onThemeToggle,
    required this.isDarkMode,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // ================= SERVICES =================
  final _geoService = GeocodingService();
  final _currentService = CurrentWeatherService();
  final _forecastService = ForecastWeatherService();
  final _searchController = TextEditingController();

  // ================= STATE =================
  String selectedCity = 'Hanoi';
  DateTime selectedDate = DateTime.now();
  bool isPastMode = false;
  bool isLoading = false;
  String? errorMessage;

  Map<String, dynamic>? current;
  List<dynamic>? forecast;
  Map<String, dynamic>? pastWeather;
  List<Map<String, dynamic>> dailyForecast = [];

  final Map<String, Map<String, dynamic>> _pastCache = {};
  final cities = ['Hanoi', 'Ho Chi Minh', 'Da Nang', 'Hue'];

  @override
  void initState() {
    super.initState();
    _loadTodayWeather();
  }

  // ================= HELPERS =================
  String iconUrl(String icon) =>
      'https://openweathermap.org/img/wn/$icon@2x.png';

  String temp(dynamic v) {
    if (v == null) return '--';
    if (v is num) return v.round().toString();
    return '--';
  }

  bool _isToday(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _showErrorSnackbar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Đóng',
          textColor: Colors.white,
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  String _formatTime(int timestamp) {
    final dateTime = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
    return '${dateTime.hour.toString().padLeft(2, '0')}:${dateTime.minute.toString().padLeft(2, '0')}';
  }

  int _calculateUVIndex() {
    if (current == null) return 0;
    // Placeholder - có thể mở rộng bằng API call
    final hour = DateTime.now().hour;
    if (hour >= 10 && hour <= 16) return 7;
    if (hour >= 8 && hour <= 18) return 5;
    return 2;
  }

  // ================= LOAD TODAY =================
  Future<void> _loadTodayWeather() async {
    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final loc = await _geoService.getLocationByCity(selectedCity);
      final c = await _currentService.getCurrentWeather(loc);
      final f = await _forecastService.getForecast(loc);

      setState(() {
        isPastMode = false;
        current = c;
        forecast = f;
        dailyForecast = _build7DayForecast(f);
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = 'Lỗi tải dữ liệu: ${e.toString()}';
      });
      _showErrorSnackbar('Lỗi tải dữ liệu: ${e.toString()}');
    }
  }

  // ================= LOAD PAST =================
  Future<void> _loadPastWeather(DateTime date) async {
    final key = _dateKey(date);

    if (_pastCache.containsKey(key)) {
      setState(() {
        isPastMode = true;
        pastWeather = _pastCache[key];
        errorMessage = null;
      });
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final loc = await _geoService.getLocationByCity(selectedCity);

      final url =
          'https://archive-api.open-meteo.com/v1/archive'
          '?latitude=${loc.lat}'
          '&longitude=${loc.lon}'
          '&start_date=$key'
          '&end_date=$key'
          '&hourly=temperature_2m,relativehumidity_2m,pressure_msl,windspeed_10m'
          '&timezone=Asia/Bangkok';

      final res = await http.get(Uri.parse(url));

      if (res.statusCode != 200) {
        throw Exception('Lỗi API: ${res.statusCode}');
      }

      final data = jsonDecode(res.body);

      _pastCache[key] = data;

      setState(() {
        isPastMode = true;
        pastWeather = data;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
        errorMessage = 'Lỗi tải dữ liệu quá khứ: ${e.toString()}';
      });
      _showErrorSnackbar('Lỗi tải dữ liệu quá khứ: ${e.toString()}');
    }
  }

  // ================= BUILD 7 DAYS =================
  List<Map<String, dynamic>> _build7DayForecast(List list) {
    final Map<String, dynamic> map = {};
    for (var i in list) {
      final d = i['dt_txt'].substring(0, 10);
      map.putIfAbsent(d, () => i);
    }
    return map.entries.take(7).map((e) {
      return {
        'date': e.key,
        'temp': e.value['main']['temp'],
        'icon': e.value['weather'][0]['icon'],
      };
    }).toList();
  }

  // ================= MIN / MAX =================
  Map<String, String> _minMaxTempOfDay() {
    List<num> temps = [];
    final key = _dateKey(selectedDate);

    if (isPastMode && pastWeather != null) {
      final times = pastWeather!['hourly']['time'];
      final values = pastWeather!['hourly']['temperature_2m'];
      for (int i = 0; i < times.length; i++) {
        if (times[i].startsWith(key)) {
          temps.add(values[i]);
        }
      }
    }

    if (!isPastMode && forecast != null) {
      for (var item in forecast!) {
        if (item['dt_txt'].startsWith(key)) {
          temps.add(item['main']['temp']);
        }
      }
    }

    if (temps.isEmpty) return {'min': '--', 'max': '--'};

    final min = temps.reduce((a, b) => a < b ? a : b);
    final max = temps.reduce((a, b) => a > b ? a : b);

    return {'min': min.round().toString(), 'max': max.round().toString()};
  }

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dự báo thời tiết'),
        centerTitle: true,
        elevation: 2,
        shadowColor: Colors.black26,
        actions: [
          IconButton(
            icon: Icon(
              widget.isDarkMode ? Icons.light_mode : Icons.dark_mode,
              color: Colors.white,
            ),
            onPressed: widget.onThemeToggle,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadTodayWeather,
        color: const Color(0xff667eea),
        backgroundColor: Theme.of(context).brightness == Brightness.light
            ? Colors.white
            : const Color(0xff1a1f36),
        child: isLoading && current == null
            ? const Center(
                child: CircularProgressIndicator(color: Color(0xff667eea)),
              )
            : errorMessage != null
            ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 60,
                      color: Colors.red.shade400,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Có lỗi xảy ra',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        errorMessage!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xff667eea),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 12,
                        ),
                      ),
                      onPressed: _loadTodayWeather,
                      child: const Text(
                        'Thử lại',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              )
            : SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _searchBox(),
                    const SizedBox(height: 12),
                    _cityChips(),
                    const SizedBox(height: 16),
                    _weatherCard(),
                    const SizedBox(height: 16),
                    _datePicker(),
                    const SizedBox(height: 24),
                    _section('Dự báo theo giờ'),
                    isPastMode ? _pastHourly() : _hourly(),
                    const SizedBox(height: 24),
                    _section('Thông số ngày'),
                    _details(),
                    if (!isPastMode) ...[
                      const SizedBox(height: 24),
                      _section('Dự báo 7 ngày'),
                      _sevenDays(),
                    ],
                  ],
                ),
              ),
      ),
    );
  }

  // ================= UI COMPONENTS =================

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 24,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xff667eea), Color(0xff764ba2)],
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          t,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Color(0xff2c3e50),
            letterSpacing: 0.3,
          ),
        ),
      ],
    ),
  );

  Widget _searchBox() => TextField(
    controller: _searchController,
    onSubmitted: (v) {
      if (v.isNotEmpty) {
        selectedCity = v;
        _loadTodayWeather();
      }
    },
    decoration: InputDecoration(
      hintText: 'Tìm kiếm thành phố...',
      hintStyle: TextStyle(
        color: Theme.of(context).brightness == Brightness.light
            ? Colors.grey
            : Colors.grey.shade600,
        fontSize: 15,
      ),
      prefixIcon: Icon(
        Icons.search,
        color: Theme.of(context).brightness == Brightness.light
            ? Colors.grey
            : Colors.grey.shade600,
      ),
      filled: true,
      fillColor: Theme.of(context).brightness == Brightness.light
          ? Colors.white
          : const Color(0xff252d48),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: Theme.of(context).brightness == Brightness.light
              ? const Color(0xffeef2f7)
              : const Color(0xff3d4766),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(
          color: Theme.of(context).brightness == Brightness.light
              ? const Color(0xffeef2f7)
              : const Color(0xff3d4766),
          width: 1.5,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: Color(0xff667eea), width: 2),
      ),
    ),
    style: TextStyle(
      fontSize: 15,
      color: Theme.of(context).brightness == Brightness.light
          ? Colors.black
          : Colors.white,
    ),
  );

  Widget _cityChips() => Wrap(
    spacing: 10,
    runSpacing: 8,
    children: cities.map((c) {
      final isSelected = c == selectedCity;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return FilterChip(
        label: Text(
          c,
          style: TextStyle(
            color: isSelected
                ? Colors.white
                : (isDark ? Colors.white : const Color(0xff2c3e50)),
            fontWeight: FontWeight.w500,
            fontSize: 14,
          ),
        ),
        selected: isSelected,
        onSelected: (_) {
          selectedCity = c;
          _loadTodayWeather();
        },
        backgroundColor: isDark ? const Color(0xff252d48) : Colors.white,
        selectedColor: const Color(0xff667eea),
        side: BorderSide(
          color: isSelected
              ? const Color(0xff667eea)
              : (isDark ? const Color(0xff3d4766) : const Color(0xffd0d9e8)),
          width: 1.5,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      );
    }).toList(),
  );

  /// ===== WEATHER CARD (MIN/MAX LỒNG VÀO) =====
  Widget _weatherCard() {
    if (current == null) {
      return const SizedBox.shrink();
    }

    final minMax = _minMaxTempOfDay();

    final tempValue = isPastMode
        ? pastWeather!['hourly']['temperature_2m'][12]
        : current!['main']['temp'];

    final desc = isPastMode ? 'Quá khứ' : current!['weather'][0]['description'];
    final icon = isPastMode ? null : current!['weather'][0]['icon'];

    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: const [Color(0xff667eea), Color(0xff764ba2)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: const Color(0xff667eea).withOpacity(0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    selectedCity,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: 0.5,
                    ),
                  ),
                  Text(
                    'Vietnam',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
              if (icon != null) Image.network(iconUrl(icon), width: 90),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            '${temp(tempValue)}°C',
            style: const TextStyle(
              fontSize: 64,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          Text(
            desc.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w500,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(16),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _tempStat('Cao nhất', minMax['max'], Icons.arrow_upward),
                Container(
                  width: 1,
                  height: 30,
                  color: Colors.white.withOpacity(0.3),
                ),
                _tempStat('Thấp nhất', minMax['min'], Icons.arrow_downward),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _tempStat(String label, String? value, IconData icon) => Column(
    children: [
      Row(
        children: [
          Icon(icon, color: Colors.white, size: 16),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Text(
        '${value}°C',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );

  /// ===== DATE PICKER (ĐẸP HƠN) =====
  Widget _datePicker() => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.light
          ? Colors.white
          : const Color(0xff252d48),
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.08),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: Icon(
            Icons.chevron_left,
            color: Theme.of(context).brightness == Brightness.light
                ? const Color(0xff2c3e50)
                : Colors.white,
          ),
          onPressed: () {
            setState(() {
              selectedDate = selectedDate.subtract(const Duration(days: 1));
            });
            _loadPastWeather(selectedDate);
          },
        ),
        Column(
          children: [
            Text(
              'Chọn ngày',
              style: TextStyle(
                color: Theme.of(context).brightness == Brightness.light
                    ? Colors.grey
                    : Colors.grey.shade400,
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
            ),
            Text(
              '${selectedDate.day.toString().padLeft(2, '0')}/${selectedDate.month.toString().padLeft(2, '0')}/${selectedDate.year}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: Theme.of(context).brightness == Brightness.light
                    ? const Color(0xff2c3e50)
                    : Colors.white,
              ),
            ),
          ],
        ),
        IconButton(
          icon: Icon(
            Icons.calendar_month,
            color: Theme.of(context).brightness == Brightness.light
                ? const Color(0xff2c3e50)
                : Colors.white,
          ),
          onPressed: () async {
            final p = await showDatePicker(
              context: context,
              initialDate: selectedDate,
              firstDate: DateTime(2020),
              lastDate: DateTime.now(),
              builder: (context, child) => Theme(
                data: ThemeData.light().copyWith(
                  primaryColor: const Color(0xff667eea),
                  appBarTheme: const AppBarTheme(
                    backgroundColor: Color(0xff667eea),
                  ),
                ),
                child: child!,
              ),
            );
            if (p != null) {
              setState(() => selectedDate = p);
              _isToday(p) ? _loadTodayWeather() : _loadPastWeather(p);
            }
          },
        ),
      ],
    ),
  );

  /// ===== HOURLY 12H + SCROLL =====
  Widget _hourly() => SizedBox(
    height: 130,
    child: Scrollbar(
      thumbVisibility: true,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: 12,
        itemBuilder: (_, i) {
          final it = forecast![i];
          return _hourItem(
            it['dt_txt'].substring(11, 16),
            it['main']['temp'],
            it['weather'][0]['icon'],
          );
        },
      ),
    ),
  );

  Widget _pastHourly() => SizedBox(
    height: 130,
    child: ListView.builder(
      scrollDirection: Axis.horizontal,
      itemCount: 12,
      itemBuilder: (_, i) {
        final h = pastWeather!['hourly'];
        return _hourItem(
          h['time'][i].substring(11, 16),
          h['temperature_2m'][i],
          null,
        );
      },
    ),
  );

  Widget _hourItem(String time, dynamic t, String? icon) => Container(
    width: 95,
    margin: const EdgeInsets.only(right: 10),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.light
          ? Colors.white
          : const Color(0xff252d48),
      borderRadius: BorderRadius.circular(20),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.06),
          blurRadius: 12,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          time,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
            color: Theme.of(context).brightness == Brightness.light
                ? const Color(0xff2c3e50)
                : Colors.white,
          ),
        ),
        icon != null
            ? Image.network(iconUrl(icon), width: 40)
            : const Icon(Icons.history, color: Colors.grey),
        Text(
          '${temp(t)}°C',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: Color(0xff667eea),
          ),
        ),
      ],
    ),
  );

  Widget _details() {
    if (current == null && isPastMode == false) {
      return const SizedBox.shrink();
    }

    final w = isPastMode
        ? pastWeather!['hourly']['windspeed_10m'][12]
        : current!['wind']['speed'];
    final h = isPastMode
        ? pastWeather!['hourly']['relativehumidity_2m'][12]
        : current!['main']['humidity'];
    final p = isPastMode
        ? pastWeather!['hourly']['pressure_msl'][12]
        : current!['main']['pressure'];

    final sunrise = current != null && !isPastMode
        ? _formatTime(current!['sys']['sunrise'] as int)
        : '--:--';
    final sunset = current != null && !isPastMode
        ? _formatTime(current!['sys']['sunset'] as int)
        : '--:--';
    final uvIndex = !isPastMode ? _calculateUVIndex() : 0;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const AlwaysScrollableScrollPhysics(),
      child: Row(
        children: [
          _detailBox(Icons.air, 'Gió', '$w km/h'),
          const SizedBox(width: 12),
          _detailBox(Icons.water_drop, 'Độ ẩm', '$h %'),
          const SizedBox(width: 12),
          _detailBox(Icons.speed, 'Áp suất', '$p hPa'),
          const SizedBox(width: 12),
          _detailBox(Icons.wb_sunny, 'UV Index', '$uvIndex'),
          const SizedBox(width: 12),
          _detailBox(Icons.brightness_5, 'Mặt trời mọc', sunrise),
          const SizedBox(width: 12),
          _detailBox(Icons.brightness_3, 'Mặt trời lặn', sunset),
        ],
      ),
    );
  }

  Widget _detailBox(IconData i, String t, String v) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Theme.of(context).brightness == Brightness.light
          ? Colors.white
          : const Color(0xff252d48),
      borderRadius: BorderRadius.circular(18),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withOpacity(0.06),
          blurRadius: 12,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xff667eea), Color(0xff764ba2)],
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(i, color: Colors.white, size: 24),
        ),
        const SizedBox(height: 8),
        Text(
          t,
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).brightness == Brightness.light
                ? Colors.grey
                : Colors.grey.shade400,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          v,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 16,
            color: Theme.of(context).brightness == Brightness.light
                ? const Color(0xff2c3e50)
                : Colors.white,
          ),
        ),
      ],
    ),
  );

  Widget _sevenDays() => Column(
    children: dailyForecast.map((d) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.light
              ? Colors.white
              : const Color(0xff252d48),
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.06),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.light
                        ? const Color(0xfff0f4ff)
                        : const Color(0xff3d4766),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Image.network(iconUrl(d['icon']), width: 40),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d['date'],
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: Theme.of(context).brightness == Brightness.light
                            ? const Color(0xff2c3e50)
                            : Colors.white,
                      ),
                    ),
                    Text(
                      _getDayName(d['date']),
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).brightness == Brightness.light
                            ? Colors.grey
                            : Colors.grey.shade400,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xff667eea), Color(0xff764ba2)],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${temp(d['temp'])}°C',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      );
    }).toList(),
  );

  String _getDayName(String dateStr) {
    try {
      final parts = dateStr.split('-');
      final date = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      final dayNames = [
        'Thứ Hai',
        'Thứ Ba',
        'Thứ Tư',
        'Thứ Năm',
        'Thứ Sáu',
        'Thứ Bảy',
        'Chủ Nhật',
      ];
      return dayNames[date.weekday - 1];
    } catch (e) {
      return '';
    }
  }
}
