import 'dart:io';

/// 单个探测目标的结果
class ProbeResult {
  final String target;
  final bool ok;
  final int ms;
  final String? error;

  const ProbeResult(this.target, this.ok, this.ms, [this.error]);

  @override
  String toString() => ok ? '$target  连通 ${ms}ms' : '$target  失败 $ms ms $error';
}

/// 网络连通性自检
///
/// 测速全部失败时用来区分「引擎问题」和「网络问题」：
/// 直接用 Dart 的 Socket 连几个已知可用的 Cloudflare 边缘 IP，
/// 与测速引擎走同一套系统网络栈，结果能反映真实情况。
class NetDiag {
  NetDiag._();

  /// 常用的 Cloudflare 边缘 IP（来自官方网段内的实际在用地址）
  static const List<String> cfTargets = [
    '104.16.0.1',
    '104.16.1.1',
    '103.21.244.211',
    '172.64.0.1',
    '162.159.36.1',
    '1.1.1.1',
  ];

  /// 逐个探测，返回结果列表
  static Future<List<ProbeResult>> probeCloudflare({
    Duration timeout = const Duration(seconds: 4),
    int port = 443,
  }) async {
    final out = <ProbeResult>[];
    for (final t in cfTargets) {
      out.add(await _probe(t, port, timeout));
    }
    return out;
  }

  static Future<ProbeResult> _probe(String host, int port, Duration timeout) async {
    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(host, port, timeout: timeout);
      sw.stop();
      socket.destroy();
      return ProbeResult('$host:$port', true, sw.elapsedMilliseconds);
    } catch (e) {
      sw.stop();
      return ProbeResult('$host:$port', false, sw.elapsedMilliseconds, _short(e));
    }
  }

  static String _short(Object e) {
    final s = e.toString();
    if (s.contains('timed out')) return '(超时)';
    if (s.contains('Connection refused')) return '(连接被拒绝)';
    if (s.contains('Network is unreachable')) return '(网络不可达)';
    if (s.contains('Permission denied')) return '(无网络权限)';
    if (s.contains('No route to host')) return '(无路由)';
    if (s.length > 40) return s.substring(0, 40);
    return s;
  }

  /// 生成可读的诊断报告
  static String report(List<ProbeResult> results) {
    final ok = results.where((r) => r.ok).length;
    final b = StringBuffer()
      ..writeln('Cloudflare 443 端口连通性：$ok/${results.length} 成功');
    if (ok == 0) {
      b
        ..writeln()
        ..writeln('【全部失败】说明本机到 Cloudflare 的 TCP 连接被阻断了，')
        ..writeln('测速引擎拿到同样的网络环境，因此可用 IP 必然为 0。')
        ..writeln('请依次检查：')
        ..writeln('1. 系统设置 → 应用管理 → CFST 测速 → 流量使用情况，确认「移动数据」与「WLAN」都允许联网')
        ..writeln('2. 是否开了 VPN/代理（v2rayNG、Clash、Proton 等），全部关掉再试')
        ..writeln('3. 换到 WiFi 再试一次');
    } else if (ok < results.length) {
      b
        ..writeln()
        ..writeln('部分节点不通属正常（不同网段路由不同），但只要有部分连通，')
        ..writeln('测速就应该能出结果。若测速仍为 0，请把本页与运行日志一起反馈。');
    }
    b.writeln();
    for (final r in results) {
      b.writeln('· $r');
    }
    return b.toString();
  }
}
