import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/ip_probe.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/header_gradient.dart';
import '../widgets/progress_ring.dart';
import '../widgets/world_map.dart';

/// 首页 —— 对应 HTML 版：标题「位置」+ 国家·IP 胶囊 + 世界地图 + 定位脉冲
/// + 「内核已加载」+ 测速卡片 + 探索区。
class HomePage extends StatefulWidget {
  final AppState state;
  const HomePage({super.key, required this.state});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Path>? _mapPaths;

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    WorldMapData.load().then((p) {
      if (mounted) setState(() => _mapPaths = p);
    });
    // 首帧后探测本机 IP
    WidgetsBinding.instance.addPostFrameCallback((_) => s.refreshIp());
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final loc = s.location;
        final p = s.progress;
        final running = p.phase == RunPhase.latency || p.phase == RunPhase.download ||
            p.phase == RunPhase.preparing;

        return SingleChildScrollView(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ===== 顶部：标题 + 胶囊 + 地图 =====
              SizedBox(
                height: 400,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Positioned.fill(child: SizedBox()),
                    // 地图
                    Positioned(
                      top: 96,
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: WorldMapView(
                        paths: _mapPaths,
                        pinLon: loc.hasCoords ? loc.lon : null,
                        pinLat: loc.hasCoords ? loc.lat : null,
                      ),
                    ),
                    // 顶部渐变 + 标题 + 胶囊
                    HeaderGradient(
                      height: 300,
                      title: '位置',
                      titleTop: 26,
                      capsuleTop: 72,
                      capsule: LocationPill(
                        country: s.ipLoading ? '定位中' : loc.shortCountry,
                        ip: s.ipLoading ? '···' : loc.displayIp,
                        loading: s.ipLoading,
                        onTap: () => s.refreshIp(force: true),
                      ),
                    ),
                  ],
                ),
              ),

              // ===== 内核已加载 =====
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                child: Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: s.engineReady ? CfstColors.mint : CfstColors.warning,
                        boxShadow: [
                          BoxShadow(
                            color: (s.engineReady ? CfstColors.mint : CfstColors.warning)
                                .withValues(alpha: 0.6),
                            blurRadius: 8,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      s.engineReady ? '内核已加载 · ${s.engineVersion}' : '内核未就绪',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.3,
                        color: CfstColors.textSecondary,
                      ),
                    ),
                    const Spacer(),
                    if (s.netType != null)
                      CfstChip(
                        label: s.netType!.label,
                        color: CfstColors.mint,
                      ),
                    if (s.isVpn) ...[
                      const SizedBox(width: 6),
                      const CfstChip(
                        label: 'VPN/代理',
                        color: CfstColors.warning,
                      ),
                    ],
                  ],
                ),
              ),

              // ===== 测速卡片 =====
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _SpeedCard(state: s, running: running),
              ),

              // ===== 最近结果 =====
              if (s.results.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SectionTitle('最近结果', action: '查看全部', onAction: () => s.goTab(1)),
                      for (final r in s.results.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: ResultRow(result: r, state: s),
                        ),
                    ],
                  ),
                ),

              // ===== 探索 =====
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                child: Row(
                  children: [
                    const Text(
                      '探索',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: CfstColors.textPrimary,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'IP 输入 · 参数 · 结果',
                      style: TextStyle(
                        fontSize: 13,
                        color: CfstColors.textTertiary.withValues(alpha: 0.55),
                        letterSpacing: 1.2,
                      ),
                    ),
                    const Spacer(),
                    Icon(Icons.chevron_right,
                        size: 18, color: CfstColors.textTertiary.withValues(alpha: 0.6)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}

class _SpeedCard extends StatelessWidget {
  final AppState state;
  final bool running;
  const _SpeedCard({required this.state, required this.running});

  @override
  Widget build(BuildContext context) {
    final p = state.progress;
    final s = state;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [CfstColors.cardTop, CfstColors.card],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0x12FFFFFF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              // 闪电图标
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: CfstColors.mint,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: CfstColors.mint.withValues(alpha: 0.28),
                      blurRadius: 11,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: const Icon(Icons.bolt, size: 24, color: Color(0xFF10131A)),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '网络测速',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: CfstColors.textPrimary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${s.paramsSummary}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: CfstColors.textTertiary,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              // 实时速度
              if (running)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      p.currentSpeed.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: CfstColors.primarySoft,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Text(
                      'MB/s 实时',
                      style: TextStyle(fontSize: 10, color: CfstColors.textTertiary),
                    ),
                  ],
                )
              else
                InkWell(
                  onTap: () => s.goTab(2),
                  borderRadius: BorderRadius.circular(8),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(Icons.info_outline,
                        size: 22, color: CfstColors.textTertiary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          // 进度环 / 空闲态
          if (running || p.phase == RunPhase.done || p.phase == RunPhase.stopped)
            Row(
              children: [
                ProgressRing(
                  ratio: p.ratio,
                  size: 128,
                  running: running,
                  centerTop: running ? '${(p.ratio * 100).round()}%' : '完成',
                  centerMid: p.phase == RunPhase.download
                      ? '下载测速 ${p.done}/${p.total > 0 ? p.total : s.downloadTotal}'
                      : '延迟测速 ${p.done}/${p.total}',
                  centerBottom: '用时 ${_fmtDur(p.elapsed)}',
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _kv('可用', '${p.usable}', CfstColors.mint),
                      const SizedBox(height: 10),
                      _kv('阶段', p.phase.label, CfstColors.primarySoft),
                      const SizedBox(height: 10),
                      _kv('已测', '${p.done}', CfstColors.textPrimary),
                    ],
                  ),
                ),
              ],
            ),
          // 进度消息（引擎提示、0 结果诊断等）
          if (p.message.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: (p.phase == RunPhase.error
                        ? CfstColors.danger
                        : CfstColors.primary)
                    .withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                p.message,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.5,
                  color: p.phase == RunPhase.error
                      ? CfstColors.danger
                      : CfstColors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          // 按钮
          Row(
            children: [
              Expanded(
                flex: 2,
                child: CfstButton(
                  label: running ? '测速中…' : '开始测速',
                  icon: running ? null : Icons.play_arrow_rounded,
                  onPressed: running
                      ? null
                      : () async {
                          await s.startTest();
                          if (!context.mounted) return;
                          final err = s.lastError;
                          if (err != null) {
                            s.lastError = null;
                            // 引擎错误往往包含完整命令行与诊断日志，用可滚动弹窗展示
                            await showDetailDialog(
                              context,
                              title: '引擎启动失败',
                              content: err,
                              isError: true,
                            );
                          }
                        },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CfstGhostButton(
                  label: '停止',
                  onPressed: running ? () => s.stopTest() : null,
                  danger: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _kv(String k, String v, Color c) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 12, color: CfstColors.textTertiary)),
          Text(
            v,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: c,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      );

  static String _fmtDur(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final sec = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$sec';
  }
}

/// 一行结果（首页/结果页共用）
class ResultRow extends StatelessWidget {
  final SpeedResult result;
  final AppState state;
  final bool showSpeed;

  const ResultRow({
    super.key,
    required this.result,
    required this.state,
    this.showSpeed = true,
  });

  @override
  Widget build(BuildContext context) {
    final colo = result.colo == 'N/A' ? null : result.colo;
    return CfstCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () {
        state.copyResult(result);
      },
      child: Row(
        children: [
          // 左侧强调条
          Container(
            width: 3,
            height: 36,
            decoration: BoxDecoration(
              color: CfstColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.address,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: CfstColors.textPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '#${colo ?? 'N/A'} · ${result.delayMs.toStringAsFixed(0)} ms · 丢包 ${(result.lossRate * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: CfstColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          if (showSpeed)
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  result.speedMBs.toStringAsFixed(2),
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: CfstColors.mint,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const Text(
                  'MB/s',
                  style: TextStyle(fontSize: 9.5, color: CfstColors.textTertiary),
                ),
              ],
            ),
          if (colo != null) ...[
            const SizedBox(width: 10),
            CfstChip(label: colo, color: CfstColors.primarySoft, outlined: true),
          ],
        ],
      ),
    );
  }
}
