import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_state.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'home_page.dart';

/// 结果页：结果列表 + 排序切换 + 复制 / 导出 / 分享
class ResultsPage extends StatefulWidget {
  final AppState state;
  const ResultsPage({super.key, required this.state});

  @override
  State<ResultsPage> createState() => _ResultsPageState();
}

enum _SortBy { speed, delay, loss }

class _ResultsPageState extends State<ResultsPage> {
  _SortBy _sort = _SortBy.speed;

  AppState get s => widget.state;

  List<SpeedResult> get _sorted {
    final list = [...s.results];
    // 只测延迟时速度为 0，默认排序改用延迟
    final onlyDelay = s.params['dd'] == true;
    if (onlyDelay && _sort == _SortBy.speed) {
      list.sort((a, b) => a.delayMs.compareTo(b.delayMs));
      return list;
    }
    switch (_sort) {
      case _SortBy.speed:
        list.sort((a, b) => b.speedMBs.compareTo(a.speedMBs));
      case _SortBy.delay:
        list.sort((a, b) => a.delayMs.compareTo(b.delayMs));
      case _SortBy.loss:
        list.sort((a, b) => a.lossRate.compareTo(b.lossRate));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final list = _sorted;
        final running = s.isRunning;

        return Column(
          children: [
            // 顶部操作条
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      list.isEmpty ? '还没有结果' : '共 ${list.length} 条',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: CfstColors.textPrimary,
                      ),
                    ),
                  ),
                  _sortChip('按速度', _SortBy.speed),
                  const SizedBox(width: 6),
                  _sortChip('按延迟', _SortBy.delay),
                  const SizedBox(width: 6),
                  _sortChip('丢包', _SortBy.loss),
                ],
              ),
            ),
            if (running)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: LinearProgressIndicator(
                  minHeight: 2,
                  backgroundColor: const Color(0xFFF0E5D9),
                  valueColor: AlwaysStoppedAnimation(CfstColors.primary),
                ),
              ),
            Expanded(
              child: list.isEmpty
                  ? EmptyHint(
                      icon: Icons.speed_outlined,
                      title: running ? '测速进行中…' : '还没有结果',
                      subtitle: running
                          ? '完成延迟测速后会陆续出现可用 IP'
                          : '去首页点「开始测速」，即可用内置 Cloudflare 官方 IP 段测速。',
                      action: running
                          ? null
                          : CfstButton(
                              label: '去测速',
                              icon: Icons.play_arrow_rounded,
                              expand: false,
                              onPressed: () => s.goTab(0),
                            ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, i) {
                        final r = list[i];
                        return Dismissible(
                          key: ValueKey('${r.address}-$i'),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            decoration: BoxDecoration(
                              color: CfstColors.danger.withValues(alpha: 0.22),
                              borderRadius: BorderRadius.circular(CfstRadius.card),
                            ),
                            child: const Icon(Icons.copy_rounded,
                                color: CfstColors.danger, size: 20),
                          ),
                          onDismissed: (_) {
                            s.copyResult(r);
                            _copyToClipboard(r.copyLine);
                          },
                          child: ResultRow(result: r, state: s),
                        );
                      },
                    ),
            ),
            // 底部操作
            if (list.isNotEmpty)
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0x0DFFFFFF))),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: CfstGhostButton(
                        label: '复制全部',
                        icon: Icons.copy_all_rounded,
                        onPressed: () {
                          final text = list.map((e) => e.copyLine).join('\n');
                          _copyToClipboard(text, msg: '已复制 ${list.length} 条');
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: CfstButton(
                        label: '导出 CSV',
                        icon: Icons.ios_share_rounded,
                        onPressed: () => _export(context),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _sortChip(String label, _SortBy v) {
    final active = _sort == v;
    return GestureDetector(
      onTap: () => setState(() => _sort = v),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active
              ? CfstColors.primary.withValues(alpha: 0.18)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? CfstColors.primary.withValues(alpha: 0.6) : const Color(0xFF3A3B4A),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? CfstColors.primarySoft : CfstColors.textTertiary,
          ),
        ),
      ),
    );
  }

  void _copyToClipboard(String text, {String? msg}) {
    Clipboard.setData(ClipboardData(text: text));
    if (mounted) showCfstSnack(context, msg ?? '已复制到剪贴板');
  }

  Future<void> _export(BuildContext context) async {
    final text = s.buildCsv();
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      showCfstSnack(context, 'CSV 内容已复制到剪贴板（可粘贴保存为 .csv）');
    }
  }
}
