import 'dart:io';
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../models/sticker.dart';
import '../services/sticker_picker.dart';
import '../theme/app_theme.dart';
import '../widgets/sticker_view.dart';
import '../widgets/weather_card.dart';
import 'appearance_screen.dart' show aBg;
import 'cutout_editor_page.dart';

/// 二级页 3：卡片插图（2026-11-21 视觉提质改版）。
/// 变化：预览做成占满整行的展示台（解决右侧一大片空白）；
/// 大小/左右/上下/反转收进「微调」底部弹层，主界面只留预览+选图，去掉廉价的长说明和重复完成按钮。
/// 底色改为跟随当前所选主题（浅色主题自动用深色字，保证读得清）。
class StickerPage extends StatefulWidget {
  const StickerPage({super.key});

  @override
  State<StickerPage> createState() => _StickerPageState();
}

class _StickerPageState extends State<StickerPage> {
  double _scale = 1.0;
  double _dx = 0.0;
  double _dy = 0.0;
  bool _picking = false;

  /// 当前主题（底色/文字/主色全从它取，二级页跟着走）。
  AppTheme get _t => themes[appState.themeIndex];

  /// 微调弹层配色（2026-11-21）：底色直接跟随当前主题底色 bgTop，
  /// 和页面所选颜色一致（老板要求弹出底色跟选的颜色走）。
  /// 控件主色用 primary 混一点深墨压一压，避免亮蓝那种刺眼的工业感；
  /// 文字用主题 text/sub，和底色天然协调。
  Color get _accent => Color.lerp(_t.primary, const Color(0xFF2A2F3A), 0.34)!;
  /// 弹层底色用主题的渐变顶色（所选底色），稍混一点白保证控件够清晰。
  Color get _softBg => Color.lerp(_t.bgTop, Colors.white, 0.12)!;

  @override
  void initState() {
    super.initState();
    _scale = appState.stickerScale;
    _dx = appState.stickerDx;
    _dy = appState.stickerDy;
  }

  String get _dxLabel {
    if (_dx.abs() < 0.03) return '默认';
    return '${_dx < 0 ? '左' : '右'}${(_dx.abs() * 100).round()}%';
  }

  String get _dyLabel {
    if (_dy.abs() < 0.03) return '默认';
    return '${_dy < 0 ? '下' : '上'}${(_dy.abs() * 100).round()}%';
  }

  /// 微调弹层里的紧凑滑杆：标签 + 滑杆 + 数值。
  Widget _compactSlider(String label, String value, double v, double min,
      double max, ValueChanged<double> onChanged) {
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text(label,
                style: TextStyle(fontSize: 12, color: _t.sub)),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: v,
                min: min,
                max: max,
                divisions: 40,
                activeColor: _accent,
                inactiveColor: _accent.withOpacity(0.16),
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 56,
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _t.chipBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(value,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        fontSize: 11,
                        color: _accent,
                        fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 「微调」底部弹层：三个滑杆 + 左右反转，可从预览入口呼出。
  void _showTuneSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // 老板要求：调细节时上方预览卡保持常亮——遮罩全透明，不压暗背景。
      barrierColor: Colors.transparent,
      builder: (ctx) => ListenableBuilder(
        listenable: appState,
        builder: (sheetCtx, _) {
          final t = themes[appState.themeIndex];
          return Container(
            decoration: BoxDecoration(
              // 底色跟随当前主题（卡色混一点主色），任何底色下都协调；
              // 描边用主题主色，按钮/滑杆同为一套色，不再固定墨金。
              color: _softBg,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(26)),
              border: Border.all(color: _t.primary.withOpacity(0.28), width: 1),
              boxShadow: [
                BoxShadow(
                  color: _t.primary.withOpacity(0.24),
                  blurRadius: 20,
                  offset: const Offset(0, -5),
                ),
              ],
            ),
            padding: EdgeInsets.fromLTRB(
                20, 12, 20, 24 + MediaQuery.of(sheetCtx).viewPadding.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: t.sub.withOpacity(0.35),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: _t.primary.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(Icons.tune_rounded,
                          color: _accent, size: 17),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('微调插图',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: _t.text)),
                        Text('边调边看上方预览',
                            style: TextStyle(
                                fontSize: 10, color: _t.sub)),
                      ],
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () async {
                        await appState.resetStickerLayout();
                        if (mounted) {
                          setState(() {
                            _scale = 1.0;
                            _dx = 0;
                            _dy = 0;
                          });
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _t.chipBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('恢复默认',
                            style: TextStyle(
                                fontSize: 11, color: _accent)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _compactSlider('大小', '${(_scale * 100).round()}%', _scale,
                    0.5, 1.8, (v) {
                  setState(() => _scale = v);
                  appState.setStickerScale(v);
                }),
                _compactSlider('左右', _dxLabel, _dx, -1.5, 1.5, (v) {
                  setState(() => _dx = v);
                  appState.setStickerOffset(v, _dy);
                }),
                _compactSlider('上下', _dyLabel, _dy, -1.5, 1.5, (v) {
                  setState(() => _dy = v);
                  appState.setStickerOffset(_dx, v);
                }),
                const SizedBox(height: 2),
                Row(
                  children: [
                    SizedBox(
                        width: 34,
                        child: Text('反转',
                            style: TextStyle(fontSize: 12, color: _t.text))),
                    Expanded(
                      child: Text(
                        '左右镜像整张插图',
                        style: TextStyle(fontSize: 11.5, color: _t.sub),
                      ),
                    ),
                    Switch(
                      value: appState.stickerFlip,
                      activeColor: _accent,
                      onChanged: (v) => appState.setStickerFlip(v),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const SizedBox(height: 4),
                SizedBox(
                  height: 46,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          _accent,
                          Color.lerp(_accent, _t.primary, 0.45) ?? _accent,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: _t.primary.withOpacity(0.34),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15)),
                      ),
                      onPressed: () => Navigator.of(sheetCtx).pop(),
                      child: const Text('完成',
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1)),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickFromAlbum() async {
    if (_picking) return;
    setState(() => _picking = true);
    final path = await StickerPicker.pick();
    if (!mounted) return;
    setState(() => _picking = false);
    if (path == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('没有选到图片'),
        backgroundColor: Color(0xFF233750),
      ));
      return;
    }

    // 选完先进抠图页：AI 自动抠（B），不满意再橡皮/魔棒修（A）。
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => CutoutEditorPage(sourcePath: path)),
    );
    if (!mounted) return;

    if (result == null) {
      // 取消抠图：把刚复制进来的原图删掉，别留垃圾文件。
      try {
        final f = File(path);
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
      return;
    }

    await appState.addCustomSticker(result);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('抠好了，已设为当前插图 · 不喜欢就长按删掉'),
        backgroundColor: Color(0xFF233750),
      ));
    }
  }

