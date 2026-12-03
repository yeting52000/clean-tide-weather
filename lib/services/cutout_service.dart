import 'package:flutter/services.dart';

/// 端上抠图通道：推理、笔刷、魔棒、导出都在 Android 原生跑（ONNX Runtime）。
/// Dart 这边只负责手势和显示，不搬像素，所以不会卡。
/// 2026-11-10：原生报错不再被静默吞掉，错误信息会带回页面显示，方便定位。
class CutoutService {
  static const _channel = MethodChannel('com.sunny.clean_tide/sticker');

  /// 打开一张图，返回首帧预览和基本信息。
  static Future<CutoutSession?> begin(String path) async {
    try {
      final r = await _channel.invokeMapMethod<String, dynamic>(
          'cutBegin', {'path': path});
      if (r == null) return null;
      return CutoutSession(
        animated: r['animated'] as bool? ?? false,
        frameCount: r['frameCount'] as int? ?? 1,
        width: (r['width'] as num?)?.toInt() ?? 0,
        height: (r['height'] as num?)?.toInt() ?? 0,
        preview: r['preview'] as String? ?? '',
      );
    } catch (_) {
      return null;
    }
  }

  /// 自动抠图。mode: 0=智能 / 1=精细 / 2=干净。
  /// ai=false 只跑轻量智能补抠（秒出、不加载模型、绝不闪退）；
  /// ai=true 才加载 44MB 模型跑 1024 推理，由用户主动点「AI 精修」触发。
  static Future<CutoutResult?> auto({int mode = 0, bool ai = true}) =>
      _simple('cutAuto', {'mode': mode, 'ai': ai});

  /// 笔刷。newStroke=true 表示一笔的开始（只在这里存撤销点）；
  /// 手指按住连续擦除时的后续增量传 false，实时刷新但撤销仍一次回退。
  static Future<CutoutResult?> stroke({
    required List<Offset2> points,
    required double radius,
    required bool erase,
    bool newStroke = true,
  }) async {
    final flat = <double>[];
    for (final p in points) {
      flat..add(p.x)..add(p.y);
    }
    return _simple('cutStroke', {
      'points': flat,
      'radius': radius,
      'erase': erase,
      'newStroke': newStroke,
    });
  }

  /// 手指移动中的增量：只改原生蒙版、不生成 / 回传 PNG，微秒级完成。
  /// 这样手势不会被「编码整张图 + 跨通道传字节 + 解码」拖成滞后轨迹。
  static Future<bool> strokeFast({
    required List<Offset2> points,
    required double radius,
    required bool erase,
    bool newStroke = true,
  }) async {
    final flat = <double>[];
    for (final p in points) {
      flat..add(p.x)..add(p.y);
    }
    try {
      await _channel.invokeMethod('cutStroke', {
        'points': flat,
        'radius': radius,
        'erase': erase,
        'newStroke': newStroke,
        'fast': true,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  /// 单独取一张当前预览（低频调用，把真实抠图结果刷到画面上）。
  static Future<CutoutResult?> preview() => _simple('cutPreview');

  static Future<CutoutResult?> wand(double x, double y) =>
      _simple('cutWand', {'x': x, 'y': y});

  /// 手动裁剪：x/y/w/h 都是图片像素坐标。裁剪后图片尺寸会变，
  /// 返回的 width/height 供编辑器同步画布坐标系。
  static Future<CutoutResult?> crop(int x, int y, int w, int h) =>
      _simple('cutCrop', {'x': x, 'y': y, 'w': w, 'h': h});

  static Future<CutoutResult?> undo() => _simple('cutUndo');

  static Future<CutoutResult?> reset() => _simple('cutReset');

  static Future<List<String>> renderAll() async {
    try {
      final r = await _channel.invokeListMethod<String>('cutRenderAll');
      return r ?? const [];
    } catch (_) {
      return const [];
    }
  }

  /// 保存：静图返回文件路径，动图返回帧目录。
  static Future<CutoutCommit?> commit() async {
    try {
      final r = await _channel.invokeMapMethod<String, dynamic>('cutCommit');
      if (r == null) return null;
      return CutoutCommit(
        path: r['path'] as String? ?? '',
        animated: r['animated'] as bool? ?? false,
        frames: r['frames'] as int? ?? 1,
      );
    } catch (_) {
      return null;
    }
  }

  /// 继续修图：覆盖原插图路径保存（不新建），返回原路径。
  static Future<CutoutCommit?> commitTo(String target) async {
    try {
      final r = await _channel.invokeMapMethod<String, dynamic>(
          'cutCommitTo', {'target': target});
      if (r == null) return null;
      return CutoutCommit(
        path: r['path'] as String? ?? target,
        animated: r['animated'] as bool? ?? false,
        frames: r['frames'] as int? ?? 1,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> cancel() async {
    try {
      await _channel.invokeMethod('cutCancel');
    } catch (_) {}
  }

  static Future<CutoutResult?> _simple(String method,
      [Map<String, dynamic>? args]) async {
    try {
      final r = await _channel.invokeMapMethod<String, dynamic>(method, args);
      if (r == null) {
        return CutoutResult(preview: '', error: '抠图没返回结果');
      }
      final frames = (r['frames'] as List?)?.whereType<String>().toList();
      return CutoutResult(
        preview: r['preview'] as String? ?? '',
        frames: frames,
        engine: r['engine'] as String?,
        note: r['note'] as String?,
        coverage: (r['coverage'] as num?)?.toDouble(),
        width: (r['width'] as num?)?.toInt(),
        height: (r['height'] as num?)?.toInt(),
        error: (r['error'] as String?)?.isEmpty == false
            ? r['error'] as String
            : null,
      );
    } on PlatformException catch (e) {
      // 把原生异常原样带回来，页面上能看到具体原因，不再只显示「没成功」。
      return CutoutResult(preview: '', error: e.message ?? '抠图失败');
    } catch (e) {
      return CutoutResult(preview: '', error: '$e');
    }
  }
}

class Offset2 {
  final double x;
  final double y;
  const Offset2(this.x, this.y);
}

class CutoutSession {
  final bool animated;
  final int frameCount;
  final int width;
  final int height;
  final String preview;
  const CutoutSession({
    required this.animated,
    required this.frameCount,
    required this.width,
    required this.height,
    required this.preview,
  });
}

class CutoutResult {
  final String preview;
  final List<String>? frames;
  final String? engine; // ai / smart / weak
  final String? note;
  final double? coverage;
  final int? width; // 裁剪后图片新尺寸（仅 cutCrop 返回）
  final int? height;
  final String? error;
  const CutoutResult({
    required this.preview,
    this.frames,
    this.engine,
    this.note,
    this.coverage,
    this.width,
    this.height,
    this.error,
  });

  bool get ok => error == null && preview.isNotEmpty;
}

class CutoutCommit {
  final String path;
  final bool animated;
  final int frames;
  const CutoutCommit(
      {required this.path, required this.animated, required this.frames});
}
