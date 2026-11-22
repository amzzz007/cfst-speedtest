import 'package:flutter/material.dart';

import '../core/app_state.dart';
import '../core/ip_probe.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// 设置页：IP 数据源、网络信息、引擎日志、教程、关于
class SettingsPage extends StatelessWidget {
  final AppState state;
  const SettingsPage({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            const Text(
              '设置',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: CfstColors.textPrimary,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 16),

            _section('本机网络'),
            CfstCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _row('公网 IP', state.location.displayIp, mono: true,
                      onTap: () => _copy(context, state.location.ip)),
                  _divider(),
                  _row('归属地', state.location.shortCountry +
                      (state.location.city.isNotEmpty ? ' · ${state.location.city}' : '')),
                  _divider(),
                  _row('运营商', state.location.isp.isEmpty ? '—' : state.location.isp),
                  _divider(),
                  _row('网络类型', state.netType?.label ?? '未知'),
                  _divider(),
                  _row('内网 IP', state.localIpAddress ?? '—', mono: true),
                  if (state.location.hasCoords) ...[
                    _divider(),
                    _row(
                      '坐标',
                      '${state.location.lat.toStringAsFixed(2)}, ${state.location.lon.toStringAsFixed(2)}',
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: CfstButton(
                      label: state.ipLoading ? '探测中…' : '重新探测',
                      icon: Icons.refresh_rounded,
                      dense: true,
                      onPressed: state.ipLoading ? null : () => state.refreshIp(force: true),
                    ),
                  ),
                ],
              ),
            ),

