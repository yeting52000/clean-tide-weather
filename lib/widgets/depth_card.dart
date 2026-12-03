import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 2026-11-06 老板反馈修正：
/// 之前用「四条边各一种颜色」的 Border 做上亮下暗，Flutter 在圆角处会把四边
/// 按 45° 斜切拼接 —— 看上去就是直角框 + 四个白色小尖角，很难看。
/// 现在统一改为：细边用同色 Border.all（圆角干净），立体厚度用一条完整的
/// 「圆角渐变描边」(DepthStrokePainter)：同一个 RRect + 同一支渐变画笔，
/// 四角颜色连续过渡，圆角还是圆角，也不会拼出白色尖痕。

/// 统一色细边：圆角处不会斜切，绝不留白色尖角。
Border depthBorder({bool filled = false, double w = 2.0}) => Border.all(
      color: Colors.white.withOpacity(filled ? 0.50 : 0.72),
      width: w,
    );

/// 下陷凹槽细边：统一色、偏暗（槽内壁不该有亮白边），下陷感交给渐变 + 内壁阴影。
Border insetBorder({double w = 2.0}) => Border.all(
      color: const Color(0x2EFFFFFF),
      width: w,
    );

/// 凹槽内壁渐变：上深（被外沿挡光）→ 中平 → 下亮（反光），模拟 inset 内阴影。
LinearGradient insetGradient() => const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0x80000000),
        Color(0x47000000),
        Color(0x1A000000),
        Color(0x3DFFFFFF),
      ],
      stops: [0.0, 0.30, 0.70, 1.0],
    );

/// 一条完整的圆角渐变描边。
///
/// 上/左偏亮、下/右偏暗的体积感由渐变本身给出，四角是同一条路径上的连续
/// 颜色，不会出现四边异色 Border 那种斜切白色尖角。
class DepthStrokePainter extends CustomPainter {
  final double radius;
  final double width;
  final bool inset;

  const DepthStrokePainter({
    this.radius = 18,
    this.width = 2.2,
    this.inset = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(width / 2),
      Radius.circular(math.max(1.0, radius - width / 2)),
    );
    final grad = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: inset
          ? const [
              Color(0x8C000000),
              Color(0x33000000),
              Color(0x59FFFFFF),
              Color(0xC2FFFFFF),
            ]
          : const [
              Color(0xF2FFFFFF),
              Color(0x9CFFFFFF),
              Color(0x33000000),
              Color(0x6B000000),
            ],
      stops: const [0.0, 0.34, 0.68, 1.0],
    );
    final paint = Paint()
      ..shader = grad.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = true
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant DepthStrokePainter old) =>
      old.radius != radius || old.width != width || old.inset != inset;
}

/// 便捷构造器：给任意圆角卡片叠一层立体渐变描边。
CustomPainter depthStroke(
        {double radius = 18, double width = 2.2, bool inset = false}) =>
    DepthStrokePainter(radius: radius, width: width, inset: inset);

/// 立体 3D 厚边卡片（圆角版）。
///
/// 立体来源：外框渐变厚边 + 圆角渐变描边 + 三层投影（下方主色/深色、
/// 上方白色反光）；内层卡片再叠一层微渐变和统一色细边，形成鼓起的体积。
/// 全程圆角，不使用四边异色 Border。
class DepthCard extends StatelessWidget {
  final Widget child;
  final Color fill;
  final Color accent;
  final double radius;
  final double border;
  final EdgeInsetsGeometry padding;
  final bool filled;
  final Gradient? fillGradient;
  final bool clipChild;

  const DepthCard({
    super.key,
    required this.child,
    required this.fill,
    required this.accent,
    this.radius = 18,
    this.border = 3.6,
    this.padding = const EdgeInsets.all(16),
    this.filled = false,
    this.fillGradient,
    this.clipChild = false,
  });

