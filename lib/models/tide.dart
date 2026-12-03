// 潮汐数据模型。
// 说明：接口只给「逐小时海平面高度」，高低潮时刻是 App 本地算出来的（见 tide_calc.dart）。

class TidePoint {
  final DateTime time;
  final double height; // 米，相对全球平均海平面

  const TidePoint({required this.time, required this.height});
}

class TideExtreme {
  final DateTime time;
  final double height;
  final bool isHigh; // true=高潮(满潮)  false=低潮(干潮)

  const TideExtreme({
    required this.time,
    required this.height,
    required this.isHigh,
  });
}

class TideDay {
  final DateTime date;
  final List<TideExtreme> extremes;

  /// 当天白天(06:00-19:00)最低的那个低潮 —— 赶海就看它。
  final TideExtreme? bestDayLow;

  const TideDay({
    required this.date,
    required this.extremes,
    required this.bestDayLow,
  });

  bool get canForage => bestDayLow != null;

  DateTime? get windowStart =>
      bestDayLow?.time.subtract(const Duration(hours: 2));

  DateTime? get windowEnd => bestDayLow?.time;
}

class TideBundle {
  final List<TidePoint> points;
  final List<TideDay> days; // 7 天
  final double? currentLevel;
  final bool? isEbbing; // true=正在退潮
  final DateTime? nextLow;
  final DateTime fetchedAt;

  const TideBundle({
    required this.points,
    required this.days,
    required this.currentLevel,
    required this.isEbbing,
    required this.nextLow,
    required this.fetchedAt,
  });
}
