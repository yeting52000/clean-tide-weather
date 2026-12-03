import 'dart:math';
import 'package:flutter/material.dart';

/// 把 WMO 天气代码归类成几种「动画场景」。
enum WxScene { sun, cloud, fog, rain, snow, storm }

WxScene sceneOf(int code) {
  if (code == 0 || code == 1) return WxScene.sun; // 晴 / 大部晴朗
  if (code == 45 || code == 48) return WxScene.fog; // 雾
  if (code >= 71 && code <= 77) return WxScene.snow; // 雪
  if (code >= 85 && code <= 86) return WxScene.snow; // 阵雪
  if (code >= 95) return WxScene.storm; // 雷雨 / 雷暴
  // 其余：毛毛雨、雨、冻雨、阵雨 → 雨
  if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return WxScene.rain;
  return WxScene.cloud; // 多云 / 阴
}

/// 动态天气背景：根据天气代码播放对应的轻量动画（雨丝 / 雪花 / 光晕 / 云 / 雾 / 闪电）。
/// 放在卡片里或整页背后都行，本身透明，只画粒子，不挡文字。
class WeatherBackground extends StatefulWidget {
  final int code;
  final bool isDay;
  final double opacity; // 整体强度，0~1

  const WeatherBackground({
    super.key,
    required this.code,
    this.isDay = true,
    this.opacity = 1,
  });

  @override
  State<WeatherBackground> createState() => _WeatherBackgroundState();
}

class _WeatherBackgroundState extends State<WeatherBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  final Random _r = Random(20261105);
  late final WxScene _scene;
  late final List<_Drop> _rain;
  late final List<_Flake> _snow;
  late final List<_Cloud> _clouds;
  late final List<double> _fog;

  @override
  void initState() {
    super.initState();
    _scene = sceneOf(widget.code);
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
    _rain = List.generate(
        70,
        (_) => _Drop(_r.nextDouble(), _r.nextDouble(),
            0.6 + _r.nextDouble() * 0.8, 0.012 + _r.nextDouble() * 0.02));
    _snow = List.generate(
        60,
        (_) => _Flake(_r.nextDouble(), _r.nextDouble(),
            0.5 + _r.nextDouble() * 0.8, 0.004 + _r.nextDouble() * 0.006));
    _clouds = List.generate(
        5,
        (_) => _Cloud(_r.nextDouble(), 0.12 + _r.nextDouble() * 0.55,
            0.5 + _r.nextDouble() * 0.5, 0.002 + _r.nextDouble() * 0.004));
    _fog = List.generate(6, (_) => _r.nextDouble());
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => CustomPaint(
        painter: _WxPainter(
            _scene, _ctrl.value, widget.opacity, _rain, _snow, _clouds, _fog),
        size: Size.infinite,
      ),
    );
  }
}

class _Drop {
  final double x, y, len, spd;
  _Drop(this.x, this.y, this.len, this.spd);
}

class _Flake {
  final double x, y, r, spd;
  _Flake(this.x, this.y, this.r, this.spd);
}

class _Cloud {
  final double x, y, s, spd;
  _Cloud(this.x, this.y, this.s, this.spd);
}

class _WxPainter extends CustomPainter {
  final WxScene scene;
  final double t;
  final double op;
  final List<_Drop> rain;
  final List<_Flake> snow;
  final List<_Cloud> clouds;
  final List<double> fog;

  _WxPainter(this.scene, this.t, this.op, this.rain, this.snow, this.clouds,
      this.fog);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    switch (scene) {
      case WxScene.sun:
        _paintSun(canvas, w, h);
        break;
      case WxScene.cloud:
        _paintClouds(canvas, w, h);
        break;
      case WxScene.fog:
        _paintFog(canvas, w, h);
        break;
      case WxScene.rain:
        _paintRain(canvas, w, h);
        break;
      case WxScene.snow:
        _paintSnow(canvas, w, h);
        break;
      case WxScene.storm:
        _paintRain(canvas, w, h);
        _paintFlash(canvas, w, h);
        break;
    }
  }

  void _paintSun(Canvas c, double w, double h) {
    final cx = w * 0.82, cy = h * 0.16, R = min(w, h) * 0.16;
    // 柔光晕
    final glow = Paint()
      ..shader = RadialGradient(colors: [
        Colors.white.withOpacity(0.45 * op),
        Colors.white.withOpacity(0)
      ]).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: R * 2.4));
    c.drawCircle(Offset(cx, cy), R * 2.4, glow);
    // 缓慢旋转的光芒
    final rays = Paint()
      ..color = Colors.white.withOpacity(0.35 * op)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final ang = t * 2 * pi;
    for (int i = 0; i < 12; i++) {
      final a = ang + i * pi / 6;
      final x1 = cx + cos(a) * R * 1.25, y1 = cy + sin(a) * R * 1.25;
      final x2 = cx + cos(a) * R * 1.75, y2 = cy + sin(a) * R * 1.75;
      c.drawLine(Offset(x1, y1), Offset(x2, y2), rays);
    }
    // 太阳本体
    c.drawCircle(Offset(cx, cy), R * 0.72,
        Paint()..color = Colors.white.withOpacity(0.92 * op));
  }

  void _paintClouds(Canvas c, double w, double h) {
    for (final cl in clouds) {
      final x = ((cl.x + t * cl.spd) % 1.2 - 0.1) * w;
      final y = cl.y * h;
      final s = cl.s * min(w, h);
      final p = Paint()..color = Colors.white.withOpacity(0.16 * op);
      c.drawOval(
          Rect.fromCenter(
              center: Offset(x, y), width: s * 2.4, height: s * 1.1),
          p);
      c.drawOval(
          Rect.fromCenter(
              center: Offset(x + s * 0.6, y + s * 0.12),
              width: s * 1.6,
              height: s * 0.9),
          p);
    }
  }

  void _paintFog(Canvas c, double w, double h) {
    for (int i = 0; i < fog.length; i++) {
      final y = ((fog[i] + t * 0.02) % 1.0) * h;
      final p = Paint()..color = Colors.white.withOpacity(0.10 * op);
      c.drawRect(Rect.fromLTRB(-w * 0.1, y, w * 1.1, y + h * 0.06), p);
    }
  }

  void _paintRain(Canvas c, double w, double h) {
    final p = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withOpacity(0.5 * op);
    for (final d in rain) {
      final y = ((d.y + t * d.spd * 40) % 1.0) * h;
      final x = d.x * w;
      final len = d.len * h * 0.05;
      c.drawLine(Offset(x, y), Offset(x - len * 0.3, y + len), p);
    }
  }

  void _paintSnow(Canvas c, double w, double h) {
    final p = Paint()..color = Colors.white.withOpacity(0.85 * op);
    for (final f in snow) {
      final y = ((f.y + t * f.spd * 40) % 1.0) * h;
      final x = (f.x + sin(y / h * 6.28) * 0.03) * w;
      final r = f.r * min(w, h) * 0.012;
      c.drawCircle(Offset(x, y), r, p);
    }
  }

  void _paintFlash(Canvas c, double w, double h) {
    // 闪电：每半个周期闪一下
    final m = t % 0.5;
    double a = 0;
    if (m < 0.04) {
      a = (0.04 - m) / 0.04;
    } else if (m > 0.46) {
      a = (m - 0.46) / 0.04;
    }
    if (a > 0) {
      c.drawRect(Rect.fromLTWH(0, 0, w, h),
          Paint()..color = Colors.white.withOpacity(0.5 * a * op));
    }
  }

  @override
  bool shouldRepaint(covariant _WxPainter old) => true;
}
