import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/ip_probe.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/flag_badge.dart';
import '../widgets/header_gradient.dart';
import '../widgets/progress_ring.dart';
import '../widgets/world_map.dart';

/// 首页
///
/// 结构：
///   顶部地图区（浅橙渐变 + 国家·IP 胶囊 + 墨卡托世界地图 + 地区热度）
///   测速卡片（进度环 / 开始·停止）
///   结果列表（测速完成后展开，按速度排序，默认前 10 条）
///
/// 测速全部完成后，地图区会自动上收折叠，把空间让给结果列表；
/// 想再看地图可以点击顶部把手，或下拉展开。
class HomePage extends StatefulWidget {
  final AppState state;
  const HomePage({super.key, required this.state});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  AppState get s => widget.state;

  /// 地图区是否折叠（测速完成后自动设为 true）
  bool _mapCollapsed = false;

  /// 用户手动展开时，本轮锁定不再自动折叠
  bool _userOverrodeCollapse = false;

  /// 上一帧是否处于结束态（用于检测"新一轮测速开始"）
  bool _lastPhaseWasTerminal = false;

  late final AnimationController _collapseAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 0,
  );

  /// 结果列表默认展示条数
  int _visibleCount = 10;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => s.refreshIp());
    _collapseAnim.addStatusListener((st) {
      if (st == AnimationStatus.completed || st == AnimationStatus.dismissed) {
        if (mounted) setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _collapseAnim.dispose();
    super.dispose();
  }

  void _setCollapsed(bool collapsed, {bool byUser = false}) {
    if (byUser) _userOverrodeCollapse = true;
    if (_mapCollapsed == collapsed) return;
    setState(() => _mapCollapsed = collapsed);
    if (collapsed) {
      _collapseAnim.forward();
    } else {
      _collapseAnim.reverse();
    }
  }

  /// 测速刚完成：自动收起地图
  /// 是否已排过自动折叠（避免 build 每帧都排一次回调）
  bool _collapseScheduled = false;

  void _maybeAutoCollapse(RunPhase phase) {
    if (phase != RunPhase.done) return;
    if (_mapCollapsed || _userOverrodeCollapse || _collapseScheduled) return;
    if (s.results.isEmpty) return;
    _collapseScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _collapseScheduled = false;
      if (mounted && !_mapCollapsed && !_userOverrodeCollapse) {
        _setCollapsed(true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final loc = s.location;
        final p = s.progress;
        final running = p.phase == RunPhase.latency ||
            p.phase == RunPhase.download ||
            p.phase == RunPhase.preparing;

        // 新一轮测速开始：重置手动展开标记，恢复自动折叠行为
        if (p.phase == RunPhase.preparing || p.phase == RunPhase.latency) {
          if (_userOverrodeCollapse && _lastPhaseWasTerminal) {
            _userOverrodeCollapse = false;
          }
        }
        _lastPhaseWasTerminal =
            p.phase == RunPhase.done || p.phase == RunPhase.stopped || p.phase == RunPhase.error;
        _maybeAutoCollapse(p.phase);

        // 地图区高度按屏宽自适应。
        // 世界图是正方形且「铺满宽度」，容器越接近正方形，可见纬度越完整。
        // 取屏宽的 0.95 倍，兼顾「看到完整南北极」与「不占用过多首屏」。
        final screenW = MediaQuery.sizeOf(context).width;
        final expandedHeight = (screenW * 0.95).clamp(300.0, 520.0);
        final collapsedHeight = 64.0;
        final mapHeight = _mapCollapsed ? collapsedHeight : expandedHeight;

        return RefreshIndicator(
          color: CfstColors.primary,
          // 下拉只是临时展开；下一轮测速完成仍应自动折叠，
          // 因此这里不置 _userOverrodeCollapse
          onRefresh: () async => _setCollapsed(false),
          child: ListView(
            padding: EdgeInsets.zero,
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              // ===== 地图区（可折叠）=====
              AnimatedContainer(
                duration: const Duration(milliseconds: 520),
                curve: Curves.easeInOutCubic,
                height: mapHeight,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // 地图占满整块，标题与胶囊浮在其上（不再用大幅渐变遮盖地图）
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: expandedHeight,
                      child: RepaintBoundary(
                        child: WorldMapView(
                          selfLon: loc.hasCoords ? loc.lon : null,
                          selfLat: loc.hasCoords ? loc.lat : null,
                          hits: s.regionHits,
                          globalView: s.testStarted,
                        ),
                      ),
                    ),
                    // 顶部细窄的标题条（半透明，仅压住最上面一小条，不遮地图）
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: _MapTopBar(
                        title: '位置',
                        capsule: LocationPill(
                          country: s.ipLoading ? '定位中' : loc.shortCountry,
                          ip: s.ipLoading ? '···' : loc.displayIp,
                          loading: s.ipLoading,
                          onTap: () => s.refreshIp(force: true),
                        ),
                      ),
                    ),
                    // 折叠时盖一层页面底色，隐藏地图内容
                    if (_mapCollapsed)
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: collapsedHeight,
                        child: ColoredBox(color: CfstColors.bg),
                      ),
                    // 折叠把手（始终显示，点击切换）
                    Positioned(
                      top: _mapCollapsed ? 8 : expandedHeight - 44,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: _MapHandle(
                          collapsed: _mapCollapsed,
                          summary: _mapCollapsed
                              ? (s.results.isEmpty
                                  ? '展开地图'
                                  : '${s.regionHits.length} 个地区 · ${s.results.length} 个 IP · 展开地图')
                              : '收起地图',
                          onTap: () => _setCollapsed(!_mapCollapsed, byUser: true),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ===== 内核状态条 =====
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: s.engineReady ? CfstColors.mint : CfstColors.warning,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        s.engineReady ? '引擎就绪 · ${s.engineVersion}' : '引擎未就绪',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: CfstColors.textSecondary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (s.netType != null)
                      CfstChip(label: s.netType!.label, color: CfstColors.mint),
                  ],
                ),
              ),

              // ===== 测速卡片 =====
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _SpeedCard(state: s, running: running),
              ),

              // ===== 结果列表 =====
              if (s.results.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: _ResultSection(
                    state: s,
                    visibleCount: _visibleCount,
                    onShowMore: (n) => setState(() => _visibleCount = n),
                  ),
                ),

              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}

/// 地图顶部条：标题 + 定位胶囊，压在图上只占很窄一条
class _MapTopBar extends StatelessWidget {
  final String title;
  final Widget capsule;

  const _MapTopBar({required this.title, required this.capsule});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
          child: Row(
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.2,
                  color: CfstColors.textPrimary,
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
        capsule,
        const SizedBox(height: 6),
      ],
    );
  }
}

