import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../services/cutout_service.dart';
import '../app_state.dart';
import '../theme/app_theme.dart';

/// 抠图编辑器（老板 2026-11-07 定的 B+A，2026-11-10 智能化升级）。
/// 进来先跑轻量智能补抠（秒出、不加载模型、不闪退），AI 精修由用户主动点才跑；
/// 不满意可以放大图片（双指捏合 / 单指移动），按住手指连续擦除或补回，
/// 也能用魔棒点掉整片背景。修完保存成插图（静图 PNG，动图透明帧序列）。
class CutoutEditorPage extends StatefulWidget {
  final String sourcePath;
  /// 非空 = 「继续修图」：保存时覆盖此路径而非新建。
  final String? targetPath;

  const CutoutEditorPage(
      {super.key, required this.sourcePath, this.targetPath});

  @override
  State<CutoutEditorPage> createState() => _CutoutEditorPageState();
}

enum _Mode { erase, restore, wand, pan, crop }
enum _Gesture { none, brush, panScale, crop }

/// 裁剪框的 8 个操作点：四角 + 四边 + 框内移动。
enum _CropHandle { none, tl, tr, bl, br, t, b, l, r, move }

class _CutoutEditorPageState extends State<CutoutEditorPage> {
  // 配色跟随当前主题（2026-11-23：老板要求抠图页与卡片插图页风格一致）。
  AppTheme get _t => themes[appState.themeIndex];
  Color get _bg => _t.bgTop;                                   // 页面底色＝主题底色
  Color get _accent => _t.primary;                             // 强调色＝主题主色
  Color get _gold => Color.lerp(_t.primary, const Color(0xFFE8B400), 0.45)!; // 金色点缀＝主题色偏金
  Color get _ink => _t.text;                                   // 主文字（深色）
  Color get _sub => _t.sub;                                    // 次要文字
  Color get _card => _t.card;                                  // 卡片白底
  static const _aiNames = ['智能', '精细', '干净'];

  CutoutSession? _session;
  String? _preview;
  List<String>? _frames;
  String? _note;

  _Mode _mode = _Mode.erase;
  _Gesture _gesture = _Gesture.none;
  double _brush = 34;
  int _aiMode = 0;
  bool _busy = true;
  bool _busyAll = false;
  String _busyLabel = '正在打开图片…';
  String? _error;
  bool _upgrading = false; // 保留：进度条 UI 用（现恒 false，AI 同步跑）

  bool _playing = false;
  int _frame = 0;
  Timer? _timer;

  // ── 画布缩放 / 平移 ──
  double _scale = 1;
  Offset _pan = Offset.zero;
  double _baseScale = 1;
  Offset _basePan = Offset.zero;
  Offset _startFocal = Offset.zero;

  // ── 裁剪框（图片像素坐标，确认时直接传给原生）──
  Rect? _cropRect; // null = 还没进入裁剪 / 还没初始化
  _CropHandle _cropHandle = _CropHandle.none;
  Offset _cropStart = Offset.zero; // 手势起点（图片坐标）
  Rect _cropStartRect = Rect.zero; // 手势开始时的框

  // ── 笔刷（跟手同步，不排队）──
  List<Offset> _trail = <Offset>[]; // 屏幕坐标，本地实时画轨迹
  List<Offset2> _pending = <Offset2>[]; // 待发给原生的增量点
  Offset2? _lastPoint; // 上一批的末点，保证相邻两段连成一条线
  bool _sending = false; // 只有一批在飞
  bool _strokeFirst = true;
  bool _refreshing = false;
  bool _needRefresh = false;
  DateTime _lastRefresh = DateTime.fromMillisecondsSinceEpoch(0);

