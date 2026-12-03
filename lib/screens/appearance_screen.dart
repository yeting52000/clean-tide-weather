import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../models/sticker.dart';
import '../theme/app_theme.dart';
import '../widgets/app_icons.dart';
import '../widgets/sticker_view.dart';
import 'sticker_page.dart';

/// 外观中心（老板 2026-11-07 定稿 · 方案 ②）：
/// 三类皮肤 —— 整体底色 / 天气图标 / 卡片插图 —— 各自一张入口卡，
/// 点进去才是那一类的选择页，绝不混在一屏。深色玻璃底，没有白卡。
const Color aBg = Color(0xFF0E1420);
const Color aPanel = Color(0xFF15202F);
const Color aLine = Color(0xFF2C4256);
const Color aText = Color(0xFFEAF6FF);
const Color aSub = Color(0xFF9FB2C4);
const Color aAccent = Color(0xFF7B5CD6);
const Color aGold = Color(0xFFFFD23F);

/// 主题是否偏亮（浅底色）。15 套里前几套是浅色，后面的渐变深浅不一，
/// 用背景顶色的亮度判断，阈值 0.45 实测覆盖全部主题。
bool _isLight(AppTheme t) => t.bgTop.computeLuminance() > 0.45;

/// 直接铺在主题底色上的主文字：浅底用深色、深底用亮白色。
Color aOnBg(AppTheme t) => _isLight(t) ? t.text : aText;

/// 直接铺在主题底色上的次要文字：浅底用主题次要色、深底用固定灰蓝。
Color aOnBgSub(AppTheme t) => _isLight(t) ? t.sub : aSub;

/// 浅底玻璃卡：白卡 + 主题色淡描边 + 主题色柔和阴影（不扎眼、能浮起来）。
/// 15 套主题全是浅底白卡深字，所以统一走这一套，任何主题下都协调。
BoxDecoration aPanelDecoFor(AppTheme t) => BoxDecoration(
      color: Colors.white.withOpacity(0.90),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: t.primary.withOpacity(0.16), width: 1),
      boxShadow: [
        BoxShadow(
            color: t.primary.withOpacity(0.18),
            blurRadius: 16,
            offset: const Offset(0, 6)),
      ],
    );

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // 2026-11-21 再改：底色跟随当前所选主题（原来写死深色没跟上）；
    // 删掉「当前搭配」卡和三项的黄色标签；整体底色项直接用主题渐变展示当前色。
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final theme = themes[appState.themeIndex];
        final onBg = aOnBg(theme);
        final onBgSub = aOnBgSub(theme);
        return Scaffold(
          backgroundColor: theme.bgTop,
          appBar: AppBar(
            backgroundColor: theme.bgTop,
            foregroundColor: onBg,
            elevation: 0,
            title: Text('外观中心',
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w600, color: onBg)),
          ),
          body: Container(
            decoration: BoxDecoration(gradient: theme.gradient),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Text('三类分开设置，各自记住，互不影响',
                    style: TextStyle(fontSize: 12.5, color: onBgSub)),
                const SizedBox(height: 16),
                _entry(
                  context,
                  theme,
                  // 整体底色：直接用当前主题的渐变圆角块展示，一眼看到选了哪套。
                  thumb: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: theme.gradient,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: theme.primary.withOpacity(0.40), width: 1),
                    ),
                  ),
                  title: '整体底色',
                  sub: '当前：${theme.name} · 共 ${themes.length} 套',
                  page: const ThemePage(),
                ),
                _entry(
                  context,
                  theme,
                  thumb: WeatherIcon(WKind.sun,
                      size: 40, skin: appState.iconSkin),
                  title: '天气图标',
                  sub: '共 ${iconSkins.length} 套独立造型 · 点进去选',
                  page: const IconPage(),
                ),
                _entry(
                  context,
                  theme,
                  thumb: appState.currentSticker.hasImage
                      ? StickerView(
                          item: appState.currentSticker, size: 46, animate: false)
                      : Icon(Icons.hide_image_outlined,
                          color: theme.sub, size: 30),
                  title: '卡片插图',
                  sub: '静态 / 动图 / 相册 · 可长按删除',
                  page: const StickerPage(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _entry(
    BuildContext context,
    AppTheme theme, {
    Widget? icon,
    Widget? thumb,
    required String title,
    required String sub,
    required Widget page,
  }) =>
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: aPanelDecoFor(theme),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          leading: Container(
            width: 50,
            height: 50,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(13),
              color: theme.chipBg,
            ),
            child: thumb ?? icon,
          ),
          title: Text(title,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: theme.text)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(sub,
                style: TextStyle(fontSize: 11.5, color: theme.sub)),
          ),
          trailing: Icon(Icons.chevron_right, color: theme.primary),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => page),
          ),
        ),
      );
}

/// 二级页 1：整体底色（15 套，含三色渐变）+ 桌面卡片底色（2026-11-12 新增）。
class ThemePage extends StatelessWidget {
  const ThemePage({super.key});

