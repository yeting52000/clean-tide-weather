import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

/// 天气「场景」分类，比 WMO 代码更粗，够图标用。
enum WKind { sun, moon, cloudSun, cloud, fog, rain, snow, thunder }

/// WMO 天气代码 → 图标场景。
WKind kindOf(int c) {
  if (c == 0) return WKind.sun;
  if (c == 1 || c == 2) return WKind.cloudSun;
  if (c == 3) return WKind.cloud;
  if (c == 45 || c == 48) return WKind.fog;
  if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return WKind.rain;
  if ((c >= 71 && c <= 77) || (c >= 85 && c <= 86)) return WKind.snow;
  if (c >= 95) return WKind.thunder;
  return WKind.cloud;
}

/// 15 套图标皮肤（老板 2026-11-06 定：只保留「童趣萌」，其余全部换掉，
/// 每套必须有自己独立的造型语言，不能只是同一张笑脸换个颜色）。
/// 前 8 个 key 沿用旧值，保证已经装过 App 的本地缓存不会失效。
enum IconSkin {
  modern, // 童趣萌（保留）
  cute, // 少女粉
  steady, // 扁平几何
  classic, // 极简线稿
  cyber, // 像素 8bit
  vintage, // 霓虹赛博
  mech, // 拟物立体
  jelly, // 青绿山水（保留 key，兼容已装机缓存）
  qianjiang, // 浅绛秋山
  qinghua, // 青花瓷韵
  dunhuang, // 敦煌重彩
  paper, // 剪纸层叠
  crayon, // 蜡笔涂鸦
  glass, // 玻璃拟态
  gear, // 机械齿轮
  cube, // 等距积木
  badge, // 复古徽章
  night, // 夜光童话
  pix16, // 16bit 像素（复杂多色 · 满填充）
  pixdn, // 霓虹像素（同款骨架 · 荧光配色）
  pixold, // 经典像素（v1.1.7 原版 · 老板点名额外保留）
  lcd, // 掌机段码屏（深炭屏 · 段码仪表 · 四阶抖动）
  dots, // 点阵光场（LED 圆点 · 距离场亮度渐变）
  wave, // 电路波形（PCB 折线 · 焊盘过孔 · 底部总线）
}

/// 造型语言：决定「怎么画」，不是「涂什么颜色」。
enum ShapeLang {
  kawaii,
  girl,
  flat,
  line,
  pixel,
  neon,
  skeuo,
  ink, // 旧的纯黑墨团，保留枚举但不再用于任何皮肤
  qinglv,
  qianjiang,
  qinghua,
  dunhuang,
  paper,
  crayon,
  glass,
  gear,
  cube,
  badge,
  night,
}

class SkinMeta {
  final String key; // 存到本地缓存里的标识
  final String name;
  final String desc;
  final IconSkin id;
  final ShapeLang lang;
  const SkinMeta(this.key, this.name, this.desc, this.id, this.lang);
}

const List<SkinMeta> iconSkins = [
  // 老板点名「额外保留」的 v1.1.7 原版像素，放列表第一位，一眼能找到。
  SkinMeta('pixold', '经典像素 · 原版', '找回的旧版 · 橙黄日 / 蓝阶梯云',
      IconSkin.pixold, ShapeLang.pixel),
  SkinMeta('modern', '童趣萌', '糖果色 · 大眼笑脸', IconSkin.modern, ShapeLang.kawaii),
  SkinMeta('cute', '少女粉', '丝带爱心 · 无脸', IconSkin.cute, ShapeLang.girl),
  SkinMeta('steady', '扁平几何', '纯色块 · 无描边', IconSkin.steady, ShapeLang.flat),
  SkinMeta('classic', '极简线稿', '单色细线 · 留白', IconSkin.classic, ShapeLang.line),
  SkinMeta('cyber', '像素 8bit', '方块网格 · 锯齿', IconSkin.cyber, ShapeLang.pixel),
  SkinMeta('vintage', '霓虹赛博', '荧光描边 · 辉光', IconSkin.vintage, ShapeLang.neon),
  SkinMeta('mech', '拟物立体', '渐变球 · 强高光', IconSkin.mech, ShapeLang.skeuo),
  SkinMeta('jelly', '青绿山水', '大青绿 · 千里江山', IconSkin.jelly, ShapeLang.qinglv),
  SkinMeta('paper', '剪纸层叠', '三层错位纸片', IconSkin.paper, ShapeLang.paper),
  SkinMeta('crayon', '蜡笔涂鸦', '歪扭双线 · 斜纹', IconSkin.crayon, ShapeLang.crayon),
  SkinMeta('glass', '玻璃拟态', '半透明 · 折射高光', IconSkin.glass, ShapeLang.glass),
  SkinMeta('gear', '机械齿轮', '八边形 · 齿轮铆钉', IconSkin.gear, ShapeLang.gear),
  SkinMeta('cube', '等距积木', '等轴测立方体', IconSkin.cube, ShapeLang.cube),
  SkinMeta('badge', '复古徽章', '双环放射 · 缎带', IconSkin.badge, ShapeLang.badge),
  SkinMeta('night', '夜光童话', '月牙星点 · 柔光', IconSkin.night, ShapeLang.night),
  SkinMeta('pix16', '16bit 像素', '多色 · 满填充 · 带描边层次', IconSkin.pix16, ShapeLang.pixel),
  SkinMeta('pixdn', '霓虹像素', '荧光配色 · 同款像素骨架', IconSkin.pixdn, ShapeLang.pixel),
  // 2026-11-11 新增三套电子系，造型语言各不相同（不是同一张图换色）。
  SkinMeta('lcd', '掌机段码屏', '深炭屏 · 段码仪表 · 四阶抖动颗粒',
      IconSkin.lcd, ShapeLang.pixel),
  SkinMeta('dots', '点阵光场', 'LED 光点 · 亮度渐变 · 满铺光晕',
      IconSkin.dots, ShapeLang.neon),
  SkinMeta('wave', '电路波形', 'PCB 折线 · 焊盘过孔 · 荧光走线',
      IconSkin.wave, ShapeLang.neon),
  SkinMeta('qianjiang', '浅绛秋山', '淡墨勾线 · 朱点秋叶', IconSkin.qianjiang, ShapeLang.qianjiang),
  SkinMeta('qinghua', '青花瓷韵', '钴蓝线描 · 海水江崖', IconSkin.qinghua, ShapeLang.qinghua),
  SkinMeta('dunhuang', '敦煌重彩', '土红石绿 · 飞天飘带', IconSkin.dunhuang, ShapeLang.dunhuang),
];

IconSkin skinOf(String key) {
  for (final s in iconSkins) {
    if (s.key == key) return s.id;
  }
  return IconSkin.modern;
}

ShapeLang langOf(String key) {
  for (final s in iconSkins) {
    if (s.key == key) return s.lang;
  }
  return ShapeLang.kawaii;
}

/// 一套皮肤的全部视觉参数。只有配色，造型由 ShapeLang 决定。
class _Spec {
  final IconSkin id;
  final ShapeLang lang;
  final Color sun1, sun2, cloud1, cloud2, accent, accent2, moon, line;
  const _Spec({
    required this.id,
    required this.lang,
    required this.sun1,
    required this.sun2,
    required this.cloud1,
    required this.cloud2,
    required this.accent,
    required this.accent2,
    required this.moon,
    required this.line,
  });
}

_Spec specOf(IconSkin id) {
  switch (id) {
    case IconSkin.modern: // 童趣萌（保留原样）
      return const _Spec(
        id: IconSkin.modern, lang: ShapeLang.kawaii,
        sun1: Color(0xFFFFD84D), sun2: Color(0xFFFFA726),
        cloud1: Color(0xFFFFFFFF), cloud2: Color(0xFFD8EAF8),
        accent: Color(0xFF4FC3F7), accent2: Color(0xFFFF8A80),
        moon: Color(0xFFFFE9A8), line: Color(0xFF4A3B52),
      );
    case IconSkin.cute: // 少女粉
      return const _Spec(
        id: IconSkin.cute, lang: ShapeLang.girl,
        sun1: Color(0xFFFFB6D9), sun2: Color(0xFFFF6FA8),
        cloud1: Color(0xFFFFF3FA), cloud2: Color(0xFFFFC2E0),
        accent: Color(0xFFFF5C9E), accent2: Color(0xFFB28DFF),
        moon: Color(0xFFFFD9F0), line: Color(0xFF8A4A72),
      );
    case IconSkin.steady: // 扁平几何
      return const _Spec(
        id: IconSkin.steady, lang: ShapeLang.flat,
        sun1: Color(0xFFF5A623), sun2: Color(0xFFE8743B),
        cloud1: Color(0xFF4A90D9), cloud2: Color(0xFF2F6F8F),
        accent: Color(0xFF2F8FBF), accent2: Color(0xFFE8743B),
        moon: Color(0xFFF2C14E), line: Color(0xFF2B3A45),
      );
    case IconSkin.classic: // 极简线稿
      return const _Spec(
        id: IconSkin.classic, lang: ShapeLang.line,
        sun1: Color(0xFF3F5A68), sun2: Color(0xFF3F5A68),
        cloud1: Color(0xFF3F5A68), cloud2: Color(0xFF3F5A68),
        accent: Color(0xFF3F5A68), accent2: Color(0xFF3F5A68),
        moon: Color(0xFF3F5A68), line: Color(0xFF3F5A68),
      );
    case IconSkin.cyber: // 像素 8bit
      return const _Spec(
        id: IconSkin.cyber, lang: ShapeLang.pixel,
        sun1: Color(0xFFFFD23F), sun2: Color(0xFFFF8C42),
        cloud1: Color(0xFF7BDFF2), cloud2: Color(0xFF3D8FB8),
        accent: Color(0xFF3D8FB8), accent2: Color(0xFFEE6C4D),
        moon: Color(0xFFF7E8A4), line: Color(0xFF22303C),
      );
    case IconSkin.pixold: // 经典像素 · 原版（v1.1.7 简单 2 拼色）
      return const _Spec(
        id: IconSkin.pixold, lang: ShapeLang.pixel,
        sun1: Color(0xFFFFC93C), sun2: Color(0xFFFF8A2B),
        cloud1: Color(0xFF8ED8F8), cloud2: Color(0xFF3E8FC9),
        accent: Color(0xFF3E8FC9), accent2: Color(0xFF2A6FA8),
        moon: Color(0xFFFFE9A0), line: Color(0xFF2A3A4A),
      );
    case IconSkin.vintage: // 霓虹赛博
      return const _Spec(
        id: IconSkin.vintage, lang: ShapeLang.neon,
        sun1: Color(0xFFFF3FA4), sun2: Color(0xFF9B5CFF),
        cloud1: Color(0xFF26E0FF), cloud2: Color(0xFF5A6BFF),
        accent: Color(0xFF26E0FF), accent2: Color(0xFFFF3FA4),
        moon: Color(0xFFFFE86B), line: Color(0xFF2A1B4A),
      );
    case IconSkin.mech: // 拟物立体
      return const _Spec(
        id: IconSkin.mech, lang: ShapeLang.skeuo,
        sun1: Color(0xFFFFE9A8), sun2: Color(0xFFE8862B),
        cloud1: Color(0xFFFFFFFF), cloud2: Color(0xFF9FB8C8),
        accent: Color(0xFF3E9BD8), accent2: Color(0xFF2B5F86),
        moon: Color(0xFFFFF0C0), line: Color(0xFF6B4A2F),
      );
    case IconSkin.jelly: // 青绿山水
      return const _Spec(
        id: IconSkin.jelly, lang: ShapeLang.qinglv,
        sun1: Color(0xFFD9A441), sun2: Color(0xFFB98B2E),
        cloud1: Color(0xFFFBF6E9), cloud2: Color(0xFFA9CDBB),
        accent: Color(0xFF2E7D8F), accent2: Color(0xFF6FA98A),
        moon: Color(0xFFFBF6E9), line: Color(0xFF2E7D8F),
      );
    case IconSkin.qianjiang: // 浅绛秋山
      return const _Spec(
        id: IconSkin.qianjiang, lang: ShapeLang.qianjiang,
        sun1: Color(0xFFC0563A), sun2: Color(0xFFD9A441),
        cloud1: Color(0xFFF5EFE2), cloud2: Color(0xFFE8D2B4),
        accent: Color(0xFF7A756B), accent2: Color(0xFFB9673F),
        moon: Color(0xFFF5EFE2), line: Color(0xFF7A756B),
      );
    case IconSkin.qinghua: // 青花瓷韵
      return const _Spec(
        id: IconSkin.qinghua, lang: ShapeLang.qinghua,
        sun1: Color(0xFF2F5FA8), sun2: Color(0xFF1E427A),
        cloud1: Color(0xFFF7F4EA), cloud2: Color(0xFF7FA6D9),
        accent: Color(0xFF2F5FA8), accent2: Color(0xFF7FA6D9),
        moon: Color(0xFFF7F4EA), line: Color(0xFF2F5FA8),
      );
    case IconSkin.dunhuang: // 敦煌重彩
      return const _Spec(
        id: IconSkin.dunhuang, lang: ShapeLang.dunhuang,
        sun1: Color(0xFFB04A3A), sun2: Color(0xFFD2A15C),
        cloud1: Color(0xFFF0E4CC), cloud2: Color(0xFF5E8C7A),
        accent: Color(0xFF3E5E86), accent2: Color(0xFFB04A3A),
        moon: Color(0xFFF0E4CC), line: Color(0xFF3E5E86),
      );
    case IconSkin.paper: // 剪纸层叠
      return const _Spec(
        id: IconSkin.paper, lang: ShapeLang.paper,
        sun1: Color(0xFFFF8A5B), sun2: Color(0xFFE8573F),
        cloud1: Color(0xFF7ED0B4), cloud2: Color(0xFF2E8B72),
        accent: Color(0xFF3D7FC1), accent2: Color(0xFFF4C95D),
        moon: Color(0xFFFFE0A3), line: Color(0xFF37474F),
      );
    case IconSkin.crayon: // 蜡笔涂鸦
      return const _Spec(
        id: IconSkin.crayon, lang: ShapeLang.crayon,
        sun1: Color(0xFFFFC46B), sun2: Color(0xFFF08C5A),
        cloud1: Color(0xFFD9E7C8), cloud2: Color(0xFF8FBF9F),
        accent: Color(0xFF6FA8A0), accent2: Color(0xFFE59AA6),
        moon: Color(0xFFF7E2A8), line: Color(0xFF5C5148),
      );
    case IconSkin.glass: // 玻璃拟态
      return const _Spec(
        id: IconSkin.glass, lang: ShapeLang.glass,
        sun1: Color(0xFF8FD3FF), sun2: Color(0xFF5B8DEF),
        cloud1: Color(0xFFD8ECFF), cloud2: Color(0xFF7FB2E8),
        accent: Color(0xFF5BC8E8), accent2: Color(0xFFB28DFF),
        moon: Color(0xFFE6DBFF), line: Color(0xFF3A5A8C),
      );
    case IconSkin.gear: // 机械齿轮
      return const _Spec(
        id: IconSkin.gear, lang: ShapeLang.gear,
        sun1: Color(0xFFB8C4CC), sun2: Color(0xFF6E7D88),
        cloud1: Color(0xFF9AAAB5), cloud2: Color(0xFF5C6D78),
        accent: Color(0xFFE0A030), accent2: Color(0xFF4A5A66),
        moon: Color(0xFFD8E2E8), line: Color(0xFF2E3A44),
      );
    case IconSkin.cube: // 等距积木
      return const _Spec(
        id: IconSkin.cube, lang: ShapeLang.cube,
        sun1: Color(0xFFFFD45C), sun2: Color(0xFFE8873B),
        cloud1: Color(0xFF6FC4E8), cloud2: Color(0xFF2F7FB0),
        accent: Color(0xFF4FA9D8), accent2: Color(0xFFEF6B5B),
        moon: Color(0xFFFFE8A8), line: Color(0xFF2B3A45),
      );
    case IconSkin.badge: // 复古徽章
      return const _Spec(
        id: IconSkin.badge, lang: ShapeLang.badge,
        sun1: Color(0xFFE7B84B), sun2: Color(0xFFB87B2E),
        cloud1: Color(0xFFF4E7C8), cloud2: Color(0xFFC9A86A),
        accent: Color(0xFF8C3B32), accent2: Color(0xFF3C5A66),
        moon: Color(0xFFF7E3B0), line: Color(0xFF4A3524),
      );
    case IconSkin.night: // 夜光童话
      return const _Spec(
        id: IconSkin.night, lang: ShapeLang.night,
        sun1: Color(0xFF7C6BD6), sun2: Color(0xFF3F3A8C),
        cloud1: Color(0xFF8FA8E8), cloud2: Color(0xFF4A5AA8),
        accent: Color(0xFF9BE8FF), accent2: Color(0xFFFFD98A),
        moon: Color(0xFFFFF0B0), line: Color(0xFF2B2A5A),
      );
    case IconSkin.pix16:
      return const _Spec(
        id: IconSkin.pix16, lang: ShapeLang.pixel,
        sun1: Color(0xFFE23F), sun2: Color(0xFF9E2C),
        cloud1: Color(0xFFFFFFFF), cloud2: Color(0xFFBFD7EA),
        accent: Color(0xFF3FA9F5), accent2: Color(0xFF1E6FB0),
        moon: Color(0xFFFFF1B8), line: Color(0xFF2A3B4D),
      );
    case IconSkin.pixdn:
      return const _Spec(
        id: IconSkin.pixdn, lang: ShapeLang.pixel,
        sun1: Color(0xFFE13F), sun2: Color(0xFFFF5CA8),
        cloud1: Color(0xFF8A7BFF), cloud2: Color(0xFF4B3FB0),
        accent: Color(0xFF2EE6FF), accent2: Color(0xFF1AA6FF),
        moon: Color(0xFFC8B6FF), line: Color(0xFF160B2E),
      );
    // 电子系三套：配色只给潮汐小图标用，天气图标由各自独立 painter 绘制。
    case IconSkin.lcd: // 掌机段码屏 · 深炭底冷灰阶 + 琥珀
      return const _Spec(
        id: IconSkin.lcd, lang: ShapeLang.pixel,
        sun1: Color(0xFFFFC24A), sun2: Color(0xFF9AAAB6),
        cloud1: Color(0xFFE2ECF2), cloud2: Color(0xFF586772),
        accent: Color(0xFF94A4B0), accent2: Color(0xFF2B343C),
        moon: Color(0xFFE2ECF2), line: Color(0xFF151B21),
      );
    case IconSkin.dots: // 点阵光场 · 荧光青紫
      return const _Spec(
        id: IconSkin.dots, lang: ShapeLang.neon,
        sun1: Color(0xFFFF8A2B), sun2: Color(0xFFFFE488),
        cloud1: Color(0xFF8FE8FF), cloud2: Color(0xFF2E7DE0),
        accent: Color(0xFF9B5CFF), accent2: Color(0xFF2EE6FF),
        moon: Color(0xFFD6C6FF), line: Color(0xFF0E1626),
      );
    case IconSkin.wave: // 电路波形 · 青绿荧光走线
      return const _Spec(
        id: IconSkin.wave, lang: ShapeLang.neon,
        sun1: Color(0xFFFFC24A), sun2: Color(0xFF3DE0B0),
        cloud1: Color(0xFF28C8F0), cloud2: Color(0xFF1B2E38),
        accent: Color(0xFF3DE0B0), accent2: Color(0xFF28C8F0),
        moon: Color(0xFFB8F0FF), line: Color(0xFF0E1A22),
      );
  }
}

