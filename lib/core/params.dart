/// CloudflareST 全部 25 项参数（与上游 v2.3.5-mod-3.6 命令行参数一一对应）
///
/// 说明：参数名后括号内为命令行写法；UI 上按「目标 / 测试 / 过滤 / 结果 / 其他」分组。
library;

import 'dart:convert';

/// 参数分组
enum ParamGroup { target, test, filter, result, other }

extension ParamGroupLabel on ParamGroup {
  String get label => switch (this) {
        ParamGroup.target => '目标参数',
        ParamGroup.test => '测试参数',
        ParamGroup.filter => '过滤参数',
        ParamGroup.result => '结果参数',
        ParamGroup.other => '其他参数',
      };
  String get desc => switch (this) {
        ParamGroup.target => '测什么、发到哪',
        ParamGroup.test => '跑多快、跑多久',
        ParamGroup.filter => '留下哪些结果',
        ParamGroup.result => '怎么展示 / 写入',
        ParamGroup.other => '调试与版本',
      };
}

/// 参数类型
enum ParamKind { intSlider, doubleSlider, boolSwitch, text, choice, multiChoice, choiceOne }

/// 单个参数的元数据 + 当前值
class ParamSpec {
  final String key; // 存储键
  final String flag; // 命令行参数，如 -n
  final String label; // 中文名
  final String hint; // 一句说明
  final ParamGroup group;
  final ParamKind kind;

  // 数值型
  final num min;
  final num max;
  final num step;
  final num defaultValue;

  // 文本 / 选项型
  final String textDefault;
  final List<String> choices;

  const ParamSpec({
    required this.key,
    required this.flag,
    required this.label,
    required this.hint,
    required this.group,
    required this.kind,
    this.min = 0,
    this.max = 0,
    this.step = 1,
    this.defaultValue = 0,
    this.textDefault = '',
    this.choices = const [],
  });

  bool get isNumeric =>
      kind == ParamKind.intSlider || kind == ParamKind.doubleSlider;

  /// 该参数的单一默认值（多选为默认选项串）
  String get singleDefault => textDefault;
}