  @override
  Widget build(BuildContext context) => aScaffold(
        context,
        '整体底色',
        '只管整页背景和卡片主色；图标、插图在各自页面里选',
        ListenableBuilder(
          listenable: appState,
          builder: (_, __) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (int i = 0; i < themes.length; i++) _swatch(i),
                ],
              ),
              const SizedBox(height: 28),
              Text('桌面卡片底色',
                  style: TextStyle(
                      fontSize: 14,
                      color: aOnBg(themes[appState.themeIndex]),
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('只影响手机桌面那张天气卡片，App 内界面不变',
                  style: TextStyle(
                      fontSize: 11, color: aOnBgSub(themes[appState.themeIndex]))),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _cardBgChoice(
                      title: '透明底色',
                      sub: '无底色 · 直接透出壁纸',
                      selected: appState.widgetTransparent,
                      checker: true,
                      onTap: () => appState.setWidgetTransparent(true),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _cardBgChoice(
                      title: '跟随整体底色',
                      sub: '彩色渐变 · 跟当前主题走',
                      selected: !appState.widgetTransparent,
                      checker: false,
                      onTap: () => appState.setWidgetTransparent(false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '透明底色下，数字、图标和玻璃胶囊会自动加高光描边，浅色壁纸也看得清。\n'
                '切换后桌面卡片会立刻重画，不用重新添加卡片。',
                style: TextStyle(
                    fontSize: 11,
                    color: aOnBgSub(themes[appState.themeIndex]),
                    height: 1.7),
              ),
            ],
          ),
        ),
      );

  /// 桌面卡片底色的两个选项：透明用棋盘格预览，彩色用当前主题渐变预览。
  Widget _cardBgChoice({
    required String title,
    required String sub,
    required bool selected,
    required bool checker,
    required VoidCallback onTap,
  }) {
    final theme = themes[appState.themeIndex];
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.94),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
              color: selected ? theme.primary : theme.primary.withOpacity(0.18),
              width: selected ? 2 : 1),
          boxShadow: [
            BoxShadow(
                color: theme.primary.withOpacity(selected ? 0.22 : 0.13),
                blurRadius: selected ? 13 : 10,
                offset: const Offset(0, 5)),
          ],
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 36,
                height: 36,
                child: checker
                    ? const _Checker()
                    : Container(
                        decoration: BoxDecoration(gradient: theme.gradient),
                        child: const Icon(Icons.palette_rounded,
                            color: Colors.white70, size: 18),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: theme.text)),
                  const SizedBox(height: 3),
                  Text(sub,
                      style: TextStyle(fontSize: 10, color: theme.sub)),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded,
                  color: theme.primary, size: 17),
          ],
        ),
      ),
    );
  }

  Widget _swatch(int i) {
    final t = themes[i];
    final selected = appState.themeIndex == i;
    return GestureDetector(
      onTap: () => appState.setTheme(i),
      child: SizedBox(
        width: 66,
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                gradient: t.gradient,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: selected ? aGold : Colors.white.withOpacity(0.24),
                  width: selected ? 3 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withOpacity(0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 4)),
                ],
              ),
              child: selected
                  ? const Icon(Icons.check, color: aGold, size: 22)
                  : (t.isGradient
                      ? const Align(
                          alignment: Alignment.bottomRight,
                          child: Padding(
                            padding: EdgeInsets.all(4),
                            child: Text('渐',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700)),
                          ),
                        )
                      : null),
            ),
            const SizedBox(height: 6),
            Text(t.name,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 10.5,
                    color: selected ? aGold : aSub,
                    fontWeight:
                        selected ? FontWeight.w700 : FontWeight.normal)),
          ],
        ),
      ),
    );
  }
}

/// 棋盘格小预览：直观表示「无底色、透出壁纸」。
class _Checker extends StatelessWidget {
  const _Checker();

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _CheckerPainter(),
        child: const SizedBox(width: 36, height: 36),
      );
}

class _CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final light = Paint()..color = const Color(0xFFE9EEF3);
    final dark = Paint()..color = const Color(0xFFAFBECB);
    const n = 4;
    final cell = s.width / n;
    for (int y = 0; y < n; y++) {
      for (int x = 0; x < n; x++) {
        c.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell),
            (x + y) % 2 == 0 ? light : dark);
      }
    }
    c.drawRect(
      Offset.zero & s,
      Paint()
        ..color = Colors.white.withOpacity(0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _CheckerPainter old) => false;
}

/// 二级页 2：天气图标（18 套，每套 3 个真实天气图标体现造型差异）。
class IconPage extends StatefulWidget {
  const IconPage({super.key});

  @override
  State<IconPage> createState() => _IconPageState();
}

class _IconPageState extends State<IconPage> {
  /// 图标预渲染缓存：key = skin|kind，value = 渲染好的 ui.Image（含透明背景）。
  /// 点阵光场/电路那几套自绘极贵（441 点阵 + 模糊），滑动时 cell 复用反复
  /// 执行就掉帧。预热成图片后滚动只贴图，不再走 CustomPaint。
  static final Map<String, ui.Image?> _imgCache = {};
  static bool _warming = false;

  @override
  void initState() {
    super.initState();
    _prewarm();
  }