/// 自绘天气图标。skin 传皮肤 key（见 iconSkins），全 App 统一。
/// - active=false 整体转灰（底部导航未选中态）。
/// - bg 参数保留兼容，但**不画任何底/圈**（老板要求彻底去掉白圈）。
/// - isDay=false 且晴天时画月亮。
class WeatherIcon extends StatelessWidget {
  final WKind kind;
  final double size;
  final bool active;
  final bool isDay;
  final bool bg;
  final String skin;

  const WeatherIcon(
    this.kind, {
    super.key,
    this.size = 24,
    this.active = true,
    this.isDay = true,
    this.bg = false,
    this.skin = 'modern',
  });

  @override
  Widget build(BuildContext context) {
    final draw = (kind == WKind.sun && !isDay) ? WKind.moon : kind;
    final spec = specOf(skinOf(skin));
    return SizedBox(
      width: size,
      height: size,
      // 2026-11-21 性能修复：图标是自绘静态内容，用 RepaintBoundary 隔离成独立层，
      // 列表滚动时复用已栅格化的结果，不再反复执行 441 点阵/模糊等昂贵绘制。
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _WIconPainter(draw, active, spec),
          size: Size(size, size),
        ),
      ),
    );
  }
}

/// 把「当前选中的皮肤」天气图标渲染成 PNG 文件，供桌面卡片原生端直接贴图。
/// 这样卡片上的天气图标和 App 内点选的那套皮肤 100% 一致
/// （老板 2026-11-12 要求：卡片天气图标要跟着 App 里选的一样）。
/// 返回文件路径；任何异常都返回 null（原生会自动回退到内置画法）。
/// [px] 为渲染像素边长，内部按此尺寸出图，原生端再按需缩放，保证清晰不糊。
Future<String?> renderWeatherIconToFile(
  String skinKey,
  int code,
  bool isDay,
  double px,
) async {
  try {
    final draw = (kindOf(code) == WKind.sun && !isDay) ? WKind.moon : kindOf(code);
    final spec = specOf(skinOf(skinKey));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _WIconPainter(draw, true, spec).paint(canvas, Size(px, px));
    final picture = recorder.endRecording();
    final img = await picture.toImage(px.toInt(), px.toInt());
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return null;
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/widget_weather_icon.png');
    await file.writeAsBytes(bytes.buffer.asUint8List());
    return file.path;
  } catch (_) {
    return null;
  }
}

/// 把单个天气图标渲染成内存图片（供长列表预渲染缓存用）。
/// [px] 是渲染像素边长（一般是逻辑尺寸 × 设备像素比，保证清晰）。
/// 拿不到时返回 null，调用方回退到自绘 WeatherIcon。
Future<ui.Image?> renderWeatherIconImage(
  String skinKey,
  WKind kind,
  double px, {
  bool active = true,
  bool isDay = true,
}) async {
  try {
    final draw = (kind == WKind.sun && !isDay) ? WKind.moon : kind;
    final spec = specOf(skinOf(skinKey));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    _WIconPainter(draw, active, spec).paint(canvas, Size(px, px));
    final picture = recorder.endRecording();
    return await picture.toImage(px.round(), px.round());
  } catch (_) {
    return null;
  }
}

class _WIconPainter extends CustomPainter {
  final WKind kind;
  final bool active;
  final _Spec s;
  _WIconPainter(this.kind, this.active, this.s);

  Color tone(Color c) =>
      active ? c : Color.lerp(c, const Color(0xFF9AA4AE), 0.82)!;

  Paint fill(Color c) => Paint()..color = tone(c);
  Paint fillA(Color c, double a) => Paint()..color = tone(c).withOpacity(a);

