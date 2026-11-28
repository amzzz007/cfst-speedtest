import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle, Clipboard, ClipboardData;
import 'prefs.dart';

import 'colo_regions.dart';
import 'engine.dart';
import 'ip_probe.dart';
import 'models.dart';
import 'net_diag.dart';
import '../widgets/world_map.dart';
import 'params.dart';
import 'repo_link.dart';

/// 全局应用状态（单例 + ChangeNotifier）
class AppState extends ChangeNotifier {
  static final AppState instance = AppState._();
  AppState._();

  // ===== 位置 / 网络 =====
  IpLocation location = IpLocation.empty();
  NetType? netType;
  bool isVpn = false;
  String? localIpAddress;
  bool ipLoading = false;
  String? ipError;

  // ===== 参数 =====
  CfstParams params = CfstParams();

  // ===== IP 输入 =====
  String customIpText = '';
  bool useCustomIp = false;
  String builtinIpv4 = '';
  String builtinIpv6 = '';

  // ===== 测速引擎 =====
  final CfstEngine engine = CfstEngine();
  bool engineReady = false;
  String engineVersion = 'cfst';
  RunProgress progress = const RunProgress();
  final List<SpeedResult> results = [];
  final List<String> logs = [];

  int downloadTotal = 10;

  // ===== 导航 =====
  int tabIndex = 0;

  late Prefs _prefs;

  Future<void> init() async {
    _prefs = await Prefs.open();
    params = CfstParams.decode(_prefs.getString('cfst_params'));
    customIpText = _prefs.getString('cfst_ip_text') ?? '';
    useCustomIp = customIpText.trim().isNotEmpty;
    downloadTotal = (params['dn'] as int?) ?? 10;

    // 首次启动 → 准备展示 Star 引导
    starPromptPending = (_prefs.getString(RepoLink.prefKey) ?? '') != '1';

    _bindEngine();

    // 加载内置 IP 段
    builtinIpv4 = await _loadAsset('assets/data/ip.txt');
    builtinIpv6 = await _loadAsset('assets/data/ipv6.txt');

    notifyListeners();

    // 引擎自检与 IP 探测都放后台，不阻塞首屏
    unawaited(_checkEngine());
    unawaited(refreshIp());
  }

  bool _engineChecked = false;

  /// 后台检查引擎是否可执行（不阻塞启动）
  Future<void> _checkEngine() async {
    if (_engineChecked) return;
    _engineChecked = true;
    try {
      final bin = await engine.resolveBinary();
      engineReady = true;
      engineVersion = engine.engineVersionLine ?? 'cfst';
      _addLog('引擎就绪：$bin');
    } catch (e) {
      engineReady = false;
      _addLog('引擎不可用：$e');
    }
    notifyListeners();
  }

  /// 手动重试引擎检查（设置页可调用）
  Future<void> retryEngine() async {
    _engineChecked = false;
    await _checkEngine();
  }

  Future<String> _loadAsset(String p) async {
    try {
      return await rootBundle.loadString(p);
    } catch (_) {
      return '';
    }
  }

  void _bindEngine() {
    engine.onProgress = (p) {
      // 只在界面可见字段真正变化时重建，避免每 100ms 无意义刷新
      final changed = p.phase != progress.phase ||
          p.done != progress.done ||
          p.total != progress.total ||
          p.usable != progress.usable ||
          p.currentSpeed != progress.currentSpeed ||
          p.message != progress.message;
      progress = p;
      if (p.phase == RunPhase.download && p.total > 0) downloadTotal = p.total;
      if (changed) notifyListeners();
    };
    engine.onLog = (line) {
      // 日志逐行 notifyListeners 会让整个界面反复重建（地图/列表），是卡顿主因。
      // 改为节流：最多每 500ms 通知一次，既保证日志面板实时刷新，又不拖累主界面。
      _addLog(line);
      _logDirty = true;
      _logNotifyThrottle ??= Timer(const Duration(milliseconds: 500), () {
        _logNotifyThrottle = null;
        if (_logDirty) {
          _logDirty = false;
          notifyListeners();
        }
      });
    };
    engine.onResults = (r) {
      results
        ..clear()
        ..addAll(r);
      notifyListeners();
      // 只有在「跑完但没结果」时才做网络自检；
      // 用户主动停止导致的空结果不应误报成网络问题
      final finishedNaturally = progress.phase == RunPhase.done;
      if (r.isEmpty && finishedNaturally && !_userStopped) {
        unawaited(runNetDiag());
      }
    };
  }

