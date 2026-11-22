import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 底部导航栏（对应 HTML 的 .tabbar：
/// 未选中为线性图标，选中为 54x54 圆角方块高亮 + 紫色文字）
class CfstTabBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  final List<CfstTab> tabs;

  const CfstTabBar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.tabs,
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Container(
      height: 64 + bottom,
      padding: EdgeInsets.only(bottom: bottom),
      decoration: const BoxDecoration(
        color: CfstColors.surfaceAlt,
        border: Border(top: BorderSide(color: Color(0x0F8A6A4A))),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: _TabItem(
                tab: tabs[i],
                active: i == index,
                onTap: () => onChanged(i),
              ),
            ),
        ],
      ),
    );
  }
}

class CfstTab {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  const CfstTab({required this.label, required this.icon, required this.activeIcon});
}

class _TabItem extends StatelessWidget {
  final CfstTab tab;
  final bool active;
  final VoidCallback onTap;

  const _TabItem({required this.tab, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            width: active ? 42 : 30,
            height: active ? 42 : 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? CfstColors.navActive : Colors.transparent,
              borderRadius: BorderRadius.circular(active ? 13 : 8),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: CfstColors.navActive.withValues(alpha: 0.42),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              active ? tab.activeIcon : tab.icon,
              size: active ? 22 : 23,
              color: active ? CfstColors.textOnPrimary : CfstColors.textTertiary,
            ),
          ),
          const SizedBox(height: 3),
          AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              fontSize: 11,
              height: 1.2,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              letterSpacing: 0.6,
              color: active ? CfstColors.primarySoft : CfstColors.textTertiary,
            ),
            child: Text(tab.label),
          ),
        ],
      ),
    );
  }
}
