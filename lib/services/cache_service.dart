import 'package:shared_preferences/shared_preferences.dart';
import '../models/place.dart';

/// 本地存储层：存默认地点 + 外观设置 + 上次拉到的两份原始 JSON。
/// 作用：弱网/断网先显示上次结果，30 分钟内不重复请求（省流量、不后台偷跑）。
class CacheService {
  static const _w = 'cache_weather_json';
  static const _t = 'cache_tide_json';
  static const _time = 'cache_time';
  static const _place = 'cache_place';
  static const _defaultPlace = 'default_place';
  static const _theme = 'theme_index';
  static const _iconSkin = 'icon_skin';
  static const _sticker = 'sticker_key';
  static const _stickerScale = 'sticker_scale';
  static const _stickerDx = 'sticker_dx';
  static const _stickerDy = 'sticker_dy';
  static const _stickerFlip = 'sticker_flip';
  static const _customStickers = 'custom_stickers';
  // 2026-11-12：桌面卡片底色是否「无底色透明」（默认透明）。
  static const _widgetTransparent = 'widget_transparent';
  static const ttl = Duration(minutes: 30);

  Future<int> themeIndex() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getInt(_theme) ?? 0;
  }

  Future<void> saveTheme(int i) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setInt(_theme, i);
  }

  Future<String> iconSkin() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString(_iconSkin) ?? 'modern';
  }

  Future<void> saveIconSkin(String key) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_iconSkin, key);
  }

  // ── 插图（跟底色、天气图标各自独立记住）──
  Future<String> stickerKey() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getString(_sticker) ?? 'wanye';
  }

  Future<void> saveStickerKey(String key) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_sticker, key);
  }

  Future<double> stickerScale() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getDouble(_stickerScale) ?? 1.0;
  }

  Future<void> saveStickerScale(double v) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setDouble(_stickerScale, v);
  }

  /// 插图位置：跨度 -1.5~1.5，0 是默认右下角。分别对应左右 / 上下偏移。
  Future<double> stickerDx() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getDouble(_stickerDx) ?? 0.0;
  }

  Future<double> stickerDy() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getDouble(_stickerDy) ?? 0.0;
  }

  Future<void> saveStickerOffset(double dx, double dy) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setDouble(_stickerDx, dx);
    await sp.setDouble(_stickerDy, dy);
  }

  /// 插图左右反转（水平镜像）。
  Future<bool> stickerFlip() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getBool(_stickerFlip) ?? false;
  }

  Future<void> saveStickerFlip(bool v) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_stickerFlip, v);
  }

  /// 桌面卡片底色：true=无底色透明（透壁纸），false=跟随整体底色的彩色渐变。
  Future<bool> widgetTransparent() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getBool(_widgetTransparent) ?? true;
  }

  Future<void> saveWidgetTransparent(bool v) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setBool(_widgetTransparent, v);
  }

  /// 相册导入后存的是 App 私有目录里的绝对路径列表。
  Future<List<String>> customStickers() async {
    final sp = await SharedPreferences.getInstance();
    return sp.getStringList(_customStickers) ?? <String>[];
  }

  Future<void> saveCustomStickers(List<String> paths) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setStringList(_customStickers, paths);
  }

  Future<Place?> defaultPlace() async {
    final sp = await SharedPreferences.getInstance();
    return Place.decode(sp.getString(_defaultPlace));
  }

  Future<void> saveDefaultPlace(Place p) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_defaultPlace, p.encode());
  }

  /// 返回 (天气JSON, 潮汐JSON, 缓存时间, 缓存对应的地点)
  Future<(String?, String?, DateTime?, Place?)> read() async {
    final sp = await SharedPreferences.getInstance();
    final ms = sp.getInt(_time);
    return (
      sp.getString(_w),
      sp.getString(_t),
      ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms),
      Place.decode(sp.getString(_place)),
    );
  }

  Future<void> write({
    required String weather,
    required String tide,
    required DateTime time,
    required Place place,
  }) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_w, weather);
    await sp.setString(_t, tide);
    await sp.setInt(_time, time.millisecondsSinceEpoch);
    await sp.setString(_place, place.encode());
  }

  /// 2026-11-13：天气和潮汐**分开存**。
  /// 以前必须两个都拉成功才写缓存；境外接口偶发超时时，一次失败就啥都不存，
  /// 导致每次冷启动都是空白页「检查网络」。现在谁成功就先存谁。
  Future<void> writeWeather({
    required String weather,
    required DateTime time,
    required Place place,
  }) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_w, weather);
    await sp.setInt(_time, time.millisecondsSinceEpoch);
    await sp.setString(_place, place.encode());
  }

  Future<void> writeTide(String tide) async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString(_t, tide);
  }

  bool fresh(DateTime? t) =>
      t != null && DateTime.now().difference(t) < ttl;
}
