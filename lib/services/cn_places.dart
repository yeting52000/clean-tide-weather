import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/place.dart';

/// 全国省 / 市 / 区县离线地名表（阿里云 DataV 行政区划中心点）。
/// 老板 2026-11-12：只认烟台太狭小，要能搜到全国各地区。
/// 数据内置在 App 里，不联网、不依赖国外接口，输入即出结果。
class CnPlace {
  final String name; // 本级名称，如「市南区」
  final String parent; // 上级名称，如「青岛市」
  final String full; // 全路径，如「山东省 · 青岛市 · 市南区」
  final double lon;
  final double lat;
  final int level; // 1=省 2=市 3=区县

  const CnPlace({
    required this.name,
    required this.parent,
    required this.full,
    required this.lon,
    required this.lat,
    required this.level,
  });

  factory CnPlace.fromJson(Map<String, dynamic> j) => CnPlace(
        name: j['n'] as String? ?? '',
        parent: j['p'] as String? ?? '',
        full: j['s'] as String? ?? '',
        lon: (j['lon'] as num).toDouble(),
        lat: (j['lat'] as num).toDouble(),
        level: (j['lv'] as num).toInt(),
      );

  /// 显示名：区县带上所属市，避免同名分不清。
  String get label => level == 3 ? '$parent · $name' : name;

  String get levelLabel => switch (level) {
        1 => '省 / 直辖市',
        2 => '地级市',
        _ => '区 / 县',
      };

  Place toPlace() => Place(name: label, lat: lat, lon: lon);
}

class CnPlaces {
  CnPlaces._();

  static List<CnPlace> _items = <CnPlace>[];
  static bool _tried = false;

  static bool get ready => _items.isNotEmpty;
  static int get count => _items.length;

  /// 首次进入地点页时加载（约 3000 条，毫秒级）。
  static Future<void> ensure() async {
    if (_tried) return;
    _tried = true;
    try {
      final raw = await rootBundle.loadString('assets/data/cn_places.json');
      final j = jsonDecode(raw) as Map<String, dynamic>;
      _items = (j['items'] as List<dynamic>)
          .map((e) => CnPlace.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);
    } catch (_) {
      _items = <CnPlace>[];
    }
  }

  /// 搜索：精确名 > 名字开头 > 全路径开头 > 名字包含 > 全路径包含。
  /// 支持「青岛」「市南」「山东青岛」这类写法，离线秒出。
  static List<CnPlace> search(String q, {int limit = 40}) {
    final key = q.trim().replaceAll(RegExp(r'\s+'), '');
    if (key.isEmpty || _items.isEmpty) return <CnPlace>[];
    int score(CnPlace p) {
      final n = p.name;
      final s = p.full.replaceAll(' · ', '').replaceAll(' ', '');
      if (n == key) return 0;
      if (n.startsWith(key)) return 1;
      if (s.startsWith(key)) return 2;
      if (n.contains(key)) return 3;
      if (s.contains(key)) return 4;
      return 99;
    }

    final hits = <MapEntry<CnPlace, int>>[];
    for (final p in _items) {
      final s = score(p);
      if (s < 99) hits.add(MapEntry(p, s));
    }
    hits.sort((a, b) {
      final c = a.value.compareTo(b.value);
      if (c != 0) return c;
      final l = a.key.level.compareTo(b.key.level);
      if (l != 0) return l;
      return a.key.full.length.compareTo(b.key.full.length);
    });
    return hits.take(limit).map((e) => e.key).toList(growable: false);
  }

  static List<CnPlace> provinces() =>
      _items.where((e) => e.level == 1).toList(growable: false);

  static List<CnPlace> citiesOf(String province) => _items
      .where((e) => e.level == 2 && e.parent == province)
      .toList(growable: false);

  static List<CnPlace> districtsOf(String province, String city) => _items
      .where((e) =>
          e.level == 3 && e.parent == city && e.full.startsWith(province))
      .toList(growable: false);

  /// 按名称取一个地点（名字相同优先取级别高的，如「青岛市」取市不取区）。
  static CnPlace? exact(String name) {
    for (final p in _items) {
      if (p.name == name) return p;
    }
    return null;
  }
}