/// 地图折叠把手
class _MapHandle extends StatelessWidget {
  final bool collapsed;
  final String summary;
  final VoidCallback onTap;

  const _MapHandle({
    required this.collapsed,
    required this.summary,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0x22E8823A)),
          boxShadow: [
            BoxShadow(
              color: const Color(0x148A6A4A),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              collapsed ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_up_rounded,
              size: 18,
              color: CfstColors.primarySoft,
            ),
            const SizedBox(width: 4),
            Text(
              summary,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: CfstColors.primarySoft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 测速卡片
class _SpeedCard extends StatelessWidget {
  final AppState state;
  final bool running;
  const _SpeedCard({required this.state, required this.running});

  @override
  Widget build(BuildContext context) {
    final p = state.progress;
    final s = state;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [CfstColors.cardTop, CfstColors.card],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x148A6A4A)),
        boxShadow: [
          BoxShadow(
            color: const Color(0x148A6A4A),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: CfstColors.primaryTint,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.bolt_rounded,
                    size: 22, color: CfstColors.primaryDeep),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '网络测速',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: CfstColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      s.paramsSummary,
                      style: const TextStyle(
                        fontSize: 11,
                        color: CfstColors.textTertiary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (running)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      p.currentSpeed.toStringAsFixed(1),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: CfstColors.primarySoft,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Text('MB/s',
                        style: TextStyle(fontSize: 9.5, color: CfstColors.textTertiary)),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (running || p.phase == RunPhase.done || p.phase == RunPhase.stopped)
            Row(
              children: [
                RepaintBoundary(
                  child: ProgressRing(
                  ratio: p.ratio,
                  size: 120,
                  running: running,
                  centerTop: running ? '${(p.ratio * 100).round()}%' : '完成',
                  centerMid: p.phase == RunPhase.download
                      ? '下载 ${p.done}/${p.total > 0 ? p.total : s.downloadTotal}'
                      : '延迟 ${p.done}/${p.total}',
                  centerBottom: '用时 ${_fmtDur(p.elapsed)}',
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _kv('可用', '${p.usable}', CfstColors.mint),
                      const SizedBox(height: 9),
                      _kv('阶段', p.phase.label, CfstColors.primarySoft),
                      const SizedBox(height: 9),
                      _kv('已测', '${p.done}', CfstColors.textPrimary),
                    ],
                  ),
                ),
              ],
            ),
          if (p.message.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: (p.phase == RunPhase.error ? CfstColors.danger : CfstColors.primary)
                    .withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                p.message,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: p.phase == RunPhase.error
                      ? CfstColors.danger
                      : CfstColors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: 13),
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
          Text(k, style: const TextStyle(fontSize: 11.5, color: CfstColors.textTertiary)),
          Flexible(
            child: Text(
              v,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: c,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      );

  static String _fmtDur(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }
}

/// 结果区：按速度排序，默认前 10 条，可展开更多
class _ResultSection extends StatelessWidget {
  final AppState state;
  final int visibleCount;
  final ValueChanged<int> onShowMore;

  const _ResultSection({
    required this.state,
    required this.visibleCount,
    required this.onShowMore,
  });

  @override
  Widget build(BuildContext context) {
    // 只测延迟（-dd）时速度恒为 0，按速度排序没有意义 → 改按延迟升序
    final onlyDelay = state.params['dd'] == true;
    final sorted = [...state.results]..sort(
        onlyDelay
            ? (a, b) => a.delayMs.compareTo(b.delayMs)
            : (a, b) => b.speedMBs.compareTo(a.speedMBs),
      );
    final shown = sorted.take(visibleCount).toList();
    final hasMore = sorted.length > visibleCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          '测速结果',
          action: hasMore ? '显示全部 ${sorted.length} 个' : null,
          onAction: hasMore ? () => onShowMore(sorted.length) : null,
        ),
        for (final r in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ResultRow(result: r, state: state),
          ),
        if (hasMore)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Center(
              child: TextButton(
                onPressed: () => onShowMore(visibleCount + 10),
                style: TextButton.styleFrom(
                  foregroundColor: CfstColors.primarySoft,
                  textStyle: const TextStyle(fontSize: 12.5),
                ),
                child: Text('再显示 10 个（还有 ${sorted.length - visibleCount} 个）'),
              ),
            ),
          ),
      ],
    );
  }
}

