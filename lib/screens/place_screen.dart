import 'package:flutter/material.dart';
import '../app_state.dart';
import '../models/place.dart';
import '../services/cn_places.dart';
import '../services/geocoding_api.dart';
import '../services/location_service.dart';
import '../services/widget_service.dart';

/// 页面 3「选择地点」：全国离线搜索 / 省→市→区县浏览 / 当前位置 / 常用地点。
/// 2026-11-12 老板：只认烟台太狭小，要能搜到全国各地区。
/// 选中后天气、潮汐、桌面卡片一起跟着换。
class PlaceScreen extends StatefulWidget {
  const PlaceScreen({super.key});

  @override
  State<PlaceScreen> createState() => _PlaceScreenState();
}

class _PlaceScreenState extends State<PlaceScreen> {
  final _ctrl = TextEditingController();
  List<CnPlace> _local = <CnPlace>[];
  List<Place> _online = <Place>[];
  bool _searching = false;
  bool _ready = false;
  String? _msg;

  // 浏览模式：null=省份列表，设了省=该省市列表，再设市=区县列表
  bool _browsing = false;
  String? _province;
  String? _city;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await CnPlaces.ensure();
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    FocusScope.of(context).unfocus();
    final q = _ctrl.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _searching = true;
      _msg = null;
      _browsing = false;
      _local = CnPlaces.search(q);
      _online = <Place>[];
    });
    // 离线表没命中才走网络（国外地名库做兜底，不耽误离线秒搜）
    if (_local.isEmpty) {
      try {
        final r = await GeocodingApi.search(q);
        if (mounted) {
          setState(() {
            _online = r;
            _msg = r.isEmpty ? '全国表和网络都没搜到，换个名字试试' : null;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() => _msg = '网络搜索失败，检查网络后重试');
        }
      }
    }
    if (mounted) setState(() => _searching = false);
  }

  Future<void> _useLocation() async {
    setState(() => _msg = '正在定位…');
    final p = await LocationService.current();
    if (!mounted) return;
    if (p == null) {
      setState(() => _msg = '没拿到定位（没给权限或没开定位服务）。用固定地点也照样能用。');
      return;
    }
    _pick(p);
  }

  void _pick(Place p) {
    Navigator.of(context).pop();
    appState.setPlace(p); // 不等待，回到主页后自己刷新
  }

  void _pickCn(CnPlace p) => _pick(p.toPlace());

  /// 常用地点：烟台保持原来的 9 个（含「烟台开发区」这个自定义点），
  /// 青岛从全国表精确取，另外给一批热门城市。
  List<CnPlace> _quickOf(List<String> names) {
    final out = <CnPlace>[];
    for (final n in names) {
      final p = CnPlaces.exact(n);
      if (p != null) out.add(p);
    }
    return out;
  }

  List<CnPlace> get _qingdao => _quickOf(const [
        '青岛市',
        '市南区',
        '市北区',
        '黄岛区',
        '崂山区',
        '李沧区',
        '城阳区',
        '即墨区',
        '胶州市',
        '平度市',
        '莱西市',
      ]);

  List<CnPlace> get _hot => _quickOf(const [
        '北京市',
        '上海市',
        '广州市',
        '深圳市',
        '杭州市',
        '成都市',
        '西安市',
        '大连市',
        '威海市',
        '日照市',
        '连云港市',
        '三亚市',
        '厦门市',
        '天津市',
      ]);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('选择地点')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  decoration: InputDecoration(
                    hintText: '全国省 / 市 / 区县，如：青岛、市南、三亚',
                    hintStyle: const TextStyle(fontSize: 12),
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                  ),
                  onChanged: (_) {
                    // 输入即搜，离线表毫秒级，不用点按钮
                    if (_ctrl.text.trim().length >= 2) _search();
                  },
                  onSubmitted: (_) => _search(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _searching ? null : _search,
                child: const Text('搜索'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _useLocation,
                  icon: const Icon(Icons.my_location, size: 17),
                  label: const Text('用当前位置', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() {
                    _browsing = !_browsing;
                    _province = null;
                    _city = null;
                  }),
                  icon: const Icon(Icons.account_tree_outlined, size: 17),
                  label: const Text('按省浏览全国', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
          if (_searching)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(_msg!,
                  style: const TextStyle(fontSize: 13, color: Colors.orange)),
            ),

          // ── 浏览模式：省 → 市 → 区县 ──
          if (_browsing) _browseSection(),

          // ── 搜索结果 ──
          if (_local.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text('搜索结果 · 本地（${_local.length}）',
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600)),
            ..._local.map((p) => _cnTile(p)),
          ],
          if (_online.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('搜索结果 · 网络',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ..._online.map((p) => _tile(p.name, p.name, p)),
          ],

          // ── 常用地点 ──
          const SizedBox(height: 16),
          const Text('常用 · 烟台',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          ...Place.presets.map((p) => _tile(p.name, '山东省 · 烟台', p)),
          if (_qingdao.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('常用 · 青岛',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ..._qingdao.map((p) => _cnTile(p)),
          ],
          if (_hot.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('常用 · 其他城市',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ..._hot.map((p) => _cnTile(p)),
          ],

          // ── 桌面卡片（荣耀 70 Pro 保活引导）──
          const SizedBox(height: 20),
          _widgetSection(),
          const SizedBox(height: 14),
          Text(
            _ready
                ? '已内置全国 ${CnPlaces.count} 个省 / 市 / 区县，离线秒搜；不给定位权限也能用。'
                : '正在加载全国地名表…',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _browseSection() {
    List<CnPlace> list;
    String title;
    if (_province == null) {
      list = CnPlaces.provinces();
      title = '全国 · 选择省 / 直辖市';
    } else if (_city == null) {
      list = CnPlaces.citiesOf(_province!);
      title = _province!;
    } else {
      list = CnPlaces.districtsOf(_province!, _city!);
      title = '$_province · $_city';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            if (_province != null)
              TextButton.icon(
                onPressed: () => setState(() {
                  if (_city != null) {
                    _city = null;
                  } else {
                    _province = null;
                  }
                }),
                icon: const Icon(Icons.arrow_back, size: 15),
                label: const Text('上一级', style: TextStyle(fontSize: 12)),
              ),
          ],
        ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(10),
            child: Text('这一级没有更多下级了，直接点上面的地点就能用。',
                style: TextStyle(fontSize: 12, color: Colors.grey)),
          ),
        ...list.map((p) {
          final hasChildren = p.level == 1
              ? CnPlaces.citiesOf(p.name).isNotEmpty
              : p.level == 2
                  ? CnPlaces.districtsOf(_province ?? p.parent, p.name).isNotEmpty
                  : false;
          return _cnTile(
            p,
            canExpand: hasChildren,
            onExpand: () => setState(() {
              if (p.level == 1) {
                _province = p.name;
                _city = null;
              } else {
                _city = p.name;
              }
            }),
          );
        }),
        const Divider(),
      ],
    );
  }

  Widget _widgetSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F6FB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD6E5F2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.widgets_outlined, size: 18, color: Color(0xFF2F6F8F)),
              SizedBox(width: 8),
              Text('手机桌面卡片',
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w600,
                      color: Color(0xFF2F6F8F))),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '添加：长按桌面空白处 → 窗口小工具 / 桌面卡片 → 找到「净潮天气」→ 拖到桌面；'
            '长按卡片可调整大小。点一下卡片会立刻刷新天气，卡片底部写着更新时间。',
            style: TextStyle(fontSize: 12, height: 1.6, color: Color(0xFF44586A)),
          ),
          const SizedBox(height: 6),
          const Text(
            '荣耀手机要一直自动更新：手机管家 → 应用启动管理 → 净潮天气 → '
            '关掉「自动管理」，手动勾选允许自启动 / 关联启动 / 后台活动，'
            '否则系统省电会拦住后台刷新。',
            style: TextStyle(fontSize: 12, height: 1.6, color: Color(0xFF8A5A20)),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => WidgetService.refresh(),
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('立即刷新卡片', style: TextStyle(fontSize: 12)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => WidgetService.openAppSettings(),
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text('去允许后台', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cnTile(CnPlace p,
      {bool canExpand = false, VoidCallback? onExpand}) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(
        p.label == appState.place.name
            ? Icons.check_circle
            : Icons.place_outlined,
        color: p.label == appState.place.name
            ? const Color(0xFF2F6F8F)
            : Colors.grey,
        size: 20,
      ),
      title: Text(p.label, style: const TextStyle(fontSize: 15)),
      subtitle: Text('${p.full} · ${p.levelLabel}',
          style: const TextStyle(fontSize: 11, color: Colors.grey)),
      trailing: canExpand
          ? IconButton(
              icon: const Icon(Icons.chevron_right, size: 20),
              tooltip: '看下一级',
              onPressed: onExpand,
            )
          : null,
      onTap: () => _pickCn(p),
    );
  }

  Widget _tile(String title, String subtitle, Place p) {
    final selected = p.name == appState.place.name;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(
        selected ? Icons.check_circle : Icons.place_outlined,
        color: selected ? const Color(0xFF2F6F8F) : Colors.grey,
        size: 20,
      ),
      title: Text(title, style: const TextStyle(fontSize: 15)),
      subtitle: Text('$subtitle · ${p.lat.toStringAsFixed(2)}, ${p.lon.toStringAsFixed(2)}',
          style: const TextStyle(fontSize: 11, color: Colors.grey)),
      onTap: () => _pick(p),
    );
  }
}