  bool _logDirty = false;
  Timer? _logNotifyThrottle;

  /// 清空日志脏标记（日志面板消费后调用）
  void markLogClean() => _logDirty = false;

  void _addLog(String line) {
    logs.add(line);
    if (logs.length > 800) logs.removeRange(0, logs.length - 800);
  }

  // ===== 本机 IP 探测 =====
  Future<void> refreshIp({bool force = false}) async {
    if (ipLoading) return;
    ipLoading = true;
    ipError = null;
    notifyListeners();

    try {
      final loc = await IpProbe.instance.probe(forceRefresh: force);
      location = loc;
      netType = await IpProbe.instance.netType();
      isVpn = netType == NetType.vpn;
      localIpAddress = await IpProbe.instance.localIp();
    } catch (e) {
      ipError = e.toString();
      // 兜底：至少拿到内网地址与网络类型
      netType = await IpProbe.instance.netType();
      isVpn = netType == NetType.vpn;
      localIpAddress = await IpProbe.instance.localIp();
      if (localIpAddress != null && location.ip.isEmpty) {
        location = IpLocation(ip: localIpAddress!, country: '内网');
      }
    } finally {
      ipLoading = false;
      notifyListeners();
    }
  }

  // ===== 参数 =====
  void setParam(String key, dynamic value) {
    params.set(key, value);
    if (key == 'dn') downloadTotal = value as int;
    _prefs.setString('cfst_params', params.encode());
    notifyListeners();
  }

  /// 单项恢复默认
  void resetParam(String key) {
    params.resetOne(key);
    if (key == 'dn') downloadTotal = (params['dn'] as int?) ?? 10;
    _prefs.setString('cfst_params', params.encode());
    notifyListeners();
  }

  void resetParams() {
    params.resetAll();
    // 与 resetParam 保持一致：恢复默认后 downloadTotal 也要跟着复位，
    // 否则界面上的下载进度分母会停留在旧值
    downloadTotal = (params['dn'] as int?) ?? 10;
    _prefs.setString('cfst_params', params.encode());
    notifyListeners();
  }

  // ===== IP 输入 =====
  void setCustomIp(String text) {
    customIpText = text;
    useCustomIp = text.trim().isNotEmpty;
    _prefs.setString('cfst_ip_text', text);
    notifyListeners();
  }

  void clearCustomIp() {
    customIpText = '';
    useCustomIp = false;
    _prefs.remove('cfst_ip_text');
    notifyListeners();
  }

  String get paramsSummary {
    final p = params;
    final ports = p.selectedPorts;
    final portText = ports.length > 1
        ? '${ports.length} 个端口'
        : '端口 ${ports.first}';
    return '$portText · ${p.modeName} · 线程 ${p['n']} · ${p['t']} 次';
  }

  // ===== 测速控制 =====
  bool get isRunning =>
      engine.isRunning ||
      progress.phase == RunPhase.latency ||
      progress.phase == RunPhase.download;

  Future<void> startTest() async {
    if (isRunning) return;
    results.clear();
    _userStopped = false; // 新一轮测速，复位停止标记
    testStarted = true; // 地图切到全球总览
    progress = const RunProgress(phase: RunPhase.preparing, message: '准备中…');
    notifyListeners();

    try {
      await engine.start(
        params: params,
        ipText: useCustomIp ? customIpText : '',
        builtinIpv4: builtinIpv4,
        builtinIpv6: builtinIpv6,
      );
    } catch (e) {
      progress = RunProgress(phase: RunPhase.error, message: '$e');
      _addLog('启动失败：$e');
      lastError = '$e';
      notifyListeners();
    }
  }

