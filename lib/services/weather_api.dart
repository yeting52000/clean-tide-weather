import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/place.dart';
import '../models/weather.dart';

/// 天气数据层：Open-Meteo Forecast API
/// 免费、非商用免 API key、免注册；只传经纬度就能拿 7 天预报。
class WeatherApi {
  /// 2026-11-13 实测：同一个天气服务有多个官方域名，国内不同运营商 / ROM 下
  /// 有的能通、有的长期被拦。老板手机 `api.open-meteo.com` 重试 3 次全超时，
  /// 而 `historical-forecast-api.open-meteo.com` 连测 5 次都 1 秒内返回，
  /// 且完整参数（current / hourly / daily / 8 天）返回的数据结构完全一样。
  /// 所以内置两条线路：挨个试，谁通用谁，并记住成功那条，下次秒出。
  static const hosts = <String>[
    'historical-forecast-api.open-meteo.com', // 实测最快最稳，优先
    'api.open-meteo.com', // 官方主域名，兜底
  ];
  static const _hostKey = 'weather_host_ok';
  static const _timeout = Duration(seconds: 12);

  static Uri uriFor(Place p, [String? host]) =>
      Uri.https(host ?? hosts.first, '/v1/forecast', {
        'latitude': p.lat.toString(),
        'longitude': p.lon.toString(),
        'current':
            'temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,wind_direction_10m,is_day',
        'hourly': 'temperature_2m,precipitation_probability,weather_code',
        'daily':
            'weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,wind_speed_10m_max,sunrise,sunset',
        'timezone': 'Asia/Shanghai',
        'forecast_days': '8', // 多取一天保险，页面只显示 7 天
      });

  static Future<String?> _lastHost() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString(_hostKey);
  }

  static Future<void> _saveHost(String host) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_hostKey, host);
  }

  /// 取回原始 JSON 字符串（直接存缓存，省去模型反序列化的麻烦）。
  /// 优先走上次成功的线路；失败自动切下一条，全失败才抛带真实原因的异常。
  Future<String> fetchRaw(Place p) async {
    final last = await _lastHost();
    final order = <String>[
      if (last != null && hosts.contains(last)) last,
      ...hosts.where((h) => h != last),
    ];
    Object? err;
    for (final host in order) {
      try {
        final resp = await http.get(uriFor(p, host)).timeout(_timeout);
        if (resp.statusCode != 200) {
          throw Exception('天气接口返回 HTTP ${resp.statusCode}');
        }
        final body = utf8.decode(resp.bodyBytes);
        if (body.isEmpty) throw Exception('天气接口返回空内容');
        await _saveHost(host); // 记住这条能通的线路，下次直接用
        return body;
      } catch (e) {
        err = e;
      }
    }
    throw Exception(reasonOf(err));
  }

  /// 把 Dart 的异常翻译成老板看得懂的话，别再一律说「检查网络」。
  static String reasonOf(Object? e) {
    final s = (e?.toString() ?? '未知原因').replaceAll('Exception: ', '');
    if (s.contains('TimeoutException')) {
      return '连天气服务器超时（已自动切换线路重试）';
    }
    if (s.contains('SocketException') || s.contains('Failed host lookup')) {
      return '连不上天气服务器（域名解析失败或被网络拦住）';
    }
    if (s.contains('HandshakeException') || s.contains('CERTIFICATE')) {
      return '安全连接失败（证书校验没过）';
    }
    return s;
  }

  static double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
  static int _i(dynamic v) => (v as num?)?.toInt() ?? 0;

  static double _at(Map<String, dynamic> m, String key, int i) {
    final list = m[key] as List?;
    if (list == null || i >= list.length) return 0;
    return (list[i] as num?)?.toDouble() ?? 0;
  }

  static String _sAt(Map<String, dynamic> m, String key, int i) {
    final list = m[key] as List?;
    if (list == null || i >= list.length || list[i] == null) return '--:--';
    final s = list[i] as String;
    return s.contains('T') ? s.split('T').last : s;
  }

  static WeatherBundle parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (j['error'] == true) {
      throw Exception(j['reason'] ?? '天气接口报错');
    }

    final c = j['current'] as Map<String, dynamic>;
    final hAll = j['hourly'] as Map<String, dynamic>?;

    // 2026-11-18：接口偶发「current 说晴、但同一时刻 hourly 是毛毛雨且降水概率100%」
    // （实测 current.weather_code=0，hourly 当前小时=51、daily 今天=53）。
    // 卡片图标/文案/背景动画全用 current.code，就直接显示成晴天，跟实际下雨矛盾。
    // 这里用「当前小时」的逐小时 code + 降水概率做校验：当前报晴/少云、但该时段在下雨
    // （code>=51）或降水概率 >=40%，就采用逐小时的 code，让显示跟实际一致。
    int effCode = _i(c['weather_code']);
    DateTime? curTime;
    try { curTime = DateTime.parse(c['time'] as String); } catch (_) {}
    if (curTime != null && (effCode <= 2 || effCode == 3) && hAll != null) {
      final hTimes = (hAll['time'] as List?)?.cast<String>() ?? const <String>[];
      int? idx;
      for (int i = 0; i < hTimes.length; i++) {
        try {
          final t = DateTime.parse(hTimes[i]);
          if (t.difference(curTime).inMinutes.abs() <= 30) { idx = i; break; }
        } catch (_) {}
      }
      if (idx != null) {
        final hc = _at(hAll, 'weather_code', idx).toInt();
        final pop = _at(hAll, 'precipitation_probability', idx).toInt();
        if (hc >= 51 || pop >= 40) effCode = hc >= 51 ? hc : 61;
      }
    }

    final current = CurrentWeather(
      time: curTime ?? DateTime.now(),
      temp: _d(c['temperature_2m']),
      feelsLike: _d(c['apparent_temperature']),
      humidity: _i(c['relative_humidity_2m']),
      windSpeed: _d(c['wind_speed_10m']),
      windDir: _i(c['wind_direction_10m']),
      code: effCode,
      isDay: _i(c['is_day']) == 1,
    );

    final d = j['daily'] as Map<String, dynamic>;
    final dTimes = (d['time'] as List).cast<String>();
    final daily = <DailyWeather>[];
    for (int i = 0; i < dTimes.length && daily.length < 7; i++) {
      daily.add(DailyWeather(
        date: DateTime.parse(dTimes[i]),
        code: _at(d, 'weather_code', i).toInt(),
        tMax: _at(d, 'temperature_2m_max', i),
        tMin: _at(d, 'temperature_2m_min', i),
        precipProb: _at(d, 'precipitation_probability_max', i).toInt(),
        windMax: _at(d, 'wind_speed_10m_max', i),
        sunrise: _sAt(d, 'sunrise', i),
        sunset: _sAt(d, 'sunset', i),
      ));
    }

    final h = hAll ?? <String, dynamic>{};
    final hTimes = (h['time'] as List?)?.cast<String>() ?? const <String>[];
    final hourly = <HourlyWeather>[];
    for (int i = 0; i < hTimes.length; i++) {
      hourly.add(HourlyWeather(
        time: DateTime.parse(hTimes[i]),
        temp: _at(h, 'temperature_2m', i),
        code: _at(h, 'weather_code', i).toInt(),
        precipProb: _at(h, 'precipitation_probability', i).toInt(),
      ));
    }

    return WeatherBundle(
      current: current,
      daily: daily,
      hourly: hourly,
      fetchedAt: DateTime.now(),
    );
  }
}
