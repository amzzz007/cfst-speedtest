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

  Map<String, dynamic>? _activeParams;
  Timer? _ticker;
  DateTime? _startAt;
  RunProgress _progress = const RunProgress();
  /// 当前的过滤条件摘要（用于 0 结果时的诊断提示）
  String get _filterHint => _activeParams?['tl']?.toString() ?? '?';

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

  /// 启动测速
  ///
  /// [params] 参数；[ipText] 用户粘贴的 IP 列表（空则使用内置 CF 段）
  Future<void> start({
    required CfstParams params,
    required String ipText,
    required String builtinIpv4,
    required String builtinIpv6,
  }) async {
    if (isRunning) throw EngineException('已有测速在运行');
    // 复位上一次遗留的运行态，否则第二次测速会被误判为"用户已停止"
    _stopRequested = false;
    _forceSettleTimer?.cancel();
    _forceSettleTimer = null;
    _activeParams = params.toJson();

    final bin = await resolveBinary();
    final dir = await _ensureWorkDir();
    _log.clear();

    // 准备 IP 文件
    final wantV6 = params['ipv6'] == true;
    final baseText = ipText.trim().isNotEmpty
        ? ipText
        : (wantV6 ? builtinIpv6 : builtinIpv4);

    // 多端口：cfst 的 -tp 只有一个全局值，多选端口通过给每条 IP 带上端口实现
    // （引擎支持「网段:端口」与「IP:端口」写法，结果为该条目独占的端口）
    final ports = params.selectedPorts;
    var text = baseText;
    if (ports.length > 1) {
      text = _expandPorts(baseText, ports);
      _appendLog('多端口模式：${ports.join(", ")}（每个端口各测一遍）');
    }

    final ipFile = File('${dir.path}/ip_selected.txt');
    await ipFile.writeAsString(text);

    final csvPath = '${dir.path}/result.csv';
    final csvFile = File(csvPath);
    if (await csvFile.exists()) await csvFile.delete();

    final args = <String>[
      '-f', ipFile.path,
      ...params.toArgs(),
      '-o', csvPath,
    ];

    // 只关颜色输出，便于逐行解析。
    // 注意：实测显式设置 GOMAXPROCS 反而会让可用数骤降
    //（=1 时仅 6 条，=2 及以上直接 0 条），不设置时最稳（20 条）。
    // 因此这里刻意清空该变量，让 Go 运行时自行决定。
    final env = <String, String>{
      ...Platform.environment,
      'NO_COLOR': '1',
      'TERM': 'dumb',
      'GOMAXPROCS': '',
    };

    _appendLog('▶ $bin ${args.join(' ')}');
    _startAt = DateTime.now();
    _progress = const RunProgress(phase: RunPhase.preparing, message: '启动引擎…');
    _emit();

    Process proc;
    try {
      proc = await Process.start(
        bin,
        args,
        workingDirectory: dir.path,
        environment: env,
        includeParentEnvironment: true,
      );
    } on ProcessException catch (e) {
      // ProcessException 的 toString 会附带完整命令行（含超长 -durl），
      // 界面放不下；这里只保留错误码与可执行路径，完整命令已写入运行日志。
      _appendLog('引擎执行失败：${e.message} (exit=${e.errorCode}) path=$bin');
      final hint = e.message.contains('Permission denied')
          ? '无权执行该文件（Android 10+ 只允许从 nativeLibraryDir 执行）'
          : e.message;
      throw EngineException('无法执行测速引擎：$hint\n路径：$bin');
    } catch (e) {
      throw EngineException('无法执行测速引擎：$e');
    }
    _proc = proc;

    // 引擎每次启动都会因为 .first_run 打印声明，删掉以保持输出干净
    try {
      final fr = File('${dir.path}/.first_run');
      if (await fr.exists()) await fr.delete();
    } catch (_) {}

    // 合并 stdout/stderr 按行处理
    final completer = Completer<int>();
    void pump(Stream<List<int>> s) {
      s
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(_handleLine, onError: (Object e) {
        _appendLog('! 流错误：$e');
      });
    }

    pump(proc.stdout);
    pump(proc.stderr);

    // 每 100ms 刷新一次「用时」，与进度环的补间配合，读数连续跳动。
    // 进度环本身用 TweenAnimationBuilder 平滑，这里只负责时间文本。
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final start = _startAt;
      if (start == null) return;
      final elapsed = DateTime.now().difference(start);
      // 秒数没变就不重建，避免无谓的整页刷新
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
      _startAt = null; // 清空基准，避免下一轮测速沿用上一轮的时间
      _progress = _progress.copyWith(elapsed: endElapsed);

      // CSV 是权威结果
      final results = await _readCsv(csvPath);
      if (results.isNotEmpty) {
        _progress = _progress.copyWith(
          phase: code == 0 ? RunPhase.done : RunPhase.stopped,
          done: _progress.total > 0 ? _progress.total : _progress.done,
          currentSpeed: results.first.speedMBs,
        );
        onResults?.call(results);
      } else if (_stopRequested) {
        // 用户主动停止：不是异常，保持 stopped 阶段和已有提示
        _progress = _progress.copyWith(phase: RunPhase.stopped);
      } else {
        String msg;
        if (code != 0) {
          msg = '引擎退出码 $code，未产出结果';
        } else if (_progress.usable == 0) {
          // 引擎跑完但一个可用 IP 都没有：最常见是延迟/丢包过滤太严
          msg = '测速完成，但没有可用 IP。\n'
              '常见原因：① 延迟上限 [-tl] 太严（当前 ${_filterHint}）'
              '② 网络走了代理会全部失败 ③ 运营商限制。\n'
              '建议：把「平均延迟上限」调到 9999 再测一次，看真实延迟分布。';
        } else {
          msg = '测速完成，但结果被过滤掉了（可用 ${_progress.usable} 个）';
        }
        _progress = _progress.copyWith(
          phase: code == 0 ? RunPhase.done : RunPhase.error,
          message: msg,
        );
      }
      _emit();
      completer.complete(code);
    });

    // 不阻塞 UI
    unawaited(completer.future);
  }

  /// 为每个 IP / 网段条目追加端口，实现「一个 IP 在多个端口各测一次」
  ///
  /// 输入行格式可能是：`IP`、`IP:port`、`CIDR`、`CIDR:port`、`[v6]:port`、`CIDR=n`
  /// 已带端口的条目保持原样（尊重用户显式指定），其余按端口列表展开。
  String _expandPorts(String text, List<int> ports) {
    final out = <String>[];
    for (final rawLine in text.split(RegExp(r'\r?\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#') || line.startsWith('//')) {
        out.add(line);
        continue;
      }
      // 去掉行尾注释
      var host = line;
      final hashIdx = host.indexOf('#');
      if (hashIdx > 0) host = host.substring(0, hashIdx).trim();
      if (host.isEmpty) continue;

      // 「网段=数量」写法（如 172.64.0.0/24=100）要保留 =N 后缀在末尾，
      // 端口必须插在 =N 之前，否则引擎会把 "100:443" 当成数量而报错
      final eq = host.lastIndexOf('=');
      if (eq > 0) {
        final base = host.substring(0, eq);
        final count = host.substring(eq + 1);
        if (_hasExplicitPort(base)) {
          out.add(host);
        } else {
          for (final p in ports) {
            out.add('$base:$p=$count');
          }
        }
        continue;
      }

      if (_hasExplicitPort(host)) {
        out.add(host);
        continue;
      }
      for (final p in ports) {
        out.add('$host:$p');
      }
    }
    return out.join('\n');
  }

  /// 判断条目是否已自带端口
  bool _hasExplicitPort(String host) {
    if (host.startsWith('[')) {
      // [v6]:port
      final close = host.indexOf(']');
      return close > 0 && host.length > close + 1 && host[close + 1] == ':';
    }
    final colonCount = ':'.allMatches(host).length;
    if (colonCount == 1) {
      final idx = host.indexOf(':');
      return int.tryParse(host.substring(idx + 1)) != null;
    }
    // 纯 IPv6（多个冒号）不带端口
    return false;
  }

  /// 停止测速
  bool _stopRequested = false;
  Timer? _forceSettleTimer;

  Future<void> stop() async {
    final p = _proc;
    if (p == null) return;

    // 引擎（Go 版 cfst）不订阅任何信号，收到 SIGINT/SIGTERM 会直接终止，
    // 不会执行 ExportCsv，因此本次测速结果无法保留。
    // 这是引擎自身的限制，App 侧如实告知，而不是把退出码当成"异常"。
    _stopRequested = true;
    _appendLog('⏹ 用户停止测速（引擎不响应信号，本次结果不保留）');
    _progress = _progress.copyWith(
      phase: RunPhase.stopped,
      message: '已停止。说明：测速引擎只在全部跑完后才写结果文件，'
          '中途停止无法保留已测数据；如需保留请让它跑完，'
          '或用「可用数量提前结束 -tn」让它提前完成。',
    );
    _emit();
    try {
      p.kill(ProcessSignal.sigterm);
    } catch (_) {}
  }


  /// 极简 CSV 拆分（引擎输出不含引号包裹字段）
  /// 读取引擎写出的 result.csv（这是唯一可信的结果来源）
  Future<List<SpeedResult>> _readCsv(String path) async {
    try {
      final f = File(path);
      if (!await f.exists()) return [];
      var text = await f.readAsString();
      if (text.startsWith('\uFEFF')) text = text.substring(1);
      final lines = text
          .split(RegExp(r'\r?\n'))
          .where((l) => l.trim().isNotEmpty)
          .toList();
      if (lines.length < 2) return [];
      final out = <SpeedResult>[];
      for (var i = 1; i < lines.length; i++) {
        final r = SpeedResult.fromCsvCells(_splitCsvLine(lines[i]));
        if (r != null) out.add(r);
      }
      return out;
    } catch (e) {
      _appendLog('! 读取结果文件失败：$e');
      return [];
    }
  }

  List<String> _splitCsvLine(String line) => line.split(',');

  // ===== stdout 解析 =====
  //
  // 已知输出（NO_COLOR 模式）：
  //   开始延迟测速（模式：TCP, 端口：443, 范围：0 ~ 9999 ms, 丢包：1.00）
  //   12/1200 [ 1%] 可用: 3
  //   开始下载测速（下限：0.00 MB/s, 所需：10, 队列：10）
  //   3|0 12.34 MB/s
  //   完整测速结果已写入 ...
  void _handleLine(String raw) {
    final line = raw.trim();
    if (line.isEmpty) return;
    if (line.startsWith('WARNING: linker')) return;
    _appendLog(line);

    if (line.contains('开始延迟测速')) {
      _updatePhase(RunPhase.latency, message: '延迟测速中…');
      final total = _extractTotalFromBanner(line);
      if (total > 0) {
        _progress = _progress.copyWith(total: total);
      }
      return;
    }

    if (line.contains('开始下载测速')) {
      _updatePhase(RunPhase.download, message: '下载测速中…');
      _progress = _progress.copyWith(done: 0);
      return;
    }

    // 延迟进度：  done/total [pct%] 可用: n
    final latency = RegExp(r'(\d+)/(\d+)\s*\[[^\]]*\]\s*(?:可用[:：]\s*(\d+))?').firstMatch(line);
    if (latency != null && _progress.phase == RunPhase.latency) {
      _progress = _progress.copyWith(
        done: int.parse(latency.group(1)!),
        total: int.parse(latency.group(2)!),
        usable: latency.group(3) != null
            ? int.parse(latency.group(3)!)
            : _progress.usable,
      );
      _emit();
      return;
    }

    // 下载进度： success|fail 12.34 MB/s
    final dl = RegExp(r'(\d+)\|(\d+)\s+([\d.]+)\s*MB/s').firstMatch(line);
    if (dl != null && _progress.phase == RunPhase.download) {
      final speed = double.tryParse(dl.group(3)!) ?? 0;
      _progress = _progress.copyWith(
        done: _progress.done + 1,
        currentSpeed: speed,
      );
      _emit();
      return;
    }

    if (line.contains('完整测速结果已写入')) {
      _updatePhase(RunPhase.done, message: '测速完成');
      return;
    }

    // 引擎的显式错误
    if (line.contains('[错误]') || line.contains('Error:') || line.contains('错误')) {
      _progress = _progress.copyWith(message: line);
      _emit();
    }
  }

  int _extractTotalFromBanner(String line) {
    // banner 不含总数；总数在首条进度里给出，这里返回 0
    return 0;
  }

  /// 推进阶段。
  ///
  /// 只允许在「本次运行内部」向前推进（preparing → latency → download → done），
  /// 不能拿枚举序号直接比较：done/stopped/error 排在后面，
  /// 若用序号判断，下一轮测速的 preparing 会被 done 挡住，界面卡在"完成"不动。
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
    final cur = _progress.phase;
    final curRank = _forwardOrder[cur] ?? 0;
    final newRank = _forwardOrder[p] ?? 0;
    // 同一次运行里允许向前推进；新一轮运行（preparing）永远允许
    if (p != RunPhase.preparing && newRank < curRank) return;
    _progress = _progress.copyWith(phase: p, message: message, done: 0);
    _emit();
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
