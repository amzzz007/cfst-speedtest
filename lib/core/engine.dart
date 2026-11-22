import 'dart:async';
import 'dart:convert';
import 'dart:io';


import 'prefs.dart';

import 'models.dart';
import 'params.dart';

/// cfst 引擎封装
///
/// 引擎来源优先级：
/// 1. 安装包内 `lib/<abi>/libcfst.so`（Android 会把 native lib 解到 nativeLibraryDir，
///    文件名以 lib 开头、扩展名 .so，AOSP 会在该目录执行时放行，布局与旧版 1.2.0 一致）
/// 2. 内置 assets 复制的可执行文件（iOS/桌面调试用）
///
/// 运行方式：以子进程方式启动，逐行读取 stdout 解析进度，
/// 结束后读取 `-o result.csv` 得到权威结果（CSV 是唯一可信来源）。
class CfstEngine {
  CfstEngine();

  Process? _proc;
  Directory? _workDir;
  final List<String> _log = [];
  static const int _maxLogLines = 2000;

  List<String> get log => List.unmodifiable(_log);

  bool get isRunning => _proc != null;

  /// 回调：进度更新
  void Function(RunProgress)? onProgress;
  /// 回调：一行原始日志
  void Function(String line)? onLog;
  /// 回调：结果更新（下载阶段结束后给出最终列表）
  void Function(List<SpeedResult> results)? onResults;

  Timer? _ticker;
  DateTime? _startAt;
  RunProgress _progress = const RunProgress();

  /// 解析并准备引擎可执行文件路径
  ///
  /// Android 10+ 的 W^X 限制只允许从 nativeLibraryDir 执行二进制（app 私有目录
  /// 一律 Permission denied），所以 nativeLibraryDir 是唯一正确路径。
  /// 若在那里找不到，则明确报错并给出日志，而不是退到必然失败的私有目录。
  Future<String> resolveBinary() async {
    if (Platform.isAndroid) {
      final libs = await _nativeLibDir();
      _appendLog('nativeLibraryDir = ${libs ?? "(未能探测)"}');

      final candidates = <String>[
        if (libs != null) '$libs/libcfst.so',
      ];
      for (final c in candidates) {
        final f = File(c);
        final exists = await f.exists();
        _appendLog('检查 $c → 存在=$exists');
        if (!exists) continue;
        final isElf = await _looksExecutable(f);
        _appendLog('  ELF 校验=${isElf}，大小=${await f.length()}');
        if (!isElf) continue;
        if (await _canExec(c)) return c;
        _appendLog('  该路径可执行性自检未通过');
      }

      throw EngineException(
        '未能在 nativeLibraryDir 找到可执行的测速引擎。\n'
        'Android 10+ 禁止从应用私有目录执行二进制，'
        '引擎必须随 APK 的 jniLibs 打包并以 extractNativeLibs=true 安装。\n'
        '诊断日志：${_log.join(" | ")}',
      );
    }

    // 桌面 / 测试环境
    final dir = await _ensureWorkDir();
    final local = File('${dir.path}/cfst');
    if (await local.exists()) {
      await _ensureExecutable(local);
      return local.path;
    }
    throw EngineException('找不到可执行的测速引擎：${local.path}');
  }