  Future<void> _prewarm() async {
    if (_warming) return;
    _warming = true;
    // 后台逐张渲染，每张之间让出一帧，不阻塞 UI 首屏。
    // 分辨率按 3x 逻辑尺寸（图标显示 28px，渲染 84px，够清晰）。
    const px = 84.0;
    for (final s in iconSkins) {
      var changed = false;
      for (final k in WKind.values) {
        final key = '${s.key}|${k.name}';
        if (_imgCache.containsKey(key)) continue;
        final img = await renderWeatherIconImage(s.key, k, px);
        _imgCache[key] = img;
        changed = true;
      }
      // 每渲染完一套刷新一次（23 次而非 184 次），减少 rebuild。
      if (!mounted) return;
      if (changed) setState(() {});
      await Future<void>.delayed(Duration.zero); // 让出事件循环，不挡 UI
    }
    _warming = false;
  }

  /// 单个图标：缓存就绪就贴预渲染图（零绘制开销），否则自绘兜底。
  Widget _iconTile(String skin, WKind kind) {
    final img = _imgCache['$skin|${kind.name}'];
    if (img != null) {
      return SizedBox(
        width: 28,
        height: 28,
        child: RawImage(image: img, width: 28, height: 28),
      );
    }
    return WeatherIcon(kind, size: 28, skin: skin);
  }

  @override
  Widget build(BuildContext context) {
    // 性能修复（2026-11-21）：独立 Scaffold + 纯 ListView.builder 懒加载 +
    // 图标预渲染图片缓存。上面的缓存把最贵的自绘结果提前栅格化，
    // 滚动时直接贴图，彻底消除滑到复杂图标时的掉帧。
    return ListenableBuilder(
      listenable: appState,
      builder: (_, __) {
        final t = themes[appState.themeIndex];
        final onBg = aOnBg(t);
        final onBgSub = aOnBgSub(t);
        return Scaffold(
          backgroundColor: t.bgTop,
          appBar: AppBar(
            backgroundColor: t.bgTop,
            foregroundColor: onBg,
            elevation: 0,
            title: Text('天气图标',
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w600, color: onBg)),
          ),
          body: Container(
            decoration: BoxDecoration(gradient: t.gradient),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
              itemCount: iconSkins.length + 1,
              // 预构建视口外几屏，滑到复杂图标时不至于临时现画。
              cacheExtent: 600,
              itemBuilder: (_, i) {
                if (i == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text(
                        '所选风格同时用于：首页大图标、未来 7 天、逐小时、底部导航',
                        style: TextStyle(fontSize: 12, color: onBgSub)),
                  );
                }
                return _card(iconSkins[i - 1]);
              },
            ),
          ),
        );
      },
    );
  }

  Widget _card(SkinMeta meta) {
    final t = themes[appState.themeIndex];
    final selected = appState.iconSkin == meta.key;
    return GestureDetector(
      onTap: () => appState.setIconSkin(meta.key),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: selected ? t.primary.withOpacity(0.10) : Colors.white.withOpacity(0.94),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? t.primary : t.primary.withOpacity(0.20),
            width: selected ? 2.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: t.primary.withOpacity(selected ? 0.26 : 0.13),
              blurRadius: selected ? 12 : 8,
              offset: Offset(0, selected ? 5 : 3),
            ),
          ],
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 一套皮肤的全部 8 种天气图标铺满一行（老板定的「所有图标列出来」）。
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final k in WKind.values) _iconTile(meta.key, k),
                  ],
                ),
                const SizedBox(height: 9),
                Row(
                  children: [
                    Text(meta.name,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: selected ? t.primary : t.text)),
                    if (selected) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: t.primary,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text('使用中',
                            style: TextStyle(
                                fontSize: 10,
                                color: Colors.white,
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(meta.desc,
                    style: TextStyle(fontSize: 11, color: t.sub)),
              ],
            ),
            // 右上实心勾选角标，选中一眼可辨。
            if (selected)
              Positioned(
                right: 0,
                top: 0,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: t.primary,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: t.primary.withOpacity(0.45),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.check,
                      color: Colors.white, size: 15),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 二级页共用的外壳（2026-11-21：底色跟随当前所选主题）。
/// 暴露在背景上的文字会自动切色：浅色主题用深色字，深色主题用亮字，
/// 里面的卡片保持深色玻璃质感，保证任何主题下都读得清、风格统一。
Widget aScaffold(
        BuildContext context, String title, String sub, Widget body) =>
    ListenableBuilder(
      listenable: appState,
      builder: (_, __) {
        final t = themes[appState.themeIndex];
        final onBg = aOnBg(t);
        final onBgSub = aOnBgSub(t);
        return Scaffold(
          backgroundColor: t.bgTop,
          appBar: AppBar(
            backgroundColor: t.bgTop,
            foregroundColor: onBg,
            elevation: 0,
            title: Text(title,
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w600, color: onBg)),
          ),
          body: Container(
            decoration: BoxDecoration(gradient: t.gradient),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
              children: [
                Text(sub, style: TextStyle(fontSize: 12, color: onBgSub)),
                const SizedBox(height: 18),
                body,
              ],
            ),
          ),
        );
      },
    );
