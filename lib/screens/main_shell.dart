import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../app_version.dart';
import '../theme/app_theme.dart';
import 'appearance_screen.dart';
import 'home_screen.dart';
import 'tide_screen.dart';
import 'place_screen.dart';

/// 外壳：顶部地点名 + 切换/刷新，底部「天气 / 潮汐」两个标签。
/// 用 IndexedStack 保住两个页面的滚动位置和展开状态。
/// 右上角「皮肤」现在进「外观中心」：底色 / 天气图标 / 插图 三类分开的二级页。
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    appState.init(); // 启动：先读缓存，再联网刷新
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final theme = themes[appState.themeIndex];
        // 整页只铺一条主题渐变：连底部导航栏那块也吃到同一条渐变的末段。
        // 这样底栏底色天然跟着所选的「整体底色」走，不会再浮一层发白的白玻璃底。
        return Container(
          decoration: BoxDecoration(gradient: theme.gradient),
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              title: Text(
                appState.place.name,
                style: const TextStyle(
                    fontSize: 20, fontWeight: FontWeight.w600),
              ),
              actions: [
                // 版本信息：点一下看当前装的是哪一版，避免装多了记不住。
                IconButton(
                  tooltip: '版本信息',
                  icon: const Icon(Icons.info_outline),
                  onPressed: () => showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('版本信息'),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('CleanTide 天气潮汐',
                              style: Theme.of(ctx).textTheme.titleMedium),
                          const SizedBox(height: 8),
                          Text('版本号：$appVersion'),
                          Text('内部版本：$appBuild'),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('知道了'),
                        ),
                      ],
                    ),
                  ),
                ),
                if (appState.loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Center(
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: '外观中心',
                  icon: const Icon(Icons.palette_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const AppearanceScreen()),
                  ),
                ),
                IconButton(
                  tooltip: '切换地点',
                  icon: const Icon(Icons.place_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PlaceScreen()),
                  ),
                ),
                IconButton(
                  tooltip: '刷新',
                  icon: const Icon(Icons.refresh),
                  onPressed: () => appState.refresh(force: true),
                ),
              ],
            ),
            body: SafeArea(
              child: IndexedStack(
                index: _index,
                children: const [HomeScreen(), TideScreen()],
              ),
            ),
            bottomNavigationBar:
                _buildBottomBar(theme, _index, (i) => setState(() => _index = i)),
          ),
        );
      },
    );
  }

  /// 底栏（2026-11-11 三次定稿）：外层大框整个删掉，两个 tab 彻底透明。
  /// 未选 = 白色月亮 / 低潮；选中 = **多色**太阳 / 巨浪（每个部位不同颜色），
  /// 不再用一条渐变把整块图标刷成单一颜色。仍不加框 / 线 / 胶囊底 / 阴影。
  Widget _buildBottomBar(
      AppTheme theme, int index, ValueChanged<int> onTap) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
      child: Row(
        children: [
          Expanded(
            child: _navTile('天气', _NavGlyph.moon, _NavGlyph.sun,
                index == 0, theme, () => onTap(0)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _navTile('潮汐', _NavGlyph.lowTide, _NavGlyph.wave,
                index == 1, theme, () => onTap(1)),
          ),
        ],
      ),
    );
  }

  Widget _navTile(String label, _NavGlyph idleGlyph, _NavGlyph activeGlyph,
      bool active, AppTheme theme, VoidCallback onTap) {
    final lightBg = theme.bgBottom.computeLuminance() > 0.5;
    final idleFg = lightBg ? theme.sub : Colors.white.withOpacity(0.82);
    final size = active ? 31.0 : 23.0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: AnimatedScale(
          scale: active ? 1.06 : 1.0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: Size(size, size),
                painter: _NavGlyphPainter(
                    active ? activeGlyph : idleGlyph, active, idleFg),
              ),
              const SizedBox(height: 5),
              // 文字：选中多色渐变，未选白色（浅底自动翻深色）
              active
                  ? ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (rect) => const LinearGradient(
                        colors: [
                          Color(0xFFFFC93C),
                          Color(0xFFFF6B8A),
                          Color(0xFF4FC3F7),
                        ],
                      ).createShader(rect),
                      child: Text(label,
                          style: const TextStyle(
                              fontSize: 14,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.8)),
                    )
                  : Text(label,
                      style: TextStyle(
                          fontSize: 12,
                          height: 1.15,
                          fontWeight: FontWeight.w500,
                          color: idleFg,
                          letterSpacing: 0.2)),
            ],
          ),
        ),
      ),
    );
  }
}

enum _NavGlyph { sun, moon, wave, lowTide }

/// 多色自绘图标：选中态每个部位用独立颜色（金黄 / 橙红 / 粉 / 青 / 白高光），
/// 是「彩色图标」而不是「单色图标刷一层渐变」。未选态保持纯白造型。
class _NavGlyphPainter extends CustomPainter {
  final _NavGlyph glyph;
  final bool active;
  final Color idle;
  const _NavGlyphPainter(this.glyph, this.active, this.idle);