  Paint sk(Color c, double w) => Paint()
    ..color = tone(c)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  Paint halo(Color c, double r) => Paint()
    ..color = tone(c).withOpacity(0.55)
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, r);

  Paint shader(Gradient g, Rect r) => Paint()..shader = g.createShader(r);

  @override
  void paint(Canvas c, Size size) {
    final p = size.width;
    // 电子系三套走完全独立的造型，绝不落进 _scene 的通用画法里。
    if (s.id == IconSkin.lcd ||
        s.id == IconSkin.dots ||
        s.id == IconSkin.wave) {
      _spriteTech(c, p, kind);
      return;
    }
    if (_isGuofeng(s.lang)) {
      _paintGuofeng(c, p, _gfKind(kind), s.lang, active);
      return;
    }
    if (s.lang == ShapeLang.pixel) {
      if (s.id == IconSkin.pixold) {
        _pixelSpriteOld(c, p, kind, s); // 找回的 v1.1.7 原版经典像素
      } else if (s.id == IconSkin.cyber) {
        _pixelSprite(c, p, kind, s); // 16 网格复杂像素
      } else {
        _pixelSpriteFine(c, p, kind, s); // 32 网格精致版
      }
      return;
    }
    _scene(c, p);
    // 只有「童趣萌」有笑脸，其余各套都是各自独立的造型，绝不是同一张脸换色。
    if (s.lang == ShapeLang.kawaii && kind != WKind.moon) _face(c, p);
    _decor(c, p);
  }

  // ─────── 电子系三套（2026-11-11 新增，造型语言彼此独立） ───────
  // lcd  = 深炭掌机屏 + 7 段粗条 + 四阶抖动颗粒 + 仪表信号/读数条
  // dots = LED 圆点阵 + 距离场亮度渐变 + 光晕满铺（无底）
  // wave = PCB 45° 折线 + 焊盘过孔 + 底部总线（无底）
  // 共同原则：深色 / 彩色元素，绝不画白底、白圈；天气符号保持可辨认。
  void _spriteTech(Canvas c, double p, WKind kind) {
    if (s.id == IconSkin.lcd) {
      _drawLcd(c, p, kind);
    } else if (s.id == IconSkin.dots) {
      _drawDots(c, p, kind);
    } else {
      _drawCircuit(c, p, kind);
    }
  }

  // ── ① 掌机段码屏：深炭底 + 冷灰四阶 + 琥珀，粗颗粒抖动 ──
  void _drawLcd(Canvas c, double p, WKind kind) {
    const scr = Color(0xFF151B21);
    const edge = Color(0xFF64727E);
    const g0 = Color(0xFF2B343C);
    const g1 = Color(0xFF586772);
    const g2 = Color(0xFF94A4B0);
    const g3 = Color(0xFFE2ECF2);
    const amber = Color(0xFFFFC24A);

    // 深炭色屏幕（深色，不是白底），带一圈冷灰亮边。
    final rr = RRect.fromRectAndRadius(
        Rect.fromLTWH(p * 0.035, p * 0.035, p * 0.93, p * 0.93),
        Radius.circular(p * 0.14));
    c.drawRRect(rr, fill(scr));
    c.drawRRect(
        rr,
        Paint()
          ..color = tone(edge).withOpacity(0.80)
          ..style = PaintingStyle.stroke
          ..strokeWidth = p * 0.016);

    // 四角 L 形定位标记
    final cm = Paint()
      ..color = tone(g1)
      ..strokeWidth = p * 0.012
      ..strokeCap = StrokeCap.square;
    for (final q in <List<double>>[
      [0.10, 0.10, 1.0, 1.0],
      [0.90, 0.10, -1.0, 1.0],
      [0.10, 0.90, 1.0, -1.0],
      [0.90, 0.90, -1.0, -1.0],
    ]) {
      c.drawLine(Offset(q[0] * p, q[1] * p),
          Offset((q[0] + q[2] * 0.045) * p, q[1] * p), cm);
      c.drawLine(Offset(q[0] * p, q[1] * p),
          Offset(q[0] * p, (q[1] + q[3] * 0.045) * p), cm);
    }

    // 四阶抖动颗粒：Bayer 4×4 阈值撒暗点，做粗颗粒质感
    const bayer = <int>[
      0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5
    ];
    const gn = 24;
    final gs = p * 0.86 / gn;
    for (int y = 0; y < gn; y++) {
      for (int x = 0; x < gn; x++) {
        final v = bayer[(y % 4) * 4 + (x % 4)];
        if (v >= 12) {
          c.drawRect(
              Rect.fromLTWH(p * 0.07 + x * gs, p * 0.07 + y * gs,
                  gs * 0.42, gs * 0.42),
              fillA(g0, 0.75));
        } else if (v >= 9) {
          c.drawRect(
              Rect.fromLTWH(p * 0.07 + x * gs, p * 0.07 + y * gs,
                  gs * 0.28, gs * 0.28),
              fillA(g0, 0.42));
        }
      }
    }

    // 顶部信号格 + 底部读数条：天气不同，点亮格数不同（仪表感）
    const signal = <WKind, int>{
      WKind.sun: 4, WKind.moon: 1, WKind.cloudSun: 3, WKind.cloud: 3,
      WKind.fog: 2, WKind.rain: 4, WKind.snow: 3, WKind.thunder: 4,
    };
    const level = <WKind, int>{
      WKind.sun: 5, WKind.moon: 1, WKind.cloudSun: 4, WKind.cloud: 3,
      WKind.fog: 2, WKind.rain: 5, WKind.snow: 3, WKind.thunder: 5,
    };
    final lit = signal[kind] ?? 3;
    final lv = level[kind] ?? 3;
    for (int i = 0; i < 4; i++) {
      c.drawRect(
          Rect.fromLTWH(p * (0.60 + i * 0.065), p * 0.115, p * 0.042,
              p * 0.032),
          fill(i < lit ? g2 : g0));
    }
    for (int i = 0; i < 5; i++) {
      c.drawRect(
          Rect.fromLTWH(p * (0.18 + i * 0.135), p * 0.855, p * 0.10,
              p * 0.035),
          fill(i < lv ? amber : g0));
    }

    // 段码原语：粗方头线段 + 方块
    void seg(double x1, double y1, double x2, double y2, double w,
        Color col) {
      c.drawLine(
          Offset(x1 * p, y1 * p),
          Offset(x2 * p, y2 * p),
          Paint()
            ..color = tone(col)
            ..strokeWidth = w * p
            ..strokeCap = StrokeCap.butt);
    }

    void box(double x, double y, double w, double h, Color col) {
      c.drawRect(Rect.fromLTWH(x * p, y * p, w * p, h * p), fill(col));
    }

    // 阶梯云：三层错位段码块
    void cloudLcd(double ox, double oy, double k) {
      box(ox + 0.02 * k, oy + 0.20 * k, 0.52 * k, 0.10 * k, g1);
      box(ox + 0.08 * k, oy + 0.10 * k, 0.40 * k, 0.11 * k, g2);
      box(ox + 0.16 * k, oy + 0.02 * k, 0.24 * k, 0.10 * k, g3);
      box(ox + 0.02 * k, oy + 0.30 * k, 0.52 * k, 0.025 * k, g0);
    }

    // 八边形段码太阳：圆盘与八向放射严格同心
    void sunLcd(double cx, double cy, double r, Color core) {
      seg(cx - r * 0.42, cy - r, cx + r * 0.42, cy - r, 0.055, core);
      seg(cx - r * 0.42, cy + r, cx + r * 0.42, cy + r, 0.055, g1);
      seg(cx - r, cy - r * 0.42, cx - r, cy + r * 0.42, 0.055, g2);
      seg(cx + r, cy - r * 0.42, cx + r, cy + r * 0.42, 0.055, g2);
      seg(cx - r * 0.72, cy - r * 0.72, cx - r * 0.42, cy - r, 0.055,
          core);
      seg(cx + r * 0.42, cy - r, cx + r * 0.72, cy - r * 0.72, 0.055,
          core);
      seg(cx - r, cy + r * 0.42, cx - r * 0.72, cy + r * 0.72, 0.055, g1);
      seg(cx + r * 0.72, cy + r * 0.72, cx + r, cy + r * 0.42, 0.055, g1);
      box(cx - r * 0.30, cy - r * 0.30, r * 0.60, r * 0.60, core);
      for (int i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final dx = math.cos(a), dy = math.sin(a);
        seg(cx + dx * r * 1.35, cy + dy * r * 1.35,
            cx + dx * r * 1.72, cy + dy * r * 1.72, 0.045, g2);
      }
    }

    switch (kind) {
      case WKind.sun:
        sunLcd(0.50, 0.48, 0.145, amber);
        break;
      case WKind.moon:
        // 阶梯月牙 + 两颗星点
        seg(0.58, 0.22, 0.38, 0.30, 0.055, g3);
        seg(0.38, 0.30, 0.32, 0.50, 0.055, g3);
        seg(0.32, 0.50, 0.38, 0.70, 0.055, g2);
        seg(0.38, 0.70, 0.58, 0.78, 0.055, g2);
        seg(0.58, 0.78, 0.52, 0.64, 0.050, g1);
        seg(0.52, 0.64, 0.46, 0.50, 0.050, g1);
        seg(0.46, 0.50, 0.52, 0.36, 0.050, g1);
        seg(0.52, 0.36, 0.58, 0.22, 0.050, g2);
        box(0.68, 0.30, 0.032, 0.032, g3);
        box(0.72, 0.46, 0.024, 0.024, g2);
        break;
      case WKind.cloudSun:
        sunLcd(0.68, 0.36, 0.075, amber);
        cloudLcd(0.20, 0.44, 0.88);
        break;
      case WKind.cloud:
        cloudLcd(0.22, 0.38, 1.0);
        break;
      case WKind.fog:
        const lens = <double>[0.60, 0.44, 0.56, 0.36];
        const cols = <Color>[g1, g3, g2, g1];
        for (int i = 0; i < 4; i++) {
          final y = 0.34 + i * 0.115;
          seg(0.50 - lens[i] / 2, y, 0.50 + lens[i] / 2, y, 0.055,
              cols[i]);
        }
        break;
      case WKind.rain:
        cloudLcd(0.22, 0.28, 1.0);
        for (int i = 0; i < 3; i++) {
          final x = 0.32 + i * 0.18;
          seg(x, 0.63, x - 0.02, 0.70, 0.045, g3);
          seg(x - 0.02, 0.73, x - 0.04, 0.79, 0.045, g2);
        }
        break;
      case WKind.snow:
        cloudLcd(0.22, 0.28, 1.0);
        for (int i = 0; i < 6; i++) {
          final x = 0.28 + (i % 3) * 0.22;
          final y = 0.65 + (i ~/ 3) * 0.11;
          seg(x - 0.026, y, x + 0.026, y, 0.028, g3);
          seg(x, y - 0.026, x, y + 0.026, 0.028, g3);
        }
        break;
      case WKind.thunder:
        cloudLcd(0.22, 0.28, 1.0);
        seg(0.56, 0.60, 0.44, 0.70, 0.055, amber);
        seg(0.44, 0.70, 0.52, 0.70, 0.055, amber);
        seg(0.52, 0.70, 0.42, 0.80, 0.055, amber);
        break;
    }
  }

  // ── ② 点阵光场：LED 圆点阵 + 距离场亮度渐变，满铺发光 ──
  void _drawDots(Canvas c, double p, WKind kind) {
    // 三档色：暗底噪 / 中间色 / 高光（白色只做点缀，不铺底）
    Color c0 = const Color(0xFF2A2A3E);
    Color c1 = const Color(0xFF7C6BD6);
    Color c2 = const Color(0xFFE6DBFF);
    switch (kind) {
      case WKind.sun:
        c0 = const Color(0xFF4A2418);
        c1 = const Color(0xFFFF8A2B);
        c2 = const Color(0xFFFFE488);
        break;
      case WKind.moon:
        c0 = const Color(0xFF20204E);
        c1 = const Color(0xFF7C6BD6);
        c2 = const Color(0xFFE6DBFF);
        break;
      case WKind.cloudSun:
        c0 = const Color(0xFF1E3048);
        c1 = const Color(0xFF3FA9F5);
        c2 = const Color(0xFFFFD98A);
        break;
      case WKind.cloud:
        c0 = const Color(0xFF123A4A);
        c1 = const Color(0xFF2E9BC9);
        c2 = const Color(0xFF9BE8FF);
        break;
      case WKind.fog:
        c0 = const Color(0xFF1E3340);
        c1 = const Color(0xFF6E93A6);
        c2 = const Color(0xFFD6E8F0);
        break;
      case WKind.rain:
        c0 = const Color(0xFF12304A);
        c1 = const Color(0xFF2E7DE0);
        c2 = const Color(0xFF8FE8FF);
        break;
      case WKind.snow:
        c0 = const Color(0xFF1E3A5E);
        c1 = const Color(0xFF6FC4E8);
        c2 = const Color(0xFFFFFFFF);
        break;
      case WKind.thunder:
        c0 = const Color(0xFF2A1B4A);
        c1 = const Color(0xFF9B5CFF);
        c2 = const Color(0xFFFFE86B);
        break;
    }

    double clamp01(double v) => v.clamp(0.0, 1.0).toDouble();
    // 饱和系数让形状内部「实心」，边缘仍留渐变层次；
    // 不乘的话 21×21 点阵里只有圆心几个点亮，天气会散成一把碎点认不出来。
    double disc(double x, double y, double cx, double cy, double r) =>
        clamp01((1.0 -
                math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) /
                    r) *
            1.9);
    double segD(double x, double y, double x1, double y1, double x2,
        double y2, double w) {
      final vx = x2 - x1, vy = y2 - y1;
      final t = clamp01(((x - x1) * vx + (y - y1) * vy) /
          (vx * vx + vy * vy + 1e-9));
      final dx = x - (x1 + vx * t), dy = y - (y1 + vy * t);
      return clamp01((1.0 - math.sqrt(dx * dx + dy * dy) / w) * 1.7);
    }
    double cloud(double x, double y, double cx, double cy, double k) {
      final a = disc(x, y, cx - 0.16 * k, cy + 0.02 * k, 0.15 * k);
      final b = disc(x, y, cx + 0.02 * k, cy - 0.09 * k, 0.19 * k);
      final d = disc(x, y, cx + 0.18 * k, cy + 0.03 * k, 0.14 * k);
      final base = disc(x, y, cx, cy + 0.09 * k, 0.28 * k) * 0.85;
      return math.max(math.max(a, b), math.max(d, base));
    }

    // 每种天气一个「形状强度场」，0=背景光点，1=形状核心
    double field(double x, double y) {
      switch (kind) {
        case WKind.sun:
          final core = disc(x, y, 0.50, 0.48, 0.19);
          final a = math.atan2(y - 0.48, x - 0.50);
          final d = math.sqrt(
              (x - 0.50) * (x - 0.50) + (y - 0.48) * (y - 0.48));
          final k = (a / (math.pi / 4)).round();
          final da = (a - k * (math.pi / 4)).abs();
          final ray = (d > 0.21 && d < 0.40 && da < 0.24)
              ? clamp01((0.40 - d) / 0.10)
              : 0.0;
          return math.max(core, ray * 0.96);
        case WKind.moon:
          return clamp01((disc(x, y, 0.48, 0.50, 0.30) -
                  disc(x, y, 0.62, 0.38, 0.26) * 1.10) *
              1.7);
        case WKind.cloudSun:
          return math.max(disc(x, y, 0.66, 0.34, 0.13),
              cloud(x, y, 0.44, 0.60, 0.85));
        case WKind.cloud:
          return cloud(x, y, 0.50, 0.50, 1.0);
        case WKind.fog:
          double f = 0.0;
          const lens = <double>[0.34, 0.28, 0.32, 0.24];
          for (int i = 0; i < 4; i++) {
            final yy = 0.34 + i * 0.13;
            final band = clamp01((1.0 - (y - yy).abs() / 0.085) * 1.8);
            final win = clamp01(1.0 - (x - 0.5).abs() / lens[i]);
            f = math.max(f, band * win);
          }
          return f;
        case WKind.rain:
          double f = cloud(x, y, 0.50, 0.38, 0.90) * 0.90;
          for (int i = 0; i < 3; i++) {
            final sx = 0.32 + i * 0.18;
            f = math.max(f, segD(x, y, sx, 0.58, sx - 0.06, 0.80, 0.058));
          }
          return f;
        case WKind.snow:
          double f = disc(x, y, 0.50, 0.50, 0.075);
          for (int i = 0; i < 6; i++) {
            final a = i * math.pi / 3;
            final ex = 0.50 + 0.28 * math.cos(a);
            final ey = 0.50 + 0.28 * math.sin(a);
            f = math.max(f, segD(x, y, 0.50, 0.50, ex, ey, 0.052));
            final mx = 0.50 + 0.18 * math.cos(a);
            final my = 0.50 + 0.18 * math.sin(a);
            f = math.max(
                f,
                segD(x, y, mx, my, mx + 0.075 * math.cos(a + 0.9),
                    my + 0.075 * math.sin(a + 0.9), 0.040));
            f = math.max(
                f,
                segD(x, y, mx, my, mx + 0.075 * math.cos(a - 0.9),
                    my + 0.075 * math.sin(a - 0.9), 0.040));
          }
          return f;
        case WKind.thunder:
          double f = cloud(x, y, 0.50, 0.32, 0.80) * 0.75;
          f = math.max(f, segD(x, y, 0.56, 0.44, 0.40, 0.66, 0.065));
          f = math.max(f, segD(x, y, 0.40, 0.66, 0.54, 0.66, 0.065));
          f = math.max(f, segD(x, y, 0.54, 0.66, 0.42, 0.86, 0.065));
          return f;
      }
    }

    // 主体柔光 + 21×21 LED 点阵（未点亮处也留极暗点，画面才丰满）
    c.drawCircle(Offset(p * 0.5, p * 0.5), p * 0.34, halo(c1, p * 0.10));
    const n = 21;
    final step = p / n;
    for (int j = 0; j < n; j++) {
      for (int i = 0; i < n; i++) {
        final x = (i + 0.5) / n, y = (j + 0.5) / n;
        final t = field(x, y);
        final col = t < 0.5
            ? Color.lerp(c0, c1, t * 2.0)!
            : Color.lerp(c1, c2, (t - 0.5) * 2.0)!;
        final ctr = Offset((i + 0.5) * step, (j + 0.5) * step);
        final rad = step * (0.13 + 0.35 * t);
        c.drawCircle(ctr, rad, fillA(col, 0.10 + 0.90 * t));
        if (t > 0.78) {
          c.drawCircle(ctr, rad * 1.9, fillA(c2, 0.10));
        }
      }
    }
  }

  // ── ③ 电路波形：PCB 折线走线 + 焊盘 + 过孔 + 底部总线 ──
  void _drawCircuit(Canvas c, double p, WKind kind) {
    const board = Color(0xFF1B2E38);
    const teal = Color(0xFF3DE0B0);
    const cyan = Color(0xFF28C8F0);
    const amber = Color(0xFFFFC24A);
    const ice = Color(0xFFB8F0FF);

    // 一条走线 = 暗板底 + 模糊辉光 + 亮线，端点全是 45° / 90° 折角
    void trace(List<List<double>> pts, Color col, double w) {
      final path = Path();
      path.moveTo(pts[0][0] * p, pts[0][1] * p);
      for (int i = 1; i < pts.length; i++) {
        path.lineTo(pts[i][0] * p, pts[i][1] * p);
      }
      c.drawPath(path, sk(board, w * p * 2.6));
      c.drawPath(
          path,
          Paint()
            ..color = tone(col).withOpacity(0.30)
            ..style = PaintingStyle.stroke
            ..strokeWidth = w * p * 3.2
            ..strokeJoin = StrokeJoin.round
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, p * 0.035));
      c.drawPath(path, sk(col, w * p));
    }

    void pad(double x, double y, double r, Color col) {
      c.drawCircle(Offset(x * p, y * p), r * p, fill(col));
      c.drawCircle(
          Offset(x * p, y * p),
          r * p * 2.0,
          Paint()
            ..color = tone(col).withOpacity(0.55)
            ..style = PaintingStyle.stroke
            ..strokeWidth = p * 0.010);
    }

    void via(double x, double y, Color col) {
      c.drawCircle(Offset(x * p, y * p), p * 0.022, fill(board));
      c.drawCircle(Offset(x * p, y * p), p * 0.022, sk(col, p * 0.010));
    }

    void chip(double cx, double cy, double r, Color col) {
      final rr = RRect.fromRectAndRadius(
          Rect.fromCenter(
              center: Offset(cx * p, cy * p),
              width: r * 2 * p,
              height: r * 2 * p),
          Radius.circular(p * 0.016));
      c.drawRRect(rr, fill(board));
      c.drawRRect(rr, sk(col, p * 0.012));
      for (int i = 0; i < 4; i++) {
        final dx = (i % 2 == 0) ? -1.0 : 1.0;
        final dy = (i < 2) ? -1.0 : 1.0;
        c.drawLine(
            Offset((cx + dx * r) * p, (cy + dy * r * 0.5) * p),
            Offset((cx + dx * (r + 0.045)) * p, (cy + dy * r * 0.5) * p),
            sk(col, p * 0.012));
      }
    }

    // 每套都有的板级装饰：底部总线 + 四角过孔
    trace([
      [0.12, 0.91],
      [0.88, 0.91]
    ], teal, 0.009);
    via(0.12, 0.91, teal);
    via(0.88, 0.91, teal);
    trace([
      [0.10, 0.10],
      [0.10, 0.22]
    ], board, 0.008);
    trace([
      [0.90, 0.10],
      [0.90, 0.18]
    ], board, 0.008);

    switch (kind) {
      case WKind.sun: // 八边形芯片 + 八向放射走线 + 焊盘
        trace([
          [0.43, 0.32],
          [0.57, 0.32],
          [0.68, 0.43],
          [0.68, 0.57],
          [0.57, 0.68],
          [0.43, 0.68],
          [0.32, 0.57],
          [0.32, 0.43],
          [0.43, 0.32]
        ], amber, 0.016);
        const rays = <List<List<double>>>[
          [
            [0.50, 0.32],
            [0.50, 0.20]
          ],
          [
            [0.68, 0.50],
            [0.80, 0.50]
          ],
          [
            [0.50, 0.68],
            [0.50, 0.80]
          ],
          [
            [0.32, 0.50],
            [0.20, 0.50]
          ],
          [
            [0.57, 0.32],
            [0.64, 0.25]
          ],
          [
            [0.68, 0.43],
            [0.75, 0.36]
          ],
          [
            [0.68, 0.57],
            [0.75, 0.64]
          ],
          [
            [0.57, 0.68],
            [0.64, 0.75]
          ],
        ];
        for (final q in rays) {
          trace(q, amber, 0.012);
          pad(q.last[0], q.last[1], 0.018, amber);
        }
        chip(0.50, 0.50, 0.075, amber);
        break;
      case WKind.moon: // 月牙折线 + 星形焊盘
        trace([
          [0.58, 0.22],
          [0.38, 0.30],
          [0.32, 0.50],
          [0.38, 0.70],
          [0.58, 0.78],
          [0.52, 0.64],
          [0.46, 0.50],
          [0.52, 0.36],
          [0.58, 0.22]
        ], cyan, 0.016);
        chip(0.38, 0.50, 0.045, cyan);
        trace([
          [0.68, 0.28],
          [0.68, 0.40]
        ], amber, 0.010);
        trace([
          [0.62, 0.34],
          [0.74, 0.34]
        ], amber, 0.010);
        pad(0.68, 0.34, 0.014, amber);
        via(0.76, 0.56, cyan);
        break;
      case WKind.cloudSun: // 小八边形 + 阶梯云 + 汇入节点
        trace([
          [0.58, 0.20],
          [0.70, 0.20],
          [0.76, 0.26],
          [0.76, 0.36],
          [0.70, 0.42],
          [0.58, 0.42],
          [0.52, 0.36],
          [0.52, 0.26],
          [0.58, 0.20]
        ], amber, 0.013);
        chip(0.64, 0.31, 0.045, amber);
        trace([
          [0.16, 0.68],
          [0.16, 0.56],
          [0.28, 0.56],
          [0.28, 0.48],
          [0.42, 0.48],
          [0.42, 0.42],
          [0.58, 0.42],
          [0.58, 0.50],
          [0.70, 0.50],
          [0.70, 0.58],
          [0.80, 0.58],
          [0.80, 0.68],
          [0.16, 0.68]
        ], cyan, 0.014);
        trace([
          [0.64, 0.42],
          [0.64, 0.48]
        ], amber, 0.010);
        pad(0.64, 0.48, 0.016, amber);
        break;
      case WKind.cloud: // 阶梯云轮廓 + 内部平行走线
        trace([
          [0.18, 0.62],
          [0.18, 0.48],
          [0.28, 0.48],
          [0.28, 0.38],
          [0.40, 0.38],
          [0.40, 0.30],
          [0.58, 0.30],
          [0.58, 0.38],
          [0.70, 0.38],
          [0.70, 0.48],
          [0.82, 0.48],
          [0.82, 0.62],
          [0.18, 0.62]
        ], cyan, 0.016);
        trace([
          [0.28, 0.54],
          [0.72, 0.54]
        ], teal, 0.010);
        trace([
          [0.36, 0.44],
          [0.64, 0.44]
        ], teal, 0.010);
        pad(0.18, 0.62, 0.016, cyan);
        pad(0.82, 0.62, 0.016, cyan);
        via(0.40, 0.30, cyan);
        via(0.58, 0.30, cyan);
        break;
      case WKind.fog: // 四条长短不一的横向走线 + 过孔
        const lens = <double>[0.66, 0.48, 0.60, 0.40];
        for (int i = 0; i < 4; i++) {
          final y = 0.30 + i * 0.14;
          final L = lens[i];
          trace([
            [0.50 - L / 2, y],
            [0.50 + L / 2, y]
          ], i % 2 == 0 ? teal : cyan, 0.014);
          pad(0.50 + L / 2, y, 0.016, cyan);
          via(0.50 - L / 2, y, teal);
        }
        trace([
          [0.24, 0.30],
          [0.24, 0.72]
        ], board, 0.008);
        break;
      case WKind.rain: // 云 + 三条下坠走线 + 水滴焊盘
        trace([
          [0.18, 0.48],
          [0.18, 0.36],
          [0.30, 0.36],
          [0.30, 0.28],
          [0.44, 0.28],
          [0.44, 0.22],
          [0.60, 0.22],
          [0.60, 0.28],
          [0.72, 0.28],
          [0.72, 0.36],
          [0.82, 0.36],
          [0.82, 0.48],
          [0.18, 0.48]
        ], cyan, 0.014);
        for (int i = 0; i < 3; i++) {
          final x = 0.32 + i * 0.18;
          trace([
            [x, 0.52],
            [x, 0.68],
            [x - 0.04, 0.76]
          ], teal, 0.012);
          pad(x - 0.04, 0.76, 0.018, cyan);
        }
        break;
      case WKind.snow: // 六角雪花走线 + 分叉 + 中心芯片
        for (int i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          final ex = 0.50 + 0.30 * math.cos(a);
          final ey = 0.50 + 0.30 * math.sin(a);
          trace([
            [0.50, 0.50],
            [ex, ey]
          ], ice, 0.014);
          pad(ex, ey, 0.016, ice);
          final mx = 0.50 + 0.19 * math.cos(a);
          final my = 0.50 + 0.19 * math.sin(a);
          trace([
            [mx, my],
            [mx + 0.075 * math.cos(a + 0.9), my + 0.075 * math.sin(a + 0.9)]
          ], cyan, 0.010);
          trace([
            [mx, my],
            [mx + 0.075 * math.cos(a - 0.9), my + 0.075 * math.sin(a - 0.9)]
          ], cyan, 0.010);
        }
        chip(0.50, 0.50, 0.055, ice);
        break;
      case WKind.thunder: // 闪电折线 + 回路 + 焊盘
        trace([
          [0.60, 0.20],
          [0.38, 0.52],
          [0.54, 0.52],
          [0.38, 0.80]
        ], amber, 0.020);
        pad(0.60, 0.20, 0.020, amber);
        pad(0.38, 0.80, 0.020, amber);
        trace([
          [0.68, 0.26],
          [0.52, 0.58],
          [0.62, 0.58],
          [0.48, 0.82]
        ], teal, 0.009);
        via(0.38, 0.52, amber);
        via(0.54, 0.52, amber);
        break;
    }
  }

  // ───────────────────────── 复杂像素风（16×16） ─────────────────────────
  /// 饱满填充、多色、带高光/阴影/描边的层次化像素精灵。
  /// 找回的 v1.1.7 原版经典像素：简单 2 拼色、橙黄太阳 + 蓝阶梯云、无黑粗描边。
  /// 太阳圆盘与八向光芒严格同一中心、上下左右镜像对称（老板点名「太阳要正」）。
  void _pixelSpriteOld(Canvas c, double p, WKind kind, _Spec s) {
    const n = 16;
    final cell = p / n;
    void px(int x, int y, Color col) {
      if (x < 0 || y < 0 || x >= n || y >= n) return;
      c.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell + 0.6, cell + 0.6), fill(col));
    }

    // disc 圆心为 (cx-0.5, cy-0.5)；所有坐标都按这个中心做镜像。
    bool disc(int x, int y, int cx, int cy, double r) {
      final dx = x - cx + 0.5, dy = y - cy + 0.5;
      return dx * dx + dy * dy <= r * r;
    }

    void block(int x0, int y0, int w, int h, Color col) {
      for (int y = y0; y < y0 + h; y++) {
        for (int x = x0; x < x0 + w; x++) px(x, y, col);
      }
    }

    // 太阳：圆盘居中 + 8 向光芒。每对光芒都关于 (cx-0.5,cy-0.5) 严格镜像。
    void sun(int cx, int cy, {double discR = 4.6, int rayR = 7}) {
      const hi = 0xFFFFD86A; // 亮黄
      const lo = 0xFFFF9A2E; // 橙
      const rayCol = Color(0xFFFFC93C);
      // 2×2 块中心 = (x0+0.5, y0+0.5)；成对中心之和须 = 2*(cx-0.5) = 2cx-1，
      // 才是关于圆盘真中心 (cx-0.5, cy-0.5) 的严格镜像。
      // 正交：上/下、左/右
      block(cx - 1, cy - rayR, 2, 2, rayCol); // 上
      block(cx - 1, cy + rayR - 2, 2, 2, rayCol); // 下
      block(cx - rayR, cy - 1, 2, 2, rayCol); // 左
      block(cx + rayR - 2, cy - 1, 2, 2, rayCol); // 右
      // 对角：四角镜像
      final d = (rayR * 0.72).round();
      block(cx + d - 1, cy - d, 2, 2, rayCol); // 右上
      block(cx + d - 1, cy + d - 2, 2, 2, rayCol); // 右下
      block(cx - d - 1, cy - d - 1, 2, 2, rayCol); // 左上
      block(cx - d - 1, cy + d - 1, 2, 2, rayCol); // 左下
      // 圆盘：上半亮、下半橙，2 拼色，无黑描边
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          if (!disc(x, y, cx, cy, discR)) continue;
          px(x, y, (y < cy) ? Color(hi) : Color(lo));
        }
      }
      // 左右对称的两点高光（不造成偏心）
      px(cx - 2, cy - 2, const Color(0xFFFFE9A8));
      px(cx + 1, cy - 2, const Color(0xFFFFE9A8));
    }

    void moon(int cx, int cy) {
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          if (!disc(x, y, cx, cy, 4.6)) continue;
          if (disc(x, y, cx + 2, cy - 2, 4.0)) continue;
          px(x, y, (y < cy) ? s.moon : Color.lerp(s.moon, s.accent, 0.35)!);
        }
      }
    }

    bool cloudAt(int x, int y, int cx, int cy) {
      const r = <double>[3.4, 3.8, 3.2, 5.2];
      const ox = <int>[-3, 3, 0, 0];
      const oy = <int>[1, 1, -2, 3];
      for (int i = 0; i < 4; i++) {
        if (disc(x, y, cx + ox[i], cy + oy[i], r[i])) return true;
      }
      return false;
    }

    // 蓝阶梯云：顶浅、底深，2 拼色，无黑描边
    void cloud(int cx, int cy) {
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          if (!cloudAt(x, y, cx, cy)) continue;
          final top = !cloudAt(x, y - 1, cx, cy);
          px(x, y, top ? s.cloud1 : s.cloud2);
        }
      }
    }

    switch (kind) {
      case WKind.sun:
        sun(8, 8);
        break;
      case WKind.moon:
        moon(8, 8);
        break;
      case WKind.cloudSun:
        // 太阳在右上，缩小到光芒不被网格边缘切掉；云在左下
        sun(10, 6, discR: 3.2, rayR: 5);
        cloud(6, 11);
        break;
      case WKind.cloud:
        cloud(8, 9);
        break;
      case WKind.fog:
        cloud(8, 6);
        block(2, 11, 12, 1, s.accent);
        block(3, 13, 10, 1, s.accent2);
        break;
      case WKind.rain:
        cloud(8, 6);
        for (int i = 0; i < 3; i++) {
          final x = 4 + i * 4;
          block(x, 11, 1, 2, s.accent);
          block(x + 1, 12, 1, 2, s.accent2);
        }
        break;
      case WKind.snow:
        cloud(8, 6);
        for (int i = 0; i < 3; i++) {
          final x = 4 + i * 4;
          px(x, 12, Colors.white);
          px(x, 14, Colors.white);
        }
        break;
      case WKind.thunder:
        cloud(8, 6);
        block(8, 11, 2, 2, s.sun1);
        block(7, 13, 2, 2, s.sun2);
        block(8, 15, 2, 1, s.sun1);
        break;
    }
  }

  /// 同一套画法 + 不同 _Spec 配色 = 多套像素皮肤（cyber / pix16 / pixdn…）。
  void _pixelSprite(Canvas c, double p, WKind kind, _Spec s) {
    const n = 16;
    final cell = p / n;
    void px(int x, int y, Color col) {
      if (x < 0 || y < 0 || x >= n || y >= n) return;
      c.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell + 0.6, cell + 0.6), fill(col));
    }

    bool disc(int x, int y, int cx, int cy, double r) {
      final dx = x - cx + 0.5, dy = y - cy + 0.5;
      return dx * dx + dy * dy <= r * r;
    }

    // 云朵掩码：三团 + 底座，构成饱满的云。
    bool cloudAt(int x, int y, int cx, int cy) {
      const r = <double>[4.4, 4.8, 5.2, 6.6];
      const ox = <int>[-3, 3, 0, 0];
      const oy = <int>[1, 1, -2, 3];
      for (int i = 0; i < 4; i++) {
        if (disc(x, y, cx + ox[i], cy + oy[i], r[i])) return true;
      }
      return false;
    }

    void drawCloud(int cx, int cy, Color c1, Color c2, Color line) {
      final mask = List.generate(n, (_) => List<bool>.filled(n, false));
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          mask[y][x] = cloudAt(x, y, cx, cy);
        }
      }
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          if (!mask[y][x]) continue;
          final edge = (x == 0 || y == 0 || x == n - 1 || y == n - 1) ||
              !mask[y - 1][x] ||
              !mask[y + 1][x] ||
              !mask[y][x - 1] ||
              !mask[y][x + 1];
          if (edge) {
            px(x, y, line);
          } else if (y <= cy - 3) {
            px(x, y, Colors.white.withOpacity(0.92));
          } else if (y >= cy + 2) {
            px(x, y, c2);
          } else {
            px(x, y, c1);
          }
        }
      }
    }

    void drawSun(int cx, int cy, Color s1, Color s2, Color line,
        {double discR = 4.6, int rayR = 7}) {
      // 光芒：8 个 2×2 块，每对都关于 (cx-0.5, cy-0.5) 严格镜像，太阳不歪。
      // 正交
      void ray(int x0, int y0) {
        for (int dy = 0; dy < 2; dy++) {
          for (int dx = 0; dx < 2; dx++) px(x0 + dx, y0 + dy, s1);
        }
      }
      ray(cx - 1, cy - rayR); // 上
      ray(cx - 1, cy + rayR - 2); // 下
      ray(cx - rayR, cy - 1); // 左
      ray(cx + rayR - 2, cy - 1); // 右
      final d = (rayR * 0.72).round();
      ray(cx + d - 1, cy - d); // 右上
      ray(cx + d - 1, cy + d - 2); // 右下
      ray(cx - d - 1, cy - d - 1); // 左上
      ray(cx - d - 1, cy + d - 1); // 左下
      // 圆盘：描边环 + 竖向明暗（上亮下暗、左右对称，绝不斜向）
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          if (!disc(x, y, cx, cy, discR)) continue;
          if (!disc(x, y, cx, cy, discR - 1)) {
            px(x, y, line);
            continue;
          }
          final t = (cy + discR - (y + 0.5)) / (2 * discR);
          if (t < 0.34) {
            px(x, y, Color.lerp(s1, Colors.white, 0.28)!);
          } else if (t < 0.68) {
            px(x, y, s1);
          } else {
            px(x, y, s2);
          }
        }
      }
      // 高光：左右对称的两点，不造成偏心
      px(cx - 2, cy - 2, Colors.white.withOpacity(0.8));
      px(cx + 1, cy - 2, Colors.white.withOpacity(0.8));
    }

    void drawMoon(int cx, int cy, Color m, Color line) {
      final shade = Color.lerp(m, Colors.black, 0.22)!;
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          final inMain = disc(x, y, cx, cy, 5.1);
          final inCut = disc(x, y, cx + 3, cy - 3, 4.6);
          if (!inMain || inCut) continue;
          if (!disc(x, y, cx, cy, 4.2)) {
            px(x, y, line);
          } else {
            final dx = x - cx, dy = y - cy;
            if (dx + dy < 0) {
              px(x, y, Colors.white.withOpacity(0.80));
            } else if (dx + dy > 3) {
              px(x, y, shade);
            } else {
              px(x, y, m);
            }
          }
        }
      }
    }

    switch (kind) {
      case WKind.sun:
        drawSun(8, 8, s.sun1, s.sun2, s.line);
        break;
      case WKind.moon:
        drawMoon(8, 8, s.moon, s.line);
        break;
      case WKind.cloudSun:
        // 太阳在右上、缩小，避免与云打架；仍是同一套端正画法
        drawSun(11, 5, s.sun1, s.sun2, s.line, discR: 3.0, rayR: 5);
        drawCloud(6, 11, s.cloud1, s.cloud2, s.line);
        break;
      case WKind.cloud:
        drawCloud(8, 9, s.cloud1, s.cloud2, s.line);
        break;
      case WKind.fog:
        drawCloud(8, 7, s.cloud1, s.cloud2, s.line);
        for (int i = 0; i < 3; i++) {
          final y = 11 + i * 2;
          for (int x = 2; x < 14; x++) {
            if (x % 3 == 0) continue;
            px(x, y, s.accent);
            px(x, y + 1, Color.lerp(s.accent, s.accent2, 0.5)!);
          }
        }
        break;
      case WKind.rain:
        drawCloud(8, 7, s.cloud1, s.cloud2, s.line);
        for (int i = 0; i < 3; i++) {
          final x = 4 + i * 4;
          for (int k = 0; k < 3; k++) {
            px(x, 12 + k, s.accent);
            px(x + 1, 12 + k, s.accent2);
          }
        }
        break;
      case WKind.snow:
        drawCloud(8, 7, s.cloud1, s.cloud2, s.line);
        for (int i = 0; i < 3; i++) {
          final x = 4 + i * 4, y = 13;
          px(x, y, Colors.white);
          px(x, y - 1, s.accent);
          px(x, y + 1, s.accent);
          px(x - 1, y, s.accent);
          px(x + 1, y, s.accent);
        }
        break;
      case WKind.thunder:
        drawCloud(8, 7, s.cloud1, s.cloud2, s.line);
        const bolt = [
          [8, 11], [7, 12], [8, 12], [7, 13], [8, 13], [8, 14], [7, 15], [8, 15]
        ];
        for (final pr in bolt) {
          px(pr[0], pr[1], s.sun1);
        }
        px(8, 13, s.accent2);
        px(7, 14, s.accent2);
        break;
    }
  }

  /// 精致像素（32 网格 · 多色分层 · 8 向对称光芒 · 竖向明暗保证「正」）。
  /// 仅用于 pix16 / pixdn；cyber 仍走原 16 网格 _pixelSprite，原版像素保留。
  void _pixelSpriteFine(Canvas c, double p, WKind kind, _Spec s) {
    const n = 32;
    final cell = p / n;
    void px(int x, int y, Color col) {
      if (x < 0 || y < 0 || x >= n || y >= n) return;
      c.drawRect(
          Rect.fromLTWH(x * cell, y * cell, cell + 0.6, cell + 0.6), fill(col));
    }

    bool disc(int x, int y, int cx, int cy, double r) {
      final dx = x - cx + 0.5, dy = y - cy + 0.5;
      return dx * dx + dy * dy <= r * r;
    }

    // 竖向 5 层明暗：t=0(顶)亮 → 1(底)暗，左右对称，圆盘不歪。
    Color vt(double t, Color a, Color b) {
      if (t < 0.16) return Color.lerp(a, Colors.white, 0.62)!;
      if (t < 0.42) return a;
      if (t < 0.66) return Color.lerp(a, b, 0.55)!;
      if (t < 0.86) return b;
      return Color.lerp(b, Colors.black, 0.30)!;
    }

    void drawSun(int cx, int cy, Color a, Color b, Color line,
        {int rayR = 14, double discR = 9.5}) {
      // 8 向对称光芒：正交 rayR、对角 rayR*0.707（视觉半径一致），圆盘严格居中、不歪。
      final rd = (rayR * 0.707).round();
      final rays = [
        [0, -rayR], [rayR, 0], [0, rayR], [-rayR, 0],
        [rd, -rd], [rd, rd], [-rd, rd], [-rd, -rd]
      ];
      for (final r in rays) {
        final rx = cx + r[0], ry = cy + r[1];
        for (int dx = -1; dx <= 1; dx++) {
          for (int dy = -1; dy <= 1; dy++) px(rx + dx, ry + dy, a);
        }
      }
      final R = discR, Ri = discR - 2.5;
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          if (!disc(x, y, cx, cy, R)) continue;
          if (!disc(x, y, cx, cy, Ri)) {
            px(x, y, line);
            continue;
          }
          final t = (cy + R - (y + 0.5)) / (2 * R);
          px(x, y, vt(t, a, b));
        }
      }
      // 顶部高光带（左右对称，强化「正」）
      for (int x = cx - 3; x <= cx + 3; x++) {
        px(x, cy - (discR * 0.74).round(), Color.lerp(a, Colors.white, 0.6)!);
      }
    }

    void drawMoon(int cx, int cy, Color m, Color line) {
      final shade = Color.lerp(m, Colors.black, 0.25)!;
      const R = 12.0, Ri = 9.5;
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          final inMain = disc(x, y, cx, cy, R);
          final inCut = disc(x, y, cx + 7, cy - 7, R - 0.5);
          if (!inMain || inCut) continue;
          if (!disc(x, y, cx, cy, Ri)) {
            px(x, y, line);
            continue;
          }
          final t = (cy + R - (y + 0.5)) / (2 * R);
          Color col = vt(t, m, shade);
          if (x > cx && y < cy) {
            col = Color.lerp(col, Colors.white, 0.22)!; // 受光侧更亮
          }
          px(x, y, col);
        }
      }
    }

    bool cloudAt(int x, int y, int cx, int cy) {
      const r = <double>[8.8, 9.6, 10.4, 13.2];
      const ox = <int>[-6, 6, 0, 0];
      const oy = <int>[2, 2, -4, 6];
      for (int i = 0; i < 4; i++) {
        if (disc(x, y, cx + ox[i], cy + oy[i], r[i])) return true;
      }
      return false;
    }

    void drawCloud(int cx, int cy, Color c1, Color c2, Color line) {
      final mask = List.generate(n, (_) => List<bool>.filled(n, false));
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) mask[y][x] = cloudAt(x, y, cx, cy);
      }
      for (int y = 0; y < n; y++) {
        for (int x = 0; x < n; x++) {
          if (!mask[y][x]) continue;
          final edge = (x == 0 || y == 0 || x == n - 1 || y == n - 1) ||
              !mask[y - 1][x] ||
              !mask[y + 1][x] ||
              !mask[y][x - 1] ||
              !mask[y][x + 1];
          if (edge) {
            px(x, y, line);
          } else {
            final t = (cy + 6 - y) / 18; // 上亮下暗
            px(x, y, vt(t, c1, c2));
          }
        }
      }
    }

    switch (kind) {
      case WKind.sun:
        drawSun(16, 16, s.sun1, s.sun2, s.line);
        break;
      case WKind.moon:
        drawMoon(16, 16, s.moon, s.line);
        break;
      case WKind.cloudSun:
        // 太阳在右上并缩小，光芒完整不被网格边缘切掉；云在左下
        drawSun(21, 11, s.sun1, s.sun2, s.line, rayR: 9, discR: 6.2);
        drawCloud(13, 21, s.cloud1, s.cloud2, s.line);
        break;
      case WKind.cloud:
        drawCloud(16, 20, s.cloud1, s.cloud2, s.line);
        break;
      case WKind.fog:
        drawCloud(16, 13, s.cloud1, s.cloud2, s.line);
        // 明显的雾：3 条厚雾带（主题中色，与浅云对比清晰），横跨、轻微断点像流动
        for (int i = 0; i < 3; i++) {
          final y = 22 + i * 4;
          for (int x = 3; x < 29; x++) {
            if (x % 5 == 2) continue;
            px(x, y, s.accent);
            px(x, y + 1, Color.lerp(s.accent, s.cloud2, 0.45)!);
          }
        }
        break;
      case WKind.rain:
        drawCloud(16, 14, s.cloud1, s.cloud2, s.line);
        // 明显的雨：5 列、每列 2px 宽、深色雨丝（对比强）+ 浅侧，斜向下落
        for (int i = 0; i < 5; i++) {
          final x = 5 + i * 6;
          for (int k = 0; k < 9; k++) {
            px(x, 19 + k, s.line);
            px(x + 1, 19 + k, Color.lerp(s.line, s.accent, 0.45)!);
          }
        }
        break;
      case WKind.snow:
        drawCloud(16, 16, s.cloud1, s.cloud2, s.line);
        for (int i = 0; i < 3; i++) {
          final x = 8 + i * 8, y = 24;
          for (int dx = -1; dx <= 1; dx++) px(x + dx, y, Colors.white);
          for (int dy = -1; dy <= 1; dy++) px(x, y + dy, Colors.white);
          px(x, y, s.accent);
        }
        break;
      case WKind.thunder:
        drawCloud(16, 15, s.cloud1, s.cloud2, s.line);
        const bolt = [
          [17, 22], [15, 25], [17, 25], [15, 28], [17, 28],
          [16, 31], [18, 31], [15, 34]
        ];
        for (final pr in bolt) px(pr[0], pr[1], s.sun1);
        px(17, 28, s.accent2);
        px(16, 31, s.accent2);
        break;
    }
  }

  // ───────────────────────── 场景组装 ─────────────────────────
  void _scene(Canvas c, double p) {
    switch (kind) {
      case WKind.sun:
        _disc(c, p, p * 0.5, p * 0.5, p * 0.30);
        break;
      case WKind.moon:
        _moon(c, p);
        break;
      case WKind.cloudSun:
        _disc(c, p, p * 0.68, p * 0.30, p * 0.15);
        _cloud(c, p, p * 0.44, p * 0.58, p * 0.26);
        break;
      case WKind.cloud:
        _cloud(c, p, p * 0.5, p * 0.52, p * 0.33);
        break;
      case WKind.fog:
        _cloud(c, p, p * 0.5, p * 0.36, p * 0.28);
        _fog(c, p);
        break;
      case WKind.rain:
        _cloud(c, p, p * 0.46, p * 0.40, p * 0.29);
        for (int i = 0; i < 3; i++) {
          _mini(c, 'drop', p * (0.37 + i * 0.17), p * (0.70 + (i % 2) * 0.08),
              p * 0.040, s.accent);
        }
        break;
      case WKind.snow:
        _cloud(c, p, p * 0.46, p * 0.40, p * 0.29);
        for (int i = 0; i < 3; i++) {
          _mini(c, 'flake', p * (0.38 + i * 0.16), p * (0.70 + (i % 2) * 0.08),
              p * 0.038, s.accent);
        }
        break;
      case WKind.thunder:
        _cloud(c, p, p * 0.46, p * 0.38, p * 0.29);
        _bolt(c, p);
        break;
    }
  }

  // ───────────────────────── 太阳 / 主圆 ─────────────────────────
  void _disc(Canvas c, double p, double cx, double cy, double R) {
    switch (s.lang) {
      case ShapeLang.kawaii:
        _rays(c, p, cx, cy, R, 12, round: true, width: 0.050, len: 0.42);
        _gradCircle(c, cx, cy, R, s.sun1, s.sun2, p * 0.028, s.line);
        _gloss(c, cx, cy, R, 0.24, 0.55);
        break;

      case ShapeLang.girl:
        // 少女粉：射线换成 8 颗小圆点，圆用柔渐变，无脸
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          c.drawCircle(
              Offset(cx + math.cos(a) * R * 1.48, cy + math.sin(a) * R * 1.48),
              p * 0.022, fill(s.sun1));
        }
        final rect = Rect.fromCircle(center: Offset(cx, cy), radius: R);
        c.drawCircle(
            Offset(cx, cy),
            R,
            shader(
                LinearGradient(
                  colors: [tone(s.sun1), tone(s.sun2)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                rect));
        c.drawCircle(Offset(cx, cy), R, sk(Colors.white, p * 0.020));
        _gloss(c, cx, cy, R, 0.32, 0.68);
        break;

      case ShapeLang.flat:
        // 扁平几何：8 根直角矩形射线 + 纯色正圆，无描边无高光
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          c.save();
          c.translate(cx, cy);
          c.rotate(a);
          c.drawRect(
              Rect.fromLTWH(R * 1.24, -p * 0.026, R * 0.34, p * 0.052),
              fill(s.sun1));
          c.restore();
        }
        c.drawCircle(Offset(cx, cy), R, fill(s.sun1));
        break;

      case ShapeLang.line:
        // 极简线稿：只描边，大量留白
        for (int i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          c.drawLine(
            Offset(cx + math.cos(a) * R * 1.28, cy + math.sin(a) * R * 1.28),
            Offset(cx + math.cos(a) * R * 1.62, cy + math.sin(a) * R * 1.62),
            sk(s.line, p * 0.013),
          );
        }
        c.drawCircle(Offset(cx, cy), R, sk(s.line, p * 0.016));
        c.drawCircle(
            Offset(cx, cy), R * 0.58, sk(s.line, p * 0.010));
        break;

      case ShapeLang.pixel:
        // 像素 8bit：方块网格拼出圆，射线也是方块
        final step = p / 20.0;
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          final x = cx + math.cos(a) * R * 1.52;
          final y = cy + math.sin(a) * R * 1.52;
          c.drawRect(Rect.fromLTWH(x - step / 2, y - step / 2, step, step),
              fill(s.sun1));
        }
        for (double x = cx - R; x <= cx + R; x += step) {
          for (double y = cy - R; y <= cy + R; y += step) {
            final dx = x + step / 2 - cx, dy = y + step / 2 - cy;
            if (dx * dx + dy * dy <= R * R) {
              final shade = (dx + dy) < 0 ? s.sun1 : s.sun2;
              c.drawRect(Rect.fromLTWH(x, y, step * 0.94, step * 0.94),
                  fill(shade));
            }
          }
        }
        break;

      case ShapeLang.neon:
        // 霓虹赛博：辉光描边 + 故障横线，不填实心
        _rays(c, p, cx, cy, R, 12, round: false, width: 0.018, len: 0.34,
            glow: true);
        c.drawCircle(Offset(cx, cy), R, halo(s.sun1, p * 0.075));
        c.drawCircle(Offset(cx, cy), R, sk(s.sun1, p * 0.045));
        c.drawCircle(Offset(cx, cy), R, sk(Colors.white, p * 0.014));
        c.drawLine(Offset(cx - R * 1.2, cy - R * 0.22),
            Offset(cx + R * 0.4, cy - R * 0.22), sk(s.accent, p * 0.012));
        c.drawLine(Offset(cx - R * 0.3, cy + R * 0.30),
            Offset(cx + R * 1.2, cy + R * 0.30), sk(s.accent2, p * 0.012));
        break;

      case ShapeLang.skeuo:
        // 拟物立体：投影 + 径向渐变球 + 大白高光 + 底部反光
        c.drawOval(
            Rect.fromCenter(
                center: Offset(cx + p * 0.012, cy + R * 1.02),
                width: R * 1.7,
                height: R * 0.34),
            Paint()..color = Colors.black.withOpacity(0.16));
        final rect = Rect.fromCircle(center: Offset(cx, cy), radius: R);
        c.drawCircle(
            Offset(cx, cy),
            R,
            shader(
                RadialGradient(
                  center: const Alignment(-0.35, -0.40),
                  radius: 1.15,
                  colors: [Colors.white, tone(s.sun1), tone(s.sun2)],
                  stops: const [0.0, 0.42, 1.0],
                ),
                rect));
        c.drawCircle(Offset(cx, cy), R, sk(tone(s.sun2), p * 0.012));
        c.drawOval(
            Rect.fromCenter(
                center: Offset(cx - R * 0.32, cy - R * 0.40),
                width: R * 0.72,
                height: R * 0.44),
            Paint()..color = Colors.white.withOpacity(0.78));
        c.drawArc(
            Rect.fromCircle(center: Offset(cx, cy), radius: R * 0.82),
            0.25 * math.pi,
            0.50 * math.pi,
            false,
            Paint()
              ..color = Colors.white.withOpacity(0.55)
              ..style = PaintingStyle.stroke
              ..strokeWidth = p * 0.016);
        break;

      case ShapeLang.ink:
      case ShapeLang.qinglv:
      case ShapeLang.qianjiang:
      case ShapeLang.qinghua:
      case ShapeLang.dunhuang:
        // 水墨国风：不规则墨团 + 飞溅 + 朱砂印
        final rnd = math.Random(7);
        c.drawCircle(Offset(cx, cy), R * 0.92, fill(s.sun1));
        for (int i = 0; i < 5; i++) {
          final a = i * math.pi * 2 / 5;
          c.drawCircle(
              Offset(cx + math.cos(a) * R * 0.78, cy + math.sin(a) * R * 0.78),
              R * (0.20 + rnd.nextDouble() * 0.16),
              fill(s.sun1));
        }
        for (int i = 0; i < 12; i++) {
          final a = rnd.nextDouble() * math.pi * 2;
          final d = R * (1.22 + rnd.nextDouble() * 0.48);
          c.drawCircle(
              Offset(cx + math.cos(a) * d, cy + math.sin(a) * d),
              p * (0.004 + rnd.nextDouble() * 0.006),
              fill(s.sun1));
        }
        c.drawRect(
            Rect.fromLTWH(cx + R * 0.62, cy + R * 0.58, p * 0.10, p * 0.10),
            fill(s.accent2));
        break;

      case ShapeLang.paper:
        // 剪纸层叠：三层错位圆片，每层带下投影
        final r = R * 0.96;
        for (int i = 2; i >= 0; i--) {
          final ox = (2 - i) * p * 0.016;
          final oy = (2 - i) * p * 0.022;
          final col = i == 2
              ? tone(s.line).withOpacity(0.28)
              : i == 1
                  ? tone(s.sun2)
                  : tone(s.sun1);
          c.drawCircle(Offset(cx + ox, cy + oy), r, fill(col));
          c.drawCircle(
              Offset(cx + ox, cy + oy), r, sk(tone(s.line), p * 0.008));
        }
        for (int i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          final bx = cx + math.cos(a) * R * 1.46;
          final by = cy + math.sin(a) * R * 1.46;
          final tri = Path()
            ..moveTo(bx, by - p * 0.045)
            ..lineTo(bx + p * 0.045, by + p * 0.025)
            ..lineTo(bx - p * 0.045, by + p * 0.025)
            ..close();
          c.drawPath(tri, fill(s.sun2));
        }
        break;

      case ShapeLang.crayon:
        // 蜡笔涂鸦：歪扭多边形 + 斜线纹理 + 双描边
        final rnd = math.Random(23);
        final poly = _wobbly(cx, cy, R, 12, rnd, p * 0.020);
        c.save();
        c.clipPath(poly);
        for (double k = -2 * R; k < 2 * R; k += p * 0.055) {
          c.drawLine(Offset(cx - R + k, cy - R), Offset(cx - R + k + 2 * R, cy + R),
              sk(s.sun2, p * 0.016));
        }
        c.restore();
        c.drawPath(poly, sk(s.line, p * 0.018));
        c.drawPath(
            _wobbly(cx + p * 0.008, cy - p * 0.006, R * 1.04, 12, math.Random(31), p * 0.014),
            sk(tone(s.line).withOpacity(0.45), p * 0.010));
        break;

      case ShapeLang.glass:
        // 玻璃拟态：半透明填充 + 白描边 + 左上高光弧 + 折射色块
        c.drawCircle(Offset(cx, cy), R, fillA(s.sun1, 0.42));
        c.drawCircle(
            Offset(cx, cy), R, sk(Colors.white.withOpacity(0.90), p * 0.018));
        c.drawArc(
            Rect.fromCircle(center: Offset(cx, cy), radius: R * 0.80),
            math.pi * 1.05,
            math.pi * 0.62,
            false,
            Paint()
              ..color = Colors.white.withOpacity(0.92)
              ..style = PaintingStyle.stroke
              ..strokeWidth = p * 0.026
              ..strokeCap = StrokeCap.round);
        c.drawCircle(
            Offset(cx + R * 0.36, cy + R * 0.42), R * 0.22, fillA(s.sun2, 0.55));
        break;

      case ShapeLang.gear:
        // 机械齿轮：八边形 + 12 齿 + 中心铆钉
        for (int i = 0; i < 12; i++) {
          final a = i * math.pi / 6;
          c.save();
          c.translate(cx, cy);
          c.rotate(a);
          c.drawRRect(
              RRect.fromRectAndRadius(
                  Rect.fromLTWH(R * 1.02, -p * 0.030, R * 0.30, p * 0.060),
                  Radius.circular(p * 0.006)),
              fill(s.sun2));
          c.restore();
        }
        final oct = _polygon(cx, cy, R, 8, math.pi / 8);
        c.drawPath(
            oct,
            shader(
                LinearGradient(
                  colors: [tone(s.sun1), tone(s.sun2)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                Rect.fromCircle(center: Offset(cx, cy), radius: R)));
        c.drawPath(oct, sk(s.line, p * 0.018));
        c.drawCircle(Offset(cx, cy), R * 0.34, fill(s.line));
        c.drawCircle(Offset(cx, cy), R * 0.16, fill(s.accent));
        for (final a in [0.0, math.pi / 2, math.pi, math.pi * 1.5]) {
          c.drawCircle(
              Offset(cx + math.cos(a) * R * 0.64, cy + math.sin(a) * R * 0.64),
              p * 0.014,
              fill(s.line));
        }
        break;

      case ShapeLang.cube:
        // 等距积木：用三个菱面拼一个立方体代替圆
        _isoCube(c, cx, cy, R, s.sun1, s.sun2);
        for (int i = 0; i < 4; i++) {
          final a = i * math.pi / 2 + math.pi / 4;
          _isoCube(c, cx + math.cos(a) * R * 1.48, cy + math.sin(a) * R * 1.48,
              R * 0.20, s.sun1, s.sun2);
        }
        break;

      case ShapeLang.badge:
        // 复古徽章：双环 + 放射线 + 内部小圆 + 底部缎带
        c.drawCircle(Offset(cx, cy), R * 1.36, sk(s.line, p * 0.014));
        c.drawCircle(Offset(cx, cy), R * 1.22, sk(s.sun2, p * 0.010));
        for (int i = 0; i < 20; i++) {
          final a = i * math.pi / 10;
          c.drawLine(
            Offset(cx + math.cos(a) * R * 1.22, cy + math.sin(a) * R * 1.22),
            Offset(cx + math.cos(a) * R * 1.34, cy + math.sin(a) * R * 1.34),
            sk(s.sun2, p * 0.008),
          );
        }
        c.drawCircle(
            Offset(cx, cy),
            R * 0.94,
            shader(
                LinearGradient(
                  colors: [tone(s.sun1), tone(s.sun2)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                Rect.fromCircle(center: Offset(cx, cy), radius: R)));
        c.drawCircle(Offset(cx, cy), R * 0.94, sk(s.line, p * 0.014));
        final rib = Path()
          ..moveTo(cx - R * 0.90, cy + R * 1.16)
          ..lineTo(cx - R * 1.26, cy + R * 1.62)
          ..lineTo(cx - R * 0.44, cy + R * 1.42)
          ..lineTo(cx, cy + R * 1.58)
          ..lineTo(cx + R * 0.44, cy + R * 1.42)
          ..lineTo(cx + R * 1.26, cy + R * 1.62)
          ..lineTo(cx + R * 0.90, cy + R * 1.16)
          ..close();
        c.drawPath(rib, fill(s.accent));
        c.drawPath(rib, sk(s.line, p * 0.010));
        break;

      case ShapeLang.night:
        // 夜光童话：月牙 + 柔光 + 星点，完全没有放射状太阳
        c.drawCircle(Offset(cx, cy), R * 1.18, halo(s.moon, p * 0.070));
        c.saveLayer(null, Paint());
        c.drawCircle(Offset(cx, cy), R, fill(s.moon));
        c.drawCircle(Offset(cx + R * 0.50, cy - R * 0.30), R * 0.90,
            Paint()..blendMode = BlendMode.clear);
        c.restore();
        _twinkle(c, cx - R * 1.18, cy - R * 0.72, p * 0.055, fill(s.accent2));
        _twinkle(c, cx + R * 1.24, cy + R * 0.34, p * 0.040, fill(s.accent));
        _twinkle(c, cx - R * 0.30, cy + R * 1.36, p * 0.032, fill(s.accent2));
        break;
    }
  }

  // ───────────────────────── 月亮 ─────────────────────────
  void _moon(Canvas c, double p) {
    final cx = p * 0.5, cy = p * 0.5, R = p * 0.30;
    if (s.lang == ShapeLang.pixel) {
      final step = p / 20.0;
      for (double x = cx - R; x <= cx + R; x += step) {
        for (double y = cy - R; y <= cy + R; y += step) {
          final dx = x + step / 2 - cx, dy = y + step / 2 - cy;
          final inMain = dx * dx + dy * dy <= R * R;
          final dx2 = x + step / 2 - (cx + R * 0.5);
          final dy2 = y + step / 2 - (cy - R * 0.32);
          final inCut = dx2 * dx2 + dy2 * dy2 <= (R * 0.92) * (R * 0.92);
          if (inMain && !inCut) {
            c.drawRect(Rect.fromLTWH(x, y, step * 0.94, step * 0.94),
                fill(s.moon));
          }
        }
      }
      return;
    }
    if (s.lang == ShapeLang.line || s.lang == ShapeLang.neon) {
      c.drawArc(
          Rect.fromCircle(center: Offset(cx, cy), radius: R),
          0.55 * math.pi,
          1.35 * math.pi,
          false,
          s.lang == ShapeLang.neon
              ? halo(s.moon, p * 0.05)
              : sk(s.line, p * 0.018));
      _twinkle(c, p * 0.76, p * 0.28, p * 0.048, sk(s.moon, p * 0.014));
      return;
    }
    c.saveLayer(null, Paint());
    c.drawCircle(Offset(cx, cy), R,
        s.lang == ShapeLang.skeuo
            ? shader(
                RadialGradient(colors: [Colors.white, tone(s.moon)]),
                Rect.fromCircle(center: Offset(cx, cy), radius: R))
            : fill(s.moon));
    c.drawCircle(Offset(cx + R * 0.50, cy - R * 0.32), R * 0.92,
        Paint()..blendMode = BlendMode.clear);
    c.restore();
    if (s.lang == ShapeLang.kawaii || s.lang == ShapeLang.girl) {
      c.drawArc(
          Rect.fromCircle(center: Offset(cx, cy), radius: R),
          0.0,
          math.pi * 2,
          false,
          sk(s.line, p * 0.020));
    }
    _twinkle(c, p * 0.76, p * 0.26, p * 0.045, fill(s.sun1));
    _twinkle(c, p * 0.84, p * 0.44, p * 0.030, fill(s.sun1));
  }

  // ───────────────────────── 云 ─────────────────────────
  void _cloud(Canvas c, double p, double cx, double cy, double r) {
    final path = _cloudPath(cx, cy, r);
    final rect = Rect.fromLTRB(cx - r, cy - r, cx + r, cy + r);
    switch (s.lang) {
      case ShapeLang.kawaii:
        _blob(c, cx, cy + r * 0.14, r, fill(s.cloud2));
        _blob(c, cx, cy - r * 0.06, r * 0.96, fill(s.cloud1));
        c.drawPath(_cloudPath(cx, cy - r * 0.06, r * 0.96),
            sk(s.line, p * 0.026));
        break;

      case ShapeLang.girl:
        c.drawPath(
            path,
            shader(
                LinearGradient(
                  colors: [tone(s.cloud1), tone(s.cloud2)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                rect));
        c.drawPath(path, sk(Colors.white, p * 0.020));
        c.drawCircle(Offset(cx - r * 0.40, cy - r * 0.30), r * 0.20,
            Paint()..color = Colors.white.withOpacity(0.72));
        break;

      case ShapeLang.flat:
        c.drawPath(path, fill(s.cloud1));
        break;

      case ShapeLang.line:
        c.drawPath(path, sk(s.line, p * 0.016));
        c.drawLine(Offset(cx - r * 0.6, cy + r * 0.62),
            Offset(cx + r * 0.6, cy + r * 0.62), sk(s.line, p * 0.010));
        break;

      case ShapeLang.pixel:
        final step = p / 20.0;
        for (double x = cx - r; x <= cx + r; x += step) {
          for (double y = cy - r; y <= cy + r; y += step) {
            if (path.contains(Offset(x + step / 2, y + step / 2))) {
              c.drawRect(Rect.fromLTWH(x, y, step * 0.94, step * 0.94),
                  fill((y < cy) ? s.cloud1 : s.cloud2));
            }
          }
        }
        break;

      case ShapeLang.neon:
        c.drawPath(path, halo(s.cloud1, p * 0.060));
        c.drawPath(path, sk(s.cloud1, p * 0.040));
        c.drawPath(path, sk(Colors.white, p * 0.012));
        break;

      case ShapeLang.skeuo:
        c.drawPath(
            Path.from(path)..shift(const Offset(0, 4)),
            Paint()..color = Colors.black.withOpacity(0.14));
        c.drawPath(
            path,
            shader(
                LinearGradient(
                  colors: [Colors.white, tone(s.cloud1), tone(s.cloud2)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.50, 1.0],
                ),
                rect));
        c.drawPath(path, sk(s.cloud2, p * 0.012));
        c.drawOval(
            Rect.fromCenter(
                center: Offset(cx - r * 0.28, cy - r * 0.18),
                width: r * 0.62,
                height: r * 0.30),
            Paint()..color = Colors.white.withOpacity(0.72));
        break;

      case ShapeLang.ink:
      case ShapeLang.qinglv:
      case ShapeLang.qianjiang:
      case ShapeLang.qinghua:
      case ShapeLang.dunhuang:
        final rnd = math.Random(13);
        c.drawPath(path, fill(s.cloud1));
        for (int i = 0; i < 9; i++) {
          c.drawCircle(
              Offset(cx + (rnd.nextDouble() - 0.5) * r * 2.6,
                  cy + (rnd.nextDouble() - 0.5) * r * 1.4),
              p * (0.004 + rnd.nextDouble() * 0.008),
              fill(s.sun1));
        }
        break;

      case ShapeLang.paper:
        for (int i = 2; i >= 0; i--) {
          final sh = Path.from(path)
            ..shift(Offset((2 - i) * p * 0.014, (2 - i) * p * 0.020));
          final col = i == 2
              ? tone(s.line).withOpacity(0.24)
              : i == 1
                  ? tone(s.cloud2)
                  : tone(s.cloud1);
          c.drawPath(sh, fill(col));
          c.drawPath(sh, sk(s.line, p * 0.008));
        }
        break;

      case ShapeLang.crayon:
        c.save();
        c.clipPath(path);
        for (double k = -2 * r; k < 2 * r; k += p * 0.055) {
          c.drawLine(Offset(cx - r + k, cy - r), Offset(cx - r + k + 2 * r, cy + r),
              sk(s.cloud2, p * 0.016));
        }
        c.restore();
        c.drawPath(path, sk(s.line, p * 0.018));
        break;

      case ShapeLang.glass:
        c.drawPath(path, fillA(s.cloud1, 0.45));
        c.drawPath(path, sk(Colors.white.withOpacity(0.92), p * 0.018));
        c.drawArc(
            Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.66),
            math.pi * 1.10,
            math.pi * 0.55,
            false,
            Paint()
              ..color = Colors.white.withOpacity(0.90)
              ..style = PaintingStyle.stroke
              ..strokeWidth = p * 0.022
              ..strokeCap = StrokeCap.round);
        break;

      case ShapeLang.gear:
        // 机械：矩形化云 + 铆钉
        final blocks = <RRect>[
          RRect.fromRectAndRadius(
              Rect.fromLTWH(cx - r * 0.98, cy - r * 0.10, r * 0.80, r * 0.74),
              Radius.circular(p * 0.012)),
          RRect.fromRectAndRadius(
              Rect.fromLTWH(cx - r * 0.34, cy - r * 0.46, r * 0.94, r * 0.94),
              Radius.circular(p * 0.012)),
          RRect.fromRectAndRadius(
              Rect.fromLTWH(cx + r * 0.26, cy - r * 0.10, r * 0.80, r * 0.74),
              Radius.circular(p * 0.012)),
          RRect.fromRectAndRadius(
              Rect.fromLTWH(cx - r * 0.96, cy + r * 0.22, r * 1.92, r * 0.48),
              Radius.circular(p * 0.012)),
        ];
        for (final b in blocks) {
          c.drawRRect(b, fill(s.cloud1));
          c.drawRRect(b, sk(s.line, p * 0.016));
        }
        for (final dx in [-0.72, 0.72]) {
          c.drawCircle(Offset(cx + r * dx, cy + r * 0.44), p * 0.014,
              fill(s.accent));
        }
        break;

      case ShapeLang.cube:
        // 等距积木：三个等轴测方块叠成云
        _isoCube(c, cx - r * 0.52, cy + r * 0.10, r * 0.48, s.cloud1, s.cloud2);
        _isoCube(c, cx + r * 0.10, cy - r * 0.22, r * 0.62, s.cloud1, s.cloud2);
        _isoCube(c, cx + r * 0.62, cy + r * 0.10, r * 0.46, s.cloud1, s.cloud2);
        break;

      case ShapeLang.badge:
        c.drawCircle(Offset(cx, cy), r * 1.28, sk(s.line, p * 0.012));
        c.drawPath(
            Path.from(path)..shift(Offset.zero),
            fill(s.cloud1));
        c.drawPath(path, sk(s.line, p * 0.014));
        break;

      case ShapeLang.night:
        c.drawCircle(Offset(cx, cy), r * 0.92, halo(s.cloud2, p * 0.055));
        c.drawPath(path, fill(s.cloud2));
        c.drawPath(path, sk(s.accent, p * 0.012));
        _twinkle(c, cx + r * 0.82, cy - r * 0.48, p * 0.036, fill(s.accent2));
        break;
    }
  }

  Path _cloudPath(double cx, double cy, double r) {
    final lobes = Path()
      ..addOval(Rect.fromCircle(
          center: Offset(cx - r * 0.5, cy + r * 0.05), radius: r * 0.55))
      ..addOval(Rect.fromCircle(
          center: Offset(cx + r * 0.5, cy + r * 0.05), radius: r * 0.55))
      ..addOval(Rect.fromCircle(
          center: Offset(cx, cy - r * 0.12), radius: r * 0.60));
    final base = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - r * 0.96, cy - r * 0.02, cx + r * 0.96,
            cy + r * 0.46),
        Radius.circular(r * 0.30),
      ));
    return Path.combine(PathOperation.union, lobes, base);
  }

  void _blob(Canvas c, double cx, double cy, double r, Paint paint) {
    c.drawCircle(Offset(cx - r * 0.5, cy + r * 0.12), r * 0.6, paint);
    c.drawCircle(Offset(cx + r * 0.5, cy + r * 0.12), r * 0.6, paint);
    c.drawCircle(Offset(cx, cy - r * 0.1), r * 0.62, paint);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(cx - r * 0.96, cy - r * 0.02, cx + r * 0.96,
            cy + r * 0.34),
        Radius.circular(r * 0.32),
      ),
      paint,
    );
  }

  // ───────────────────────── 降水小部件 ─────────────────────────
  void _mini(Canvas c, String type, double x, double y, double r, Color col) {
    switch (s.lang) {
      case ShapeLang.pixel:
      case ShapeLang.cube:
      case ShapeLang.paper:
        c.drawRect(Rect.fromLTWH(x - r * 0.7, y - r * 0.7, r * 1.4, r * 1.4),
            fill(col));
        break;
      case ShapeLang.line:
        c.drawLine(Offset(x - r, y - r), Offset(x + r, y + r),
            sk(s.line, r * 0.34));
        c.drawLine(Offset(x + r, y - r), Offset(x - r, y + r),
            sk(s.line, r * 0.22));
        break;
      case ShapeLang.neon:
        c.drawCircle(Offset(x, y), r * 1.4, halo(col, r * 0.9));
        c.drawCircle(Offset(x, y), r * 0.8, fill(col));
        break;
      case ShapeLang.gear:
        c.drawPath(_polygon(x, y, r, 4, 0), fill(col));
        break;
      case ShapeLang.badge:
      case ShapeLang.night:
        _twinkle(c, x, y, r, fill(col));
        break;
      case ShapeLang.girl:
        _heart(c, x, y, r * 1.1, tone(col));
        break;
      case ShapeLang.ink:
      case ShapeLang.qinglv:
      case ShapeLang.qianjiang:
      case ShapeLang.qinghua:
      case ShapeLang.dunhuang:
        c.drawCircle(Offset(x, y), r * 0.9, fill(s.sun1));
        c.drawCircle(Offset(x + r * 1.4, y + r * 0.8), r * 0.24,
            fill(s.sun1));
        break;
      case ShapeLang.glass:
        c.drawCircle(Offset(x, y), r, fillA(col, 0.55));
        c.drawCircle(Offset(x, y), r,
            sk(Colors.white.withOpacity(0.85), r * 0.22));
        break;
      case ShapeLang.crayon:
        c.drawLine(Offset(x - r * 0.6, y - r), Offset(x + r * 0.5, y + r),
            sk(s.line, r * 0.36));
        break;
      case ShapeLang.skeuo:
        c.drawCircle(Offset(x, y), r,
            shader(RadialGradient(colors: [Colors.white, tone(col)]),
                Rect.fromCircle(center: Offset(x, y), radius: r)));
        break;
      default:
        c.drawCircle(Offset(x, y), r, fill(col));
        c.drawCircle(Offset(x - r * 0.30, y - r * 0.32), r * 0.30,
            Paint()..color = Colors.white.withOpacity(0.85));
    }
  }

  void _fog(Canvas c, double p) {
    for (int i = 0; i < 3; i++) {
      final y = p * (0.64 + i * 0.11);
      final x1 = p * (0.26 + (i % 2) * 0.06);
      final x2 = p * (0.74 - (i % 2) * 0.06);
      if (s.lang == ShapeLang.pixel || s.lang == ShapeLang.cube) {
        final step = p * 0.07;
        for (double x = x1; x < x2; x += step) {
          c.drawRect(Rect.fromLTWH(x, y - p * 0.02, step * 0.7, p * 0.04),
              fill(s.accent));
        }
      } else if (s.lang == ShapeLang.line) {
        _wavyLine(c, x1, x2, y, p);
      } else {
        c.drawLine(Offset(x1, y), Offset(x2, y),
            sk(s.accent, p * (s.lang == ShapeLang.neon ? 0.022 : 0.050)));
        if (s.lang == ShapeLang.neon) {
          c.drawLine(Offset(x1, y), Offset(x2, y), halo(s.accent, p * 0.03));
        }
      }
    }
  }

  void _wavyLine(Canvas c, double x1, double x2, double y, double p) {
    final path = Path()..moveTo(x1, y);
    for (int i = 1; i <= 12; i++) {
      path.lineTo(x1 + (x2 - x1) * i / 12,
          y + math.sin(i * math.pi / 3) * p * 0.012);
    }
    c.drawPath(path, sk(s.line, p * 0.016));
  }

  void _bolt(Canvas c, double p) {
    final path = Path()
      ..moveTo(p * 0.55, p * 0.58)
      ..lineTo(p * 0.42, p * 0.58)
      ..lineTo(p * 0.52, p * 0.74)
      ..lineTo(p * 0.44, p * 0.74)
      ..lineTo(p * 0.61, p * 0.95)
      ..lineTo(p * 0.56, p * 0.74)
      ..lineTo(p * 0.65, p * 0.74)
      ..close();
    final col = tone(s.lang == ShapeLang.ink ? s.sun2 : s.sun1);
    if (s.lang == ShapeLang.neon) {
      c.drawPath(path, halo(s.sun1, p * 0.060));
      c.drawPath(path, sk(s.sun1, p * 0.030));
      c.drawPath(path, sk(Colors.white, p * 0.010));
      return;
    }
    if (s.lang == ShapeLang.line) {
      c.drawPath(path, sk(s.line, p * 0.016));
      return;
    }
    if (s.lang == ShapeLang.pixel || s.lang == ShapeLang.cube) {
      c.drawRect(Rect.fromLTWH(p * 0.50, p * 0.60, p * 0.09, p * 0.16),
          fill(col));
      c.drawRect(Rect.fromLTWH(p * 0.45, p * 0.76, p * 0.09, p * 0.16),
          fill(col));
      return;
    }
    c.drawPath(path, fill(col));
    if (s.lang == ShapeLang.kawaii ||
        s.lang == ShapeLang.girl ||
        s.lang == ShapeLang.paper) {
      c.drawPath(path, sk(s.line, p * 0.012));
    }
  }

  // ───────────────────────── 装饰层 ─────────────────────────
  void _decor(Canvas c, double p) {
    switch (s.lang) {
      case ShapeLang.kawaii:
        _twinkle(c, p * 0.18, p * 0.24, p * 0.048, fill(s.sun1));
        _twinkle(c, p * 0.84, p * 0.30, p * 0.034, fill(s.accent2));
        _twinkle(c, p * 0.76, p * 0.80, p * 0.026, fill(s.sun1));
        break;
      case ShapeLang.girl:
        _heart(c, p * 0.20, p * 0.24, p * 0.052, tone(s.accent));
        _heart(c, p * 0.82, p * 0.76, p * 0.036, tone(s.accent2));
        _bow(c, p * 0.78, p * 0.22, p);
        break;
      case ShapeLang.crayon:
        final pen = sk(tone(s.line).withOpacity(0.34), p * 0.010);
        c.drawLine(Offset(p * 0.14, p * 0.80), Offset(p * 0.24, p * 0.86), pen);
        c.drawLine(Offset(p * 0.78, p * 0.16), Offset(p * 0.88, p * 0.12), pen);
        c.drawLine(Offset(p * 0.10, p * 0.48), Offset(p * 0.16, p * 0.52), pen);
        break;
      case ShapeLang.night:
        final rnd = math.Random(5);
        for (int i = 0; i < 7; i++) {
          c.drawCircle(
              Offset(rnd.nextDouble() * p, rnd.nextDouble() * p),
              p * (0.005 + rnd.nextDouble() * 0.006),
              fill(s.accent2));
        }
        break;
      case ShapeLang.badge:
      case ShapeLang.ink:
      case ShapeLang.qinglv:
      case ShapeLang.qianjiang:
      case ShapeLang.qinghua:
      case ShapeLang.dunhuang:
        final rnd = math.Random(17);
        final dot = Paint()..color = tone(s.line).withOpacity(0.13);
        for (int i = 0; i < 22; i++) {
          c.drawCircle(Offset(rnd.nextDouble() * p, rnd.nextDouble() * p),
              p * 0.005, dot);
        }
        break;
      case ShapeLang.neon:
        c.drawLine(Offset(p * 0.10, p * 0.86), Offset(p * 0.34, p * 0.86),
            sk(s.accent, p * 0.010));
        c.drawLine(Offset(p * 0.68, p * 0.14), Offset(p * 0.90, p * 0.14),
            sk(s.accent2, p * 0.010));
        break;
      case ShapeLang.gear:
        for (final x in [0.14, 0.86]) {
          for (final y in [0.14, 0.86]) {
            c.drawCircle(Offset(p * x, p * y), p * 0.016, fill(s.line));
          }
        }
        break;
      default:
        break;
    }
  }

  // ───────────────────────── 通用绘制小工具 ─────────────────────────
  void _rays(Canvas c, double p, double cx, double cy, double R, int n,
      {required bool round, required double width, required double len,
      bool glow = false}) {
    final paint = Paint()
      ..color = tone(s.sun1)
      ..strokeWidth = p * width
      ..strokeCap = round ? StrokeCap.round : StrokeCap.butt;
    for (int i = 0; i < n; i++) {
      final a = i * math.pi * 2 / n;
      final o1 = Offset(cx + math.cos(a) * R * 1.30, cy + math.sin(a) * R * 1.30);
      final o2 = Offset(cx + math.cos(a) * R * (1.30 + len),
          cy + math.sin(a) * R * (1.30 + len));
      if (glow) c.drawLine(o1, o2, halo(s.sun1, p * 0.030));
      c.drawLine(o1, o2, paint);
    }
  }

  void _gradCircle(Canvas c, double cx, double cy, double R, Color c1, Color c2,
      double sw, Color line) {
    final rect = Rect.fromCircle(center: Offset(cx, cy), radius: R);
    c.drawCircle(
        Offset(cx, cy),
        R,
        shader(RadialGradient(colors: [tone(c1), tone(c2)]), rect));
    c.drawCircle(Offset(cx, cy), R, sk(line, sw));
  }

  void _gloss(Canvas c, double cx, double cy, double R, double f, double o) {
    c.drawCircle(Offset(cx - R * 0.34, cy - R * 0.36), R * f,
        Paint()..color = Colors.white.withOpacity(o));
  }

  Path _polygon(double cx, double cy, double R, int n, double rot) {
    final path = Path();
    for (int i = 0; i < n; i++) {
      final a = rot + i * math.pi * 2 / n;
      final x = cx + math.cos(a) * R, y = cy + math.sin(a) * R;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  Path _wobbly(double cx, double cy, double R, int n, math.Random rnd,
      double amp) {
    final path = Path();
    for (int i = 0; i < n; i++) {
      final a = i * math.pi * 2 / n;
      final rr = R + (rnd.nextDouble() - 0.5) * amp * 2;
      final x = cx + math.cos(a) * rr, y = cy + math.sin(a) * rr;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    return path..close();
  }

  /// 等轴测立方体：顶面 / 左面 / 右面三个菱面。
  void _isoCube(Canvas c, double cx, double cy, double R, Color top,
      Color side) {
    final w = R, h = R * 0.56, d = R * 0.52;
    final t = Path()
      ..moveTo(cx, cy - h * 1.4)
      ..lineTo(cx + w, cy - h * 0.4)
      ..lineTo(cx, cy + h * 0.6)
      ..lineTo(cx - w, cy - h * 0.4)
      ..close();
    final l = Path()
      ..moveTo(cx - w, cy - h * 0.4)
      ..lineTo(cx, cy + h * 0.6)
      ..lineTo(cx, cy + h * 0.6 + d)
      ..lineTo(cx - w, cy - h * 0.4 + d)
      ..close();
    final r = Path()
      ..moveTo(cx, cy + h * 0.6)
      ..lineTo(cx + w, cy - h * 0.4)
      ..lineTo(cx + w, cy - h * 0.4 + d)
      ..lineTo(cx, cy + h * 0.6 + d)
      ..close();
    final pr = Rect.fromLTRB(cx - w, cy - h * 1.5, cx + w, cy + h + d);
    c.drawPath(t,
        shader(LinearGradient(colors: [Colors.white.withOpacity(0.55), tone(top)],
            begin: Alignment.topLeft, end: Alignment.bottomRight), pr));
    c.drawPath(l, fill(Color.lerp(tone(side), Colors.black, 0.18)!));
    c.drawPath(r, fill(tone(side)));
    c.drawPath(t, sk(s.line, R * 0.045));
    c.drawPath(l, sk(s.line, R * 0.045));
    c.drawPath(r, sk(s.line, R * 0.045));
  }

  void _heart(Canvas c, double x, double y, double r, Color col) {
    final path = Path()
      ..moveTo(x, y + r * 0.85)
      ..cubicTo(x - r * 1.6, y - r * 0.15, x - r * 0.55, y - r * 1.25, x,
          y - r * 0.38)
      ..cubicTo(x + r * 0.55, y - r * 1.25, x + r * 1.6, y - r * 0.15, x,
          y + r * 0.85)
      ..close();
    c.drawPath(path, Paint()..color = col);
  }

  void _bow(Canvas c, double bx, double by, double p) {
    final wing = Path()
      ..moveTo(bx, by)
      ..lineTo(bx - p * 0.10, by - p * 0.065)
      ..lineTo(bx - p * 0.10, by + p * 0.065)
      ..close();
    final wing2 = Path()
      ..moveTo(bx, by)
      ..lineTo(bx + p * 0.10, by - p * 0.065)
      ..lineTo(bx + p * 0.10, by + p * 0.065)
      ..close();
    c.drawPath(wing, fill(s.accent));
    c.drawPath(wing2, fill(s.accent));
    c.drawCircle(Offset(bx, by), p * 0.028, fill(s.sun1));
  }

  void _twinkle(Canvas c, double x, double y, double r, Paint paint) {
    c.drawLine(Offset(x - r, y), Offset(x + r, y), paint);
    c.drawLine(Offset(x, y - r), Offset(x, y + r), paint);
  }

  /// 童趣萌专属大眼笑脸（其它 14 套都不画）。
  void _face(Canvas c, double p) {
    final cx = p * 0.5;
    final cy = p * (kind == WKind.sun ? 0.50 : 0.55);
    final er = p * 0.043;
    for (final dx in [-0.085, 0.085]) {
      final ex = cx + p * dx;
      c.drawCircle(Offset(ex, cy), er,
          Paint()..color = Colors.white.withOpacity(0.94));
      c.drawCircle(Offset(ex + p * 0.008, cy + p * 0.004), er * 0.66,
          fill(s.line));
      c.drawCircle(Offset(ex - p * 0.011, cy - p * 0.015), er * 0.28,
          Paint()..color = Colors.white);
    }
    c.drawArc(
      Rect.fromCircle(center: Offset(cx, cy + p * 0.055), radius: p * 0.070),
      0.12 * math.pi,
      0.76 * math.pi,
      false,
      sk(s.line, p * 0.016),
    );
    final blush = Paint()..color = tone(s.accent2).withOpacity(0.62);
    c.drawCircle(Offset(cx - p * 0.155, cy + p * 0.055), p * 0.032, blush);
    c.drawCircle(Offset(cx + p * 0.155, cy + p * 0.055), p * 0.032, blush);
  }

  @override
  bool shouldRepaint(covariant _WIconPainter old) =>
      old.kind != kind || old.active != active || old.s.id != s.id;
}

/// 潮汐波浪图标：造型也跟随皮肤（线稿/像素/霓虹/剪纸…各不相同）。
class TideIcon extends StatelessWidget {
  final double size;
  final bool active;
  final String skin;
  const TideIcon(
      {super.key, this.size = 24, this.active = true, this.skin = 'modern'});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          painter: _TidePainter(active, specOf(skinOf(skin)), langOf(skin)),
          size: Size(size, size),
        ),
      );
}

