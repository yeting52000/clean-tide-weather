import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../models/sticker.dart';

/// 天气卡右下角那张透明插图。
/// - 不留任何方框 / 圆底 / 底色：素材本身是 RGBA 透明图，这里只画图片。
/// - 投影用「沿轮廓」的做法：复制一份染黑、下移几个像素，再叠原图，
///   不会出现一整块矩形阴影。
/// - 动图用 12 张透明帧自己轮播，不依赖系统动图解码器，头发丝不会带白边。
class StickerView extends StatefulWidget {
  final StickerItem item;
  final double size;
  final bool animate;

  const StickerView({
    super.key,
    required this.item,
    this.size = 190,
    this.animate = true,
  });

  @override
  State<StickerView> createState() => _StickerViewState();
}

class _StickerViewState extends State<StickerView> {
  int _frame = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _restart();
  }

  @override
  void didUpdateWidget(covariant StickerView old) {
    super.didUpdateWidget(old);
    if (old.item.key != widget.item.key || old.animate != widget.animate) {
      _frame = 0;
      _restart();
    }
  }

  void _restart() {
    _timer?.cancel();
    _timer = null;
    if (widget.animate && widget.item.isAnimated) {
      _timer = Timer.periodic(const Duration(milliseconds: 95), (_) {
        if (!mounted) return;
        setState(() {
          _frame = (_frame + 1) % widget.item.frames!.length;
        });
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    if (!item.hasImage) return const SizedBox.shrink();
    final src = item.isAnimated
        ? item.frames![_frame % item.frames!.length]
        : (item.asset ?? item.filePath!);

    // 内置素材走 asset，相册抠出来的走文件；动图的帧同理。
    final isAsset = src.startsWith('assets/');
    Image buildImage() => isAsset
        ? Image.asset(
            src,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          )
        : Image.file(
            File(src),
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
          );

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 沿轮廓的投影（透明区域不会被染黑，所以没有矩形影子）
          Transform.translate(
            offset: const Offset(3, 6),
            child: ColorFiltered(
              colorFilter: const ColorFilter.mode(
                  Color(0x8C000000), BlendMode.srcATop),
              child: Opacity(opacity: 0.55, child: buildImage()),
            ),
          ),
          buildImage(),
        ],
      ),
    );
  }
}
