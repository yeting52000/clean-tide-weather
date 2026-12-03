import 'dart:io';

/// 天气卡右下角的「插图」：跟天气图标彻底分开，只做装饰。
/// 老板 2026-11-07 定稿：温度那行保留天气图标，天气文字进胶囊，
/// 人物/动图只是额外叠一层透明插图，不留任何方框、圆底、底色。
class StickerItem {
  final String key;
  final String name;
  final String? asset;
  final List<String>? frames;
  final String? filePath;
  final bool builtin;
  // 已抠插图对应的「原图」路径：相册抠图时存进插图目录，用于「继续修图」重新打开。
  final String? origin;

  const StickerItem({
    required this.key,
    required this.name,
    this.asset,
    this.frames,
    this.filePath,
    this.builtin = false,
    this.origin,
  });

  bool get isNone => key == 'none';
  bool get isAnimated => frames != null && frames!.isNotEmpty;
  bool get hasImage => asset != null || isAnimated || filePath != null;

  /// 当前该显示哪张图（动画帧由 StickerView 自己轮播）。
  String? get currentSource => asset ?? frames?.first ?? filePath;
}

const String kNoSticker = 'none';

const List<StickerItem> builtinStickers = [
  StickerItem(key: kNoSticker, name: '不要插图', builtin: true),
  StickerItem(
      key: 'wanye',
      name: '万叶 · 静态',
      asset: 'assets/stickers/wanye.png',
      builtin: true),
  StickerItem(
      key: 'hutao',
      name: '胡桃 · 静态',
      asset: 'assets/stickers/hutao.png',
      builtin: true),
  StickerItem(
    key: 'wanye_live',
    name: '万叶 · 飘叶动图',
    builtin: true,
    frames: [
      'assets/stickers/anim/f00.png',
      'assets/stickers/anim/f01.png',
      'assets/stickers/anim/f02.png',
      'assets/stickers/anim/f03.png',
      'assets/stickers/anim/f04.png',
      'assets/stickers/anim/f05.png',
      'assets/stickers/anim/f06.png',
      'assets/stickers/anim/f07.png',
      'assets/stickers/anim/f08.png',
      'assets/stickers/anim/f09.png',
      'assets/stickers/anim/f10.png',
      'assets/stickers/anim/f11.png',
    ],
  ),
];

/// 相册导入的图：key 就是它在 App 私有目录里的绝对路径。
/// 静图是一个 .png 文件；GIF 抠图后是一个目录，里面是透明帧 f00.png、f01.png…
StickerItem customSticker(String path, int index) {
  try {
    final dir = Directory(path);
    if (dir.existsSync()) {
      final frames = dir
          .listSync()
          .whereType<File>()
          .map((f) => f.path)
          .where((p) => p.toLowerCase().endsWith('.png'))
          .toList()
        ..sort();
      if (frames.isNotEmpty) {
        // 动图：原图存在 <dir>/origin（首次抠图时存下的 GIF / 原文件）
        final origin = File('$path${Platform.pathSeparator}origin');
        return StickerItem(
          key: path,
          name: '我的动图 ${index + 1}',
          frames: frames,
          filePath: frames.first,
          origin: origin.existsSync() ? origin.path : null,
        );
      }
    }
  } catch (_) {}
  // 静图：原图存在 <file>.origin.png（没有就用已抠好的图兜底，至少能再擦）
  final origin = File('$path.origin.png');
  return StickerItem(
    key: path,
    name: '我的插图 ${index + 1}',
    filePath: path,
    origin: origin.existsSync() ? origin.path : null,
  );
}

/// 按当前 key 找到要显示的插图；自定义图被删掉后自动回到「不要插图」。
StickerItem resolveSticker(String key, List<String> customs) {
  for (final s in builtinStickers) {
    if (s.key == key) return s;
  }
  final i = customs.indexOf(key);
  if (i >= 0) return customSticker(key, i);
  return builtinStickers.first;
}