  @override
  Widget build(BuildContext context) {
    final innerR = math.max(0.0, radius - border);
    Widget inner = Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(innerR),
        gradient: fillGradient ??
            LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(fill, Colors.white, filled ? 0.16 : 0.22)!,
                fill,
                Color.lerp(fill, Colors.black, filled ? 0.14 : 0.06)!,
              ],
              stops: const [0.0, 0.46, 1.0],
            ),
        border: depthBorder(filled: filled, w: 1.3),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(filled ? 0.22 : 0.10),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.white.withOpacity(filled ? 0.28 : 0.90),
            blurRadius: 5,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: child,
    );
    if (clipChild) {
      inner = ClipRRect(
        borderRadius: BorderRadius.circular(innerR),
        child: inner,
      );
    }

    // CustomPaint 只画描边、不裁剪 child，所以外层的 boxShadow 能正常投出来。
    return CustomPaint(
      foregroundPainter: DepthStrokePainter(radius: radius, width: 1.8),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: filled
                ? [
                    Colors.white.withOpacity(0.90),
                    Color.lerp(fill, Colors.white, 0.34)!,
                    Color.lerp(fill, Colors.black, 0.32)!,
                    Colors.black.withOpacity(0.55),
                  ]
                : [
                    Colors.white,
                    Color.lerp(fill, Colors.white, 0.72)!,
                    accent.withOpacity(0.38),
                    Colors.black.withOpacity(0.30),
                  ],
            stops: const [0.0, 0.28, 0.68, 1.0],
          ),
          boxShadow: [
            BoxShadow(
              color: accent.withOpacity(filled ? 0.38 : 0.26),
              blurRadius: 24,
              offset: const Offset(0, 13),
            ),
            BoxShadow(
              color: Colors.black.withOpacity(0.22),
              blurRadius: 9,
              offset: const Offset(0, 5),
            ),
            BoxShadow(
              color: Colors.white.withOpacity(0.96),
              blurRadius: 9,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        padding: EdgeInsets.all(border),
        child: inner,
      ),
    );
  }
}

/// 立体玻璃胶囊（首页信息标签 / 潮型标签）—— 还原老板喜欢的「原来版本」效果：
/// 半透明同色系（不是发白的浅灰）、上/左亮白边 + 下/右暗边、下方投影，
/// 圆角连续不斜切。2026-11-07 按截图把上一版发白扁平的胶囊改回这一版。
class DepthChip extends StatelessWidget {
  final String text;
  /// 胶囊上的文字色。默认白字（深底卡）；浅色卡可传入深色文字。
  final Color? textColor;
  /// 等宽胶囊（2×2 网格）里文字居中；默认左对齐保持其它调用不变。
  final TextAlign textAlign;
  const DepthChip(this.text,
      {super.key, this.textColor, this.textAlign = TextAlign.start});

  @override
  Widget build(BuildContext context) => CustomPaint(
        foregroundPainter: const DepthStrokePainter(radius: 14, width: 2.2),
        child: Container(
          // 2026-11-23 老板反馈：固定统一高度 + 文字单行，避免「湿度 54%」
          // 在等宽格子里被挤成两行、胶囊被撑高变形。
          height: 34,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 9),
          decoration: BoxDecoration(
            // 明亮磨砂玻璃：同色系、上亮下透，不再压一层发灰的黑，整体更搭调
            gradient: LinearGradient(
              colors: [
                Colors.white.withOpacity(0.34),
                Colors.white.withOpacity(0.20),
                Colors.white.withOpacity(0.07),
              ],
              stops: const [0.0, 0.55, 1.0],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: Colors.white.withOpacity(0.30), width: 1.0),
            boxShadow: const [
              BoxShadow(
                color: Color(0x4D000000),
                blurRadius: 8,
                offset: Offset(0, 4),
              ),
              BoxShadow(
                color: Color(0x2EFFFFFF),
                blurRadius: 5,
                offset: Offset(0, -2),
              ),
            ],
          ),
          child: Text(
            text,
            textAlign: textAlign,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.fade,
            style: TextStyle(
              fontSize: 12.5,
              color: textColor ?? Colors.white,
              fontWeight: FontWeight.w600,
              shadows: [
                Shadow(
                    color: (textColor ?? Colors.white) == Colors.white
                        ? Colors.black38
                        : Colors.white54,
                    blurRadius: 3,
                    offset: const Offset(0, 1))
              ],
            ),
          ),
        ),
      );
}
