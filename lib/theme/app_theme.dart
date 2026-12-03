import 'package:flutter/material.dart';

/// 一套配色预设：背景渐变 + 强调色 + 卡片色。
/// 老板 2026-11-06：底色从 5 套扩到 15 套，新增明显的多色渐变款。
class AppTheme {
  final String name;
  final Color bgTop; // 背景渐变顶部
  final Color bgBottom; // 背景渐变底部
  final Color? bgMid; // 渐变中间色（有值＝明显的三色渐变款）
  final Color primary; // 主强调色（图标/按钮/高亮）
  final Color card; // 卡片底色
  final Color text; // 主文字
  final Color sub; // 次要文字/说明
  final Color chipBg; // 小标签底色

  const AppTheme({
    required this.name,
    required this.bgTop,
    required this.bgBottom,
    this.bgMid,
    required this.primary,
    required this.card,
    required this.text,
    required this.sub,
    required this.chipBg,
  });

  /// 是不是「明显渐变」款（弹窗里会打个渐变小标记）。
  bool get isGradient => bgMid != null;

  LinearGradient get gradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          bgTop,
          if (bgMid != null) bgMid!,
          bgBottom,
        ],
        stops: bgMid == null
            ? const [0.0, 1.0]
            : const [0.0, 0.52, 1.0],
      );

  ThemeData toTheme() => ThemeData(
        useMaterial3: true,
        // 全局默认用微软雅黑（已打包进 App），并留系统字体兜底。
        fontFamily: 'MicrosoftYaHei',
        fontFamilyFallback: const ['PingFang SC', 'Noto Sans CJK SC', 'sans-serif'],
        colorScheme: ColorScheme.fromSeed(seedColor: primary).copyWith(
          surface: card,
        ),
        scaffoldBackgroundColor: bgTop,
        appBarTheme: AppBarTheme(
          centerTitle: false,
          elevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: text,
        ),
        cardColor: card,
        textTheme: TextTheme(
          bodyMedium: TextStyle(color: text),
          titleLarge: TextStyle(color: text, fontWeight: FontWeight.w600),
        ),
      );
}