  // ── 长按放大镜（处理细小边缘用）：按住不动 450ms 弹出，移动即取消 ──
  Timer? _lensTimer;
  bool _lensOn = false;
  Offset? _lensFocus; // 放大镜正对的手指触点（屏幕坐标）
  Offset _downLocal = Offset.zero;
  bool _lensMoved = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lensTimer?.cancel();
    if (_session != null) CutoutService.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------- 自动抠图

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _busyLabel = '正在打开图片…';
      _error = null;
    });
    final s = await CutoutService.begin(widget.sourcePath);
    if (!mounted) return;
    if (s == null) {
      setState(() {
        _busy = false;
        _error = '图片打不开，换一张试试';
      });
      return;
    }
    setState(() {
      _session = s;
      _preview = s.preview;
      _scale = 1;
      _pan = Offset.zero;
    });
    // 「继续修图」（targetPath 非空）：完全不自动跑抠图，直接进手动编辑，
    // 避免把已修好的图又用自动抠图抠乱。图已就绪，立即放开编辑。
    if (widget.targetPath != null) {
      setState(() => _busy = false);
      return;
    }
    if (widget.targetPath != null) return;
    // 2026-11-18：模型换成通用 silueta（320 输入，实测 2 秒出、真人/商品/海报都准），
    // 首次抠图直接跑 AI，一步到位拿到准结果 —— 不再「先闪一个启发式碎片、再后台慢慢补」。
    // AI 跑在独立进程，失败会兜底保留全图，绝不闪退、绝不把主体删碎。
    await _runAuto(ai: true);
  }

  Future<void> _runAuto({bool ai = true}) async {
    setState(() {
      _busy = true;
      _busyLabel = ai
          ? '正在智能抠图（约 2 秒）…'
          : '正在自动抠图…';
      _error = null;
    });
    final r = await CutoutService.auto(mode: _aiMode, ai: ai);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r == null) {
        _error = '自动抠图没返回结果，可以直接用橡皮/魔棒手动抠';
      } else if (r.error != null) {
        _error = '自动抠图失败：${r.error}';
      }
      if (r != null && r.ok) {
        _preview = r.preview;
        _frames = r.frames;
        _playing = false;
        _timer?.cancel();
      }
      if (r?.note != null) _note = r!.note;
    });
  }

  Future<void> _apply(Future<CutoutResult?> future) async {
    if (_busy) return;
    setState(() => _busy = true);
    final r = await future;
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r == null) return;
      if (r.error != null) {
        _error = r.error;
        return;
      }
      if (r.preview.isNotEmpty) _preview = r.preview;
      if (r.frames != null) _frames = r.frames;
      _playing = false;
      _timer?.cancel();
    });
  }

  // ---------------------------------------------------------------- 裁剪

  /// 进入裁剪模式：框默认取主体外接框的略大一圈（留点余量），
  /// 没有主体信息就取整张图。坐标是图片像素。
  void _enterCrop() {
    final s = _session;
    if (s == null) return;
    // 先用整图，稍后渲染出的预览是主体外接框，用户可自行拖小。
    _cropRect = Rect.fromLTWH(0, 0, s.width.toDouble(), s.height.toDouble());
    setState(() {
      _mode = _Mode.crop;
      _scale = 1;
      _pan = Offset.zero;
    });
  }

  void _exitCrop() {
    setState(() {
      _mode = _Mode.erase;
      _cropRect = null;
      _cropHandle = _CropHandle.none;
      _gesture = _Gesture.none;
    });
  }

  /// 判断触点（图片像素坐标）落在裁剪框的哪个手柄上。
  /// hit 容差按屏幕比例换算：手柄在屏幕上约 22px。
  _CropHandle _hitCropHandle(Offset p, Rect r, double imgPerScreenPx) {
    final tol = 22 * imgPerScreenPx;
    final nearL = (p.dx - r.left).abs() <= tol;
    final nearR = (p.dx - r.right).abs() <= tol;
    final nearT = (p.dy - r.top).abs() <= tol;
    final nearB = (p.dy - r.bottom).abs() <= tol;
    if (nearL && nearT) return _CropHandle.tl;
    if (nearR && nearT) return _CropHandle.tr;
    if (nearL && nearB) return _CropHandle.bl;
    if (nearR && nearB) return _CropHandle.br;
    if (nearT && p.dx > r.left && p.dx < r.right) return _CropHandle.t;
    if (nearB && p.dx > r.left && p.dx < r.right) return _CropHandle.b;
    if (nearL && p.dy > r.top && p.dy < r.bottom) return _CropHandle.l;
    if (nearR && p.dy > r.top && p.dy < r.bottom) return _CropHandle.r;
    if (r.contains(p)) return _CropHandle.move;
    // 框外点击：直接以该点为新框起点，开始拉一个全新的框
    return _CropHandle.tl;
  }

  /// 根据手柄类型 + 当前触点（图片坐标）更新裁剪框。
  void _updateCrop(_CropHandle h, Offset p) {
    final r = _cropStartRect;
    final s = _session;
    if (s == null) return;
    final maxW = s.width.toDouble();
    final maxH = s.height.toDouble();
    const minSide = 24.0; // 最小裁剪边长（图片像素）
    double l = r.left, t = r.top, rr = r.right, b = r.bottom;
    final dx = p.dx - _cropStart.dx;
    final dy = p.dy - _cropStart.dy;

    switch (h) {
      case _CropHandle.move:
        double w = rr - l, hh = b - t;
        l = (r.left + dx).clamp(0.0, maxW - w);
        t = (r.top + dy).clamp(0.0, maxH - hh);
        rr = l + w;
        b = t + hh;
        break;
      case _CropHandle.tl:
        l = (r.left + dx).clamp(0.0, rr - minSide);
        t = (r.top + dy).clamp(0.0, b - minSide);
        break;
      case _CropHandle.tr:
        rr = (r.right + dx).clamp(l + minSide, maxW);
        t = (r.top + dy).clamp(0.0, b - minSide);
        break;
      case _CropHandle.bl:
        l = (r.left + dx).clamp(0.0, rr - minSide);
        b = (r.bottom + dy).clamp(t + minSide, maxH);
        break;
      case _CropHandle.br:
        rr = (r.right + dx).clamp(l + minSide, maxW);
        b = (r.bottom + dy).clamp(t + minSide, maxH);
        break;
      case _CropHandle.t:
        t = (r.top + dy).clamp(0.0, b - minSide);
        break;
      case _CropHandle.b:
        b = (r.bottom + dy).clamp(t + minSide, maxH);
        break;
      case _CropHandle.l:
        l = (r.left + dx).clamp(0.0, rr - minSide);
        break;
      case _CropHandle.r:
        rr = (r.right + dx).clamp(l + minSide, maxW);
        break;
      case _CropHandle.none:
        return;
    }
    setState(() {
      _cropRect = Rect.fromLTRB(l, t, rr, b);
    });
  }

  /// 框外按下时：把框重置成一个以该点为顶角的最小框，方便直接拉新框。
  void _startFreshCrop(Offset p) {
    final s = _session;
    if (s == null) return;
    final maxW = s.width.toDouble();
    final maxH = s.height.toDouble();
    final l = p.dx.clamp(0.0, maxW - 24);
    final t = p.dy.clamp(0.0, maxH - 24);
    final rect = Rect.fromLTRB(l, t, (l + 24).clamp(0.0, maxW), (t + 24).clamp(0.0, maxH));
    setState(() {
      _cropRect = rect;
      _cropStartRect = rect;
      _cropHandle = _CropHandle.br;
    });
  }

  /// 确认裁剪：把图片像素坐标的框交给原生，成功后刷新预览 + 同步新尺寸。
  Future<void> _confirmCrop() async {
    final r = _cropRect;
    final s = _session;
    if (r == null || s == null || _busy) return;
    setState(() => _busy = true);
    final result = await CutoutService.crop(
      r.left.round(),
      r.top.round(),
      r.width.round(),
      r.height.round(),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (result != null && result.ok) {
        _preview = result.preview;
        if (result.frames != null) _frames = result.frames;
        // 同步裁剪后的图片尺寸，否则画布坐标换算会按旧尺寸算、笔刷错位
        final nw = result.width ?? s.width;
        final nh = result.height ?? s.height;
        _session = CutoutSession(
          animated: s.animated,
          frameCount: s.frameCount,
          width: nw,
          height: nh,
          preview: result.preview,
        );
        _note = result.note;
        _scale = 1;
        _pan = Offset.zero;
        _playing = false;
        _timer?.cancel();
        _mode = _Mode.erase;
        _cropRect = null;
        _gesture = _Gesture.none;
      } else {
        _error = result?.error ?? '裁剪失败，再试一次';
      }
    });
  }

  // ---------------------------------------------------------------- 笔刷（跟手同步）

  /// 「单飞 + 合并」：一次只发一批增量点，期间新攒的点合并进下一批，
  /// 绝不排队。原生这批只改蒙版、不生成 PNG，所以往返是微秒级，
  /// 手指到哪儿就擦到哪儿，不会再出现「手停了还在走前面轨迹」。
  void _pumpStroke() {
    if (_sending || _pending.isEmpty) return;
    final seg = <Offset2>[if (_lastPoint != null) _lastPoint!, ..._pending];
    _lastPoint = _pending.last;
    _pending = <Offset2>[];
    final first = _strokeFirst;
    _strokeFirst = false;
    final radius = (_brush / _scale).clamp(1.0, 200.0);
    final erase = _mode == _Mode.erase;
    _sending = true;
    () async {
      await CutoutService.strokeFast(
          points: seg, radius: radius, erase: erase, newStroke: first);
      if (!mounted) return;
      _sending = false;
      _requestPreview();
      _pumpStroke(); // 期间新攒的点立刻跟上，不积压
    }();
  }

  /// 真实抠图预览按 ~90ms 最多刷一次，且只有一个请求在飞；
  /// 过期的请求直接合并成一次，不会像旧版那样越积越慢。
  void _requestPreview({bool force = false}) {
    final now = DateTime.now();
    if (!force && now.difference(_lastRefresh).inMilliseconds < 90) {
      _needRefresh = true;
      return;
    }
    if (_refreshing) {
      _needRefresh = true;
      return;
    }
    _lastRefresh = now;
    _refreshing = true;
    () async {
      final r = await CutoutService.preview();
      if (!mounted) return;
      _refreshing = false;
      if (r != null && r.ok) {
        setState(() {
          _preview = r.preview; // 路径每次不同，Image.file 会自动重新加载
          _frames = null;
          _playing = false;
        });
      }
      if (_needRefresh || _pending.isNotEmpty || _sending) {
        _needRefresh = false;
        _requestPreview(force: true);
      }
    }();
  }

  void _beginBrush(Offset local, Offset2 p) {
    _trail = <Offset>[local];
    _pending = <Offset2>[p];
    _lastPoint = null;
    _strokeFirst = true;
    setState(() {}); // 触发轨迹层重绘（跟手）
    _pumpStroke();
  }

  void _addBrush(Offset local, Offset2 p) {
    _pending.add(p);
    // 必须换成新 List：CustomPainter 靠 length 变化判断重绘，
    // 旧版复用同一个 List 导致轨迹根本不跟手。
    _trail = <Offset>[..._trail, local];
    setState(() {}); // 触发轨迹层重绘（跟手）
    _pumpStroke();
  }

  void _endBrush() {
    if (_pending.isNotEmpty) _pumpStroke();
    // 等最后一笔落地再刷真实预览，然后收掉本地轨迹
    Future.delayed(const Duration(milliseconds: 140), () {
      if (!mounted) return;
      _requestPreview(force: true);
      setState(() => _trail = <Offset>[]);
    });
  }

  // ---------------------------------------------------------------- 动图 / 保存

  Future<void> _play() async {
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
      return;
    }
    if (_session?.animated != true) return;
    setState(() => _busyAll = true);
    final frames = await CutoutService.renderAll();
    if (!mounted) return;
    setState(() {
      _busyAll = false;
      if (frames.isNotEmpty) {
        _frames = frames;
        _playing = true;
        _frame = 0;
      }
    });
    if (_frames == null || _frames!.isEmpty) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 95), (_) {
      if (!mounted) return;
      setState(() => _frame = (_frame + 1) % _frames!.length);
    });
  }

  Future<void> _save() async {
    if (_busy || _session == null) return;
    setState(() => _busy = true);
    // 等最后一笔 / 最后一次预览刷新落地再导出，避免保存旧蒙版
    int guard = 0;
    while ((_sending || _refreshing) && guard++ < 200) {
      await Future.delayed(const Duration(milliseconds: 20));
    }
    final r = widget.targetPath != null
        ? await CutoutService.commitTo(widget.targetPath!)
        : await CutoutService.commit();
    if (!mounted) return;
    if (r == null || r.path.isEmpty) {
      setState(() {
        _busy = false;
        _error = '保存失败，再试一次';
      });
      return;
    }
    // 继续修图覆盖原路径；首次抠图返回新路径
    Navigator.of(context).pop(widget.targetPath ?? r.path);
  }

  // ---------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    final s = _session;
    return Scaffold(
      backgroundColor: _bg,
      body: Container(
        decoration: BoxDecoration(gradient: _t.gradient),
        child: SafeArea(
          child: Column(
            children: [
              _topBar(),
              Expanded(child: _canvas(s)),
              _toolbar(s),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      child: Row(
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('取消', style: TextStyle(color: _sub)),
          ),
          const Spacer(),
          Text('抠图',
              style: TextStyle(
                  fontSize: 16,
                  color: _ink,
                  fontWeight: FontWeight.w600)),
          const Spacer(),
          IconButton(
            tooltip: 'AI 精修：按下方所选模式重算一次（约 2 秒）',
            onPressed: (_busy || _upgrading || _session == null || _mode == _Mode.crop)
                ? null
                : () => _runAuto(ai: true),
            icon: Icon(Icons.auto_awesome, size: 20, color: _accent),
          ),
          TextButton(
            onPressed: (_busy || _session == null || _mode == _Mode.crop) ? null : _save,
            child: Text('保存',
                style: TextStyle(
                    color: (_busy || _session == null || _mode == _Mode.crop)
                        ? _sub.withOpacity(0.5)
                        : _accent,
                    fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Widget _canvas(CutoutSession? s) {
    return Stack(
      children: [
        Positioned.fill(
          child: s == null
              ? const Center(child: CircularProgressIndicator(strokeWidth: 2.4))
              : LayoutBuilder(builder: (context, box) {
                  // 图片按 contain 摆放；缩放以画布中心为锚点，平移叠加在外层。
                  final iw = s.width.toDouble();
                  final ih = s.height.toDouble();
                  if (iw <= 0 || ih <= 0) return _imageLayer(s);
                  final aspect = iw / ih;
                  double dw = box.maxWidth;
                  double dh = dw / aspect;
                  if (dh > box.maxHeight) {
                    dh = box.maxHeight;
                    dw = dh * aspect;
                  }
                  final dx = (box.maxWidth - dw) / 2;
                  final dy = (box.maxHeight - dh) / 2;
                  final center = Offset(box.maxWidth / 2, box.maxHeight / 2);

                  // 屏幕坐标 → 未变换画布坐标 → 图片像素坐标
                  Offset2 toImage(Offset local) {
                    final base = center + (local - center - _pan) / _scale;
                    final x = ((base.dx - dx) / dw * iw).clamp(0.0, iw);
                    final y = ((base.dy - dy) / dh * ih).clamp(0.0, ih);
                    return Offset2(x.toDouble(), y.toDouble());
                  }

                  // 裁剪用：同样的换算，返回 Offset（裁剪框用 Offset 坐标系）
                  Offset toImgOffset(Offset local) {
                    final p = toImage(local);
                    return Offset(p.x, p.y);
                  }

                  void clampPan() {
                    final mx = box.maxWidth * (_scale - 1) / 2;
                    final my = box.maxHeight * (_scale - 1) / 2;
                    _pan = Offset(_pan.dx.clamp(-mx, mx).toDouble(),
                        _pan.dy.clamp(-my, my).toDouble());
                  }

                  // 笔刷在屏幕上大小恒定；放大后在图片里擦得更细
                  final brushView = 2 * _brush / iw * dw;

                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: (d) {
                      if (_busy) return;
                      // 裁剪模式：拖动裁剪框手柄（不缩放画布、不擦除）
                      if (_mode == _Mode.crop && _cropRect != null) {
                        final p = toImgOffset(d.localFocalPoint);
                        // 1 屏幕像素对应多少图片像素
                        final imgPerPx = iw / dw;
                        var h = _hitCropHandle(p, _cropRect!, imgPerPx);
                        if (h == _CropHandle.none ||
                            (h == _CropHandle.tl &&
                                !_cropRect!.contains(p))) {
                          // 点在框外（_hitCropHandle 用 tl 表示「新框」）→ 重拉一个框
                          _startFreshCrop(p);
                        } else {
                          setState(() {
                            _cropHandle = h;
                            _cropStart = p;
                            _cropStartRect = _cropRect!;
                          });
                        }
                        _gesture = _Gesture.crop;
                        return;
                      }
                      if (d.pointerCount >= 2) {
                        // 双指：捏合缩放 + 拖动平移（不擦除）
                        if (_gesture == _Gesture.brush) _endBrush();
                        _gesture = _Gesture.panScale;
                        _baseScale = _scale;
                        _basePan = _pan;
                        _startFocal = d.localFocalPoint;
                        return;
                      }
                      final local = d.localFocalPoint;
                      if (_mode == _Mode.wand) {
                        final p = toImage(local);
                        _apply(CutoutService.wand(p.x, p.y));
                        return;
                      }
                      if (_mode == _Mode.pan) {
                        _gesture = _Gesture.panScale;
                        _baseScale = _scale;
                        _basePan = _pan;
                        _startFocal = local;
                        return;
                      }
                      // 橡皮/补回：按下先不擦，等判定——移动了才擦（跟手），
                      // 按住不动 450ms 则弹放大镜看细节。这样点一下仍能擦一个点。
                      _gesture = _Gesture.brush;
                      _downLocal = local;
                      _lensMoved = false;
                      _lensTimer?.cancel();
                      _lensTimer = Timer(const Duration(milliseconds: 450), () {
                        if (!mounted || _gesture != _Gesture.brush || _lensMoved) return;
                        setState(() {
                          _lensOn = true;
                          _lensFocus = _downLocal;
                        });
                      });
                    },
                    onScaleUpdate: (d) {
                      if (_busy) return;
                      if (_gesture == _Gesture.crop) {
                        _updateCrop(_cropHandle, toImgOffset(d.localFocalPoint));
                      } else if (_gesture == _Gesture.panScale) {
                        setState(() {
                          _scale = (_baseScale * d.scale).clamp(1.0, 8.0);
                          _pan = _basePan +
                              (d.localFocalPoint - _startFocal);
                          clampPan();
                        });
                      } else if (_gesture == _Gesture.brush) {
                        if (_lensOn) {
                          // 放大镜开着：移动只平移观察点，不擦除
                          setState(() => _lensFocus = d.localFocalPoint);
                          return;
                        }
                        // 手指移动超过 6px → 判定为擦除，取消放大镜计时并起笔
                        if (!_lensMoved &&
                            (d.localFocalPoint - _downLocal).distance > 6) {
                          _lensMoved = true;
                          _lensTimer?.cancel();
                          _beginBrush(_downLocal, toImage(_downLocal));
                        }
                        if (_lensMoved) {
                          _addBrush(d.localFocalPoint,
                              toImage(d.localFocalPoint));
                        }
                      }
                    },
                    onScaleEnd: (_) {
                      _lensTimer?.cancel();
                      if (_lensOn) {
                        // 关放大镜：这一笔没有真正擦除，清掉残留轨迹
                        setState(() {
                          _lensOn = false;
                          _lensFocus = null;
                          _trail = <Offset>[];
                        });
                      } else if (_gesture == _Gesture.brush) {
                        _endBrush();
                      }
                      _gesture = _Gesture.none;
                      if (_cropHandle != _CropHandle.none) {
                        setState(() => _cropHandle = _CropHandle.none);
                      }
                    },
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          child: Transform.translate(
                            offset: _pan,
                            child: Transform.scale(
                              scale: _scale,
                              alignment: Alignment.center,
                              child: SizedBox(
                                width: box.maxWidth,
                                height: box.maxHeight,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Positioned(
                                      left: dx,
                                      top: dy,
                                      width: dw,
                                      height: dh,
                                      child: _imageLayer(s),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        // 裁剪框覆盖层（图片像素坐标 → 屏幕坐标；裁剪模式恒 scale=1/pan=0）
                        if (_mode == _Mode.crop && _cropRect != null)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _CropOverlayPainter(
                                  imageRect: Rect.fromLTWH(dx, dy, dw, dh),
                                  cropPx: _cropRect!,
                                  imageW: iw,
                                  imageH: ih,
                                ),
                              ),
                            ),
                          ),
                        // 当前笔画轨迹（未变换层，跟着手指走）
                        if (_trail.isNotEmpty)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: CustomPaint(
                                painter: _TrailPainter(
                                    _trail,
                                    _mode == _Mode.erase
                                        ? const Color(0x66FF8A8A)
                                        : const Color(0x666FD3F2),
                                    brushView / 2),
                              ),
                            ),
                          ),
                        // 长按放大镜：触点上方弹出，放大显示周围画面（含已擦结果）
                        if (_lensOn && _lensFocus != null)
                          _magnifier(s, box, dx, dy, dw, dh, brushView),
                      ],
                    ),
                  );
                }),
        ),
        if (_busy)
          Positioned.fill(
            child: Container(
              color: const Color(0xCC0B111B),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                      strokeWidth: 2.6, color: _accent),
                  const SizedBox(height: 14),
                  Text(
                    _busyLabel,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFFB9C8DA)),
                  ),
                ],
              ),
            ),
          ),
        if (_error != null)
          Positioned(
            left: 16,
            right: 16,
            bottom: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFF3A2430),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF7A4A5A)),
              ),
              child: Text(_error!,
                  style:
                      const TextStyle(fontSize: 12, color: Color(0xFFE7B6C0))),
            ),
          ),
      ],
    );
  }

  Widget _imageLayer(CutoutSession s) {
    final src = _playing && _frames != null && _frames!.isNotEmpty
        ? _frames![_frame % _frames!.length]
        : _preview;
    if (src == null) return const SizedBox.shrink();
    return _CheckerBoard(
      child: Image.file(
        File(src),
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => const Center(
          child: Icon(Icons.broken_image_outlined, color: Color(0xFF6B7C8F)),
        ),
      ),
    );
  }

  /// 长按放大镜：在触点上方画一个圆窗，里面把画布内容以触点为中心放大。
  /// 图片复用 _imageLayer（Flutter 已缓存解码结果，不会重复解码/截图）。
  Widget _magnifier(CutoutSession s, BoxConstraints box, double dx, double dy,
      double dw, double dh, double brushView) {
    const R = 74.0; // 圆窗半径
    const zoom = 2.4;
    final f = _lensFocus!;
    // 圆心放在触点上方，靠近边缘则翻到下方并夹在画布内
    double cy = f.dy - R - 30;
    if (cy - R < 4) cy = f.dy + R + 30;
    final cx = f.dx.clamp(R + 4, box.maxWidth - R - 4).toDouble();
    cy = cy.clamp(R + 4, box.maxHeight - R - 4).toDouble();
    final center = Offset(cx, cy);

    // 把「屏幕坐标 p」映射到放大镜圆心：先把 p 以焦点 f 放大 zoom 倍，
    // 再平移到圆心。矩阵作用在整张画布内容上，圆窗只露出焦点附近的一小块。
    final scaleMat = Matrix4.translationValues(
            cx - f.dx * zoom, cy - f.dy * zoom, 0)
      ..scale(zoom);

    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          children: [
            // 圆窗内的放大画面
            Positioned(
              left: cx - R,
              top: cy - R,
              width: 2 * R,
              height: 2 * R,
              child: ClipOval(
                child: Transform(
                  transform: scaleMat,
                  child: SizedBox(
                    width: box.maxWidth,
                    height: box.maxHeight,
                    child: Transform.translate(
                      offset: _pan,
                      child: Transform.scale(
                        scale: _scale,
                        alignment: Alignment.center,
                        child: SizedBox(
                          width: box.maxWidth,
                          height: box.maxHeight,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Positioned(
                                left: dx,
                                top: dy,
                                width: dw,
                                height: dh,
                                child: _imageLayer(s),
                              ),
                              if (_trail.isNotEmpty)
                                CustomPaint(
                                  painter: _TrailPainter(
                                      _trail,
                                      _mode == _Mode.erase
                                          ? const Color(0x88FF8A8A)
                                          : const Color(0x886FD3F2),
                                      brushView / 2),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // 圆窗描边 + 中心十字 + 连到真实触点的引导线
            CustomPaint(
              painter: _LensFramePainter(focus: f, center: center, radius: R),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(CutoutSession? s) {
    final animated = s?.animated == true;
    return Container(
      decoration: BoxDecoration(
        color: _card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border(top: BorderSide(color: _accent.withOpacity(0.28), width: 1)),
        boxShadow: [
          BoxShadow(
            color: _accent.withOpacity(0.16),
            blurRadius: 22,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 顶部拖拽指示条：像张可上滑的卡片，视觉上不再是一块死板的深色
          Container(
            width: 38,
            height: 3.5,
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: _accent.withOpacity(0.30),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Row(
            children: [
              Expanded(child: _tool(_Mode.erase, Icons.auto_fix_normal, '橡皮', '按住手指连续擦掉背景')),
              Expanded(child: _tool(_Mode.restore, Icons.auto_fix_high, '补回', '按住手指把误删的补回来')),
              Expanded(child: _tool(_Mode.wand, Icons.colorize, '魔棒', '点一下，整片相近颜色删掉')),
              Expanded(child: _tool(_Mode.pan, Icons.pan_tool_alt_outlined, '移动', '单指拖动画布')),
              Expanded(child: _tool(_Mode.crop, Icons.crop_rounded, '裁剪', '框选要保留的区域，裁掉多余部分',
                  gold: true, onTap: _enterCrop)),
            ],
          ),
          // 撤销 / 重来挪到手指够得到的下方，独立一行、热区放大
          if (_mode != _Mode.crop)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Expanded(
                    child: _actionButton(
                      icon: Icons.restart_alt_rounded,
                      label: '重来',
                      onTap: (_busy || _session == null)
                          ? null
                          : () => _apply(CutoutService.reset()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _actionButton(
                      icon: Icons.undo_rounded,
                      label: '撤销',
                      accent: true,
                      onTap: (_busy || _session == null)
                          ? null
                          : () => _apply(CutoutService.undo()),
                    ),
                  ),
                ],
              ),
            ),
          if (_mode == _Mode.crop)
            _cropActionBar()
          else if (_mode == _Mode.erase || _mode == _Mode.restore)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _accent.withOpacity(0.13)),
                ),
                child: Row(
                  children: [
                    Text('笔刷',
                        style: TextStyle(fontSize: 12, color: _sub)),
                    Expanded(
                      child: Slider(
                        value: _brush,
                        min: 6,
                        max: 90,
                        activeColor: _mode == _Mode.erase
                            ? const Color(0xFFE86A6A)
                            : _accent,
                        inactiveColor: _accent.withOpacity(0.20),
                        onChanged: (v) => setState(() => _brush = v),
                      ),
                    ),
                    Text('${_brush.round()}',
                        style: TextStyle(
                            fontSize: 12, color: _ink)),
                    const SizedBox(width: 8),
                    Text('×${_scale.toStringAsFixed(1)}',
                        style: TextStyle(fontSize: 12, color: _accent)),
                    IconButton(
                      tooltip: '恢复原始大小',
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 30, minHeight: 30),
                      onPressed: () => setState(() {
                        _scale = 1;
                        _pan = Offset.zero;
                      }),
                      icon: Icon(Icons.fit_screen, size: 18,
                          color: _sub),
                    ),
                  ],
                ),
              ),
            ),
          // AI 档位 + AI 精修（点这个才加载 4.7MB 模型跑推理，算完直接贴回图）
          if (_mode != _Mode.crop)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _accent.withOpacity(0.13)),
                ),
                child: Row(
                  children: [
                    Text('AI',
                        style: TextStyle(fontSize: 12, color: _sub)),
                    const SizedBox(width: 8),
                    for (int i = 0; i < 3; i++) ...[
                      GestureDetector(
                        onTap: () => setState(() => _aiMode = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            color: _aiMode == i
                                ? _accent.withOpacity(0.16)
                                : _card,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: _aiMode == i
                                    ? _accent
                                    : _accent.withOpacity(0.20),
                                width: 1),
                            boxShadow: _aiMode == i
                                ? [BoxShadow(
                                    color: _accent.withOpacity(0.22),
                                    blurRadius: 10,
                                    spreadRadius: -2)]
                                : null,
                          ),
                          child: Text(_aiNames[i],
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: _aiMode == i
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: _aiMode == i
                                      ? _accent
                                      : _sub)),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    const Spacer(),
                    TextButton.icon(
                      onPressed: (_busy || _upgrading || _session == null)
                          ? null
                          : () => _runAuto(ai: true),
                      icon: const Icon(Icons.auto_awesome, size: 15),
                      label: const Text('AI 精修',
                          style: TextStyle(fontSize: 11)),
                      style: TextButton.styleFrom(
                        foregroundColor: _gold,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (_note != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(_note!,
                    style: TextStyle(fontSize: 11, color: _accent)),
              ),
            ),
          if (animated)
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 2),
              child: Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _busyAll ? null : _play,
                    icon: Icon(_playing ? Icons.pause : Icons.play_arrow, size: 18),
                    label: Text(_busyAll
                        ? '正在生成预览…'
                        : (_playing ? '暂停预览' : '看看动起来的效果')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _accent,
                      side: BorderSide(color: _accent.withOpacity(0.5)),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('这台 GIF 共 ${s!.frameCount} 帧，抠好会一起保存',
                        style: TextStyle(fontSize: 11, color: _sub)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 裁剪模式专属操作条：提示 + 取消 / 确认裁剪。
  Widget _cropActionBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '拖动四角的金色直角调整范围，或拖框内移动；框外点击可重新拉一个框',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: _sub, height: 1.4),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _busy ? null : _exitCrop,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _sub,
                  side: BorderSide(color: _accent.withOpacity(0.35)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: const Text('取消', style: TextStyle(fontSize: 13)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _busy ? null : _confirmCrop,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: _busy
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('确认裁剪',
                        style: TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// 工具图标按钮：选中态主题色描边 + 微微发光，未选中低调灰蓝。
  Widget _tool(_Mode m, IconData icon, String label, String tip,
      {bool gold = false, VoidCallback? onTap}) {
    final on = _mode == m;
    final hi = gold ? _gold : _accent;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap ?? (() => setState(() => _mode = m)),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              gradient: on
                  ? LinearGradient(colors: [
                      hi.withOpacity(0.24),
                      hi.withOpacity(0.10),
                    ])
                  : null,
              color: on ? null : _accent.withOpacity(0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: on ? hi : _accent.withOpacity(0.16),
                  width: on ? 1.5 : 1),
              boxShadow: on
                  ? [BoxShadow(color: hi.withOpacity(0.28), blurRadius: 12,
                      spreadRadius: -2)]
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 18, color: on ? hi : _sub),
                const SizedBox(height: 4),
                Text(label,
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                        color: on ? hi : _sub)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 撤销 / 重来这种次要操作按钮：大热区、并排、带描边和轻底。
  Widget _actionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
    bool accent = false,
  }) {
    final c = accent ? _accent : _ink;
    return InkWell(
      borderRadius: BorderRadius.circular(11),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: accent
              ? _accent.withOpacity(0.10)
              : _accent.withOpacity(0.05),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
              color: accent
                  ? _accent.withOpacity(0.45)
                  : _accent.withOpacity(0.18)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: onTap == null ? _sub.withOpacity(0.45) : c),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: onTap == null ? _sub.withOpacity(0.45) : c)),
          ],
        ),
      ),
    );
  }
}

/// 当前笔画轨迹：让「按住连续擦」看得见。
class _TrailPainter extends CustomPainter {
  final List<Offset> points;
  final Color color;
  final double radius;
  _TrailPainter(this.points, this.color, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final p = Paint()
      ..color = color
      ..strokeWidth = radius * 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    if (points.length == 1) {
      canvas.drawCircle(points.first, radius, p..style = PaintingStyle.fill);
      return;
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    // 先描一圈半透明白边：主体和背景都复杂时也能看清「擦到哪条线」
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0x66FFFFFF)
        ..strokeWidth = radius * 2 + 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke,
    );
    canvas.drawPath(path, p);
  }

  @override
  bool shouldRepaint(covariant _TrailPainter old) =>
      old.points.length != points.length || old.radius != radius;
}

/// 放大镜圆窗的描边、中心十字、连回手指触点的引导虚线。
class _LensFramePainter extends CustomPainter {
  final Offset focus;
  final Offset center;
  final double radius;

  const _LensFramePainter({
    required this.focus,
    required this.center,
    required this.radius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 引导虚线：圆窗中心 ↔ 真实触点，明确放大镜看的是哪里
    final dash = Paint()
      ..color = const Color(0xAA6FD3F2)
      ..strokeWidth = 1.4;
    final d = focus - center;
    final len = d.distance;
    if (len > radius) {
      final dir = d / len;
      double t = radius + 2;
      while (t < len - 6) {
        final t2 = (t + 6).clamp(0.0, len - 6);
        canvas.drawLine(center + dir * t, center + dir * t2, dash);
        t += 12;
      }
    }

    // 双层圆环：白边保证任何底色可见 + 主题色内圈
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withOpacity(0.92)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2,
    );
    canvas.drawCircle(
      center,
      radius - 2.2,
      Paint()
        ..color = const Color(0xFF6FD3F2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    // 中心十字准星（放大镜正中心＝当前观察点）
    final cross = Paint()
      ..color = const Color(0xFFFF8A8A)
      ..strokeWidth = 1.5;
    const k = 10.0;
    canvas.drawLine(
        Offset(center.dx - k, center.dy), Offset(center.dx + k, center.dy), cross);
    canvas.drawLine(
        Offset(center.dx, center.dy - k), Offset(center.dx, center.dy + k), cross);
    canvas.drawCircle(center, 2.2, Paint()..color = const Color(0xFFFF8A8A));
  }

  @override
  bool shouldRepaint(covariant _LensFramePainter old) =>
      old.focus != focus || old.center != center || old.radius != radius;
}

class _CheckerBoard extends StatelessWidget {
  final Widget child;
  const _CheckerBoard({required this.child});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CustomPaint(
        painter: _CheckerPainter(),
        child: child,
      ),
    );
  }
}

class _CheckerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = const Color(0xFF1B2534);
    canvas.drawRect(Offset.zero & size, p);
    const cell = 12.0;
    final q = Paint()..color = const Color(0xFF233044);
    for (double y = 0; y < size.height; y += cell) {
      for (double x = 0; x < size.width; x += cell) {
        if (((x / cell).floor() + (y / cell).floor()) % 2 == 0) {
          canvas.drawRect(Rect.fromLTWH(x, y, cell, cell), q);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// 裁剪框：框外压暗、框内透亮，白边 + 三分网格 + 四角直角手柄。
class _CropOverlayPainter extends CustomPainter {
  final Rect imageRect; // 图片在屏幕上的矩形
  final Rect cropPx; // 裁剪框（图片像素坐标）
  final double imageW;
  final double imageH;

  _CropOverlayPainter({
    required this.imageRect,
    required this.cropPx,
    required this.imageW,
    required this.imageH,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (imageW <= 0 || imageH <= 0) return;
    // 图片像素 → 屏幕
    final sx = imageRect.width / imageW;
    final sy = imageRect.height / imageH;
    final crop = Rect.fromLTRB(
      imageRect.left + cropPx.left * sx,
      imageRect.top + cropPx.top * sy,
      imageRect.left + cropPx.right * sx,
      imageRect.top + cropPx.bottom * sy,
    );

    // 1) 框外遮罩：整屏压暗，再把裁剪框区域挖空
    final dim = Paint()..color = const Color(0xB3000000);
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(Offset.zero & size, dim);
    canvas.drawRect(crop, Paint()..blendMode = BlendMode.clear);
    canvas.restore();

    // 2) 裁剪框白边
    final edge = Paint()
      ..color = Colors.white.withOpacity(0.95)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawRect(crop, edge);

    // 3) 三分网格线
    final grid = Paint()
      ..color = Colors.white.withOpacity(0.34)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (int i = 1; i < 3; i++) {
      final x = crop.left + crop.width * i / 3;
      final y = crop.top + crop.height * i / 3;
      canvas.drawLine(Offset(x, crop.top), Offset(x, crop.bottom), grid);
      canvas.drawLine(Offset(crop.left, y), Offset(crop.right, y), grid);
    }

    // 4) 四角直角手柄（金色，粗一点，一眼看出可拖）
    final handle = Paint()
      ..color = const Color(0xFFE8C06A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round;
    const len = 18.0;
    // 左上
    canvas.drawLine(crop.topLeft, crop.topLeft + const Offset(len, 0), handle);
    canvas.drawLine(crop.topLeft, crop.topLeft + const Offset(0, len), handle);
    // 右上
    canvas.drawLine(crop.topRight, crop.topRight - const Offset(len, 0), handle);
    canvas.drawLine(crop.topRight, crop.topRight + const Offset(0, len), handle);
    // 左下
    canvas.drawLine(crop.bottomLeft, crop.bottomLeft + const Offset(len, 0), handle);
    canvas.drawLine(crop.bottomLeft, crop.bottomLeft - const Offset(0, len), handle);
    // 右下
    canvas.drawLine(crop.bottomRight, crop.bottomRight - const Offset(len, 0), handle);
    canvas.drawLine(crop.bottomRight, crop.bottomRight - const Offset(0, len), handle);
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter old) =>
      old.cropPx != cropPx || old.imageRect != imageRect;
}
