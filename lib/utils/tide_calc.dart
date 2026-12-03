import '../models/tide.dart';

/// 【核心算法】把「逐小时海平面高度」变成赶海能用的信息。
///
/// 免费接口不直接给「几点满潮、几点干潮」，只给每小时一个潮位数字。
/// 所以这里做两件事：
///   1) 找局部最高/最低点 = 高潮/低潮；再用三点抛物线插值把时刻精确到分钟级。
///   2) 挑出白天最低的那个低潮，往前推 2 小时 = 建议赶海窗口。
///      （赶海要在最低潮前 1~2 小时到，露出的滩面最大）
class TideCalc {
  TideCalc._();

  static List<TideExtreme> extremes(List<TidePoint> pts) {
    final out = <TideExtreme>[];
    for (int i = 1; i < pts.length - 1; i++) {
      final a = pts[i - 1].height;
      final b = pts[i].height;
      final c = pts[i + 1].height;

      // 比左右都高 → 高潮；比左右都低 → 低潮。
      // 用 > / < 而不是 >= / <=，避免一段平线被算成好几个潮。
      if (b > a && b >= c) {
        out.add(TideExtreme(
          time: _refine(pts[i].time, a, b, c),
          height: b,
          isHigh: true,
        ));
      } else if (b < a && b <= c) {
        out.add(TideExtreme(
          time: _refine(pts[i].time, a, b, c),
          height: b,
          isHigh: false,
        ));
      }
    }
    return out;
  }

  /// 抛物线顶点修正：三点 (-1,a) (0,b) (1,c) 的极值位置
  /// delta = 0.5*(a-c)/(a-2b+c)，单位是小时。
  static DateTime _refine(DateTime t, double a, double b, double c) {
    final denom = a - 2 * b + c;
    if (denom.abs() < 1e-9) return t;
    var delta = 0.5 * (a - c) / denom;
    if (delta > 1) delta = 1;
    if (delta < -1) delta = -1;
    return t.add(Duration(minutes: (delta * 60).round()));
  }

  /// 按「今天起 7 天」分组，并给每天算出最佳赶海低潮。
  static List<TideDay> groupByDay(List<TideExtreme> ex, DateTime now,
      {int days = 7}) {
    final today = DateTime(now.year, now.month, now.day);
    final result = <TideDay>[];

    for (int d = 0; d < days; d++) {
      final day = today.add(Duration(days: d));
      final inDay = ex
          .where((e) =>
              e.time.year == day.year &&
              e.time.month == day.month &&
              e.time.day == day.day)
          .toList();

      // 只认白天(06:00-19:00)的低潮，夜里退潮没法赶海。
      final dayLows = inDay
          .where((e) => !e.isHigh && e.time.hour >= 6 && e.time.hour < 19)
          .toList();
      dayLows.sort((x, y) => x.height.compareTo(y.height));

      result.add(TideDay(
        date: day,
        extremes: inDay,
        bestDayLow: dayLows.isEmpty ? null : dayLows.first,
      ));
    }
    return result;
  }

  /// 当前是在涨潮还是退潮：看当前时刻所处的那一小时潮位是升还是降。
  static bool? isEbbing(List<TidePoint> pts, DateTime now) {
    for (int i = 0; i < pts.length - 1; i++) {
      if (!now.isBefore(pts[i].time) && now.isBefore(pts[i + 1].time)) {
        return pts[i + 1].height < pts[i].height;
      }
    }
    return null;
  }

  /// 当前潮位（接口没给 current 时，用逐小时数据线性插值兜底）。
  static double? levelAt(List<TidePoint> pts, DateTime now) {
    for (int i = 0; i < pts.length - 1; i++) {
      if (!now.isBefore(pts[i].time) && now.isBefore(pts[i + 1].time)) {
        final span = pts[i + 1].time.difference(pts[i].time).inMinutes;
        if (span <= 0) return pts[i].height;
        final ratio = now.difference(pts[i].time).inMinutes / span;
        return pts[i].height + (pts[i + 1].height - pts[i].height) * ratio;
      }
    }
    return pts.isEmpty ? null : pts.last.height;
  }

  static TideBundle build(
    List<TidePoint> pts, {
    double? currentLevel,
    DateTime? now,
  }) {
    final t = now ?? DateTime.now();
    final ex = extremes(pts);
    final futureLows =
        ex.where((e) => !e.isHigh && e.time.isAfter(t)).toList();
    final DateTime? nextLow = futureLows.isEmpty ? null : futureLows.first.time;

    return TideBundle(
      points: pts,
      days: groupByDay(ex, t),
      currentLevel: currentLevel ?? levelAt(pts, t),
      isEbbing: isEbbing(pts, t),
      nextLow: nextLow,
      fetchedAt: t,
    );
  }
}