            _section('IP 数据源'),
            CfstCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        state.useCustomIp ? '自定义 IP 列表' : '内置 CF 段',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: CfstColors.textPrimary,
                        ),
                      ),
                      const Spacer(),
                      if (state.useCustomIp)
                        TextButton(
                          onPressed: () => state.clearCustomIp(),
                          style: TextButton.styleFrom(
                            foregroundColor: CfstColors.textTertiary,
                            minimumSize: const Size(0, 30),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('切回内置', style: TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    state.useCustomIp
                        ? '共 ${state.customIpText.split('\n').where((e) => e.trim().isNotEmpty).length} 行'
                        : '内置 Cloudflare 官方 IPv4 段，每个 /24 随机取 1 个',
                    style: const TextStyle(fontSize: 11.5, color: CfstColors.textTertiary),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: CfstGhostButton(
                      label: '编辑 IP 列表',
                      icon: Icons.edit_note_rounded,
                      onPressed: () => _openIpEditor(context),
                    ),
                  ),
                ],
              ),
            ),

            _section('测速引擎'),
            CfstCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                children: [
                  _row('状态', state.engineReady ? '已就绪' : '未就绪'),
                  const SizedBox(height: 6),
                  if (!state.engineReady)
                    SizedBox(
                      width: double.infinity,
                      child: CfstGhostButton(
                        label: '重新检测引擎',
                        icon: Icons.refresh_rounded,
                        onPressed: () => state.retryEngine(),
                      ),
                    ),
                  _divider(),
                  _row('版本', 'v2.3.5-mod-3.6 (Go)'),
                  _divider(),
                  _row('参数项', '${25} 项全支持'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: CfstGhostButton(
                          label: '运行日志',
                          icon: Icons.terminal_rounded,
                          onPressed: () => _openLogs(context),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: CfstGhostButton(
                          label: '诊断详情',
                          icon: Icons.bug_report_outlined,
                          onPressed: () => showDetailDialog(
                            context,
                            title: '诊断信息',
                            content: _diagnostics(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: CfstGhostButton(
                          label: state.netDiagRunning ? '检测中…' : '网络自检',
                          icon: Icons.wifi_tethering_rounded,
                          onPressed: state.netDiagRunning
                              ? null
                              : () async {
                                  await state.runNetDiag();
                                  if (!context.mounted) return;
                                  await showDetailDialog(
                                    context,
                                    title: '网络连通性自检',
                                    content: state.netDiagReport ?? '（无结果）',
                                    isError: (state.netDiagReport ?? '').contains('全部失败'),
                                  );
                                },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            _section('帮助'),
            CfstCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  _navRow(Icons.menu_book_rounded, '3 分钟上手', () => _openGuide(context, _guideQuickStart)),
                  _divider(),
                  _navRow(Icons.tune_rounded, '参数说明', () => _openGuide(context, _guideParams)),
                  _divider(),
                  _navRow(Icons.help_outline_rounded, '常见问题排查', () => _openGuide(context, _guideFaq)),
                  _divider(),
                  _navRow(Icons.code_rounded, '复制格式详解', () => _openGuide(context, _guideCopy)),
                ],
              ),
            ),

            _section('关于'),
            CfstCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CFST 测速 · Flutter 版',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: CfstColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '引擎：CloudflareST v2.3.5-mod-3.6（masgzy 基于 XIU2/CloudflareSpeedTest 修改）\n'
                    '协议：GPL-3.0\n'
                    '本 App 是官方 Go 引擎的 Flutter GUI 封装，测速算法、IP 生成、过滤、排序与桌面版一致。',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.6,
                      color: CfstColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    '本软件仅用于网络测速与选路，Cloudflare CDN 明文禁止代理方式滥用，'
                    '请遵守服务条款，自行承担使用风险。',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.55,
                      color: CfstColors.warning,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(
                'v2.0.0 · Flutter 重构版',
                style: TextStyle(
                  fontSize: 11,
                  color: CfstColors.textTertiary.withValues(alpha: 0.6),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8, left: 2),
        child: Text(
          t,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: CfstColors.textTertiary,
            letterSpacing: 0.8,
          ),
        ),
      );

  Widget _divider() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 9),
        child: Divider(height: 1, color: Color(0x0DFFFFFF)),
      );

  Widget _row(String k, String v, {bool mono = false, VoidCallback? onTap}) => InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 78,
              child: Text(
                k,
                style: const TextStyle(fontSize: 13, color: CfstColors.textTertiary),
              ),
            ),
            Expanded(
              child: Text(
                v,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  color: CfstColors.textPrimary,
                  fontFeatures: mono ? const [FontFeature.tabularFigures()] : null,
                ),
              ),
            ),
          ],
        ),
      );

  Widget _navRow(IconData icon, String label, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 19, color: CfstColors.primarySoft),
              const SizedBox(width: 12),
              Text(
                label,
                style: const TextStyle(fontSize: 14, color: CfstColors.textPrimary),
              ),
              const Spacer(),
              const Icon(Icons.chevron_right, size: 18, color: CfstColors.textTertiary),
            ],
          ),
        ),
      );

  void _copy(BuildContext context, String t) {
    if (t.isEmpty) return;
    showCfstSnack(context, '已复制 $t');
  }

  // ===== 子页面 =====
  void _openIpEditor(BuildContext context) {
    final ctrl = TextEditingController(text: state.customIpText);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: CfstColors.surfaceAlt,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Text(
                    'IP 列表',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: CfstColors.textPrimary,
                    ),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '每行一个，# 之后是备注',
                      style: TextStyle(fontSize: 11.5, color: CfstColors.textTertiary),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: ctrl,
                  maxLines: null,
                  expands: true,
                  style: const TextStyle(fontSize: 13, color: CfstColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: '103.21.244.211:2087\n104.16.1.1\n172.64.0.0/24\n# 注释行会被跳过',
                    hintStyle: const TextStyle(fontSize: 12.5, color: CfstColors.textTertiary),
                    filled: true,
                    fillColor: CfstColors.fieldBg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Row(
                children: [
                  Expanded(
                    child: CfstGhostButton(
                      label: '取消',
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: CfstButton(
                      label: '保存',
                      onPressed: () {
                        state.setCustomIp(ctrl.text);
                        Navigator.pop(ctx);
                        showCfstSnack(context, '已保存自定义 IP');
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 汇总关键诊断信息，方便一键复制反馈
  String _diagnostics() {
    final b = StringBuffer()
      ..writeln('== CFST 诊断 ==')
      ..writeln('引擎状态: ${state.engineReady ? "就绪" : "未就绪"}')
      ..writeln('引擎版本: ${state.engineVersion}')
      ..writeln('公网 IP: ${state.location.displayIp}')
      ..writeln('归属地: ${state.location.shortCountry}')
      ..writeln('网络类型: ${state.netType?.label ?? "未知"}')
      ..writeln('内网 IP: ${state.localIpAddress ?? "-"}')
      ..writeln('参数: ${state.paramsSummary}')
      ..writeln()
      ..writeln('== 最近日志（${state.logs.length} 条）==');
    for (final l in state.logs.reversed.take(60)) {
      b.writeln(l);
    }
    return b.toString();
  }

  void _openLogs(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: CfstColors.surfaceAlt,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => ListenableBuilder(
        listenable: state,
        builder: (c, _) {
          final logs = state.logs.reversed.take(300).toList();
          return SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.6,
            child: Column(
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    '运行日志',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: CfstColors.textPrimary,
                    ),
                  ),
                ),
                Expanded(
                  child: logs.isEmpty
                      ? const Center(
                          child: Text(
                            '（暂无日志）',
                            style: TextStyle(fontSize: 13, color: CfstColors.textTertiary),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: logs.length,
                          itemBuilder: (c, i) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              logs[i],
                              style: const TextStyle(
                                fontSize: 11,
                                fontFamily: 'monospace',
                                color: CfstColors.textSecondary,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ),
                ),
                const SizedBox(height: 12),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openGuide(BuildContext context, _GuideContent content) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: CfstColors.bg,
          appBar: AppBar(
            backgroundColor: CfstColors.bg,
            elevation: 0,
            title: Text(
              content.title,
              style: const TextStyle(fontSize: 16, color: CfstColors.textPrimary),
            ),
            iconTheme: const IconThemeData(color: CfstColors.textPrimary),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              for (final section in content.sections) ...[
                Text(
                  section.$1,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: CfstColors.primarySoft,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  section.$2,
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.75,
                    color: CfstColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GuideContent {
  final String title;
  final List<(String, String)> sections;
  const _GuideContent(this.title, this.sections);
}

const _guideQuickStart = _GuideContent('3 分钟上手', [
  ('第 1 步：直接点「开始测速」', '默认用内置 Cloudflare 官方 IP 段（ip.txt），每个 /24 段随机取 1 个 IP，'
      'TCP 443 端口测延迟，取延迟最低的前 10 个逐个下载测速，按下载速度排序输出结果。手机 WiFi 下约 1~3 分钟。'),
  ('第 2 步：看结果', '平均延迟：越小越好，代表你到该 IP 的网络往返时间；\n'
      '下载速度：越大越好，代表实际速度上限（受你的带宽限制）；\n'
      '地区码：该 IP 由哪个 Cloudflare 机房应答（HKG 香港 / LAX 洛杉矶 / NRT 东京）；\n'
      '丢包：0 最好，>20% 基本不可用。'),
  ('第 3 步：复制', '点结果任意一行复制本行，形如 103.21.244.211:2087 #HKG优先[198ms]。'
      '「#」之后是备注，任何工具/脚本都只读 # 之前的 IP:端口。'),
  ('第 4 步：粘贴到你的工具里', '改 hosts / DNS 解析、写进代理客户端（v2ray、clash 等）的节点地址、'
      '写入路由器或软路由的 DDNS 脚本，或做反代加速。'),
]);

const _guideParams = _GuideContent('参数说明', [
  ('目标参数', '测速端口 -tp：延迟与下载测速使用的 TCP 端口。\n'
      '延迟测速地址 -url：仅 HTTPing 与 -getcolo 使用，必须是 CF 托管域名。\n'
      '下载测速地址 -durl：下载测速实际下载的文件，必须 CF 托管、能直接下载的大文件。\n'
      '使用 IPv6 -ipv6：改用内置 IPv6 段。'),
  ('测试参数', '延迟测速线程 -n：并发数，手机建议 50~300。\n'
      '延迟测速次数 -t：每 IP 测几次取平均。\n'
      '可用数量提前结束 -tn：找到这么多可用 IP 就提前结束延迟测速。\n'
      '下载测速数量 -dn / 时间 -dt：取延迟最低的前 N 个，每个最多测多少秒。\n'
      '测速模式 -httping：TCPing（默认，最快最省流量）或 HTTPing（能拿地区码）。\n'
      '匹配地区 -cfcolo：如 HKG,NRT,SIN。\n'
      '总测速 IP 数量 -qn：从 IP 段均匀采样，如 1000。'),
  ('过滤参数', '平均延迟上限 -tl：只保留低于该延迟的 IP。\n'
      '平均延迟下限 -tll：排除低得反常的假 IP。\n'
      '丢包率上限 -tlr：0 为不允许丢包，1.00 为不过滤。\n'
      '下载速度下限 -sl：达到该速度才保留。'),
  ('结果参数', '结果展示条数 -p：0 为全部显示。\n'
      '结果显示端口 -sp：结果里显示 IP:PORT。\n'
      '综合排序 -zs：按速度、延迟、丢包综合评分排序。'),
]);

const _guideFaq = _GuideContent('常见问题排查', [
  ('Q1：结果全是 0.00 MB/s', '下载测速地址失效（被 403/404 拦截）。打开「调试输出 -debug」再测，'
      '查看日志里的具体 HTTP 状态码，然后换 -durl（必须是 CF 托管的可下载大文件）。'),
  ('Q2：可用 IP 很少甚至 0 个', '手机正在走代理 → 先关掉，CFST 测速不走代理才准确；'
      '延迟条件太苛刻 → 调大 -tl（先设 9999 看真实分布）；丢包条件太严 → -tlr 先设 1.00；'
      '运营商在限制 → 降低线程 -n 到 50，加 -pi 100 再试。'),
  ('Q3：平均延迟特别低（0.xx ms）', '说明测速走了本地代理/回环，结果不可用。关掉代理/VPN 后重测。'),
  ('Q4：地区码全是 N/A', 'TCPing 模式本来就不产生 HTTP 请求。勾选「强制获取地区码 -getcolo」，'
      '或改用 HTTPing 模式（需 -url 为 CF 托管域名）。'),
  ('Q5：测速很慢 / 手机发烫', '降低 -n 到 50；用 -qn 限制总量；勾选 -dd 只测延迟。'),
  ('Q6：点开始后提示无法执行引擎', 'App 需要把引擎放到可执行位置。如果被系统安全策略拦截，'
      '请在系统设置里允许本 App 运行（关闭「禁止后台执行」类限制），或重启 App。'),
]);

const _guideCopy = _GuideContent('复制格式详解', [
  ('本 App 的复制格式', 'IP:端口 #备注[延迟]\n\n「IP:端口」是真正可用的部分，任何客户端/脚本只取 # 之前的内容；'
      '「#」之后全是备注，不参与任何解析，写中文、表情、时间都可以。'),
  ('支持的粘贴写法', '1. 完整格式：103.21.244.211:2087 #HKG优先[198ms]\n'
      '2. 只要 IP：104.16.1.1（用参数里的端口）\n'
      '3. 网段：172.64.0.0/24（每个 /24 随机取 1 个）\n'
      '4. 网段=数量：2606:4700::/48=1000（均匀采样）\n'
      '5. 带方括号的 IPv6：[2606:4700::1]:443\n'
      '6. 英文逗号分隔（原版 -ip 语法）\n'
      '7. 以空格分隔的行也会被识别'),
  ('规则', '每行一个；# 、// 与空白会截断；重复条目自动去重；'
      '无法识别的行会被忽略；只有注释的行会被跳过，不报错。'),
]);