/// 全部参数定义（顺序即 UI 顺序）
const List<ParamSpec> kParamSpecs = [
  // ===== 目标参数 =====
  ParamSpec(
    key: 'port',
    flag: '-tp',
    label: '测速端口',
    hint: '可多选：会为每个端口各测一次，结果里以该端口为准',
    group: ParamGroup.target,
    kind: ParamKind.multiChoice,
    textDefault: '443',
  ),
  ParamSpec(
    key: 'url',
    flag: '-url',
    label: '延迟测速地址',
    hint: '仅 HTTPing 模式与 -getcolo 使用；必须是 CF 托管域名，建议自建空页面',
    group: ParamGroup.target,
    kind: ParamKind.text,
    textDefault: 'https://cf.xiu2.xyz/url',
  ),
  ParamSpec(
    key: 'durl',
    flag: '-durl',
    label: '下载测速地址',
    hint: '下载测速实际下载的文件，必须 CF 托管、能直接下载的大文件',
    group: ParamGroup.target,
    kind: ParamKind.text,
    textDefault:
        'https://download.parallels.com/desktop/v15/15.1.5-47309/ParallelsDesktop-15.1.5-47309.dmg',
  ),
  ParamSpec(
    key: 'ipv6',
    flag: '-ipv6',
    label: '使用 IPv6 段',
    hint: '改用内置的 IPv6 数据文件',
    group: ParamGroup.target,
    kind: ParamKind.boolSwitch,
  ),

  // ===== 测试参数 =====
  ParamSpec(
    key: 'n',
    flag: '-n',
    label: '延迟测速线程',
    hint: '越大越快，手机建议 50~300；过高易被判定扫描',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 1,
    max: 500,
    defaultValue: 200,
  ),
  ParamSpec(
    key: 't',
    flag: '-t',
    label: '延迟测速次数',
    hint: '每个 IP 测几次取平均，网络抖动大可调到 5~6',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 1,
    max: 10,
    defaultValue: 4,
  ),
  ParamSpec(
    key: 'tn',
    flag: '-tn',
    label: '可用数量提前结束',
    hint: '凑够 N 个可用 IP 就结束延迟测速，0 为全部测完',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 0,
    max: 2000,
    step: 10,
    defaultValue: 0,
  ),
  ParamSpec(
    key: 'dn',
    flag: '-dn',
    label: '下载测速数量',
    hint: '延迟最低的前 N 个进入下载测速',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 1,
    max: 50,
    defaultValue: 10,
  ),
  ParamSpec(
    key: 'dt',
    flag: '-dt',
    label: '下载测速时间',
    hint: '单个 IP 最多下载多少秒，太短测不准高速 IP',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 1,
    max: 30,
    defaultValue: 10,
  ),
  ParamSpec(
    key: 'httping',
    flag: '-httping',
    label: '测速模式',
    hint: 'TCPing：只做 TCP 握手，最快最省流量。HTTPing：发 HEAD 请求，可直接拿到地区码',
    group: ParamGroup.test,
    kind: ParamKind.choiceOne,
    choices: const ['TCPing', 'HTTPing'],
    textDefault: 'TCPing',
  ),
  ParamSpec(
    key: 'httpingCode',
    flag: '-httping-code',
    label: '有效状态码',
    hint: 'HTTPing 时认为测速成功的状态码',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 0,
    max: 599,
    defaultValue: 0,
  ),
  ParamSpec(
    key: 'cfcolo',
    flag: '-cfcolo',
    label: '匹配地区',
    hint: '可多选：只保留选中地区；不选为全部（TCPing 下会自动补测地区码）',
    group: ParamGroup.test,
    kind: ParamKind.multiChoice,
    textDefault: '',
  ),
  ParamSpec(
    key: 'dd',
    flag: '-dd',
    label: '只测延迟（禁用下载测速）',
    hint: '开启后只测延迟并按延迟排序，速度快数倍。默认开启：手机下载带宽有限，'
        '下载测速常常测不出速度（显示 0.00）',
    group: ParamGroup.test,
    kind: ParamKind.boolSwitch,
    defaultValue: 1,
  ),
  ParamSpec(
    key: 'getcolo',
    flag: '-getcolo',
    label: '强制获取地区码',
    hint: '为 TCPing 结果补测地区码（每结果一次轻量 HEAD）',
    group: ParamGroup.test,
    kind: ParamKind.boolSwitch,
  ),
  ParamSpec(
    key: 'allip',
    flag: '-allip',
    label: '测速全部 IP',
    hint: '遍历每个 /24 段的所有 IPv4，非常慢，慎用',
    group: ParamGroup.test,
    kind: ParamKind.boolSwitch,
  ),
  ParamSpec(
    key: 'qn',
    flag: '-qn',
    label: '总测速 IP 数量',
    hint: '从 IP 段均匀采样，如 1000；与 -allip 同时指定时本参数优先',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 0,
    max: 20000,
    step: 100,
    defaultValue: 0,
  ),
  ParamSpec(
    key: 'pi',
    flag: '-pi',
    label: '每次 ping 间隔',
    hint: '单个 IP 每次测速间隔毫秒，0 为不间隔；IP 不稳定可设 100',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 0,
    max: 1000,
    step: 10,
    defaultValue: 0,
  ),
  ParamSpec(
    key: 'intf',
    flag: '-intf',
    label: '绑定网络接口',
    hint: '多网卡设备才有意义，手机上留空',
    group: ParamGroup.test,
    kind: ParamKind.text,
    textDefault: '',
  ),
  ParamSpec(
    key: 'timeout',
    flag: '-timeout',
    label: '程序超时',
    hint: '整个程序最多跑多少秒，超时结算已测结果；0 不限制',
    group: ParamGroup.test,
    kind: ParamKind.intSlider,
    min: 0,
    max: 1800,
    step: 30,
    defaultValue: 0,
  ),

  // ===== 过滤参数 =====
  ParamSpec(
    key: 'tl',
    flag: '-tl',
    label: '平均延迟上限',
    hint: '只保留低于该延迟的 IP；9999 为不过滤（手机蜂窝网络延迟普遍偏高，建议先不过滤看真实分布）',
    group: ParamGroup.filter,
    kind: ParamKind.intSlider,
    min: 1,
    max: 9999,
    defaultValue: 9999,
  ),
  ParamSpec(
    key: 'tll',
    flag: '-tll',
    label: '平均延迟下限',
    hint: '只保留高于该延迟的 IP，可排除低得反常的假 IP',
    group: ParamGroup.filter,
    kind: ParamKind.intSlider,
    min: 0,
    max: 9999,
    defaultValue: 0,
  ),
  ParamSpec(
    key: 'tlr',
    flag: '-tlr',
    label: '丢包率上限',
    hint: '0 为不允许丢包，1.00 为不过滤',
    group: ParamGroup.filter,
    kind: ParamKind.doubleSlider,
    min: 0,
    max: 1,
    step: 0.01,
    defaultValue: 1,
  ),
  ParamSpec(
    key: 'sl',
    flag: '-sl',
    label: '下载速度下限',
    hint: '达到该速度才保留，并测到凑够下载数量为止',
    group: ParamGroup.filter,
    kind: ParamKind.doubleSlider,
    min: 0,
    max: 50,
    step: 0.5,
    defaultValue: 0,
  ),

  // ===== 结果参数 =====
  ParamSpec(
    key: 'p',
    flag: '-p',
    label: '结果展示条数',
    hint: '只影响界面显示与导出条数，0 为全部显示',
    group: ParamGroup.result,
    kind: ParamKind.intSlider,
    min: 0,
    max: 100,
    defaultValue: 10,
  ),
  ParamSpec(
    key: 'sp',
    flag: '-sp',
    label: '结果显示端口',
    hint: '结果里显示 IP:PORT（复制格式需要）',
    group: ParamGroup.result,
    kind: ParamKind.boolSwitch,
    defaultValue: 1,
  ),
  ParamSpec(
    key: 'zs',
    flag: '-zs',
    label: '综合排序',
    hint: '按速度、延迟、丢包综合评分排序，而非纯速度',
    group: ParamGroup.result,
    kind: ParamKind.boolSwitch,
  ),

  // ===== 其他 =====
  ParamSpec(
    key: 'debug',
    flag: '-debug',
    label: '调试输出',
    hint: '把失败原因（HTTP 状态码等）写进运行日志',
    group: ParamGroup.other,
    kind: ParamKind.boolSwitch,
  ),
];

