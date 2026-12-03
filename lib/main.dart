import 'package:flutter/material.dart';
import 'app_state.dart';
import 'screens/main_shell.dart';
import 'theme/app_theme.dart';
import 'utils/font_keep.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 保活雅黑常用字字形：让 Flutter 字体瘦身器把 GB2312 全量汉字编进字库，
  // 这样通过网络拿到的动态地名（搜索/反查定位）才不会显示成方框 □。
  final _keepGlyphs = fontKeep.length;
  runApp(const CleanTideApp());
}

class CleanTideApp extends StatelessWidget {
  const CleanTideApp({super.key});

  @override
  Widget build(BuildContext context) {
    // 主题可实时切换：选了哪套底色就按哪套重建。
    return ListenableBuilder(
      listenable: appState,
      builder: (context, _) {
        final theme = themes[appState.themeIndex];
        return MaterialApp(
          title: '净潮天气',
          debugShowCheckedModeBanner: false,
          theme: theme.toTheme(),
          home: const MainShell(),
        );
      },
    );
  }
}
