import 'dart:convert';

import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:http/http.dart' as http;

import 'package:djobs/core/maps/geo.dart';

/// The looks we draw; Google's many condition types fold into these.
enum Sky { clear, cloudy, rain, storm, wind }

Sky skyOf(String? type) {
  final t = type ?? '';
  if (t.contains('THUNDER')) return Sky.storm;
  if (t.contains('RAIN') || t.contains('SHOWER') || t.contains('HAIL')) return Sky.rain;
  if (t.contains('WIND')) return Sky.wind;
  return t == 'CLEAR' || t == 'MOSTLY_CLEAR' ? Sky.clear : Sky.cloudy;
}

class WeatherDay {
  const WeatherDay({required this.date, required this.sky, required this.text, required this.max, required this.min, required this.rain, required this.storm});
  final DateTime date;
  final Sky sky;
  final String text;
  final int max, min;

  /// Chance in percent, daytime (when the work happens).
  final int rain, storm;

  /// For the icon: an even chance of rain shouldn't look like plain sun.
  Sky get shown => rain >= 50 && sky != Sky.storm ? Sky.rain : sky;
}

class WeatherReport {
  const WeatherReport({required this.temp, required this.feels, required this.text, required this.sky, required this.day, required this.rain, required this.storm, required this.days});
  final int temp, feels, rain, storm;
  final String text;
  final Sky sky;

  /// Daylight now.
  final bool day;

  /// Today first, up to a week.
  final List<WeatherDay> days;

  static int _n(Object? v) => ((v as num?) ?? 0).round();

  static WeatherReport parse(Map<String, dynamic> now, Map<String, dynamic> forecast, {DateTime? today}) {
    final t = today ?? DateTime.now();
    final midnight = DateTime(t.year, t.month, t.day);
    final days = <WeatherDay>[
      for (final d in ((forecast['forecastDays'] as List?) ?? const []))
        if (d['displayDate'] case final Map date)
          WeatherDay(
            date: DateTime(date['year'] as int, date['month'] as int, date['day'] as int),
            sky: skyOf(d['daytimeForecast']?['weatherCondition']?['type'] as String?),
            text: (d['daytimeForecast']?['weatherCondition']?['description']?['text'] ?? '') as String,
            max: _n(d['maxTemperature']?['degrees']),
            min: _n(d['minTemperature']?['degrees']),
            rain: _n(d['daytimeForecast']?['precipitation']?['probability']?['percent']),
            storm: _n(d['daytimeForecast']?['thunderstormProbability']),
          ),
    ];
    return WeatherReport(
      temp: _n(now['temperature']?['degrees']),
      feels: _n(now['feelsLikeTemperature']?['degrees']),
      text: (now['weatherCondition']?['description']?['text'] ?? '') as String,
      sky: skyOf(now['weatherCondition']?['type'] as String?),
      day: now['isDaytime'] != false,
      rain: _n(now['precipitation']?['probability']?['percent']),
      storm: _n(now['thunderstormProbability']),
      // Google's weather day runs 7am to 7am, so before 7am the list starts with yesterday.
      days: days.where((d) => !d.date.isBefore(midnight)).toList(),
    );
  }

  /// The day with the least rain, or null without a forecast. Earliest wins a tie.
  WeatherDay? get driest {
    WeatherDay? best;
    for (final d in days) {
      if (best == null || d.rain < best.rain) best = d;
    }
    return best;
  }
}

/// Advice for a booking: what the sky means for this job at this urgency.
String weatherTip(WeatherReport w, {String? category, String? urgency, required String Function(DateTime) dayName}) {
  final anyDay = urgency == 'This week' || urgency == 'Flexible';
  if (anyDay) {
    final d = w.driest;
    if (d != null && w.days.length > 1) {
      return d.rain >= 50
          ? 'Rain is likely most days. The lowest chance is ${dayName(d.date)}, ${d.rain}%.'
          : 'Best day for the job: ${dayName(d.date)}, only ${d.rain}% chance of rain.';
    }
  }
  final today = w.days.isEmpty ? null : w.days.first;
  final rain = urgency == 'As soon as possible' ? w.rain : [w.rain, today?.rain ?? 0].reduce((a, b) => a > b ? a : b);
  final storm = urgency == 'As soon as possible' ? w.storm : [w.storm, today?.storm ?? 0].reduce((a, b) => a > b ? a : b);
  if (storm >= 50 || w.sky == Sky.storm) {
    return category == 'electrical'
        ? 'Thunderstorms are possible. Outdoor electrical work may have to wait.'
        : 'Thunderstorms are possible. Your artisan may arrive later than planned.';
  }
  if (rain >= 50 || w.sky == Sky.rain) {
    return category == 'tiling' || category == 'handyman' ? 'Rain is likely. Outdoor work may have to wait for a dry spell.' : 'Rain is likely. Allow extra time for your artisan to arrive.';
  }
  if (w.feels >= 38) return 'Very hot, it feels like ${w.feels}°. Early morning is kinder for the work.';
  return 'Good weather for the job.';
}

/// Google Weather for a place. Answers are kept for 30 minutes to save calls.
class Weather {
  Weather._();
  static http.Client client = http.Client();

  /// Tests turn it on without a key.
  static bool? debugEnabled;
  static bool get enabled => debugEnabled ?? mapsOn;

  static const _keep = Duration(minutes: 30), _t = Duration(seconds: 10);
  static final _cache = <String, (DateTime, Future<WeatherReport>)>{};

  static void clear() => _cache.clear();

  static Future<WeatherReport> at(LatLng p) {
    // About 1 km: nearby addresses share an answer.
    final key = '${p.latitude.toStringAsFixed(2)},${p.longitude.toStringAsFixed(2)}';
    final hit = _cache[key];
    if (hit != null && DateTime.now().difference(hit.$1) < _keep) return hit.$2;
    final f = _fetch(p);
    _cache[key] = (DateTime.now(), f);
    // A failure is never kept, so "Try again" really tries again.
    f.then<void>((_) {}, onError: (Object _) {
      _cache.remove(key);
    });
    return f;
  }

  static Future<WeatherReport> _fetch(LatLng p) async {
    final q = 'location.latitude=${p.latitude}&location.longitude=${p.longitude}&languageCode=en';
    Future<Map<String, dynamic>> get(String path) async {
      final r = await client.get(Uri.parse('https://weather.googleapis.com/v1/$path$q'), headers: Geo.headers).timeout(_t);
      if (r.statusCode != 200) throw http.ClientException('Weather ${r.statusCode}');
      return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    }

    final r = await Future.wait([get('currentConditions:lookup?'), get('forecast/days:lookup?days=7&pageSize=7&')]);
    return WeatherReport.parse(r[0], r[1]);
  }
}
