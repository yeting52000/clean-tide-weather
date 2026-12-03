import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/place.dart';
import '../models/tide.dart';
import '../utils/tide_calc.dart';
import 'weather_api.dart';

/// 潮汐数据层：Open-Meteo Marine API
/// 免费、免 key、免注册。变量 sea_level_height_msl = 逐小时海平面高度（含天文潮）。
/// cell_selection=sea 让接口挑最近的海上网格点（陆地坐标也能算）。
///
/// ⚠️ 官方明确说明：近岸精度有限，不能替代航海潮汐表。
///    所以界面上的「仅供参考」免责文字不能删。
class TideApi {
  static Uri uriFor(Place p) =>
      Uri.https('marine-api.open-meteo.com', '/v1/marine', {
        'latitude': p.lat.toString(),
        'longitude': p.lon.toString(),
        'hourly': 'sea_level_height_msl',
        'current': 'sea_level_height_msl',
        'timezone': 'Asia/Shanghai',
        'forecast_days': '8',
        'cell_selection': 'sea',
      });

  /// 2026-11-13：跟天气一样，超时放宽 + 失败自动重试 3 次，异常带真实原因。
  static const _timeout = Duration(seconds: 15);

  Future<String> fetchRaw(Place p) async {
    Object? last;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final resp = await http.get(uriFor(p)).timeout(_timeout);
        if (resp.statusCode != 200) {
          throw Exception('潮汐接口返回 HTTP ${resp.statusCode}');
        }
        final body = utf8.decode(resp.bodyBytes);
        if (body.isEmpty) throw Exception('潮汐接口返回空内容');
        return body;
      } catch (e) {
        last = e;
        if (attempt < 2) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
    }
    throw Exception(WeatherApi.reasonOf(last));
  }

  static TideBundle parse(String raw) {
    final j = jsonDecode(raw) as Map<String, dynamic>;
    if (j['error'] == true) {
      throw Exception(j['reason'] ?? '潮汐接口报错');
    }

    final h = j['hourly'] as Map<String, dynamic>;
    final times = (h['time'] as List).cast<String>();
    final heights = h['sea_level_height_msl'] as List?;

    final pts = <TidePoint>[];
    for (int i = 0; i < times.length; i++) {
      final v = (heights != null && i < heights.length) ? heights[i] : null;
      if (v == null) continue; // 某些格点可能缺值，跳过而不是崩掉
      pts.add(TidePoint(
        time: DateTime.parse(times[i]),
        height: (v as num).toDouble(),
      ));
    }
    if (pts.isEmpty) {
      throw Exception('这个地点附近没有可用的潮汐数据，换个沿海地点试试');
    }

    final cur = (j['current'] as Map<String, dynamic>?)?['sea_level_height_msl'];
    return TideCalc.build(
      pts,
      currentLevel: (cur as num?)?.toDouble(),
    );
  }
}
