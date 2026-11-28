import 'package:flutter/material.dart';

import '../core/repo_link.dart';
import '../core/theme.dart';
import 'common.dart';

/// 首次启动的 Star 引导弹窗
///
/// 在用户第一次进入 App 时展示一次，引导去仓库点 Star。
/// 关闭后写入偏好，不再重复弹出。
class StarPrompt {
  StarPrompt._();

  /// 展示弹窗（调用方负责判断是否首次）
  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const _StarDialog(),
    );
  }
}

class _StarDialog extends StatelessWidget {
  const _StarDialog();

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: CfstColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 图标
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                color: CfstColors.primaryTint,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(
                Icons.star_rounded,
                size: 36,
                color: CfstColors.primaryDeep,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              '喜欢这个工具吗？',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: CfstColors.textPrimary,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'CFST 测速完全免费、无广告、开源。\n'
              '如果它帮你找到了更快的节点，\n'
              '去仓库点个 Star 就是最好的支持。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.65,
                color: CfstColors.textSecondary.withValues(alpha: 0.95),
              ),
            ),
            const SizedBox(height: 20),
            // 主按钮：去点 Star
            SizedBox(
              width: double.infinity,
              child: CfstButton(
                label: '去仓库点 Star',
                icon: Icons.open_in_new_rounded,
                onPressed: () async {
                  final ok = await RepoLink.open(RepoLink.repoUrl);
                  if (!ok) await RepoLink.copyUrl();
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                  showCfstSnack(
                    context,
                    ok ? '已在浏览器中打开仓库' : '无法打开浏览器，地址已复制到剪贴板',
                    error: !ok,
                  );
                },
              ),
            ),
            const SizedBox(height: 6),
            // 次按钮：以后再说
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(
                foregroundColor: CfstColors.textTertiary,
                minimumSize: const Size(0, 38),
              ),
              child: const Text('以后再说', style: TextStyle(fontSize: 13)),
            ),
            Text(
              RepoLink.repoUrl.replaceFirst('https://', ''),
              style: TextStyle(
                fontSize: 10,
                color: CfstColors.textTertiary.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
