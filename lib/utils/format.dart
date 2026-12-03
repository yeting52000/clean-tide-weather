// 纯显示用的格式化小工具（不依赖任何三方库）。

String hm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String md(DateTime t) => '${t.month}/${t.day}';

String dayLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(d.year, d.month, d.day);
  final diff = target.difference(today).inDays;
  if (diff == 0) return '今天';
  if (diff == 1) return '明天';
  const week = ['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return week[d.weekday - 1];
}

String degree(num v) => '${v.round()}°';

String meters(num v) => '${v.toStringAsFixed(2)} m';

/// 风力等级的白话描述（按 m/s 粗分，够用就行）。
String windText(double kmh) {
  if (kmh < 5) return '微风';
  if (kmh < 20) return '轻风';
  if (kmh < 39) return '风力较大';
  return '风很大';
}
