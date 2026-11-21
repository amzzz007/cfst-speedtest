import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;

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
  final List<SpeedResult> _scratch = [];

  /// 解析并准备引擎可执行文件路径
  ///
  /// Android 上依次尝试：
  /// 1. nativeLibraryDir/libcfst.so（AGP 打包的 native lib，系统允许执行）
  /// 2. 应用私有目录下已解压的副本（从 assets 解压，chmod 755）
  /// 3. 直接解压 assets 内置引擎
  ///
  /// 每步都写入日志，便于在设置页「运行日志」定位失败原因。
  Future<String> resolveBinary() async {
    _clearDiagnostics();

    if (Platform.isAndroid) {
      // 候选 1：nativeLibraryDir
      try {
        final libs = await _nativeLibDir();
        _appendLog('nativeLibraryDir = ${libs ?? "(未知)"}');
        if (libs != null) {
          final f = File('$libs/libcfst.so');
          final ok = await f.exists() && await _looksExecutable(f);
          _appendLog('检查 $libs/libcfst.so → ${ok ? "可用" : "不可用"}');
          if (ok) {
            await _ensureExecutable(f);
            if (await _canExec(f.path)) return f.path;
            _appendLog('nativeLibraryDir 版本存在但无法执行，转用 assets');
          }
        }
      } catch (e) {
        _appendLog('nativeLibraryDir 探测失败：$e');
      }

      // 候选 2/3：私有目录解压副本 / 从 assets 解压
      final work = await _ensureWorkDir();
      final cached = File('${work.path}/cfst');
      if (await cached.exists() && await _looksExecutable(cached)) {
        await _ensureExecutable(cached);
        if (await _canExec(cached.path)) {
          _appendLog('使用私有目录引擎：${cached.path}');
          return cached.path;
        }
        _appendLog('私有目录引擎不可执行，重新解压');
      }
      final extracted = await _extractEngineFromAsset();
      if (extracted != null) return extracted;
    }

    // 桌面 / 测试
    final dir = await _ensureWorkDir();
    final local = File('${dir.path}/cfst');
    if (await local.exists()) {
      await _ensureExecutable(local);
      return local.path;
    }
    throw EngineException(
      '找不到可执行的测速引擎。日志：${_log.join(" | ")}',
    );
  }

  /// 实跑一次 `-v` 确认引擎真的能执行（比只看文件头可靠）
  Future<bool> _canExec(String path) async {
    try {
      final r = await Process.run(
        path,
        ['-v'],
        stdoutEncoding: const SystemEncoding(),
        stderrEncoding: const SystemEncoding(),
      ).timeout(const Duration(seconds: 8));
      final ok = r.exitCode == 0;
      if (ok) {
        final out = '${r.stdout}';
        _engineVersionLine = out
            .split('\n')
            .map((l) => l.trim())
            .firstWhere(
              (l) => l.contains('v2.') || l.contains('CloudflareST'),
              orElse: () => 'cfst',
            );
        _appendLog('引擎自检通过：$_engineVersionLine');
      } else {
        _appendLog('引擎自检失败 exit=${r.exitCode} ${r.stderr}');
      }
      return ok;
    } on TimeoutException {
      _appendLog('引擎自检超时（8s），判定不可执行');
      return false;
    } catch (e) {
      _appendLog('引擎无法执行：$e');
      return false;
    }
  }

  String? _engineVersionLine;
  String? get engineVersionLine => _engineVersionLine;

  void _clearDiagnostics() {}

  Future<String?> _nativeLibDir() async {
    // 通过读取 /proc/self/maps 里的 .so 路径推导（无需 platform channel）
    try {
      final maps = await File('/proc/self/maps').readAsLines();
      for (final l in maps) {
        final idx = l.indexOf('/data/app/');
        if (idx < 0) continue;
        final path = l.substring(idx).trim();
        if (path.contains('/lib/')) {
          final dir = path.substring(0, path.lastIndexOf('/'));
          return dir;
        }
      }
    } catch (_) {}
    return null;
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

  /// 从 assets 解压内置引擎到私有目录（可执行）
  Future<String?> _extractEngineFromAsset() async {
    try {
      final dir = await _ensureWorkDir();
      final out = File('${dir.path}/cfst');
      // 已解压且大小一致则复用
      if (await out.exists()) {
        final expect = (await _assetEngineBytes()).length;
        if (await out.length() == expect) {
          await _ensureExecutable(out);
          return out.path;
        }
      }
      final bytes = await _assetEngineBytes();
      await out.writeAsBytes(bytes, flush: true);
      await Process.run('chmod', ['755', out.path]);
      _appendLog('已从 assets 解压引擎：${out.path}（${bytes.length} 字节）');

      // 关键：从应用私有目录执行二进制需要系统允许，
      // 先自检，失败时把真实原因写进日志
      if (await _canExec(out.path)) return out.path;
      return null;
    } catch (e) {
      _appendLog('解压内置引擎失败：$e');
      return null;
    }
  }

  Future<List<int>> _assetEngineBytes() async {
    final data = await rootBundle.load('assets/engine/cfst-arm64');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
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

    final bin = await resolveBinary();
    final dir = await _ensureWorkDir();
    _log.clear();
    _scratch.clear();

    // 准备 IP 文件
    final wantV6 = params['ipv6'] == true;
    final text = ipText.trim().isNotEmpty
        ? ipText
        : (wantV6 ? builtinIpv6 : builtinIpv4);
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

    final env = <String, String>{
      ...Platform.environment,
      // 关闭彩色输出便于解析；同时避免首次运行打印 license
      'NO_COLOR': '1',
      'TERM': 'dumb',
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
    } catch (e) {
      throw EngineException('无法执行引擎：$e');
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

    _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (_startAt != null) {
        _progress = _progress.copyWith(elapsed: DateTime.now().difference(_startAt!));
        _emit();
      }
    });

    proc.exitCode.then((code) async {
      _ticker?.cancel();
      _ticker = null;
      _proc = null;
      _appendLog('■ 引擎退出码 $code');
      _progress = _progress.copyWith(
        elapsed: _startAt != null ? DateTime.now().difference(_startAt!) : _progress.elapsed,
      );

      // CSV 是权威结果
      final results = await _readCsv(csvPath);
      if (results.isNotEmpty) {
        _progress = _progress.copyWith(
          phase: code == 0 ? RunPhase.done : RunPhase.stopped,
          done: _progress.total > 0 ? _progress.total : _progress.done,
          currentSpeed: results.first.speedMBs,
        );
        onResults?.call(results);
      } else {
        _progress = _progress.copyWith(
          phase: code == 0 ? RunPhase.done : RunPhase.error,
          message: code == 0 ? '测速完成，但没有符合条件的结果' : '引擎异常退出（码 $code）',
        );
      }
      _emit();
      completer.complete(code);
    });

    // 不阻塞 UI
    unawaited(completer.future);
  }

  /// 停止测速
  Future<void> stop() async {
    final p = _proc;
    if (p == null) return;
    _appendLog('⏹ 正在停止…');
    _progress = _progress.copyWith(phase: RunPhase.stopped, message: '正在停止…');
    _emit();
    try {
      p.kill(ProcessSignal.sigint);
    } catch (_) {}
    // 3 秒后强杀
    Timer(const Duration(seconds: 3), () {
      try {
        p.kill(ProcessSignal.sigkill);
      } catch (_) {}
    });
  }

  Future<List<SpeedResult>> _readCsv(String path) async {
    try {
      final f = File(path);
      if (!await f.exists()) return [];
      var text = await f.readAsString();
      if (text.startsWith('\uFEFF')) text = text.substring(1);
      final lines = text.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).toList();
      if (lines.isEmpty) return [];
      final out = <SpeedResult>[];
      for (var i = 1; i < lines.length; i++) {
        final r = SpeedResult.fromCsvCells(_splitCsvLine(lines[i]));
        if (r != null) out.add(r);
      }
      return out;
    } catch (e) {
      _appendLog('! 读取 CSV 失败：$e');
      return [];
    }
  }

  /// 极简 CSV 拆分（引擎输出不含引号包裹字段）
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

  void _updatePhase(RunPhase p, {String? message}) {
    if (p.ordinal() < _progress.phase.ordinal()) return;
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

extension on RunPhase {
  int ordinal() => RunPhase.values.indexOf(this);
}

class EngineException implements Exception {
  final String message;
  EngineException(this.message);
  @override
  String toString() => message;
}