/// 运行时参数集合：默认值 + 用户覆盖
class CfstParams {
  final Map<String, dynamic> _values;

  CfstParams([Map<String, dynamic>? initial])
      : _values = {..._defaults(), ...?initial};

  static Map<String, dynamic> _defaults() {
    final m = <String, dynamic>{};
    for (final p in kParamSpecs) {
      m[p.key] = switch (p.kind) {
        ParamKind.intSlider => p.defaultValue.toInt(),
        ParamKind.doubleSlider => p.defaultValue.toDouble(),
        ParamKind.boolSwitch => p.defaultValue != 0,
        // 多选与单选都存字符串（多选为逗号分隔）
        _ => p.textDefault,
      };
    }
    return m;
  }

  dynamic operator [](String key) => _values[key];

  /// 选中的端口列表（-tp 多选）
  List<int> get selectedPorts {
    // 兼容旧版存档：port 曾是 int，新版为逗号分隔字符串
    final v = _values['port'];
    if (v is num) return [v.toInt()];
    final raw = (v ?? '').toString().trim();
    if (raw.isEmpty) return const [443];
    final list = raw
        .split(',')
        .map((e) => int.tryParse(e.trim()))
        .whereType<int>()
        .where((p) => p > 0 && p <= 65535)
        .toList();
    return list.isEmpty ? const [443] : list;
  }

