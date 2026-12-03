import 'package:flutter/material.dart';
import '../app_state.dart';
import '../models/weather.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../utils/weather_code.dart';
import '../widgets/app_icons.dart';
import '../widgets/weather_bg.dart';
import '../widgets/weather_card.dart';

/// 页面 1「今天」：当前天气大卡片 + 7 天预报（点某天展开逐小时）。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int? _expanded;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final theme = themes[appState.themeIndex];
        final w = appState.weather;
        if (w == null) return _empty();

        // 整页背后铺一层动态天气背景（淡），让列表区也跟着"活"起来。
        return Stack(
          children: [
            Positioned.fill(
              child: WeatherBackground(
                code: w.current.code,
                isDay: w.current.isDay,
                opacity: 0.30,
              ),
            ),
            RefreshIndicator(
              onRefresh: () => appState.refresh(force: true),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  _statusLine(),
                  const SizedBox(height: 10),
                  WeatherCard(w: w, theme: theme),
                  if (appState.error != null) _errorBanner(appState.error!),
                  const SizedBox(height: 20),
                  const Text('未来 7 天',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 10),
                  ...List.generate(
                      w.daily.length, (i) => _dayTile(w.daily[i], i, w, theme)),
                  const SizedBox(height: 12),
                  const Text('数据来源：Open-Meteo 免费开放数据 · 仅供参考',
                      style: TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _empty() {
    if (appState.loading) {
      // 境外接口会自动重试 3 次，最多约 45 秒；写清楚，免得被当成又卡死了。
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('正在连接天气服务…',
                style: TextStyle(fontSize: 14, color: Colors.black54)),
            SizedBox(height: 4),
            Text('正在自动切换可用线路，最多约 25 秒',
                style: TextStyle(fontSize: 11, color: Colors.black45)),
          ],
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off, size: 46, color: Colors.grey),
            const SizedBox(height: 12),
            const Text('暂时没拿到天气',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(
              appState.error ?? '还没有数据，下拉或点右上角刷新',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: Colors.black54),
            ),
            const SizedBox(height: 8),
            const Text(
              '天气服务在境外，部分线路会被运营商拦住；\n不是你手机没网，已自动切换多条线路。',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: Colors.black45),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => appState.refresh(force: true),
              child: const Text('重新加载'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statusLine() {
    final t = appState.updatedAt;
    final label = t == null ? '暂无更新时间' : '${hm(t)} 更新';
    final stale = t != null && DateTime.now().difference(t).inHours >= 1;
    const old = Color(0xFFE07000);
    return Row(
      children: [
        const Icon(Icons.schedule, size: 14, color: Colors.grey),
        const SizedBox(width: 4),
        Text(label,
            style: TextStyle(fontSize: 12, color: stale ? old : Colors.grey)),
        if (stale)
          const Padding(
            padding: EdgeInsets.only(left: 6),
            child: Text('数据较旧', style: TextStyle(fontSize: 12, color: old)),
          ),
        const Spacer(),
        if (appState.loading)
          const Text('正在刷新…',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _errorBanner(String msg) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E0),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline, size: 16, color: Colors.orange),
            const SizedBox(width: 8),
            Expanded(
                child: Text('暂时没更新成功（$msg）；下面仍是上次的数据',
                    style: const TextStyle(fontSize: 12))),
          ],
        ),
      );

  /// 7 天列表项：包一层轻白卡（圆角 + 轻阴影），从渐变背景上"浮"起来，更立体。
  Widget _dayTile(DailyWeather d, int i, WeatherBundle w, AppTheme theme) {
    final open = _expanded == i;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        // 双层边框：外层主题色淡描边 + 内层白色高光，做出精致的浮起卡片。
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
                  // 日期列：所有日期统一文字，不用「今天」胶囊标记。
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
                  WeatherIcon(kindOf(d.code),
                      size: 26, skin: appState.iconSkin),
                  const SizedBox(width: 8),
                  Text(weatherText(d.code),
                      style: TextStyle(fontSize: 12, color: theme.text)),
                  const SizedBox(width: 10),
                  Icon(Icons.water_drop,
                      size: 13, color: theme.primary.withOpacity(0.7)),
                  Text('${d.precipProb}%',
                      style: TextStyle(fontSize: 12, color: theme.sub)),
                  const SizedBox(width: 10),
                  // 温度区间做成淡底胶囊，不再光秃秃一行字。
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: theme.chipBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('${degree(d.tMin)} / ${degree(d.tMax)}',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: theme.text)),
                  ),
                  Icon(open ? Icons.expand_less : Icons.expand_more,
                      size: 18, color: theme.sub),
                ],
              ),
            ),
          ),
          if (open) _hourStrip(w.hoursOf(d.date), theme),
        ],
      ),
      ),
    );
  }

  Widget _hourStrip(List<HourlyWeather> hs, AppTheme theme) {
    if (hs.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('没有逐小时数据', style: TextStyle(fontSize: 12)),
      );
    }
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: hs.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final h = hs[i];
          return Container(
            width: 62,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: theme.chipBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Text(hm(h.time),
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
                WeatherIcon(kindOf(h.code),
                    size: 22,
                    isDay: h.time.hour >= 6 && h.time.hour < 18,
                    skin: appState.iconSkin),
                Text(degree(h.temp),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600)),
                Text('${h.precipProb}%',
                    style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ],
            ),
          );
        },
      ),
    );
  }
}
