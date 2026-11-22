import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';

/// CFST 主题的可复用组件（按钮、卡片、chip 等），对应设计稿的 M3 风格。
class CfstButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;
  final bool dense;
  final bool danger;
  final bool expand;

  const CfstButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.primary = true,
    this.dense = false,
    this.danger = false,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final bg = danger
        ? CfstColors.danger
        : (primary ? CfstColors.primary : const Color(0xFFF5EADF));
    final fg = primary || danger ? CfstColors.textOnPrimary : CfstColors.textPrimary;

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(CfstRadius.button),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(CfstRadius.button),
          child: Container(
            height: dense ? 40 : 50,
            padding: EdgeInsets.symmetric(horizontal: dense ? 14 : 20),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: fg),
                  const SizedBox(width: 7),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: dense ? 13.5 : 15.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 描边按钮
class CfstGhostButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool danger;

  const CfstGhostButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger ? CfstColors.danger : CfstColors.textPrimary;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(CfstRadius.button),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(CfstRadius.button),
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(CfstRadius.button),
            border: Border.all(color: const Color(0x33E8823A), width: 1.2),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 通用卡片
class CfstCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;
  final double radius;

  const CfstCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color,
    this.radius = CfstRadius.card,
  });

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? CfstColors.card,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0x12FFFFFF)),
      ),
      child: child,
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(radius),
      child: content,
    );
  }
}

/// 小标签（如 HKG、#HKG优先[198ms]）
class CfstChip extends StatelessWidget {
  final String label;
  final Color? color;
  final Color? textColor;
  final bool outlined;

  const CfstChip({
    super.key,
    required this.label,
    this.color,
    this.textColor,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? CfstColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: outlined ? Colors.transparent : c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(7),
        border: outlined ? Border.all(color: c.withValues(alpha: 0.5)) : null,
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: textColor ?? c,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// 段落标题
class SectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;

  const SectionTitle(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: CfstColors.textPrimary,
              letterSpacing: 0.4,
            ),
          ),
          const Spacer(),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Row(
                  children: [
                    Text(
                      action!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: CfstColors.primarySoft,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Icon(Icons.chevron_right,
                        size: 16, color: CfstColors.primarySoft),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 空状态
class EmptyHint extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const EmptyHint({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: CfstColors.textTertiary),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                color: CfstColors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: CfstColors.textTertiary,
                  height: 1.5,
                ),
              ),
            ],
            if (action != null) ...[
              const SizedBox(height: 18),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}

/// 显示一个底部提示
void showCfstSnack(BuildContext context, String msg, {bool error = false}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        msg,
        maxLines: error ? 8 : 4,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 12.5, height: 1.45),
      ),
      duration: Duration(seconds: error ? 6 : 2),
      backgroundColor: error ? const Color(0xFFFDECEA) : CfstColors.surfaceAlt,
      margin: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

/// 显示一个可滚动、可复制的详情弹窗（用于长错误信息，如引擎诊断日志）
Future<void> showDetailDialog(
  BuildContext context, {
  required String title,
  required String content,
  bool isError = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: CfstColors.card,
      title: Row(
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            size: 20,
            color: isError ? CfstColors.danger : CfstColors.primarySoft,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(fontSize: 16, color: CfstColors.textPrimary),
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(ctx).size.height * 0.55,
        ),
        child: SingleChildScrollView(
          child: SelectableText(
            content,
            style: const TextStyle(
              fontSize: 12,
              height: 1.55,
              color: CfstColors.textSecondary,
              fontFamily: 'monospace',
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: content));
            Navigator.pop(ctx);
            showCfstSnack(context, '已复制到剪贴板');
          },
          child: const Text('复制', style: TextStyle(color: CfstColors.primarySoft)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('关闭', style: TextStyle(color: CfstColors.textTertiary)),
        ),
      ],
    ),
  );
}
