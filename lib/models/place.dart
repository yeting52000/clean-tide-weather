import 'dart:convert';

/// 一个地点：名字 + 经纬度。
/// 天气和潮汐共用同一个地点，保证两个页面的数据是对齐的。
class Place {
  final String name;
  final double lat;
  final double lon;

  const Place({required this.name, required this.lat, required this.lon});

  /// 默认地点：烟台开发区（约 37.56°N, 121.25°E）。坐标可按需微调。
  static const Place defaultPlace = Place(
    name: '烟台开发区',
    lat: 37.56,
    lon: 121.25,
  );

  /// 预置烟台周边常用地点，省得每次手打。
  static const List<Place> presets = [
    defaultPlace,
    Place(name: '芝罘区', lat: 37.46, lon: 121.45),
    Place(name: '莱山区', lat: 37.51, lon: 121.44),
    Place(name: '牟平区', lat: 37.39, lon: 121.60),
    Place(name: '蓬莱区', lat: 37.83, lon: 120.76),
    Place(name: '龙口市', lat: 37.65, lon: 120.48),
    Place(name: '招远市', lat: 37.36, lon: 120.40),
    Place(name: '莱州市', lat: 37.17, lon: 119.94),
    Place(name: '长岛', lat: 37.91, lon: 120.73),
  ];

  Map<String, dynamic> toJson() => {'name': name, 'lat': lat, 'lon': lon};

  factory Place.fromJson(Map<String, dynamic> j) => Place(
        name: j['name'] as String,
        lat: (j['lat'] as num).toDouble(),
        lon: (j['lon'] as num).toDouble(),
      );

  String encode() => jsonEncode(toJson());

  static Place? decode(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      return Place.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