class _TidePainter extends CustomPainter {
  final bool active;
  final _Spec s;
  final ShapeLang lang;
  _TidePainter(this.active, this.s, this.lang);

  Color tone(Color c) =>
      active ? c : Color.lerp(c, const Color(0xFF9AA4AE), 0.82)!;

  @override
  void paint(Canvas c, Size size) {
    final p = size.width;
    if (_isGuofeng(lang)) {
      _paintGuofeng(c, p, 'tide', lang, active);
      return;
    }
    final glow = lang == ShapeLang.neon || lang == ShapeLang.night;
    final outline = lang == ShapeLang.line;
    final pixel = lang == ShapeLang.pixel ||
        lang == ShapeLang.cube ||
        lang == ShapeLang.paper ||
        lang == ShapeLang.gear;
    if (glow) {
      c.drawCircle(
        Offset(p * 0.5, p * 0.55),
        p * 0.42,
        Paint()
          ..color = tone(s.accent).withOpacity(0.40)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, p * 0.08),
      );
    }
    _wave(c, p, p * 0.44, p * 0.10, tone(s.accent), 0, outline, pixel, glow);
    _wave(c, p, p * 0.58, p * 0.085, tone(s.accent2), 1.1, outline, pixel,
        glow);
    if (lang == ShapeLang.kawaii) {
      final eye = Paint()..color = tone(s.line);
      c.drawCircle(Offset(p * 0.44, p * 0.72), p * 0.018, eye);
      c.drawCircle(Offset(p * 0.56, p * 0.72), p * 0.018, eye);
      c.drawArc(
        Rect.fromCircle(center: Offset(p * 0.50, p * 0.75), radius: p * 0.045),
        0.15 * math.pi,
        0.70 * math.pi,
        false,
        Paint()
          ..color = tone(s.line)
          ..style = PaintingStyle.stroke
          ..strokeWidth = p * 0.014
          ..strokeCap = StrokeCap.round,
      );
    } else if (lang == ShapeLang.girl) {
      final h = Path()
        ..moveTo(p * 0.50, p * 0.79)
        ..cubicTo(p * 0.38, p * 0.70, p * 0.45, p * 0.64, p * 0.50, p * 0.70)
        ..cubicTo(p * 0.55, p * 0.64, p * 0.62, p * 0.70, p * 0.50, p * 0.79)
        ..close();
      c.drawPath(h, Paint()..color = tone(s.accent));
    } else if (lang == ShapeLang.badge) {
      c.drawCircle(Offset(p * 0.5, p * 0.5), p * 0.46,
          Paint()
            ..color = tone(s.sun2)
            ..style = PaintingStyle.stroke
            ..strokeWidth = p * 0.014);
    }
  }

  void _wave(Canvas c, double p, double baseY, double amp, Color col, double ph,
      bool outline, bool pixel, bool glow) {
    final path = Path();
    final n = pixel ? 12 : 24;
    path.moveTo(0, baseY);
    for (int i = 0; i <= n; i++) {
      final x = p * i / n;
      final y = baseY - math.sin(i / n * math.pi * 3 + ph) * amp;
      if (pixel) {
        path.lineTo(x, baseY - (y < baseY ? amp : 0));
      } else {
        path.lineTo(x, y);
      }
    }
    path.lineTo(p, p);
    path.lineTo(0, p);
    path.close();
    if (glow) {
      c.drawPath(
          path,
          Paint()
            ..color = col.withOpacity(0.45)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, p * 0.05));
    }
    if (outline) {
      c.drawPath(
          path,
          Paint()
            ..color = col
            ..style = PaintingStyle.stroke
            ..strokeWidth = p * 0.018);
    } else {
      c.drawPath(path, Paint()..color = col.withOpacity(pixel ? 1.0 : 0.92));
      c.drawPath(
        path,
        Paint()
          ..color = tone(s.line).withOpacity(0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = p * 0.014,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TidePainter old) =>
      old.active != active || old.s.id != s.id;
}


// ─────── 国风山水四套（老板 2026-11-06 选定方案 01 / 02 / 05 / 06） ───────
// 按选型方案页的 100×100 构图整图绘制：青绿层叠山 / 浅绛淡彩 / 青花线描 / 敦煌重彩。
// 四套各有独立造型语言，且全部避开纯黑。与 _disc/_cloud 那套分部件逻辑完全分开。

/// 极简 SVG path 解析（M/m L/l Q/q C/c H/h V/v Z/z），供国风图标复刻方案页构图。
Path _svgPath(String d) {
  final re = RegExp(r'[MmLlQqCcHhVvZz]|-?\d*\.?\d+');
  final t = re.allMatches(d).map((m) => m.group(0)!).toList();
  final path = Path();
  int i = 0;
  double cx = 0, cy = 0, sx = 0, sy = 0;
  String cmd = 'M';
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    final tok = t[i];
    if (tok.length == 1 && RegExp(r'[A-Za-z]').hasMatch(tok)) cmd = t[i++];
    final rel = cmd.toLowerCase() == cmd;
    final up = cmd.toUpperCase();
    if (up == 'Z') {
      path.close();
      cx = sx;
      cy = sy;
      continue;
    }
    switch (up) {
      case 'M': {
        final a = n(), b = n();
        cx = rel ? cx + a : a;
        cy = rel ? cy + b : b;
        path.moveTo(cx, cy);
        sx = cx;
        sy = cy;
        cmd = rel ? 'l' : 'L';
        break;
      }
      case 'L': {
        final a = n(), b = n();
        cx = rel ? cx + a : a;
        cy = rel ? cy + b : b;
        path.lineTo(cx, cy);
        break;
      }
      case 'H': {
        final a = n();
        cx = rel ? cx + a : a;
        path.lineTo(cx, cy);
        break;
      }
      case 'V': {
        final a = n();
        cy = rel ? cy + a : a;
        path.lineTo(cx, cy);
        break;
      }
      case 'Q': {
        var x1 = n(), y1 = n(), x = n(), y = n();
        if (rel) { x1 += cx; y1 += cy; x += cx; y += cy; }
        path.quadraticBezierTo(x1, y1, x, y);
        cx = x;
        cy = y;
        break;
      }
      case 'C': {
        var x1 = n(), y1 = n(), x2 = n(), y2 = n(), x = n(), y = n();
        if (rel) { x1 += cx; y1 += cy; x2 += cx; y2 += cy; x += cx; y += cy; }
        path.cubicTo(x1, y1, x2, y2, x, y);
        cx = x;
        cy = y;
        break;
      }
    }
  }
  return path;
}

