import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/theme.dart';
import '../widgets/tab_bar.dart';
import 'home_page.dart';
import 'params_page.dart';
import 'results_page.dart';
import 'settings_page.dart';

class RootShell extends StatefulWidget {
  final AppState state;
  const RootShell({super.key, required this.state});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  static const _tabs = [
    CfstTab(label: '首页', icon: Icons.home_outlined, activeIcon: Icons.home_rounded),
    CfstTab(label: '结果', icon: Icons.list_alt_outlined, activeIcon: Icons.list_alt_rounded),
    CfstTab(label: '参数', icon: Icons.tune_outlined, activeIcon: Icons.tune_rounded),
    CfstTab(label: '设置', icon: Icons.settings_outlined, activeIcon: Icons.settings_rounded),
  ];

  AppState get s => widget.state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final index = s.tabIndex.clamp(0, _tabs.length - 1);
        return Scaffold(
          backgroundColor: CfstColors.bg,
          body: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: index,
              children: [
                HomePage(state: s),
                ResultsPage(state: s),
                ParamsPage(state: s),
                SettingsPage(state: s),
              ],
            ),
          ),
          bottomNavigationBar: CfstTabBar(
            index: index,
            onChanged: s.goTab,
            tabs: _tabs,
          ),
        );
      },
    );
  }
}