  /// 继续修图：用存好的原图重新打开抠图页，保存时覆盖原插图（不新建）。
  Future<void> _reEdit(StickerItem item) async {
    final origin = item.origin ?? item.filePath;
    if (origin == null) return;
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => CutoutEditorPage(
          sourcePath: origin,
          targetPath: item.key,
        ),
      ),
    );
    if (!mounted) return;
    if (result != null) {
      // 覆盖保存后图片路径没变，Image.file 会命中旧缓存显示修图前的图。
      // 清掉缓存再重建，预览和首页才会立刻显示刚修好的新图（不用退出重进）。
      imageCache.clear();
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('已更新这张插图'),
        backgroundColor: Color(0xFF233750),
      ));
    }
  }

  /// 长按自定义插图弹出的操作菜单：修改 / 删除，二选一，更直观。
  void _showActions(StickerItem item) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _t.card,
          borderRadius: BorderRadius.circular(18),
        ),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.edit_outlined,
                    color: _t.primary, size: 22),
                title: Text('修改这张插图',
                    style: TextStyle(fontSize: 15, color: _t.text)),
                subtitle: Text('用原图重新打开，自己手动修',
                    style: TextStyle(fontSize: 11.5, color: _t.sub)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _reEdit(item);
                },
              ),
              Divider(height: 1, color: _t.sub.withOpacity(0.2)),
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: Color(0xFFE07A8C), size: 22),
                title: Text('删除这张插图',
                    style: TextStyle(fontSize: 15, color: _t.text)),
                subtitle: Text('从列表和手机里一起删掉',
                    style: TextStyle(fontSize: 11.5, color: _t.sub)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmDelete(item);
                },
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDelete(StickerItem item) {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _t.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text('删掉这张插图？',
            style: TextStyle(fontSize: 16, color: _t.text)),
        content: Text('「${item.name}」会从列表和手机里一起删掉。',
            style: TextStyle(fontSize: 13, color: _t.sub)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('留着', style: TextStyle(color: _t.sub)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB44A5B)),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删掉'),
          ),
        ],
      ),
    ).then((ok) async {
      if (ok == true) await appState.removeCustomSticker(item.key);
    });
  }

  void _onBuiltinLongPress() {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('内置插图不用删；不想显示就选「不要插图」'),
      backgroundColor: Color(0xFF233750),
    ));
  }

  @override
  Widget build(BuildContext context) {
    // 2026-11-21 提质：主界面只留「预览展示台 + 微调入口 + 选图网格」，
    // 三个滑杆和反转收进弹层，删掉底部长说明和重复的完成按钮（顶栏已有）。
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final t = _t;
        final items = <StickerItem>[
          ...builtinStickers,
          for (int i = 0; i < appState.customStickers.length; i++)
            customSticker(appState.customStickers[i], i),
        ];
        return Scaffold(
          backgroundColor: t.bgTop,
          appBar: AppBar(
            backgroundColor: t.bgTop,
            foregroundColor: t.text,
            elevation: 0,
            title: Text('卡片插图',
                style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: t.text)),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('完成',
                    style: TextStyle(
                        fontSize: 14,
                        color: t.primary,
                        fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          body: Container(
            decoration: BoxDecoration(gradient: t.gradient),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── 固定区：整宽展示台 + 微调入口 ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Text('效果预览',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: t.text,
                                  fontWeight: FontWeight.w600)),
                          const Spacer(),
                          GestureDetector(
                            onTap: () async {
                              await appState.resetStickerLayout();
                              if (mounted) {
                                setState(() {
                                  _scale = 1.0;
                                  _dx = 0;
                                  _dy = 0;
                                });
                              }
                            },
                            child: Text('恢复默认',
                                style: TextStyle(
                                    fontSize: 11, color: t.primary)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // 2026-11-21 再改：不要展示台边框和左右留边，卡片撑满整行，
                      // 跟主界面那张 WeatherCard 一样大（同样 padding 16 + 直接放卡片）。
                      SizedBox(
                        width: double.infinity,
                        child: _StickerPreview(),
                      ),
                      const SizedBox(height: 10),
                      // 微调入口：替代原来常驻的三条滑杆 + 反转开关。
                      GestureDetector(
                        onTap: _showTuneSheet,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: t.card.withOpacity(0.82),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                                color: t.primary.withOpacity(0.25), width: 1),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.tune_rounded,
                                  color: t.primary, size: 19),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text('微调插图',
                                        style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: t.text)),
                                    const SizedBox(height: 2),
                                    Text(
                                      '大小 ${(_scale * 100).round()}% · ${_dxLabel} · ${_dyLabel}${appState.stickerFlip ? ' · 已反转' : ''}',
                                      style: TextStyle(
                                          fontSize: 10.5, color: t.sub),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right,
                                  color: t.primary, size: 18),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                // ── 选图区（可滚动，占剩下的屏幕）──
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      Text('选一张插图',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: t.text,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 10),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          childAspectRatio: 0.86,
                        ),
                        itemCount: items.length + 1,
                        itemBuilder: (_, i) {
                          if (i == items.length) return _albumTile();
                          return _tile(items[i]);
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tile(StickerItem item) {
    final selected = appState.stickerKey == item.key;
    final custom = !item.builtin;
    final t = _t;
    return GestureDetector(
      onTap: () => appState.setSticker(item.key),
      // 长按直接弹「修改 / 删除」菜单（自定义插图）；内置插图长按提示不可删。
      onLongPress: custom ? () => _showActions(item) : _onBuiltinLongPress,
      child: Container(
        decoration: BoxDecoration(
          color: selected
              ? t.primary.withOpacity(0.14)
              : t.card.withOpacity(0.55),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? t.primary : t.primary.withOpacity(0.16),
            width: selected ? 2 : 1,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Stack(
          children: [
            Center(
              child: item.isNone
                  ? Icon(Icons.block, color: t.sub, size: 30)
                  : (item.filePath != null &&
                          !File(item.filePath!).existsSync())
                      ? Icon(Icons.broken_image_outlined,
                          color: t.sub, size: 28)
                      : StickerView(item: item, size: 68, animate: false),
            ),
            if (item.isAnimated)
              const Positioned(
                top: 2,
                right: 4,
                child: Text('动',
                    style: TextStyle(
                        fontSize: 9,
                        color: Colors.white,
                        fontWeight: FontWeight.w700)),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 2,
              child: Text(item.name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 10.5,
                      color: selected ? t.primary : t.text)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _albumTile() {
    final t = _t;
    return GestureDetector(
      onTap: _picking ? null : _pickFromAlbum,
      child: Container(
        decoration: BoxDecoration(
          color: t.card.withOpacity(0.55),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: t.primary.withOpacity(0.35),
            width: 1.4,
          ),
        ),
        child: Center(
          child: _picking
              ? SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: t.primary))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.auto_fix_high, color: t.primary, size: 30),
                    const SizedBox(height: 5),
                    Text('选图抠图',
                        style: TextStyle(fontSize: 10.5, color: t.sub)),
                  ],
                ),
        ),
      ),
    );
  }
}

/// 展示台里的实时效果预览：直接复用首页同一张 WeatherCard，
/// 外层 FittedBox 等比缩放到 320 宽 —— 内容跟主页面一致。
class _StickerPreview extends StatelessWidget {
  const _StickerPreview();

  @override
  Widget build(BuildContext context) {
    final theme = themes[appState.themeIndex];
    final w = appState.weather;

    return w == null
        ? SizedBox(
            height: 190,
            child: Center(
                child: Text('天气加载中…',
                    style: TextStyle(fontSize: 12, color: theme.sub))))
        : IgnorePointer(child: WeatherCard(w: w, theme: theme));
  }
}
