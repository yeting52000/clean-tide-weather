import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../app_state.dart';
import '../models/tide.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/lunar_info.dart';
import '../widgets/depth_card.dart';

/// 页面 2「潮汐 · 赶海」：农历/大潮提示 + 当天潮汐曲线 + 涨退潮 + 赶海窗口 + 7 天高低潮。
class TideScreen extends StatefulWidget {
  const TideScreen({super.key});

  @override
  State<TideScreen> createState() => _TideScreenState();
}

class _TideScreenState extends State<TideScreen> {
  int? _expanded;
  int _selectedDay = 0; // 曲线图展示哪一天（默认今天）

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final theme = themes[appState.themeIndex];
        final t = appState.tide;
        if (t == null) return _empty();

        final lunar = lunarOf(DateTime.now());
        final today = t.days.isNotEmpty ? t.days.first : null;

        // 今日最低潮（顶部卡片只展示这一个数值 + 时间）
        final todayLows = today == null
            ? <TideExtreme>[]
            : today.extremes.where((e) => !e.isHigh).toList();
        final todayLow = todayLows.isEmpty
            ? null
            : todayLows.reduce((a, b) => a.height < b.height ? a : b);

        return RefreshIndicator(
          onRefresh: () => appState.refresh(force: true),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _hintCard(lunar, todayLow, theme),
              const SizedBox(height: 14),
              _curveCard(t, theme),
              const SizedBox(height: 14),
              _stateCard(t, theme),
              const SizedBox(height: 14),
              _forageCard(today, theme),
              const SizedBox(height: 20),
              const Text('未来 7 天高低潮',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              ...List.generate(
                  t.days.length, (i) => _dayTile(t.days[i], i, theme)),
              const SizedBox(height: 12),
              const Text(
                  '潮汐由 Open-Meteo 海平面模型本地推算 · 近岸可能有偏差，出发前请核对当地潮汐表',
                  style: TextStyle(fontSize: 11, color: Colors.grey)),
            ],
          ),
        );
      },
    );
  }

  Widget _empty() {
    if (appState.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.waves, size: 46, color: Colors.grey),
          const SizedBox(height: 12),
          Text(appState.error ?? '还没有潮汐数据，点右上角刷新',
              textAlign: TextAlign.center),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => appState.refresh(force: true),
            child: const Text('重新加载'),
          ),
        ],
      ),
    );
  }

  /// 精简版：农历 + 大/中/小潮 + 今日最低潮(数值·时间) + 一句提示。
  /// 老板拍板「框保留内容、框不要了」：去掉外层立体卡和内层灰凹槽，
  /// 内容直接平铺在页面上，靠字号层级 / 对齐 / 留白排版，不再套框、不再划线。
  Widget _hintCard(LunarInfo lunar, TideExtreme? todayLow, AppTheme theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 第一行：农历 + 潮型（扁平轻标签，不浮起、不成框）
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(Icons.calendar_month, color: theme.primary, size: 17),
              const SizedBox(width: 7),
              Text(lunar.full,
                  style: TextStyle(
                      color: theme.text,
                      fontSize: 15,
                      fontWeight: FontWeight.w600)),
              const SizedBox(width: 10),
              Text(lunar.tideType,
                  style: TextStyle(
                      color: theme.primary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 18),
          // 第二行：核心数据。大数值为主角，标签和时间做辅助，左右自然对齐。
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Icon(Icons.arrow_downward, color: theme.primary, size: 22),
              const SizedBox(width: 6),
              Text('今日最低潮',
                  style: TextStyle(color: theme.sub, fontSize: 13)),
              const Spacer(),
              Text(todayLow == null ? '' : hm(todayLow.time),
                  style: TextStyle(color: theme.sub, fontSize: 13)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            todayLow == null ? '—' : meters(todayLow.height),
            style: TextStyle(
                color: theme.text,
                fontSize: 48,
                fontWeight: FontWeight.w500,
                height: 1.05,
                letterSpacing: -1),
          ),
          const SizedBox(height: 14),
          // 第三行：一句提示
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: theme.sub, size: 15),
              const SizedBox(width: 7),
              Expanded(
                child: Text(lunar.tideTip,
                    style: TextStyle(
                        color: theme.sub, fontSize: 12, height: 1.4)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 当天/所选日的潮汐高度曲线，并在高、低潮点打标记（统一用主题色：高潮=主色，低潮=次色）。
  Widget _curveCard(TideBundle t, AppTheme theme) {
    final day = t.days[_selectedDay.clamp(0, t.days.length - 1)];
    final dayPts =
        t.points.where((p) => _sameDay(p.time, day.date)).toList();
    if (dayPts.length < 2) {
      return const SizedBox.shrink();
    }

    final spots = dayPts
        .map((p) => FlSpot(p.time.hour + p.time.minute / 60.0, p.height))
        .toList();

    final ys = dayPts.map((p) => p.height).toList();
    final minY = ys.reduce((a, b) => a < b ? a : b) - 0.4;
    final maxY = ys.reduce((a, b) => a > b ? a : b) + 0.4;

    // 高/低潮点单独画成标记（高潮=主题主色，低潮=主题次色）。
    final extremeBars = day.extremes.map((e) {
      final x = e.time.hour + e.time.minute / 60.0;
      return LineChartBarData(
        spots: [FlSpot(x, e.height)],
        isCurved: false,
        color: Colors.transparent,
        barWidth: 0,
        dotData: FlDotData(
          show: true,
          getDotPainter: (_, __, ___, ____) => FlDotCirclePainter(
            radius: 5,
            color: e.isHigh ? theme.primary : theme.sub,
            strokeColor: Colors.white,
            strokeWidth: 2,
          ),
        ),
      );
    }).toList();

    final mainBar = LineChartBarData(
      spots: spots,
      isCurved: true,
      curveSmoothness: 0.35,
      color: theme.primary,
      barWidth: 3,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: true,
        gradient: LinearGradient(
          colors: [
            theme.primary.withOpacity(0.28),
            theme.primary.withOpacity(0.02),
          ],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
    );

    final highs = day.extremes.where((e) => e.isHigh).toList();
    final lows = day.extremes.where((e) => !e.isHigh).toList();
    // 农历跟着所选日期走：点「明天 / 周日 / 周一」都会换成当天的农历与潮型。
    final dayLunar = lunarOf(day.date);

    return DepthCard(
      fill: theme.card,
      accent: theme.primary,
      radius: 22,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${dayLabel(day.date)}潮汐曲线',
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Row(
            children: [
              Text(md(day.date),
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
              const SizedBox(width: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: theme.primary.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: theme.primary.withOpacity(0.24),
                    width: 1,
                  ),
                ),
                child: Text(dayLunar.full,
                    style: TextStyle(
                        fontSize: 12,
                        color: theme.primary,
                        fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              Text(dayLunar.tideType,
                  style: TextStyle(fontSize: 11, color: theme.sub)),
            ],
          ),
          const SizedBox(height: 10),
          // 选哪一天看曲线
          SizedBox(
            height: 34,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: t.days.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final sel = i == _selectedDay;
                return ChoiceChip(
                  label: Text(dayLabel(t.days[i].date)),
                  selected: sel,
                  selectedColor: theme.primary,
                  labelStyle: TextStyle(
                    color: sel ? Colors.white : theme.sub,
                    fontSize: 12,
                  ),
                  onSelected: (_) => setState(() => _selectedDay = i),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: 24,
                minY: minY,
                maxY: maxY,
                lineBarsData: [mainBar, ...extremeBars],
                gridData: FlGridData(
                  show: true,
                  horizontalInterval: (maxY - minY) / 4,
                  drawVerticalLine: false,
                  getDrawingHorizontalLine: (_) => const FlLine(
                    color: Color(0xFFE5E9EC),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 6,
                      getTitlesWidget: (v, _) {
                        final hh = v.toInt();
                        if (hh % 6 != 0) return const SizedBox();
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('$hh:00',
                              style: TextStyle(
                                  fontSize: 10, color: theme.sub)),
                        );
                      },
                    ),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: (maxY - minY) / 4,
                      reservedSize: 38,
                      getTitlesWidget: (v, _) => Text(
                        v.toStringAsFixed(1),
                        style:
                            TextStyle(fontSize: 10, color: theme.sub),
                      ),
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipItems: (spots) => spots.map((s) {
                      return LineTooltipItem(
                        '${s.x.toInt()}:00  ${s.y.toStringAsFixed(2)} m',
                        const TextStyle(
                            color: Colors.white, fontSize: 12),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _legendDot(theme.primary),
              const SizedBox(width: 6),
              const Text('高潮', style: TextStyle(fontSize: 12)),
              const SizedBox(width: 16),
              _legendDot(theme.sub),
              const SizedBox(width: 6),
              const Text('低潮', style: TextStyle(fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          if (highs.isNotEmpty)
            _extremeLine('高潮', highs, true, theme),
          if (lows.isNotEmpty)
            _extremeLine('低潮', lows, false, theme),
        ],
      ),
    );
  }

  Widget _legendDot(Color c) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: c,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 1.5),
        ),
      );

  Widget _stateCard(TideBundle t, AppTheme theme) {
    final ebb = t.isEbbing;
    final state = ebb == null ? '潮位状态未知' : (ebb ? '正在退潮' : '正在涨潮');
    return DepthCard(
      fill: theme.card,
      accent: theme.primary,
      radius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ebb == true ? Icons.trending_down : Icons.trending_up,
                  color: theme.primary, size: 24),
              const SizedBox(width: 10),
              Text(state,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 12),
          if (t.currentLevel != null)
            Text('当前潮位 ${meters(t.currentLevel!)}',
                style: const TextStyle(fontSize: 14)),
          if (t.nextLow != null)
            Text('距下次干潮约 ${_until(t.nextLow!)}',
                style: const TextStyle(fontSize: 14)),
        ],
      ),
    );
  }

  /// 今天赶海：颜色跟随主题（不再用固定蓝），可赶海时主色浅底强调。
  Widget _forageCard(TideDay? d, AppTheme theme) {
    if (d == null) return const SizedBox.shrink();
    final ok = d.canForage;
    return DepthCard(
      // 与「正在退潮」卡用同一个底色，不再一张白一张紫；
      // 赶海的强调交给主题色标题和文字。
      fill: theme.card,
      accent: theme.primary,
      radius: 22,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('今天赶海',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: ok ? theme.primary : theme.text)),
          const SizedBox(height: 10),
          if (ok) ...[
            Text(
              '建议 ${hm(d.windowStart!)} – ${hm(d.windowEnd!)} 下海',
              style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: theme.text),
            ),
            const SizedBox(height: 6),
            Text(
              '最低潮 ${hm(d.bestDayLow!.time)} · 潮高 ${meters(d.bestDayLow!.height)}'
              '（提前 1~2 小时到，露出的滩面最大）',
              style: TextStyle(fontSize: 13, color: theme.sub),
            ),
          ] else
            Text('今天白天没有合适的低潮，换个日子再去。',
                style: TextStyle(fontSize: 15, color: theme.sub)),
        ],
      ),
    );
  }

  /// 7 天高低潮列表项：包轻白卡浮起；「白天可赶海」标签用主题色。
  Widget _dayTile(TideDay d, int i, AppTheme theme) {
    final open = _expanded == i;
    final highs = d.extremes.where((e) => e.isHigh).toList();
    final lows = d.extremes.where((e) => !e.isHigh).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        // 双层边框：外层主题色淡描边 + 内层白卡，做出精致浮起感。
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            theme.primary.withOpacity(0.16),
            theme.primary.withOpacity(0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: theme.primary.withOpacity(0.20), width: 1),
        boxShadow: [
          BoxShadow(
            color: theme.primary.withOpacity(0.13),
            blurRadius: 11,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Container(
        margin: const EdgeInsets.all(1),
        decoration: BoxDecoration(
          color: theme.card,
          borderRadius: BorderRadius.circular(19),
        ),
        child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(19),
            onTap: () => setState(() => _expanded = open ? null : i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
              child: Row(
                children: [
                  // 所有日期统一文字，不用「今天」胶囊标记。
                  SizedBox(
                    width: 46,
                    child: Text(dayLabel(d.date),
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: theme.text)),
                  ),
                  Text(md(d.date),
                      style: TextStyle(fontSize: 11.5, color: theme.sub)),
                  const Spacer(),
                  if (d.canForage)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: theme.primary.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: theme.primary.withOpacity(0.25), width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.wb_sunny_outlined,
                              size: 12, color: theme.primary),
                          const SizedBox(width: 4),
                          Text('白天可赶海',
                              style: TextStyle(
                                  fontSize: 10.5,
                                  color: theme.primary,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  const SizedBox(width: 6),
                  Icon(open ? Icons.expand_less : Icons.expand_more,
                      size: 18, color: theme.sub),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _extremeLine('满潮', highs, true, theme),
                  _extremeLine('干潮', lows, false, theme),
                ],
              ),
            ),
        ],
      ),
      ),
    );
  }

  Widget _extremeLine(String label, List<TideExtreme> list, bool high,
      AppTheme theme) {
    if (list.isEmpty) {
      return Text('$label：无数据', style: const TextStyle(fontSize: 12));
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: high ? theme.primary : theme.sub)),
          ),
          Expanded(
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              children: list
                  .map((e) => Text(
                        '${hm(e.time)} (${meters(e.height)})',
                        style: const TextStyle(fontSize: 12),
                      ))
                  .toList(),
            ),
          ),
        ],
      ),
    );
  }

  String _until(DateTime t) {
    final diff = t.difference(DateTime.now());
    if (diff.isNegative) return '—';
    final h = diff.inHours;
    final m = diff.inMinutes % 60;
    return h > 0 ? '$h 小时 $m 分' : '$m 分';
  }
}