/// 国风画笔：把方案页的 P/C/L/E/R/S/rays 助手一比一映射到 Flutter Canvas。
class _Gf {
  final Canvas c;
  final bool active;
  _Gf(this.c, this.active);

  Color k(String hex) {
    final v = int.parse(hex.substring(1), radix: 16);
    final col = Color(0xFF000000 | v);
    return active ? col : Color.lerp(col, const Color(0xFF9AA4AE), 0.82)!;
  }

  Paint f(String hex, [double op = 1]) =>
      Paint()..color = k(hex).withOpacity(op);

  Paint st(String hex, double w, [double op = 1]) => Paint()
    ..color = k(hex).withOpacity(op)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void P(String d, String fill,
      {String? stroke, double w = 0, double o = 1}) {
    if (fill != 'none') c.drawPath(_svgPath(d), f(fill, o));
    if (stroke != null) c.drawPath(_svgPath(d), st(stroke, w, o));
  }

  void S(String d, String col, double w, [double o = 1]) =>
      c.drawPath(_svgPath(d), st(col, w, o));

  void C(double x, double y, double r, String fill,
      {String? stroke, double w = 0, double o = 1}) {
    if (fill != 'none') c.drawCircle(Offset(x, y), r, f(fill, o));
    if (stroke != null) c.drawCircle(Offset(x, y), r, st(stroke, w, o));
  }

