/// 一条测速结果（对应 cfst result.csv 的一行）
class SpeedResult {
  final String ip;
  final int port;
  final int sended;
  final int received;
  final double lossRate;
  final double delayMs;
  final double speedMBs;
  final String colo;
  final String note;

  const SpeedResult({
    required this.ip,
    required this.port,
    required this.sended,
    required this.received,
    required this.lossRate,
    required this.delayMs,
    required this.speedMBs,
    required this.colo,
    this.note = '',
  });

  /// 显示用的 IP:PORT
  String get address => port > 0 ? '$ip:$port' : ip;

  /// 复制格式：`IP:PORT #备注[延迟]`（与旧版 App 一致，`#` 之后为注释）
  String get copyLine {
    final n = note.isNotEmpty ? note : (colo != 'N/A' ? '#$colo优先[${delayMs.round()}ms]' : '');
    return n.isEmpty ? address : '$address $n';
  }

  SpeedResult copyWith({String? note}) => SpeedResult(
        ip: ip,
        port: port,
        sended: sended,
        received: received,
        lossRate: lossRate,
        delayMs: delayMs,
        speedMBs: speedMBs,
        colo: colo,
        note: note ?? this.note,
      );

  /// 解析 CSV 行：IP 地址,已发送,已接收,丢包率,平均延迟,下载速度(MB/s),地区码
  static SpeedResult? fromCsvCells(List<String> cells) {
    if (cells.length < 7) return null;
    final addr = cells[0].trim();
    if (addr.isEmpty) return null;

    var host = addr;
    var port = 0;
    if (host.startsWith('[')) {
      // [::1]:443
      final end = host.indexOf(']');
      if (end > 0) {
        final rest = host.substring(end + 1);
        host = host.substring(1, end);
        if (rest.startsWith(':')) {
          port = int.tryParse(rest.substring(1)) ?? 0;
        }
      }
    } else if (host.contains(':') && host.indexOf(':') == host.lastIndexOf(':')) {
      final idx = host.indexOf(':');
      final p = int.tryParse(host.substring(idx + 1));
      if (p != null) {
        port = p;
        host = host.substring(0, idx);
      }
    }

    return SpeedResult(
      ip: host,
      port: port,
      sended: int.tryParse(cells[1].trim()) ?? 0,
      received: int.tryParse(cells[2].trim()) ?? 0,
      lossRate: double.tryParse(cells[3].trim()) ?? 0,
      delayMs: double.tryParse(cells[4].trim()) ?? 0,
      speedMBs: double.tryParse(cells[5].trim()) ?? 0,
      colo: cells[6].trim().isEmpty ? 'N/A' : cells[6].trim(),
    );
  }

  /// 导出 TXT 的一行
  String get txtLine => copyLine;
}

/// 测速阶段
enum RunPhase { idle, preparing, latency, download, done, stopped, error }

extension RunPhaseLabel on RunPhase {
  String get label => switch (this) {
        RunPhase.idle => '等待开始',
        RunPhase.preparing => '准备中',
        RunPhase.latency => '延迟测速',
        RunPhase.download => '下载测速',
        RunPhase.done => '测速完成',
        RunPhase.stopped => '已停止',
        RunPhase.error => '异常',
      };
}

/// 运行时可观察的进度快照
class RunProgress {
  final RunPhase phase;
  final int done;
  final int total;
  final int usable;
  final double currentSpeed; // MB/s，下载阶段实时速度
  final Duration elapsed;
  final String message;

  const RunProgress({
    this.phase = RunPhase.idle,
    this.done = 0,
    this.total = 0,
    this.usable = 0,
    this.currentSpeed = 0,
    this.elapsed = Duration.zero,
    this.message = '',
  });

  /// 进度比例（0~1）
  ///
  /// 延迟阶段用 done/total；进入下载阶段后延迟阶段已 100%，
  /// 若仍按 done/total 计算会让进度环从满格倒退回 0，故按阶段分别处理：
  /// 延迟阶段占前 70%，下载阶段占后 30%。
  double get ratio {
    if (phase == RunPhase.download) {
      final dlTotal = total <= 0 ? 1 : total;
      final dlRatio = (done / dlTotal).clamp(0.0, 1.0);
      return (0.70 + 0.30 * dlRatio).clamp(0.0, 1.0);
    }
    if (phase == RunPhase.done) return 1.0;
    if (total <= 0) return 0.0;
    return (done / total).clamp(0.0, 1.0) * 0.70;
  }

  RunProgress copyWith({
    RunPhase? phase,
    int? done,
    int? total,
    int? usable,
    double? currentSpeed,
    Duration? elapsed,
    String? message,
  }) =>
      RunProgress(
        phase: phase ?? this.phase,
        done: done ?? this.done,
        total: total ?? this.total,
        usable: usable ?? this.usable,
        currentSpeed: currentSpeed ?? this.currentSpeed,
        elapsed: elapsed ?? this.elapsed,
        message: message ?? this.message,
      );
}
