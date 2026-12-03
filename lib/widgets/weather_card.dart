import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../models/weather.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/weather_code.dart';
import 'weather_bg.dart';
import 'app_icons.dart';
import 'depth_card.dart';
import 'sticker_view.dart';

/// 首页「今天」的当前天气大卡片（老板 2026-11-07 定稿 + 2026-11-09 重排）。
///
/// 布局铁律：**文字与插图物理隔离、永不重叠**。
/// 左列放温度 / 天气图标 / 信息胶囊；右列（底部对齐）放透明插图，
/// 右下角整块留给插图，文字绝不探进插图占用的区域。
///
/// 做成独立 Widget，首页和「插图预览」复用同一份，保证预览和主页面长得一模一样。
class WeatherCard extends StatelessWidget {
  final WeatherBundle w;
  final AppTheme theme;
  const WeatherCard({super.key, required this.w, required this.theme});

  @override
  Widget build(BuildContext context) {
    final c = w.current;
    final today = w.daily.isNotEmpty ? w.daily.first : null;
    final sticker = appState.currentSticker;

    // 2026-11-21 老板要求：卡片底色要比「选中的主题底色」接近，只稍重一点、
    // 有一点点色差即可，不能再像以前那样用 deep primary 把卡片压得很深。
    // 做法：从主题背景色往 primary 方向只 mix 一点点；文字按卡片明暗自动切
    // 深/浅，保证浅金卡上的字也看得清（白字在亮金底上会糊成一片）。
    final cardTop = Color.lerp(theme.bgTop, theme.primary, 0.38)!;
    final cardMid = Color.lerp(theme.bgMid ?? theme.bgTop, theme.primary, 0.45)!;
    final cardBottom = Color.lerp(theme.bgBottom, theme.primary, 0.52)!;
    final avgLum = (cardTop.computeLuminance() + cardBottom.computeLuminance()) / 2;
    final onLight = avgLum > 0.46;
    final onCard = onLight ? theme.text : Colors.white;

    return Container(
      decoration: BoxDecoration(
        // 上亮下暗的微渐变 + 亮色厚边 + 顶部反光 + 底部投影 = 立体 3D 体感
        gradient: LinearGradient(
          colors: [cardTop, cardMid, cardBottom],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.45, 1.0],
        ),
        borderRadius: BorderRadius.circular(28),
        // 统一色细边，圆角处不斜切、不留白色尖角
        border: Border.all(color: Colors.white.withOpacity(0.34), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: theme.primary.withOpacity(0.40),
            blurRadius: 28,
            offset: const Offset(0, 15),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.26),
            blurRadius: 10,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.white.withOpacity(0.96),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      // 2026-11-11 修版：整卡统一裁圆角，插图收回卡片内部右下角。
      // 卡片尺寸只由文字层决定（宽扁比例恢复原样），插图再放大也不会撑大卡片。
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            // 卡内背景：右上角光晕 + 动态天气背景 + 圆角渐变描边
            Positioned.fill(
              child: Stack(
                children: [
                  Positioned(top: -40, right: -30, child: _circleGlow),
                  Positioned.fill(
                    child: WeatherBackground(
                      code: c.code,
                      isDay: c.isDay,
                      opacity: 0.45,
                    ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter:
                            const DepthStrokePainter(radius: 28, width: 2.4),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // 插图：放在文字层下面，永远不压字。
            // 用 Positioned.fill 拿「卡片真实尺寸」——之前用 Positioned(right/bottom)
            // 在可滚动列表里会拿到无限高度，0.0 * infinity 算出 NaN 偏移，
            // Transform 矩阵失效，整张插图就凭空消失了（本轮最主要的 bug）。
            if (sticker.hasImage)
              Positioned.fill(
                child: IgnorePointer(
                  child: LayoutBuilder(
                    builder: (c2, b2) {
                      final cw = b2.maxWidth;
                      final ch = b2.maxHeight;
                      // 1.0 倍 ≈ 原来的观感；倍率线性生效，超出的部分被圆角裁掉，
                      // 卡片本身不会被撑大。上限 1.8 倍，不做夸张的满屏放大。
                      final base = math.min(cw * 0.40, ch * 0.72);
                      final sz = (base * appState.stickerScale)
                          .clamp(24.0, ch * 1.05);
                      final dx = appState.stickerDx.isFinite
                          ? appState.stickerDx
                          : 0.0;
                      final dy = appState.stickerDy.isFinite
                          ? appState.stickerDy
                          : 0.0;
                      // 默认贴右下角，往内留一点余量。2026-11-13：上下左右跨度拉大
                      // （范围 -1.5~1.5，系数同步放大），跟桌面卡片原生绘制保持一致。
                      final right = 6 + cw * 0.05 - dx * cw * 0.18;
                      final bottom = 4 + ch * 0.06 + dy * ch * 0.24;
                      // 左右反转：水平镜像整张插图（含投影），跟桌面卡片一致。
                      return Stack(
                        children: [
                          Positioned(
                            right: right,
                            bottom: bottom,
                            child: Transform.scale(
                              scaleX: appState.stickerFlip ? -1.0 : 1.0,
                              child: SizedBox(
                                width: sz,
                                height: sz,
                                child: StickerView(item: sticker, size: sz),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            // 文字层：非定位，撑出卡片高度。右侧固定让出 40%，
            // 胶囊恢复横排、卡片恢复原来的宽扁比例（不再被挤成竖排）。
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
              child: LayoutBuilder(
                builder: (ctx, box) {
                  // 文字区给插图让位：用带 clamp 的绝对值（不是纯百分比），
                  // 保证宽屏上文字区足够宽、4 个胶囊能横排不挤成竖排。
                  final zoneW = sticker.hasImage
                      ? math.min(
                          (212 * appState.stickerScale).clamp(110.0, 160.0),
                          box.maxWidth * 0.40)
                      : 0.0;
                  return Container(
                    padding: EdgeInsets.only(
                        right: sticker.hasImage ? zoneW + 8 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(degree(c.temp),
                                style: TextStyle(
                                    fontSize: 74,
                                    fontWeight: FontWeight.w500,
                                    color: onCard,
                                    height: 1,
                                    shadows: [
                                      Shadow(
                                          color: onLight
                                              ? Colors.white.withOpacity(0.55)
                                              : Colors.black26,
                                          blurRadius: 8,
                                          offset: const Offset(0, 3))
                                    ])),
                            const SizedBox(width: 12),
                            WeatherIcon(kindOf(c.code),
                                size: 56, isDay: c.isDay, bg: true,
                                skin: appState.iconSkin),
                          ],
                        ),
                        const SizedBox(height: 20),
                        // 2026-11-23 老板反馈：胶囊别再竖向参差堆叠，改成整齐的
                        // 2×2 横排两列（每行两个、等宽、文字居中），一眼看过去是横向。
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                    child:
                                        _weatherChip(c.code, onCard)),
                                const SizedBox(width: 18),
                                Expanded(
                                    child: _chip(
                                        '体感 ${degree(c.feelsLike)}', onCard)),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Expanded(
                                  child: today != null
                                      ? _chip(
                                          '${degree(today.tMin)} ~ '
                                          '${degree(today.tMax)}',
                                          onCard)
                                      : const SizedBox.shrink(),
                                ),
                                const SizedBox(width: 18),
                                Expanded(
                                    child:
                                        _chip('湿度 ${c.humidity}%', onCard)),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 天气说明胶囊：2026-11-27 老板反馈，删掉小天气图标只留文字——
  /// 图标＋四字文案会把字挤出胶囊；去掉图标后最长的四字文案也能舒服居中。
  Widget _weatherChip(int code, Color onCard) => CustomPaint(
        foregroundPainter: const DepthStrokePainter(radius: 14, width: 2.2),
        child: Container(
          // 固定高度 34，和旁边 DepthChip 完全一致（老板 2026-11-23 反馈）
          height: 34,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              // 比信息胶囊更亮一档，但仍是同色系磨砂玻璃
              colors: [
                Colors.white.withOpacity(0.38),
                Colors.white.withOpacity(0.20),
                Colors.white.withOpacity(0.06),
              ],
              stops: const [0.0, 0.55, 1.0],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: Colors.white.withOpacity(0.62), width: 1.2),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x4D000000),
                  blurRadius: 9,
                  offset: Offset(0, 4)),
              BoxShadow(
                  color: Color(0x3DFFFFFF),
                  blurRadius: 5,
                  offset: Offset(0, -2)),
            ],
          ),
          child: Text(weatherText(code),
              style: TextStyle(
                fontSize: 13,
                color: onCard,
                fontWeight: FontWeight.w600,
                shadows: [
                  Shadow(
                      color: onCard == Colors.white
                          ? Colors.black38
                          : Colors.white54,
                      blurRadius: 3,
                      offset: const Offset(0, 1))
                ],
              )),
        ),
      );

  /// 信息胶囊：明亮磨砂玻璃（见 depth_card 的 DepthChip，去掉了发灰的黑色档）。
  Widget _chip(String s, Color onCard) =>
      DepthChip(s, textColor: onCard, textAlign: TextAlign.center);

  /// 大卡右上角的高光球（单独拆出来，方便整卡不裁剪时复用）。
  Widget get _circleGlow => Container(
        width: 160,
        height: 160,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              Colors.white.withOpacity(0.35),
              Colors.white.withOpacity(0),
            ],
          ),
        ),
      );
}