  /// 实跑一次 `-v` 确认引擎真的能执行（比只看文件头可靠）
  Future<bool> _canExec(String path) async {
    try {
      // 用 -h 而不是 -v 做自检：
      // -v 会联网检查版本更新（耗时数秒且会打印「检查更新失败」等干扰信息），
      // -h 只打印帮助并立即退出，不联网，最适合探测可执行性。
      final r = await Process.run(
        path,
        ['-h'],
        stdoutEncoding: const SystemEncoding(),
        stderrEncoding: const SystemEncoding(),
      ).timeout(const Duration(seconds: 5));

      final out = '${r.stdout}\n${r.stderr}';
      // 必须出现引擎自报的标识才算真的跑起来了；
      // 不能用 'cfst' 这种宽松匹配（任何输出都含该词，自检会永远通过）
      final ran = out.contains('CloudflareST') &&
          (out.contains('v2.') || out.contains('参数'));
      if (!ran) {
        _appendLog('引擎自检未通过 exit=${r.exitCode}');
        return false;
      }
      _engineVersionLine = out
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.contains('v2.') && !l.contains('WARNING'))
          .map((l) {
        final m = RegExp(r'v\d+\.\d+\.\d+[\w.\-]*').firstMatch(l);
        return m?.group(0) ?? '';
      }).firstWhere((e) => e.isNotEmpty, orElse: () => 'v2.3.5-mod-3.6');
      _appendLog('引擎自检通过：$_engineVersionLine');
      return true;
    } on TimeoutException {
      _appendLog('引擎自检超时（5s）');
      return false;
    } catch (e) {
      _appendLog('引擎无法执行：$e');
      return false;
    }
  }

  String? _engineVersionLine;
  String? get engineVersionLine => _engineVersionLine;

  /// 找 nativeLibraryDir：从 /proc/self/maps 里定位任意已加载的 .so 所在目录。
  ///
  /// libflutter.so 必定已加载，用它反推最可靠（Android 14 下 /proc/self/maps 仍可读）。
  Future<String?> _nativeLibDir() async {
    try {
      final maps = await File('/proc/self/maps').readAsLines();
      // 优先 libflutter.so / libapp.so，其次任意 /lib/<abi>/ 路径
      for (final line in maps) {
        if (line.contains('libflutter.so') || line.contains('libapp.so')) {
          final dir = _dirOfMappedSo(line);
          if (dir != null) return dir;
        }
      }
      for (final line in maps) {
        final dir = _dirOfMappedSo(line);
        if (dir != null && dir.contains('/lib/')) return dir;
      }
    } catch (e) {
      _appendLog('读取 /proc/self/maps 失败：$e');
    }
    return null;
  }

  /// 从 maps 的一行里取出 .so 所在目录
  String? _dirOfMappedSo(String line) {
    final idx = line.indexOf('/');
    if (idx < 0) return null;
    final path = line.substring(idx).trim();
    if (!path.endsWith('.so')) return null;
    final slash = path.lastIndexOf('/');
    if (slash <= 0) return null;
    return path.substring(0, slash);
  }

  Future<void> _ensureExecutable(File f) async {
    try {
      final st = await f.stat();
      final mode = st.mode & 0x1FF;
      if (mode & 0x49 != 0x49) {
        await Process.run('chmod', ['755', f.path]);
      }
    } catch (_) {}
  }

  /// 判断文件是否是可执行的 ELF（nativeLibraryDir 里也可能只有占位或非 ELF）
  Future<bool> _looksExecutable(File f) async {
    try {
      final len = await f.length();
      if (len < 4096) return false;
      final raf = await f.open();
      try {
        final head = await raf.read(4);
        return head.length == 4 &&
            head[0] == 0x7F &&
            head[1] == 0x45 &&
            head[2] == 0x4C &&
            head[3] == 0x46;
      } finally {
        await raf.close();
      }
    } catch (_) {
      return false;
    }
  }



  Future<Directory> _ensureWorkDir() async {
    if (_workDir != null) return _workDir!;
    final base = await resolveDataDir();
    final d = Directory('${base.path}/cfst_run');
    if (!await d.exists()) await d.create(recursive: true);
    _workDir = d;
    return d;
  }

  /// 释放 assets 里的默认 IP 段文件（若需要）
  Future<File?> writeIpFileFromAsset(String content, {String name = 'ip.txt'}) async {
    final dir = await _ensureWorkDir();
    final f = File('${dir.path}/$name');
    await f.writeAsString(content);
    return f;
  }

  /// 启动测速（gui-engine 协议）
  ///
  /// 旧版 Java 客户端用的是专门为 GUI 设计的子命令：
  ///     libcfst.so gui-engine run <配置文件路径>
  /// 它输出结构化 JSON 事件（start / progress / result / done / error），
  /// 并通过配置文件里的 stop_file 字段实现优雅停止——
  /// 写入该文件后引擎会结算已测结果并输出 result 事件。
  ///
  /// 相比原来的「裸命令行 + 解析彩色 stdout + 读 CSV」，
  /// 这套协议更可靠：不依赖文本格式、停止不丢结果、字段类型明确。
  Future<void> start({
    required CfstParams params,
    required String ipText,
    required String builtinIpv4,
    required String builtinIpv6,
  }) async {
    if (isRunning) throw EngineException('已有测速在运行');

    // 复位上一轮遗留状态
    _stopRequested = false;
    _log.clear();
    _resultsBuf.clear();

    final bin = await resolveBinary();
    final dir = await _ensureWorkDir();

    // 准备 IP 文件
    final wantV6 = params['ipv6'] == true;
    final baseText = ipText.trim().isNotEmpty
        ? ipText
        : (wantV6 ? builtinIpv6 : builtinIpv4);
    // 注意：多端口由 gui-engine 的配置字段 ports 原生处理
    //（引擎会对每条 IP 在每个端口各测一遍），
    // 这里不能手工给 IP 追加端口，否则会重复展开。
    final ports = params.selectedPorts;
    if (ports.length > 1) {
      _appendLog('多端口模式：${ports.join(", ")}（由引擎逐端口测速）');
    }
    final ipFile = File('${dir.path}/ip_selected.txt');
    await ipFile.writeAsString(baseText);

    // 停止哨兵文件：引擎会轮询它，存在即优雅收尾
    final stopFile = File('${dir.path}/STOP');
    if (await stopFile.exists()) await stopFile.delete();

    // 生成配置
    final cfg = _buildGuiConfig(params, ipFile.path, stopFile.path, dir.path);
    final cfgFile = File('${dir.path}/cfg.json');
    await cfgFile.writeAsString(jsonEncode(cfg));

    // 清除代理环境变量：手机代理 App 注入的 ALL_PROXY 会让测速全部失败
    final baseEnv = Map<String, String>.from(Platform.environment);
    final cleared = <String>[];
    baseEnv.forEach((k, v) {
      final low = k.toLowerCase();
      if (low.contains('proxy')) {
        cleared.add(k);
      }
    });
    for (final k in cleared) {
      baseEnv.remove(k);
    }
    if (cleared.isNotEmpty) {
      _appendLog('已清除代理环境变量：${cleared.join(", ")}');
    }

    final env = <String, String>{
      ...baseEnv,
      'NO_COLOR': '1',
      'TERM': 'dumb',
      // 旧版 Java 客户端就是这样设的：min(CPU核数, 8)
      'GOMAXPROCS': '${_goMaxProcs()}',
    };

    _appendLog('▶ $bin gui-engine run ${cfgFile.path}');
    _startAt = DateTime.now();
    _progress = const RunProgress(phase: RunPhase.preparing, message: '启动引擎…');
    _emit();

    Process proc;
    try {
      proc = await Process.start(
        bin,
        ['gui-engine', 'run', cfgFile.path],
        workingDirectory: dir.path,
        environment: env,
        includeParentEnvironment: true,
      );
    } on ProcessException catch (e) {
      _appendLog('引擎执行失败：${e.message} (exit=${e.errorCode})');
      final hint = e.message.contains('Permission denied')
          ? '无权执行该文件（Android 10+ 只允许从 nativeLibraryDir 执行）'
          : e.message;
      throw EngineException('无法执行测速引擎：$hint\n路径：$bin');
    } catch (e) {
      throw EngineException('无法执行测速引擎：$e');
    }
    _proc = proc;

    // 首次运行的声明文件，删掉保持输出干净
    try {
      final fr = File('${dir.path}/.first_run');
      if (await fr.exists()) await fr.delete();
    } catch (_) {}

    void pump(Stream<List<int>> s) {
      s
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_handleGuiLine, onError: (Object e) {
        _appendLog('! 流错误：$e');
      });
    }

    pump(proc.stdout);
    pump(proc.stderr);

    // 用时刷新：每秒一次即可（progress 事件本身已带 elapsed）
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) {
      final start = _startAt;
      if (start == null) return;
      final elapsed = DateTime.now().difference(start);
      if (elapsed.inSeconds == _progress.elapsed.inSeconds) return;
      _progress = _progress.copyWith(elapsed: elapsed);
      _emit();
    });

    proc.exitCode.then((code) async {
      _ticker?.cancel();
      _ticker = null;
      _proc = null;
      _appendLog('■ 引擎退出码 $code');
      final endElapsed =
          _startAt != null ? DateTime.now().difference(_startAt!) : _progress.elapsed;
      _startAt = null;

      if (_resultsBuf.isNotEmpty) {
        onResults?.call(List<SpeedResult>.from(_resultsBuf));
        _progress = _progress.copyWith(
          phase: _stopRequested ? RunPhase.stopped : RunPhase.done,
          elapsed: endElapsed,
        );
      } else if (_stopRequested) {
        _progress = _progress.copyWith(
          phase: RunPhase.stopped,
          elapsed: endElapsed,
          message: '已停止，未测到可用 IP。',
        );
      } else if (_gotDoneEvent) {
        _progress = _progress.copyWith(
          phase: RunPhase.done,
          elapsed: endElapsed,
          message: '测速完成，但没有可用 IP。\n'
              '常见原因：① 延迟上限太严 ② 走了代理/VPN ③ 运营商限制。\n'
              '可在「设置 → 网络自检」确认本机到 Cloudflare 的连通性。',
        );
      } else {
        _progress = _progress.copyWith(
          phase: RunPhase.error,
          elapsed: endElapsed,
          message: '引擎退出码 $code，未产出结果',
        );
      }
      _emit();
    });
  }

  /// 运行期的结果缓冲（收到 result 事件时填充）
  final List<SpeedResult> _resultsBuf = [];
  bool _gotDoneEvent = false;

  /// 用户是否请求停止（影响最终的阶段判定）
  bool _stopRequested = false;

  /// 阶段推进顺序表：不能直接用枚举序号比较，
  /// 否则 done(4) 会挡住下一轮测速的 preparing(1)，界面卡在"完成"不动。
  static const _forwardOrder = <RunPhase, int>{
    RunPhase.idle: 0,
    RunPhase.preparing: 1,
    RunPhase.latency: 2,
    RunPhase.download: 3,
    RunPhase.done: 4,
    RunPhase.stopped: 4,
    RunPhase.error: 4,
  };

  void _updatePhase(RunPhase p, {String? message}) {
    final curRank = _forwardOrder[_progress.phase] ?? 0;
    final newRank = _forwardOrder[p] ?? 0;
    // 新一轮运行的 preparing 永远允许进入
    if (p != RunPhase.preparing && newRank < curRank) return;
    _progress = _progress.copyWith(phase: p, message: message, done: 0);
    _emit();
  }

  /// 与旧版 Java 客户端一致：GOMAXPROCS = min(CPU 核数, 8)
  int _goMaxProcs() {
    final n = Platform.numberOfProcessors;
    return n > 8 ? 8 : (n < 1 ? 1 : n);
  }

  /// 构造 gui-engine 的 JSON 配置
  Map<String, dynamic> _buildGuiConfig(
    CfstParams p,
    String ipFile,
    String stopFile,
    String workDir,
  ) {
    final ports = p.selectedPorts;
    final onlyDelay = p['dd'] == true;
    final csvPath = '$workDir/gui_result.csv';
    return {
      'ip_spec': '',
      'ip_file': ipFile,
      // 必须固定为 false：引擎在 ipv6=true 时会忽略 ip_file、
      // 转而读取工作目录下的 ipv6.txt（我们并不生成该文件），
      // 导致直接报「IP 数据文件不存在: ipv6.txt」并退出码 1。
      // IPv6 段的内容已经由我们自己写入 ip_file，无需该开关。
      'ipv6': false,
      'port': ports.isEmpty ? 443 : ports.first,
      'ports': ports,
      'routines': p['n'],
      'ping_times': p['t'],
      'target_num': p['tn'],
      'test_count': p['dn'],
      'download_time': p['dt'],
      'httping': p.isHttping,
      'httping_code': p['httpingCode'],
      'cfcolo': p.selectedRegions.join(','),
      'max_delay': p['tl'],
      'min_delay': p['tll'],
      'max_loss': (p['tlr'] as double),
      'min_speed': (p['sl'] as double),
      'no_down_test': onlyDelay,
      'get_colo': p['getcolo'] == true,
      'test_all': p['allip'] == true,
      'total_num': p['qn'],
      'ping_interval': p['pi'],
      'bind_intf': (p['intf'] as String).trim(),
      'timeout': p['timeout'],
      'url': (p['url'] as String).trim(),
      'durl': (p['durl'] as String).trim(),
      'print_num': p['p'],
      'show_port': p['sp'] == true,
      'zscore': p['zs'] == true,
      'debug': p['debug'] == true,
      'output': csvPath,
      'stop_file': stopFile,
      'log_path': '$workDir/gui_run.log',
    };
  }

  /// 解析 gui-engine 输出的单行（JSON 事件或普通文本日志）
  void _handleGuiLine(String raw) {
    final line = raw.trim();
    if (line.isEmpty) return;
    if (line.startsWith('WARNING: linker')) return;

    if (line.startsWith('{')) {
      try {
        final m = jsonDecode(line);
        if (m is Map<String, dynamic>) {
          _handleEvent(m);
          return;
        }
      } catch (_) {
        // 不是合法 JSON，当普通日志处理
      }
    }
    // 引擎也会输出一些人类可读文本（表格、提示），只记录不解析
    _appendLog(line);
  }

  void _handleEvent(Map<String, dynamic> e) {
    final type = (e['type'] ?? '').toString();
    switch (type) {
      case 'start':
        final meta = e['meta'];
        if (meta is Map && meta['version'] != null) {
          _engineVersionLine = meta['version'].toString();
        }
        _updatePhase(RunPhase.latency, message: '延迟测速中…');
        break;

      case 'progress':
        final phase = (e['phase'] ?? '').toString();
        final done = (e['done'] as num?)?.toInt() ?? 0;
        final total = (e['total'] as num?)?.toInt() ?? 0;
        final usable = (e['usable'] as num?)?.toInt() ?? _progress.usable;
        final elapsedSec = (e['elapsed'] as num?)?.toDouble() ?? 0;
        final dlPhase = phase == 'download';
        if (dlPhase && _progress.phase != RunPhase.download) {
          _progress = _progress.copyWith(phase: RunPhase.download, done: 0);
        }
        _progress = _progress.copyWith(
          done: done,
          total: total,
          usable: usable,
          elapsed: Duration(milliseconds: (elapsedSec * 1000).round()),
        );
        _emit();
        break;

      case 'result':
        final list = e['result'];
        if (list is List) {
          _resultsBuf
            ..clear()
            ..addAll(list.whereType<Map>().map(_resultFromJson).whereType<SpeedResult>());
        }
        break;

      case 'stopping':
        // 引擎收到 STOP 哨兵，正在结算已测结果
        _progress = _progress.copyWith(
          phase: RunPhase.stopped,
          message: '正在结算已测结果…',
        );
        _emit();
        break;

      case 'done':
        _gotDoneEvent = true;
        _updatePhase(
          RunPhase.done,
          message: _stopRequested ? '已停止，结果已保留' : '测速完成',
        );
        break;

      case 'error':
        final msg = (e['text'] ?? '引擎错误').toString();
        _appendLog('! 引擎错误：$msg');
        _progress = _progress.copyWith(message: msg);
        _emit();
        break;

      default:
        _appendLog(jsonEncode(e));
    }
  }

  SpeedResult? _resultFromJson(Map m) {
    final ip = (m['ip'] ?? '').toString();
    if (ip.isEmpty) return null;
    return SpeedResult(
      ip: ip,
      port: (m['port'] as num?)?.toInt() ?? 0,
      sended: (m['sended'] as num?)?.toInt() ?? 0,
      received: (m['received'] as num?)?.toInt() ?? 0,
      lossRate: (m['loss'] as num?)?.toDouble() ?? 0,
      delayMs: (m['delay_ms'] as num?)?.toDouble() ?? 0,
      speedMBs: (m['speed_mbs'] as num?)?.toDouble() ?? 0,
      colo: (m['colo'] ?? 'N/A').toString(),
    );
  }

  Future<void> stop() async {
    final p = _proc;
    if (p == null) return;
    _stopRequested = true;
    _progress = _progress.copyWith(
      phase: RunPhase.stopped,
      message: '正在停止，等待引擎结算已测结果…',
    );
    _emit();

    // 写停止哨兵文件，引擎轮询到后会走「结算并输出 result」的优雅路径
    try {
      final dir = await _ensureWorkDir();
      await File('${dir.path}/STOP').writeAsString('stop');
      _appendLog('⏹ 已写入 STOP，等待引擎结算');
    } catch (e) {
      _appendLog('! 写 STOP 失败：$e');
    }

    // 兜底：8 秒内没退出才强杀（正常情况引擎会很快结算）
    Timer(const Duration(seconds: 8), () {
      if (_proc == null) return;
      _appendLog('⚠ 引擎未在 8s 内收尾，强制结束');
      try {
        _proc?.kill(ProcessSignal.sigkill);
      } catch (_) {}
    });
  }


  void _emit() => onProgress?.call(_progress);

  void _appendLog(String line) {
    _log.add(line);
    if (_log.length > _maxLogLines) _log.removeRange(0, _log.length - _maxLogLines);
    onLog?.call(line);
  }

  /// 用于调试：直接跑一次 `cfst -h`
  Future<String> help() async {
    final bin = await resolveBinary();
    final r = await Process.run(bin, ['-h'], environment: {'NO_COLOR': '1'});
    return '${r.stdout}${r.stderr}';
  }
}

class EngineException implements Exception {
  final String message;
  EngineException(this.message);
  @override
  String toString() => message;
}
