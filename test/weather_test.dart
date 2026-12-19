import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:djobs/core/data/models.dart';
import 'package:djobs/core/theme/theme.dart';
import 'package:djobs/core/theme/tokens.dart';
import 'package:djobs/core/weather/weather.dart';
import 'package:djobs/core/weather/weather_card.dart';

Map<String, dynamic> now({String type = 'CLEAR', int rain = 5, int storm = 0, num feels = 30}) => {
  'weatherCondition': {'type': type, 'description': {'text': 'Now'}},
  'temperature': {'degrees': 29.6},
  'feelsLikeTemperature': {'degrees': feels},
  'precipitation': {'probability': {'percent': rain}},
  'thunderstormProbability': storm,
  'isDaytime': true,
};
Map<String, dynamic> forecast(DateTime first, List<int> rain) => {
  'forecastDays': [
    for (final (i, r) in rain.indexed)
      {
        'displayDate': {'year': first.add(Duration(days: i)).year, 'month': first.add(Duration(days: i)).month, 'day': first.add(Duration(days: i)).day},
        'daytimeForecast': {'weatherCondition': {'type': 'CLEAR', 'description': {'text': 'Sunny'}}, 'precipitation': {'probability': {'percent': r}}, 'thunderstormProbability': 0},
        'maxTemperature': {'degrees': 32},
        'minTemperature': {'degrees': 24},
      },
  ],
};

void main() {
  final mon = DateTime(2026, 12, 14);
  String name(DateTime d) => 'day${d.day}';

  test('before 7am, yesterday is dropped so "today" is today', () {
    final w = WeatherReport.parse(now(), forecast(mon, [90, 20, 40]), today: DateTime(2026, 12, 15, 5));
    expect(w.days.first.date, DateTime(2026, 12, 15));
    expect(w.temp, 30);
  });

  test('tips follow the urgency and the trade', () {
    final w = WeatherReport.parse(now(), forecast(mon, [60, 30, 10, 10]), today: mon);
    expect(weatherTip(w, urgency: 'This week', dayName: name), contains('day16, only 10%'));
    expect(weatherTip(w, urgency: 'Today', category: 'handyman', dayName: name), contains('Outdoor work may have to wait'));
    expect(weatherTip(w, urgency: 'As soon as possible', dayName: name), 'Good weather for the job.');
    final storm = WeatherReport.parse(now(type: 'SCATTERED_THUNDERSTORMS', storm: 57), forecast(mon, [10]), today: mon);
    expect(weatherTip(storm, urgency: 'Today', category: 'electrical', dayName: name), contains('electrical'));
    final wet = WeatherReport.parse(now(), forecast(mon, [80, 70]), today: mon);
    expect(weatherTip(wet, urgency: 'Flexible', dayName: name), contains('Rain is likely most days'));
  });

  test('nearby asks share one answer; a failure is not kept', () async {
    Weather.clear();
    var calls = 0, fail = true;
    Weather.client = MockClient((r) async {
      calls++;
      if (fail) return http.Response('no', 503);
      return http.Response(jsonEncode(r.url.path.contains('current') ? now() : forecast(DateTime.now(), [10, 20])), 200);
    });
    await expectLater(Weather.at(const LatLng(5.6, -.22)), throwsA(anything));
    await Future<void>.delayed(Duration.zero);
    fail = false;
    calls = 0;
    await Future.wait([Weather.at(const LatLng(5.6, -.22)), Weather.at(const LatLng(5.601, -.2201))]);
    expect(calls, 2); // one for now, one for the week
  });

  testWidgets('the card shows the weather, and a retry when it fails', (t) async {
    Weather.clear();
    Weather.debugEnabled = true;
    addTearDown(() => Weather.debugEnabled = null);
    var fail = true;
    Weather.client = MockClient((r) async => fail ? http.Response('no', 503) : http.Response(jsonEncode(r.url.path.contains('current') ? now() : forecast(DateTime.now(), [10, 20, 5])), 200));
    const home = Address(label: 'Home', line: 'House 1', area: 'Osu', lat: 5.55, lng: -.18);
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: const Scaffold(body: SingleChildScrollView(child: WeatherCard(address: home, urgency: 'This week')))));
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('Try again'), findsOneWidget);
    fail = false;
    await t.tap(find.text('Try again'));
    await t.pump(const Duration(milliseconds: 50));
    await t.pump(const Duration(milliseconds: 1200));
    expect(find.textContaining('Best day for the job'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  // For review: OUT=<dir> WX=<dir with wx_now.json, wx_days.json>
  final out = Platform.environment['OUT'], wx = Platform.environment['WX'];
  testWidgets('render', (t) async {
    if (out == null || wx == null) return;
    Weather.debugEnabled = true;
    for (final n in ['PlusJakartaSans', 'Archivo', 'JetBrainsMono']) {
      await t.runAsync(() => (FontLoader(n)..addFont(rootBundle.load('assets/fonts/$n.ttf'))).load());
    }
    await t.runAsync(() => (FontLoader('packages/material_symbols_icons/MaterialSymbolsRounded')..addFont(rootBundle.load('packages/material_symbols_icons/lib/fonts/MaterialSymbolsRounded.ttf'))).load());
    t.view.physicalSize = const Size(720, 1960);
    t.view.devicePixelRatio = 2;
    Weather.client = MockClient((r) async => http.Response.bytes(File('$wx/${r.url.path.contains('current') ? 'wx_now' : 'wx_days'}.json').readAsBytesSync(), 200));
    const home = Address(label: 'Home', line: '24th St', area: 'Nii Okaiman East', lat: 5.60, lng: -.22);
    for (final dark in [false, true]) {
      DJ.setDark(dark);
      Weather.clear();
      final key = GlobalKey();
      await t.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(key: ValueKey(dark), debugShowCheckedModeBanner: false, theme: buildTheme(), home: const Scaffold(body: Padding(padding: EdgeInsets.all(20), child: Column(children: [
        WeatherCard(address: home, compact: true),
        SizedBox(height: 20),
        WeatherCard(address: home, category: 'handyman', urgency: 'Today'),
        SizedBox(height: 20),
        WeatherCard(address: home, category: 'plumbing', urgency: 'This week'),
      ]))))));
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 400));
      }
      await t.runAsync(() async {
        final im = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage();
        File('$out/wx_${dark ? 'dark' : 'light'}.png').writeAsBytesSync((await im.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }
    DJ.setDark(false);
    Weather.debugEnabled = null;
  });
}