  void E(double x, double y, double rx, double ry, String fill,
          [double o = 1]) =>
      c.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
          f(fill, o));

  void R(double x, double y, double w, double h, String fill,
          [double o = 1, double rx = 0]) =>
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTWH(x, y, w, h), Radius.circular(rx)),
          f(fill, o));

  void L(double x1, double y1, double x2, double y2, String col, double w,
         [double o = 1]) =>
      c.drawLine(Offset(x1, y1), Offset(x2, y2), st(col, w, o));

  void rays(double cx, double cy, double r1, double r2, String col,
      {int n = 8, double w = 1.8, double o = 1}) {
    for (int i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      L(cx + r1 * math.cos(a), cy + r1 * math.sin(a),
        cx + r2 * math.cos(a), cy + r2 * math.sin(a), col, w, o);
    }
  }
}

/// 统一月牙（替代方案页里的 SVG A 弧命令）。
const String _gfMoon = 'M70 15 Q44 15 44 31 Q44 47 70 47 Q56 31 70 15 Z';

bool _isGuofeng(ShapeLang l) =>
    l == ShapeLang.qinglv ||
    l == ShapeLang.qianjiang ||
    l == ShapeLang.qinghua ||
    l == ShapeLang.dunhuang;

String _gfKind(WKind k) {
  switch (k) {
    case WKind.sun: return 'sun';
    case WKind.moon: return 'moon';
    case WKind.cloudSun: return 'partly';
    case WKind.cloud: return 'cloudy';
    case WKind.fog: return 'fog';
    case WKind.rain: return 'rain';
    case WKind.snow: return 'snow';
    case WKind.thunder: return 'thunder';
  }
}

