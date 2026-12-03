import 'dart:io';
import 'package:flutter/foundation.dart';
import 'models/place.dart';
import 'models/sticker.dart';
import 'models/tide.dart';
import 'models/weather.dart';
import 'services/cache_service.dart';
import 'services/tide_api.dart';
import 'services/weather_api.dart';
import 'services/widget_service.dart';
import 'theme/app_theme.dart';
import 'widgets/app_icons.dart';
import 'utils/weather_code.dart';

/// 全局状态：一个页面组共用一个状态，切页不重复请求。
/// 数据流：缓存 → 显示 → 联网刷新 → 覆盖显示。
class AppState extends ChangeNotifier {
  final _cache = CacheService();

  Place place = Place.defaultPlace;
  int themeIndex = 0;
  String iconSkin = 'modern'; // 图标皮肤 key，见 widgets/app_icons.dart 的 iconSkins

  // 插图：跟底色、天气图标三类各自独立，互不影响。
  String stickerKey = 'wanye';
  double stickerScale = 1.0;
  double stickerDx = 0.0; // -1.5=最左, 0=默认右下, 1.5=最右（跨度比旧版拉大）
  double stickerDy = 0.0; // -1.5=最下, 0=默认贴底, 1.5=最上
  bool stickerFlip = false; // 插图左右反转（水平镜像）
  List<String> customStickers = <String>[];
  // 桌面卡片底色：默认「无底色透明」，可在「整体底色」页切回彩色渐变。
  bool widgetTransparent = true;

  WeatherBundle? weather;
  TideBundle? tide;
  bool loading = false;
  String? error;
  DateTime? updatedAt;

  // 桌面卡片天气图标：用当前皮肤渲染好的 PNG 路径，随天气/皮肤变化重渲。
  String? _iconSig;
  String? _iconPath;

  bool _initialized = false;

  StickerItem get currentSticker =>
      resolveSticker(stickerKey, customStickers);

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;

    final saved = await _cache.defaultPlace();
    if (saved != null) place = saved;
    themeIndex = (await _cache.themeIndex()).clamp(0, themes.length - 1);
    iconSkin = await _cache.iconSkin();
    stickerKey = await _cache.stickerKey();
    stickerScale = (await _cache.stickerScale()).clamp(0.5, 1.8);
    stickerDx = (await _cache.stickerDx()).clamp(-1.5, 1.5);
    stickerDy = (await _cache.stickerDy()).clamp(-1.5, 1.5);
    stickerFlip = await _cache.stickerFlip();
    customStickers = await _cache.customStickers();
    widgetTransparent = await _cache.widgetTransparent();
    // 清掉已经被删掉的文件，避免留下空图。
    customStickers.removeWhere((p) => !File(p).existsSync());
    if (resolveSticker(stickerKey, customStickers).isNone &&
        stickerKey != kNoSticker) {
      stickerKey = kNoSticker;
    }