  @override
  void paint(Canvas c, Size s) {
    final cx = s.width / 2;
    final cy = s.height / 2;
    final r = math.min(s.width, s.height) / 2;
    switch (glyph) {
      case _NavGlyph.sun:
        _sun(c, cx, cy, r);
        break;
      case _NavGlyph.wave:
        _wave(c, cx, cy, r);
        break;
      case _NavGlyph.moon:
        _moon(c, cx, cy, r);
        break;
      case _NavGlyph.lowTide:
        _lowTide(c, cx, cy, r);
        break;
    }
  }

  void _sun(Canvas c, double cx, double cy, double r) {
    // 短线条光芒版（老板 2026-11-21 定稿：回到原来那样，不加光晕、不加青色小点）。
    // 8 道彩色短光芒 + 金色渐变圆盘 + 深橙描边 + 左上高光。
    const rays = [
      Color(0xFFFFB13C),
      Color(0xFFFF6B5E),
      Color(0xFFFFD84D),
      Color(0xFFFF8FB1),
    ];
    for (int i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      c.drawLine(
        Offset(cx + math.cos(a) * r * 0.66, cy + math.sin(a) * r * 0.66),
        Offset(cx + math.cos(a) * r * 0.94, cy + math.sin(a) * r * 0.94),
        Paint()
          ..color = rays[i % rays.length]
          ..strokeWidth = r * 0.17
          ..strokeCap = StrokeCap.round,
      );
    }
    final disc = Paint()
      ..shader = const RadialGradient(
        center: Alignment(-0.32, -0.36),
        radius: 0.92,
        colors: [
          Color(0xFFFFF6C4),
          Color(0xFFFFD23F),
          Color(0xFFFF9A2E),
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.52));
    c.drawCircle(Offset(cx, cy), r * 0.52, disc);
    c.drawCircle(
        Offset(cx, cy),
        r * 0.52,
        Paint()
          ..color = const Color(0xFFFF7043)
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.08);
    c.drawOval(
        Rect.fromCenter(
            center: Offset(cx - r * 0.16, cy - r * 0.19),
            width: r * 0.22,
            height: r * 0.13),
        Paint()..color = Colors.white.withOpacity(0.88));
  }

  void _wave(Canvas c, double cx, double cy, double r) {
    const colors = [
      Color(0xFF2B5BFF),
      Color(0xFF17A9F0),
      Color(0xFF6FE7D2),
    ];
    for (int k = 0; k < 3; k++) {
      final baseY = cy + r * (0.06 + k * 0.25);
      final path = Path()..moveTo(cx - r, baseY);
      for (double x = -r; x <= r; x += r / 12) {
        final y = baseY +
            math.sin((x / r) * math.pi * 1.7 + k * 1.1) * r * 0.13;
        path.lineTo(cx + x, y);
      }
      path
        ..lineTo(cx + r, cy + r)
        ..lineTo(cx - r, cy + r)
        ..close();
      c.drawPath(path, Paint()..color = colors[k]);
    }
    final foam = Paint()..color = Colors.white.withOpacity(0.95);
    for (int i = 0; i < 5; i++) {
      final x = cx - r * 0.72 + i * r * 0.36;
      final y = cy - r * 0.16 + math.sin(i * 1.3) * r * 0.12;
      c.drawCircle(Offset(x, y), r * (i % 2 == 0 ? 0.085 : 0.055), foam);
    }
    c.drawLine(
        Offset(cx - r * 0.70, cy - r * 0.46),
        Offset(cx + r * 0.18, cy - r * 0.46),
        Paint()
          ..color = const Color(0xFFB8F5FF)
          ..strokeWidth = r * 0.09
          ..strokeCap = StrokeCap.round);
  }

  void _moon(Canvas c, double cx, double cy, double r) {
    final full = Path()
      ..addOval(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.74));
    final cut = Path()
      ..addOval(Rect.fromCircle(
          center: Offset(cx + r * 0.40, cy - r * 0.30), radius: r * 0.68));
    c.drawPath(Path.combine(PathOperation.difference, full, cut),
        Paint()..color = idle);
    final star = Paint()..color = idle.withOpacity(0.9);
    c.drawCircle(Offset(cx + r * 0.64, cy + r * 0.44), r * 0.07, star);
    c.drawCircle(Offset(cx + r * 0.32, cy - r * 0.68), r * 0.05, star);
  }

  void _lowTide(Canvas c, double cx, double cy, double r) {
    final drop = Path()
      ..moveTo(cx, cy - r * 0.72)
      ..quadraticBezierTo(
          cx + r * 0.54, cy + r * 0.02, cx + r * 0.34, cy + r * 0.30)
      ..quadraticBezierTo(
          cx + r * 0.20, cy + r * 0.50, cx, cy + r * 0.50)
      ..quadraticBezierTo(
          cx - r * 0.20, cy + r * 0.50, cx - r * 0.34, cy + r * 0.30)
      ..quadraticBezierTo(cx - r * 0.54, cy + r * 0.02, cx, cy - r * 0.72)
      ..close();
    c.drawPath(drop, Paint()..color = idle);
    c.drawLine(
        Offset(cx - r * 0.78, cy + r * 0.70),
        Offset(cx + r * 0.78, cy + r * 0.70),
        Paint()
          ..color = const Color(0xFFB9DCF5)
          ..strokeWidth = r * 0.10
          ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(covariant _NavGlyphPainter old) =>
      old.glyph != glyph || old.active != active || old.idle != idle;
}
