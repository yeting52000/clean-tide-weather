import 'package:flutter/material.dart';

/// WMO 天气代码 → 中文描述 + 图标。
/// WMO 代码是国际气象组织给天气现象编的号，接口返回的天气就是一串数字。
/// 图标用系统 Material 图标（兼容性最好），全部按主题色统一着色。

String weatherText(int c) {
  if (c == 0) return '晴';
  if (c == 1) return '大部晴朗';
  if (c == 2) return '局部多云';
  if (c == 3) return '阴';
  if (c == 45 || c == 48) return '有雾';
  if (c >= 51 && c <= 57) return '毛毛雨';
  if (c >= 61 && c <= 65) return '降雨';
  if (c == 66 || c == 67) return '冻雨';
  if (c >= 71 && c <= 77) return '降雪';
  if (c >= 80 && c <= 82) return '阵雨';
  if (c == 85 || c == 86) return '阵雪';
  if (c == 95) return '雷雨';
  // 2026-11-27：原「雷雨伴冰雹」5 字会把胶囊文字挤出框，压到 4 字
  if (c == 96 || c == 99) return '雷雨冰雹';
  return '天气不明';
}

IconData weatherIcon(int c, {bool isDay = true}) {
  if (c == 0 || c == 1) {
    return isDay ? Icons.wb_sunny : Icons.nights_stay;
  }
  if (c == 2) return Icons.wb_cloudy;
  if (c == 3) return Icons.cloud;
  if (c == 45 || c == 48) return Icons.blur_on;
  if (c >= 51 && c <= 67) return Icons.grain;
  if (c >= 71 && c <= 77) return Icons.ac_unit;
  if (c >= 80 && c <= 86) return Icons.grain;
  if (c >= 95) return Icons.flash_on;
  return Icons.wb_cloudy;
}
