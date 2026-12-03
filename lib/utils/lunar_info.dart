import 'package:lunar/lunar.dart';

/// 农历 + 潮汐类型（大潮/中潮/小潮）的换算。
/// 潮汐主要由月球引潮力驱动，所以跟着农历走：
///   - 朔(初一)、望(十五/十六)前后潮差最大 → 大潮
///   - 上弦/下弦(初七初八、廿二廿三)前后潮差最小 → 小潮
///   - 其余 → 中潮
class LunarInfo {
  final String monthCn; // 九月
  final String dayCn; // 十六
  final String full; // 农历 九月十六
  final String tideType; // 大潮 / 中潮 / 小潮
  final String tideTip; // 一句白话说明

  const LunarInfo({
    required this.monthCn,
    required this.dayCn,
    required this.full,
    required this.tideType,
    required this.tideTip,
  });
}

LunarInfo lunarOf(DateTime d) {
  final l = Lunar.fromDate(d);
  final monthCn = l.getMonthInChinese();
  final dayCn = l.getDayInChinese();
  final day = l.getDay();

  String type;
  String tip;
  if (day == 1 || day == 15 || day == 16) {
    type = '大潮';
    tip = '朔/望前后，潮差最大，滩涂露得最多，赶海最划算';
  } else if (day == 7 || day == 8 || day == 22 || day == 23) {
    type = '小潮';
    tip = '上/下弦前后，潮差最小，海水变化平缓';
  } else {
    type = '中潮';
    tip = '潮汐适中，介于大潮与小潮之间';
  }

  return LunarInfo(
    monthCn: monthCn,
    dayCn: dayCn,
    full: '农历 $monthCn$dayCn',
    tideType: type,
    tideTip: tip,
  );
}