  /// 用户是否主动停止过（用于区分"跑完没结果"和"中途停止"）
  bool _userStopped = false;

  Future<void> stopTest() async {
    _userStopped = true;
    await engine.stop();
  }

  // ===== 复制 / 导出 =====
  /// 复制单条结果到剪贴板。
  ///
  /// 此前只记录 lastCopied 而没有真正写剪贴板，导致点结果行"没反应"。
  void copyResult(SpeedResult r) {
    lastCopied = r.copyLine;
    Clipboard.setData(ClipboardData(text: r.copyLine));
    notifyListeners();
  }

  String? lastCopied;
  /// 最近一次错误（供界面提示）
  String? lastError;

  /// 最近一次网络自检报告（0 结果时自动生成）
  String? netDiagReport;
  bool netDiagRunning = false;

  /// 跑一次网络连通性自检
  Future<void> runNetDiag() async {
    if (netDiagRunning) return;
    netDiagRunning = true;
    notifyListeners();
    try {
      final results = await NetDiag.probeCloudflare();
      netDiagReport = NetDiag.report(results);
      for (final r in results) {
        _addLog('网络自检 $r');
      }
    } catch (e) {
      netDiagReport = '网络自检失败：$e';
    } finally {
      netDiagRunning = false;
      notifyListeners();
    }
  }

  /// 测速是否已开始过（用于切换地图为「全球总览」）
  bool testStarted = false;

  /// 是否需要在首屏引导用户去点 Star（仅首次启动为 true）
  bool starPromptPending = false;

  /// 标记 Star 弹窗已展示，之后不再弹
  Future<void> markStarPromptShown() async {
    starPromptPending = false;
    await _prefs.setString(RepoLink.prefKey, '1');
  }

  /// 按机场三字码聚合的命中统计，用于地图打点
  List<RegionHit> get regionHits {
    final counts = <String, int>{};
    for (final r in results) {
      final code = r.colo.trim().toUpperCase();
      if (code.isEmpty || code == 'N/A') continue;
      if (lookupColo(code) == null) continue;
      counts[code] = (counts[code] ?? 0) + 1;
    }
    final hits = <RegionHit>[];
    counts.forEach((code, n) {
      final reg = lookupColo(code);
      if (reg == null) return;
      final country = reg.mapCountry;
      hits.add(RegionHit(
        code: code,
        label: reg.nameZh,
        lon: reg.lon,
        lat: reg.lat,
        count: n,
        countries: country.isEmpty ? const [] : [country],
      ));
    });
    // 数量多的排后面，绘制时叠在上层
    hits.sort((a, b) => a.count.compareTo(b.count));
    return hits;
  }

  String buildCopyText({int limit = 0}) {
    final list = limit > 0 ? results.take(limit) : results;
    return list.map((e) => e.copyLine).join('\n');
  }

  String buildCsv() {
    final buf = StringBuffer();
    buf.writeln('IP 地址,端口,已发送,已接收,丢包率,平均延迟,下载速度(MB/s),地区码');
    for (final r in results) {
      buf.writeln([
        r.ip,
        r.port,
        r.sended,
        r.received,
        r.lossRate.toStringAsFixed(2),
        r.delayMs.toStringAsFixed(2),
        r.speedMBs.toStringAsFixed(2),
        r.colo,
      ].join(','));
    }
    return buf.toString();
  }

  String buildTxt() => results.map((e) => e.txtLine).join('\n');

  // ===== 导航 =====
  void goTab(int i) {
    tabIndex = i;
    notifyListeners();
  }

  // ===== 数字格式化 =====
  static String num(int v) {
    final s = v.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }
}
