import 'package:flutter/services.dart';

/// 调 Android 系统相册选一张图，返回复制到 App 私有目录后的绝对路径。
/// 不走第三方插件，也不需要存储权限；取消或失败返回 null。
class StickerPicker {
  static const _channel = MethodChannel('com.sunny.clean_tide/sticker');

  static Future<String?> pick() async {
    try {
      return await _channel.invokeMethod<String>('pickImage');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
