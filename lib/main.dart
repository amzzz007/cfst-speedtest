import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'core/app_state.dart';
import 'core/theme.dart';
import 'features/root_shell.dart';
import 'widgets/star_prompt.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 浅色主题：状态栏用深色图标
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: CfstColors.surfaceAlt,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  runApp(const CfstApp());
}

class CfstApp extends StatefulWidget {
  const CfstApp({super.key});

  @override
  State<CfstApp> createState() => _CfstAppState();
}

class _CfstAppState extends State<CfstApp> {
  final AppState _state = AppState.instance;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _state.init().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      // 首次启动：等首屏渲染完成后再弹 Star 引导，避免盖住启动动画
      if (_state.starPromptPending) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          if (!mounted) return;
          await _state.markStarPromptShown();
          if (!mounted) return;
          StarPrompt.show(context);
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CFST 测速',
      debugShowCheckedModeBanner: false,
      theme: CfstTheme.light(),
      home: _ready ? RootShell(state: _state) : const _Splash(),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: CfstColors.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                valueColor: AlwaysStoppedAnimation(CfstColors.primary),
              ),
            ),
            SizedBox(height: 18),
            Text(
              '正在准备引擎…',
              style: TextStyle(fontSize: 13, color: CfstColors.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}
