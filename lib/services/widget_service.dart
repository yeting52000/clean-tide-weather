import 'package:flutter/services.dart';

/// 桌面卡片数据桥：Flutter 把当前天气 / 地点 / 插图写给安卓原生小部件。
/// 原生侧收到后会立刻重画卡片，并把它存下来供后台定时刷新时复用。
/// 这里只负责「传话」，不 import app_state，避免循环依赖。
class WidgetService {
  WidgetService._();

  static const MethodChannel _channel =
      MethodChannel('com.sunny.clean_tide/widget');

  /// data 字段见 app_state.dart 的 _pushWidget()。
  static Future<void> push(Map<String, dynamic> data) async {
    try {
      await _channel.invokeMethod('update', data);
    } on MissingPluginException {
      // 非安卓平台（或老版本原生侧）没有这个通道，静默忽略。
    } on PlatformException {
      // 卡片原生侧出错不能拖累 App 本身。
    }
  }

  /// 立刻重画一次桌面卡片（设置页的「立即刷新」按钮）。
  static Future<void> refresh() async {
    try {
      await _channel.invokeMethod('refresh');
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }

  /// 打开本应用的系统设置页，引导老板在荣耀手机上允许自启动 / 后台活动。
  static Future<void> openAppSettings() async {
    try {
      await _channel.invokeMethod('openAppSettings');
    } on PlatformException {
      // 忽略
    } on MissingPluginException {
      // 忽略
    }
  }
}