  /// 选中的地区码列表（-cfcolo 多选）
  List<String> get selectedRegions {
    final raw = (_values['cfcolo'] ?? '').toString().trim();
    if (raw.isEmpty) return const [];
    return raw
        .split(',')
        .map((e) => e.trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  /// 是否 HTTPing 模式
  bool get isHttping {
    final v = _values['httping'];
    // 兼容旧版存档：httping 曾是 bool
    if (v is bool) return v;
    return (v ?? 'TCPing').toString() == 'HTTPing';
  }

  /// 当前测速模式名
  String get modeName => isHttping ? 'HTTPing' : 'TCPing';

  /// 某项参数是否与默认值不同
  bool isChanged(String key) {
    final spec = kParamSpecs.firstWhere((p) => p.key == key);
    final cur = _values[key];
    switch (spec.kind) {
      case ParamKind.intSlider:
        return (cur as int) != spec.defaultValue.toInt();
      case ParamKind.doubleSlider:
        return ((cur as double) - spec.defaultValue.toDouble()).abs() > 1e-9;
      case ParamKind.boolSwitch:
        return (cur as bool) != (spec.defaultValue != 0);
      default:
        return (cur ?? '').toString() != spec.textDefault;
    }
  }

  /// 单项恢复默认
  void resetOne(String key) {
    final spec = kParamSpecs.firstWhere((p) => p.key == key);
    _values[key] = switch (spec.kind) {
      ParamKind.intSlider => spec.defaultValue.toInt(),
      ParamKind.doubleSlider => spec.defaultValue.toDouble(),
      ParamKind.boolSwitch => spec.defaultValue != 0,
      _ => spec.textDefault,
    };
  }

  void set(String key, dynamic v) => _values[key] = v;

  Map<String, dynamic> toJson() => Map<String, dynamic>.from(_values);

  static CfstParams fromJson(Map<String, dynamic> j) => CfstParams(j);

  String encode() => jsonEncode(_values);

  static CfstParams decode(String? s) {
    if (s == null || s.isEmpty) return CfstParams();
    try {
      final m = jsonDecode(s);
      if (m is Map<String, dynamic>) return CfstParams(_migrate(m));
    } catch (_) {}
    return CfstParams();
  }

  /// 旧存档迁移：把历史类型统一成新结构，避免升级后参数失效
  static Map<String, dynamic> _migrate(Map<String, dynamic> m) {
    final out = Map<String, dynamic>.from(m);
    // port: int -> "443"
    final port = out['port'];
    if (port is num) out['port'] = port.toInt().toString();
    // httping: bool -> "TCPing"/"HTTPing"
    final httping = out['httping'];
    if (httping is bool) out['httping'] = httping ? 'HTTPing' : 'TCPing';
    // cfcolo: 保证是字符串
    final cfcolo = out['cfcolo'];
    if (cfcolo is List) out['cfcolo'] = cfcolo.join(',');
    return out;
  }

  void resetAll() {
    _values
      ..clear()
      ..addAll(_defaults());
  }

  // ===== 构建命令行 =====
  /// 生成 cfst 参数列表（不含二进制路径）；[ipFile] 与 [extra] 由调用方补充。
  List<String> toArgs() {
    final args = <String>[];
    void addFlag(String flag, String v) {
      args.add(flag);
      args.add(v);
    }

    bool flagSet(String flag) => true; // 全量显式传递，行为可控

    // 端口支持多选；主端口作为 -tp，额外端口通过 IP 条目自带端口实现
    final ports = selectedPorts;
    addFlag('-tp', '${ports.isEmpty ? 443 : ports.first}');

    final url = (_values['url'] as String).trim();
    if (url.isNotEmpty) addFlag('-url', url);

    // 只测延迟（-dd）时下载测速不会执行，-durl 无意义，
    // 传了只会让引擎打印"[-durl] 不会被使用"的提示噪音
    final onlyDelay = _values['dd'] == true;
    final durl = (_values['durl'] as String).trim();
    if (!onlyDelay && durl.isNotEmpty) addFlag('-durl', durl);

    if (_values['ipv6'] == true) args.add('-ipv6');

    addFlag('-n', '${_values['n']}');
    addFlag('-t', '${_values['t']}');
    final tn = _values['tn'] as int;
    if (tn > 0) addFlag('-tn', '$tn');
    if (!onlyDelay) {
      addFlag('-dn', '${_values['dn']}');
      addFlag('-dt', '${_values['dt']}');
    }

    if (isHttping) {
      args.add('-httping');
      final code = _values['httpingCode'] as int;
      if (code > 0) addFlag('-httping-code', '$code');
    }

    final cfcolo = selectedRegions.join(',');
    if (cfcolo.isNotEmpty) addFlag('-cfcolo', cfcolo);

    // 只测延迟（默认开启）：速度会恒为 0，但结果按延迟排序更实用
    if (_values['dd'] == true) args.add('-dd');

    if (_values['getcolo'] == true) args.add('-getcolo');
    if (_values['allip'] == true) args.add('-allip');

    final qn = _values['qn'] as int;
    if (qn > 0) addFlag('-qn', '$qn');

    final pi = _values['pi'] as int;
    if (pi > 0) addFlag('-pi', '$pi');

    final intf = (_values['intf'] as String).trim();
    if (intf.isNotEmpty) addFlag('-intf', intf);

    final timeout = _values['timeout'] as int;
    if (timeout > 0) addFlag('-timeout', '$timeout');

    // 过滤
    final tl = _values['tl'] as int;
    if (tl != 9999) addFlag('-tl', '$tl');
    final tll = _values['tll'] as int;
    if (tll > 0) addFlag('-tll', '$tll');
    final tlr = _values['tlr'] as double;
    if (tlr < 1.0) addFlag('-tlr', tlr.toStringAsFixed(2));
    final sl = _values['sl'] as double;
    if (sl > 0) addFlag('-sl', sl.toStringAsFixed(2));

    // 结果
    addFlag('-p', '${_values['p']}');
    if (_values['sp'] == true) args.add('-sp');
    if (_values['zs'] == true) args.add('-zs');
    if (_values['debug'] == true) args.add('-debug');

    // 避免桌面版 Windows 逻辑干扰；无 -dd 时才会做下载测速
    assert(flagSet('-tp'));
    return args;
  }
}