/// 一行结果：IP + 地区码 + 半透明国旗背景 + 速度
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
    // 只测延迟模式下速度恒为 0，主数值改为显示延迟
    final onlyDelay = state.params['dd'] == true;

    return CfstCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: () {
        state.copyResult(result);
        showCfstSnack(context, '已复制 ${result.copyLine}');
      },
      child: Row(
        children: [
          // 左侧强调条
          Container(
            width: 3,
            height: 34,
            decoration: BoxDecoration(
              color: CfstColors.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.address,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: CfstColors.textPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  onlyDelay
                      ? '丢包 ${(result.lossRate * 100).toStringAsFixed(0)}%'
                      : '${result.delayMs.toStringAsFixed(0)} ms · 丢包 ${(result.lossRate * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: CfstColors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
          if (showSpeed) ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  onlyDelay
                      ? result.delayMs.toStringAsFixed(0)
                      : result.speedMBs.toStringAsFixed(2),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: onlyDelay ? CfstColors.primaryDeep : CfstColors.mint,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  onlyDelay ? 'ms' : 'MB/s',
                  style: const TextStyle(fontSize: 9, color: CfstColors.textTertiary),
                ),
              ],
            ),
            const SizedBox(width: 10),
          ],
          // 地区码徽标（内含半透明国旗背景）
          if (colo != null) FlagBadge(code: colo),
        ],
      ),
    );
  }
}