void _paintGuofeng(
    Canvas c, double p, String kind, ShapeLang lang, bool active) {
  final g = _Gf(c, active);
  c.save();
  c.scale(p / 100.0);
  switch (lang) {
    case ShapeLang.qinglv:
      _gfQinglv(g, kind);
      break;
    case ShapeLang.qianjiang:
      _gfQianjiang(g, kind);
      break;
    case ShapeLang.qinghua:
      _gfQinghua(g, kind);
      break;
    case ShapeLang.dunhuang:
      _gfDunhuang(g, kind);
      break;
    default:
      break;
  }
  c.restore();
}

// ── 01 青绿山水：石青石绿层叠山峦 + 泥金勾山脊，一眼最亮，整排无黑 ──
void _gfQinglv(_Gf g, String k) {
  const q = '#2E7D8F', lv = '#6FA98A', j = '#D9A441';
  const bai = '#FBF6E9', li = '#A9CDBB';

  void hill() {
    g.P('M2 82 Q20 48 36 70 Q50 44 64 68 Q80 46 98 82 Z', li);
    g.P('M2 85 Q24 58 40 77 Q58 54 74 77 Q88 62 98 85 Z', lv);
    g.P('M2 88 Q26 70 46 85 Q68 68 98 88 Z', q);
    g.P('M2 82 Q20 48 36 70 Q50 44 64 68 Q80 46 98 82', 'none',
        stroke: j, w: 1.3);
  }

  void waves() {
    g.P('M2 74 Q16 52 30 74 Q44 52 58 74 Q72 52 86 74 Q93 64 98 72 L98 90 L2 90 Z', li);
    g.P('M2 80 Q16 60 30 80 Q44 60 58 80 Q72 60 86 80 Q93 72 98 78 L98 90 L2 90 Z', lv);
    g.P('M2 86 Q16 70 30 86 Q44 70 58 86 Q72 70 86 86 Q93 78 98 84 L98 90 L2 90 Z', q);
    g.P('M2 74 Q16 52 30 74 Q44 52 58 74 Q72 52 86 74', 'none',
        stroke: j, w: 1.2);
  }

  void sun() {
    g.C(70, 27, 12, j);
    g.rays(70, 27, 16, 21, j);
  }

  void cloud() {
    g.P('M16 44 q4 -10 13 -6 q5 -8 13 -2 q8 -4 10 4 q9 -1 9 7 q0 5 -8 5 l-30 0 q-8 0 -7 -8 z',
        bai, stroke: q, w: 1.4);
  }

  switch (k) {
    case 'sun':
      sun(); hill();
      break;
    case 'moon':
      g.P(_gfMoon, bai, stroke: q, w: 1.4); hill();
      break;
    case 'partly':
      sun(); hill(); cloud();
      break;
    case 'cloudy':
      hill(); cloud();
      g.P('M30 60 q4 -8 11 -5 q6 -6 12 0 q8 -3 9 5 q0 4 -7 4 l-22 0 q-5 0 -3 -4 z',
          bai, stroke: q, w: 1.2);
      break;
    case 'fog':
      hill();
      g.L(12, 40, 88, 40, bai, 5, 0.9);
      g.L(18, 50, 82, 50, bai, 4, 0.72);
      g.L(24, 60, 76, 60, bai, 3, 0.55);
      break;
    case 'rain':
    case 'snow':
      cloud(); hill();
      if (k == 'rain') {
        g.L(28, 56, 22, 74, q, 2.2);
        g.L(46, 56, 40, 74, q, 2.2);
        g.L(64, 56, 58, 74, q, 2.2);
      } else {
        g.C(28, 66, 2.4, j); g.C(46, 72, 2.4, j); g.C(64, 66, 2.4, j);
      }
      break;
    case 'thunder':
      cloud();
      g.P('M54 46 l-8 16 h8 l-6 16 16 -20 h-9 l7 -12 z', j);
      hill();
      break;
    case 'tide':
      g.C(72, 24, 9, j); waves();
      break;
  }
}