/// 15 套底色：前 5 套是原来的柔和浅色，第 6~15 套为新增（其中多数是三色明显渐变）。
/// 卡片统一白底、文字深色，保证顶栏和列表在任何底色上都读得清。
const List<AppTheme> themes = [
  // ── 原 5 套 ──
  AppTheme(
    name: '海洋蓝',
    bgTop: Color(0xFFEAF4F8),
    bgBottom: Color(0xFFD6EBF2),
    primary: Color(0xFF2F6F8F),
    card: Colors.white,
    text: Color(0xFF1A2730),
    sub: Color(0xFF6B7B85),
    chipBg: Color(0xFFEEF3F6),
  ),
  AppTheme(
    name: '日落橙',
    bgTop: Color(0xFFFFF3EC),
    bgBottom: Color(0xFFFFE0CE),
    primary: Color(0xFFE8743B),
    card: Colors.white,
    text: Color(0xFF33231B),
    sub: Color(0xFF8A6A57),
    chipBg: Color(0xFFFDEBE2),
  ),
  AppTheme(
    name: '薄荷绿',
    bgTop: Color(0xFFECF8F1),
    bgBottom: Color(0xFFD7F0E2),
    primary: Color(0xFF2E9E6B),
    card: Colors.white,
    text: Color(0xFF1B2E25),
    sub: Color(0xFF5F7E6C),
    chipBg: Color(0xFFE6F5EC),
  ),
  AppTheme(
    name: '薰衣草',
    bgTop: Color(0xFFF1EEFB),
    bgBottom: Color(0xFFE2D9F7),
    primary: Color(0xFF7B5CD6),
    card: Colors.white,
    text: Color(0xFF241C33),
    sub: Color(0xFF6E5F86),
    chipBg: Color(0xFFECE6FA),
  ),
  AppTheme(
    name: '晴空粉',
    bgTop: Color(0xFFFDEEF3),
    bgBottom: Color(0xFFFBD7E4),
    primary: Color(0xFFD6579B),
    card: Colors.white,
    text: Color(0xFF331F2A),
    sub: Color(0xFF8A6473),
    chipBg: Color(0xFFFBE6EF),
  ),

  // ── 新增 10 套（6 套三色明显渐变 + 4 套柔和双色）──
  AppTheme(
    name: '极光青绿',
    bgTop: Color(0xFF7EE8FA),
    bgMid: Color(0xFF9BF3B4),
    bgBottom: Color(0xFFEAFBCB),
    primary: Color(0xFF1F7F76),
    card: Colors.white,
    text: Color(0xFF123A38),
    sub: Color(0xFF4C7A76),
    chipBg: Color(0xFFE4F7F2),
  ),
  AppTheme(
    name: '蜜桃晚霞',
    bgTop: Color(0xFFFFD3A5),
    bgMid: Color(0xFFFDA5A5),
    bgBottom: Color(0xFFFD85B0),
    primary: Color(0xFFB8466B),
    card: Colors.white,
    text: Color(0xFF3A1E28),
    sub: Color(0xFF8A5B6B),
    chipBg: Color(0xFFFDEBEF),
  ),
  AppTheme(
    name: '深海蓝',
    bgTop: Color(0xFFA8D8F0),
    bgMid: Color(0xFF71A9DC),
    bgBottom: Color(0xFF4A7FBE),
    primary: Color(0xFF22568F),
    card: Colors.white,
    text: Color(0xFF152A3E),
    sub: Color(0xFF5B7791),
    chipBg: Color(0xFFE7F1F9),
  ),
  AppTheme(
    name: '星云紫',
    bgTop: Color(0xFFBFB0F2),
    bgMid: Color(0xFFE3B6E9),
    bgBottom: Color(0xFFFBC9E5),
    primary: Color(0xFF6E4CA6),
    card: Colors.white,
    text: Color(0xFF291C3A),
    sub: Color(0xFF71608A),
    chipBg: Color(0xFFF0EAFA),
  ),
  AppTheme(
    name: '青柠苏打',
    bgTop: Color(0xFFD4FC79),
    bgMid: Color(0xFF96E6A1),
    bgBottom: Color(0xFF8AD9CF),
    primary: Color(0xFF27795F),
    card: Colors.white,
    text: Color(0xFF183A2E),
    sub: Color(0xFF577E6E),
    chipBg: Color(0xFFE7F7E8),
  ),
  AppTheme(
    name: '樱花汽水',
    bgTop: Color(0xFFFFDEE9),
    bgMid: Color(0xFFFFC2DC),
    bgBottom: Color(0xFFB5FFFC),
    primary: Color(0xFFB84C84),
    card: Colors.white,
    text: Color(0xFF36202E),
    sub: Color(0xFF84677A),
    chipBg: Color(0xFFFCEAF2),
  ),
  AppTheme(
    name: '焦糖拿铁',
    bgTop: Color(0xFFF6D365),
    bgMid: Color(0xFFFDA085),
    bgBottom: Color(0xFFFFCBB0),
    primary: Color(0xFF9C5730),
    card: Colors.white,
    text: Color(0xFF38251A),
    sub: Color(0xFF8A6A55),
    chipBg: Color(0xFFFCEEE3),
  ),
  AppTheme(
    name: '雾霾蓝',
    bgTop: Color(0xFFE3ECF4),
    bgBottom: Color(0xFFBFD2E2),
    primary: Color(0xFF456A8B),
    card: Colors.white,
    text: Color(0xFF1C2C3A),
    sub: Color(0xFF627C91),
    chipBg: Color(0xFFEDF3F8),
  ),
  AppTheme(
    name: '奶油白',
    bgTop: Color(0xFFFFFDF7),
    bgBottom: Color(0xFFF0E4D0),
    primary: Color(0xFF876C48),
    card: Colors.white,
    text: Color(0xFF30281C),
    sub: Color(0xFF857762),
    chipBg: Color(0xFFF7F1E6),
  ),
  AppTheme(
    name: '抹茶奶绿',
    bgTop: Color(0xFFE4F1D6),
    bgMid: Color(0xFFC9E7AE),
    bgBottom: Color(0xFFA9D18E),
    primary: Color(0xFF47763F),
    card: Colors.white,
    text: Color(0xFF22351E),
    sub: Color(0xFF617A58),
    chipBg: Color(0xFFEDF6E5),
  ),

  // ── 土豪金两款（老板 2026-11-21 要「一个土豪金 + 一个土豪金渐变」）──
  // v1.1.56 再改：老板嫌原来的香槟金太淡"不够土豪"，改成正金/亮金，
  // 一眼就是金子色。白卡深字规范不变。
  // 土豪金（纯色金）：明亮的正金色铺底，饱和够高。
  AppTheme(
    name: '土豪金',
    bgTop: Color(0xFFFFF0A8),
    bgBottom: Color(0xFFF5C518),
    primary: Color(0xFFB8860B),
    card: Colors.white,
    text: Color(0xFF3A2C05),
    sub: Color(0xFF8A6A10),
    chipBg: Color(0xFFFFF3C4),
  ),
  // 土豪金渐变：亮金→纯金→深金 的三色明显渐变，全套里最"富贵"的一款。
  AppTheme(
    name: '土豪金渐变',
    bgTop: Color(0xFFFFE873),
    bgMid: Color(0xFFF5C400),
    bgBottom: Color(0xFFC8900A),
    primary: Color(0xFF9A7008),
    card: Colors.white,
    text: Color(0xFF3A2A04),
    sub: Color(0xFF846610),
    chipBg: Color(0xFFFFF0B0),
  ),
];
