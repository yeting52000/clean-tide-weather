import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/place.dart';

/// 地点搜索：Open-Meteo Geocoding API（同样免费、免 key、免注册）。
/// 把「城市名」变成「经纬度」。
class GeocodingApi {
  static Future<List<Place>> search(String name) async {
    if (name.trim().isEmpty) return [];
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': name.trim(),
      // 2026-11-12：离线表查不到时的网络兜底，多给些结果（原来只有 8 条）
      'count': '30',
      'language': 'zh',
      'format': 'json',
    });
    final resp = await http.get(uri).timeout(const Duration(seconds: 10));
    if (resp.statusCode != 200) return [];
    final j = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    final list = j['results'] as List? ?? [];

    return list.map((e) {
      final m = e as Map<String, dynamic>;
      final admin = m['admin1'] as String?;
      final country = m['country'] as String?;
      final base = m['name'] as String? ?? '未知地点';
      // 拼上省/国家，避免同名地点分不清
      final full = [base, admin, country]
          .where((s) => s != null && s.isNotEmpty && s != base)
          .join(' · ');
      return Place(
        name: full.isEmpty ? base : full,
        lat: (m['latitude'] as num).toDouble(),
        lon: (m['longitude'] as num).toDouble(),
      );
    }).toList();
  }
}