    await _restoreCache();
    notifyListeners();
    await _pushWidget(); // 冷启动先把桌面卡片喂上数据
    await refresh();
  }

  /// 把当前天气 / 地点 / 插图同步给安卓桌面卡片。
  /// 原生侧收到后立刻重画，并记下坐标供后台定时刷新使用。
  Future<void> _pushWidget() async {
    final w = weather;
    if (w == null) return;
    final c = w.current;
    final today = w.daily.isNotEmpty ? w.daily.first : null;

    // 卡片天气图标：用当前皮肤渲染成 PNG 推给原生贴图（与 App 内一致）。
    // 只在「天气码 / 昼夜 / 皮肤」变了才重渲，避免每次刷新都跑一遍。
    final sig = '${c.code}|${c.isDay ? 1 : 0}|$iconSkin';
    if (sig != _iconSig) {
      _iconSig = sig;
      _iconPath = await renderWeatherIconToFile(iconSkin, c.code, c.isDay, 200);
    }

    await WidgetService.push({
      'temp': c.temp,
      'code': c.code,
      'isDay': c.isDay ? 1 : 0,
      'feels': c.feelsLike,
      'humidity': c.humidity,
      'tMin': today?.tMin ?? c.temp,
      'tMax': today?.tMax ?? c.temp,
      'weatherText': weatherText(c.code),
      'place': place.name,
      'lat': place.lat,
      'lon': place.lon,
      'sticker': currentSticker.currentSource ?? '',
      // 动图帧列表：内置 assets 路径或相册抠图目录里的 png；>1 张时桌面卡片按帧轮播。
      'stickerFrames': currentSticker.isAnimated
          ? (currentSticker.frames ?? <String>[])
          : <String>[],
      'scale': stickerScale,
      'dx': stickerDx,
      'dy': stickerDy,
      'flip': stickerFlip ? 1 : 0,
      // 卡片渐变跟 App 当前主题主色一致（选「透明底」时原生活直接使用）
      // ignore: deprecated_member_use
      'themeColor': themes[themeIndex].primary.value,
      'transparent': widgetTransparent ? 1 : 0,
      'updated': (updatedAt ?? DateTime.now()).millisecondsSinceEpoch,
      // 皮肤同步：App 用选中皮肤渲好的天气图标 PNG 路径，原生直接贴图。
      'iconPath': _iconPath ?? '',
    });
  }

  /// 先把上次的数据摆出来，界面不白屏。
  /// 2026-11-13：天气 / 潮汐**分别恢复**，只要有一份缓存就先显示。
  /// 以前要求两份都齐全，境外接口偶发超时后缓存根本写不进去，导致每次冷启动都白屏。
  Future<void> _restoreCache() async {
    final (w, t, time, cachedPlace) = await _cache.read();
    if (cachedPlace == null) return;
    // 缓存必须是同一个地点的，切了地点不能用旧数据。
    if (cachedPlace.name != place.name ||
        (cachedPlace.lat - place.lat).abs() > 0.001) {
      return;
    }
    if (w != null) {
      try {
        weather = WeatherApi.parse(w);
      } catch (_) {}
    }
    if (t != null) {
      try {
        tide = TideApi.parse(t);
      } catch (_) {}
    }
    updatedAt = time;
  }

  /// 把单个请求包成「正文 + 失败原因」，天气挂了不影响潮汐，反之亦然。
  /// 2026-11-13：不再把所有异常吞成空串再笼统显示「检查网络」。
  Future<({String body, String? err})> _safe(
      Future<String> f, String label) async {
    try {
      return (body: await f, err: null);
    } catch (e) {
      return (body: '', err: '$label：${WeatherApi.reasonOf(e)}');
    }
  }

  Future<void> refresh({bool force = false}) async {
    // 30 分钟内且数据齐全，就不重复联网（省流量）。
    if (!force &&
        weather != null &&
        tide != null &&
        _cache.fresh(updatedAt)) {
      return;
    }

    loading = true;
    error = null;
    notifyListeners();
    try {
      // 天气和潮汐并行请求，各自独立失败（一个超时不影响另一个）。
      final results = await Future.wait([
        _safe(WeatherApi().fetchRaw(place), '天气'),
        _safe(TideApi().fetchRaw(place), '潮汐'),
      ]);
      final wr = results[0];
      final tr = results[1];
      final problems = <String>[];
      var got = false;

      if (wr.body.isNotEmpty) {
        try {
          weather = WeatherApi.parse(wr.body);
          got = true;
          // 谁成功就先存谁，不再要求天气+潮汐同时成功。
          await _cache.writeWeather(
            weather: wr.body,
            time: DateTime.now(),
            place: place,
          );
        } catch (e) {
          problems.add('天气数据格式异常（${WeatherApi.reasonOf(e)}）');
        }
      } else {
        problems.add(wr.err ?? '天气没取到');
      }

      if (tr.body.isNotEmpty) {
        try {
          tide = TideApi.parse(tr.body);
          got = true;
          await _cache.writeTide(tr.body);
        } catch (e) {
          problems.add('潮汐数据格式异常（${WeatherApi.reasonOf(e)}）');
        }
      } else {
        problems.add(tr.err ?? '潮汐没取到');
      }

      if (got) updatedAt = DateTime.now();
      // 注意：失败时不清空 weather / tide —— 有旧数据就继续显示，别再白屏。
      error = problems.isEmpty ? null : problems.join('；');
    } catch (e) {
      // 缓存写入等意外错误不能让「正在刷新」永远转圈。
      error = '刷新出错：${WeatherApi.reasonOf(e)}';
    } finally {
      loading = false;
      notifyListeners();
    }
    // 天气一更新，桌面卡片跟着变；失败也推（用已有旧数据重画，别让卡片空着）。
    try {
      await _pushWidget();
    } catch (_) {}
  }

  /// 换地点：天气和潮汐一起跟着换（需求里明确要求的）。
  Future<void> setPlace(Place p) async {
    place = p;
    weather = null;
    tide = null;
    updatedAt = null;
    error = null;
    notifyListeners();
    await _cache.saveDefaultPlace(p);
    await refresh(force: true);
  }

  /// 切换主题/底色，持久化后通知重建。
  Future<void> setTheme(int i) async {
    themeIndex = i.clamp(0, themes.length - 1);
    await _cache.saveTheme(themeIndex);
    notifyListeners();
    await _pushWidget();
  }

  /// 桌面卡片底色：透明（透出壁纸）/ 跟随整体底色的彩色渐变。
  /// 只影响桌面卡片，App 内界面不变；切完立刻重画卡片。
  Future<void> setWidgetTransparent(bool v) async {
    widgetTransparent = v;
    await _cache.saveWidgetTransparent(v);
    notifyListeners();
    await _pushWidget();
  }

  /// 切换图标皮肤，持久化后通知重建（首页、列表、底部导航一起换）。
  Future<void> setIconSkin(String key) async {
    iconSkin = key;
    await _cache.saveIconSkin(key);
    notifyListeners();
    await _pushWidget();
  }

  /// 选插图（内置或相册导入的），持久化后通知重建。
  Future<void> setSticker(String key) async {
    stickerKey = key;
    await _cache.saveStickerKey(key);
    notifyListeners();
    await _pushWidget(); // 卡片上的插图同步换
  }

  /// 大小真的能放大：0.5~1.8 倍线性生效，不再被旧的 110~170 像素上限卡死；
  /// 上限 1.8 是老板 11-11 定的「别搞太大，保持卡片原样」。
  Future<void> setStickerScale(double v) async {
    stickerScale = v.clamp(0.5, 1.8);
    await _cache.saveStickerScale(stickerScale);
    notifyListeners();
    await _pushWidget();
  }

  /// 上下左右位置，跨度 -1.5~1.5（比旧版拉大），实时预览、实时持久化。
  Future<void> setStickerOffset(double dx, double dy) async {
    stickerDx = dx.clamp(-1.5, 1.5);
    stickerDy = dy.clamp(-1.5, 1.5);
    await _cache.saveStickerOffset(stickerDx, stickerDy);
    notifyListeners();
    await _pushWidget();
  }

  /// 插图左右反转（水平镜像），实时预览、实时持久化。
  Future<void> setStickerFlip(bool v) async {
    stickerFlip = v;
    await _cache.saveStickerFlip(v);
    notifyListeners();
    await _pushWidget();
  }

  Future<void> resetStickerLayout() async {
    stickerScale = 1.0;
    stickerDx = 0.0;
    stickerDy = 0.0;
    stickerFlip = false;
    await _cache.saveStickerScale(1.0);
    await _cache.saveStickerOffset(0.0, 0.0);
    await _cache.saveStickerFlip(false);
    notifyListeners();
    await _pushWidget();
  }

  /// 相册导入：存路径并直接选为新插图。
  Future<void> addCustomSticker(String path) async {
    if (!customStickers.contains(path)) {
      customStickers.add(path);
      await _cache.saveCustomStickers(customStickers);
    }
    stickerKey = path;
    await _cache.saveStickerKey(path);
    notifyListeners();
    await _pushWidget();
  }

  /// 长按删除：文件 + 记录一起删；删掉当前正在用的就回到「不要插图」。
  /// 相册抠出来的静图是文件、动图是帧目录，两种都要能删。
  Future<void> removeCustomSticker(String path) async {
    customStickers.remove(path);
    try {
      final dir = Directory(path);
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      } else {
        final f = File(path);
        if (f.existsSync()) await f.delete();
      }
    } catch (_) {}
    await _cache.saveCustomStickers(customStickers);
    if (stickerKey == path) {
      stickerKey = kNoSticker;
      await _cache.saveStickerKey(stickerKey);
    }
    notifyListeners();
    await _pushWidget();
  }
}

/// 全局唯一实例：页面层 import 本文件即可拿到，单页应用不需要更复杂的依赖注入。
final appState = AppState();
