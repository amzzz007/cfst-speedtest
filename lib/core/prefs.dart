import 'dart:convert';
import 'dart:io';

/// 纯 Dart 的键值持久化（替代 shared_preferences，避免引入需要 Kotlin 编译的 Android 插件）
///
/// 存储在应用私有目录的 settings.json 中；首次写入时自动创建目录。
class Prefs {
  Prefs._(this._dir);

  final Directory _dir;
  Map<String, dynamic> _data = {};
  late final File _file = File('${_dir.path}/cfst_settings.json');

  static Future<Prefs> open() async {
    final dir = await resolveDataDir();
    final p = Prefs._(dir);
    await p._load();
    return p;
  }

  Future<void> _load() async {
    try {
      if (await _file.exists()) {
        final m = jsonDecode(await _file.readAsString());
        if (m is Map<String, dynamic>) _data = m;
      }
    } catch (_) {
      _data = {};
    }
  }

  Future<void> _flush() async {
    try {
      await _file.writeAsString(jsonEncode(_data), flush: true);
    } catch (_) {}
  }

  String? getString(String key) => _data[key] as String?;

  Future<void> setString(String key, String value) async {
    _data[key] = value;
    await _flush();
  }

  Future<void> remove(String key) async {
    _data.remove(key);
    await _flush();
  }
}

/// 解析应用可写的私有目录（不依赖 path_provider 插件）
///
/// Android 上 /proc/self/cmdline 给出包名，私有目录为
/// /data/user/<uid>/<pkg>/files 或 /data/data/<pkg>/files；
/// 桌面/测试环境退化为系统临时目录。
Directory? _cachedDir;

Future<Directory> resolveDataDir() async {
  if (_cachedDir != null) return _cachedDir!;

  if (Platform.isAndroid) {
    final pkg = _currentPackage();
    if (pkg != null) {
      final uid = _currentUid();
      final candidates = [
        if (uid != null) '/data/user/$uid/$pkg/files',
        '/data/data/$pkg/files',
        '/data/user/0/$pkg/files',
      ];
      for (final c in candidates) {
        try {
          final d = Directory(c);
          if (!await d.exists()) await d.create(recursive: true);
          // 探测可写
          final probe = File('${d.path}/.w');
          await probe.writeAsString('1', flush: true);
          await probe.delete();
          _cachedDir = d;
          return d;
        } catch (_) {
          continue;
        }
      }
    }
  }

  final tmp = Directory('${Directory.systemTemp.path}/cfst');
  if (!await tmp.exists()) await tmp.create(recursive: true);
  _cachedDir = tmp;
  return tmp;
}

String? _pkgCache;
String? _currentPackage() {
  if (_pkgCache != null) return _pkgCache;

  // 方式 1：/proc/self/cmdline（最可靠，内容是进程名，通常等于包名）
  try {
    final cmdline = File('/proc/self/cmdline').readAsStringSync();
    final name = cmdline.split('\u0000').first.trim();
    // 共享进程会带 :xxx 后缀，截掉
    final pkg = name.split(':').first;
    if (pkg.contains('.') && !pkg.startsWith('/')) {
      _pkgCache = pkg;
      return _pkgCache;
    }
  } catch (_) {}

  // 方式 2：从 /proc/self/maps 里 apk 路径反推（/data/app/~~x==/pkg-y==/base.apk）
  try {
    final maps = File('/proc/self/maps').readAsLinesSync();
    for (final l in maps) {
      final m = RegExp(r'/data/app/[^/]*/([A-Za-z0-9_.]+)-[^/]*/base\.apk').firstMatch(l);
      if (m != null) {
        _pkgCache = m.group(1);
        return _pkgCache;
      }
    }
  } catch (_) {}

  return null;
}

int? _uidCache;
int? _currentUid() {
  if (_uidCache != null) return _uidCache;
  try {
    for (final line in File('/proc/self/status').readAsLinesSync()) {
      if (line.startsWith('Uid:')) {
        final uid = int.tryParse(line.split(RegExp(r'\s+'))[1]);
        _uidCache = uid;
        break;
      }
    }
  } catch (_) {}
  return _uidCache;
}