// ── 02 浅绛秋山：淡墨只勾轮廓，赭石藤黄晕染，朱点秋叶 ──
void _gfQianjiang(_Gf g, String k) {
  const zhe = '#B9673F', huang = '#D9A441', mo = '#7A756B';
  const bai = '#F5EFE2', zhu = '#C0563A';

  void hill() {
    g.P('M4 86 Q22 58 38 78 Q54 52 70 76 Q84 60 96 86 L96 90 L4 90 Z',
        '#E8D2B4', o: 0.8);
    g.P('M4 84 Q22 52 38 74 Q54 46 70 72 Q84 54 96 84', 'none',
        stroke: mo, w: 2.2);
  }

  void leaf() {
    g.C(26, 62, 2.6, zhu); g.C(34, 68, 2.2, zhu);
    g.C(74, 60, 2.4, zhu); g.C(82, 66, 2, zhu);
  }

  void sun() {
    g.C(68, 28, 13, zhu);
    g.rays(68, 28, 17, 22, huang, w: 1.4);
  }

  void cloud() {
    g.P('M14 42 q8 -8 18 -3 q8 -7 18 -1 q9 -2 10 5 q0 5 -8 5 l-34 0 q-7 0 -4 -6 z',
        bai, stroke: mo, w: 1.6);
  }

  void waves() {
    g.P('M2 72 Q16 58 30 72 Q44 58 58 72 Q72 58 86 72 Q94 64 98 70', 'none',
        stroke: mo, w: 2.2);
    g.P('M2 82 Q16 68 30 82 Q44 68 58 82 Q72 68 86 82 Q94 74 98 80', 'none',
        stroke: zhe, w: 2.4);
    g.C(50, 60, 3, zhu);
  }

  switch (k) {
    case 'sun':
      sun(); hill(); leaf();
      break;
    case 'moon':
      g.P(_gfMoon, bai, stroke: mo, w: 1.8); hill();
      break;
    case 'partly':
      sun(); hill(); cloud(); leaf();
      break;
    case 'cloudy':
      cloud();
      g.P('M26 58 q8 -7 16 -2 q8 -6 16 0 q8 -2 9 5 q0 5 -8 5 l-30 0 q-6 0 -3 -5 z',
          bai, stroke: mo, w: 1.4);
      hill();
      break;
    case 'fog':
      hill();
      g.L(10, 40, 90, 40, '#E4C9A6', 6, 0.95);
      g.L(16, 52, 84, 52, '#E4C9A6', 4.5, 0.7);
      g.L(22, 62, 78, 62, '#E4C9A6', 3, 0.5);
      leaf();
      break;
    case 'rain':
      cloud(); hill();
      g.L(26, 54, 20, 72, mo, 1.8, 0.8);
      g.L(44, 54, 38, 72, mo, 1.8, 0.8);
      g.L(62, 54, 56, 72, mo, 1.8, 0.8);
      break;
    case 'snow':
      cloud(); hill();
      g.C(26, 64, 2.6, zhu); g.C(44, 70, 2.6, zhu); g.C(62, 64, 2.6, zhu);
      break;
    case 'thunder':
      cloud();
      g.P('M54 46 l-7 15 h7 l-5 15 14 -19 h-8 l6 -11 z', zhu);
      hill();
      break;
    case 'tide':
      waves();
      break;
  }
}

// ── 05 青花瓷韵：圆形开光 + 钴蓝细线双勾 + 海水江崖纹 ──
void _gfQinghua(_Gf g, String k) {
  const lan = '#2F5FA8', dan = '#7FA6D9', shen = '#1E427A';

  void ring() {
    g.C(50, 50, 45, 'none', stroke: lan, w: 1.6);
    g.C(50, 50, 40, 'none', stroke: dan, w: 1, o: 0.8);
  }

  void petal() {
    g.C(50, 44, 13, 'none', stroke: lan, w: 2);
    for (int i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      g.E(50 + 13 * math.cos(a), 44 + 13 * math.sin(a), 4, 2.4, dan, 0.9);
    }
    g.C(50, 44, 5, lan);
  }

  void cloudline() {
    g.S('M18 56 q8 -10 16 -4 q6 -9 14 -2 q8 -6 14 0 q8 -3 10 4', lan, 2.2);
    g.S('M22 66 q10 -7 20 -2 q10 -6 20 0', dan, 1.6);
  }

  void jiangya() {
    for (int row = 0; row < 3; row++) {
      for (int i = 0; i < 6; i++) {
        final x = 8 + i * 15 + (row % 2) * 7;
        g.S('M$x ${70 + row * 8} q7 -8 14 0', dan, 1.4);
      }
    }
    g.P('M36 62 L44 40 L52 56 L60 36 L68 62 Z', 'none', stroke: lan, w: 2);
  }

  switch (k) {
    case 'sun':
      ring(); petal(); g.rays(50, 44, 18, 23, lan, w: 1.4);
      break;
    case 'moon':
      ring();
      g.P('M58 30 Q36 30 36 45 Q36 60 58 60 Q48 45 58 30 Z', 'none',
          stroke: lan, w: 2.2);
      g.C(70, 38, 2.5, lan); g.C(64, 48, 2, dan);
      break;
    case 'partly':
      ring(); petal(); cloudline();
      break;
    case 'cloudy':
      ring(); cloudline();
      g.S('M20 44 q10 -8 20 -2 q10 -7 20 1 q9 -4 14 2', lan, 2);
      break;
    case 'fog':
      ring();
      g.S('M18 40 L82 40', lan, 2);
      g.S('M18 50 L82 50', dan, 1.8);
      g.S('M22 60 L78 60', lan, 1.6);
      g.S('M26 70 L74 70', dan, 1.4);
      break;
    case 'rain':
      ring(); cloudline();
      g.L(28, 62, 24, 76, lan, 1.6);
      g.L(44, 64, 40, 78, lan, 1.6);
      g.L(60, 62, 56, 76, lan, 1.6);
      g.L(74, 64, 70, 78, lan, 1.6);
      break;
    case 'snow':
      ring(); cloudline();
      g.C(30, 68, 2.4, dan); g.C(46, 74, 2.4, dan);
      g.C(62, 68, 2.4, dan); g.C(76, 74, 2.2, dan);
      break;
    case 'thunder':
      ring(); cloudline();
      g.P('M52 48 l-7 14 h7 l-5 14 13 -18 h-7 l5 -10 z', shen);
      break;
    case 'tide':
      ring(); jiangya();
      break;
  }
}

// ── 06 敦煌重彩：土红石绿壁画色块 + 飞天飘带 + 翻卷色浪 ──
void _gfDunhuang(_Gf g, String k) {
  const tu = '#B04A3A', lv = '#5E8C7A', huang = '#D2A15C';
  const jin = '#3E5E86', bai = '#F0E4CC';

  void ribbon(String d, String col, double w, [double o = 1]) =>
      g.S(d, col, w, o);

  void hill() {
    g.P('M2 84 Q22 56 40 78 Q58 50 76 76 Q88 62 98 84 L98 92 L2 92 Z', lv);
    g.P('M2 88 Q26 68 46 86 Q68 66 98 88 L98 92 L2 92 Z', tu);
    g.P('M2 84 Q22 56 40 78 Q58 50 76 76 Q88 62 98 84', 'none',
        stroke: huang, w: 1.6);
  }

  void sun() {
    g.C(66, 28, 15, tu);
    g.C(66, 28, 20, 'none', stroke: huang, w: 2.4);
    g.rays(66, 28, 24, 29, huang, w: 1.6);
  }

  void cloud() {
    ribbon('M12 44 Q34 30 54 44 Q72 32 90 44', lv, 8);
    ribbon('M16 54 Q38 42 58 54 Q76 44 88 54', jin, 5, 0.85);
  }

  void speck() {
    g.C(20, 30, 1.8, huang, o: 0.8);
    g.C(84, 66, 2, huang, o: 0.8);
    g.C(30, 72, 1.6, bai, o: 0.9);
    g.C(72, 20, 1.5, huang, o: 0.8);
  }

  void waves() {
    g.P('M2 74 Q18 48 36 72 Q46 58 58 70 Q74 46 92 70 Q96 64 98 68 L98 92 L2 92 Z', jin);
    g.P('M2 82 Q20 60 38 80 Q52 66 64 78 Q80 58 98 80 L98 92 L2 92 Z', lv);
    g.P('M2 88 Q22 74 42 88 Q62 74 80 88 Q90 80 98 86 L98 92 L2 92 Z', tu);
    g.P('M2 74 Q18 48 36 72 Q46 58 58 70 Q74 46 92 70', 'none',
        stroke: huang, w: 1.8);
    g.C(20, 56, 2.4, bai, o: 0.9);
    g.C(76, 54, 2, bai, o: 0.9);
  }

  switch (k) {
    case 'sun':
      sun(); hill(); speck();
      break;
    case 'moon':
      g.P('M62 16 Q40 16 40 32 Q40 48 62 48 Q52 32 62 16 Z', jin);
      g.C(78, 26, 2.5, huang); g.C(72, 40, 2, huang);
      hill();
      break;
    case 'partly':
      sun(); cloud(); hill();
      break;
    case 'cloudy':
      cloud();
      ribbon('M12 64 Q36 52 58 64 Q76 54 90 64', tu, 6);
      hill();
      break;
    case 'fog':
      ribbon('M8 38 Q50 32 92 38', huang, 6, 0.9);
      ribbon('M12 50 Q50 44 88 50', jin, 5, 0.75);
      ribbon('M16 62 Q50 56 84 62', lv, 4, 0.6);
      hill();
      break;
    case 'rain':
      cloud();
      g.L(26, 58, 20, 76, lv, 2.4);
      g.L(44, 60, 38, 78, lv, 2.4);
      g.L(62, 58, 56, 76, lv, 2.4);
      g.L(78, 60, 72, 78, lv, 2.4);
      hill();
      break;
    case 'snow':
      cloud();
      g.C(26, 68, 2.6, huang); g.C(44, 74, 2.6, huang);
      g.C(62, 68, 2.6, huang); g.C(78, 74, 2.4, huang);
      hill();
      break;
    case 'thunder':
      cloud();
      g.P('M54 44 l-8 16 h8 l-6 16 16 -20 h-9 l7 -12 z', huang);
      hill();
      break;
    case 'tide':
      waves();
      break;
  }
}
