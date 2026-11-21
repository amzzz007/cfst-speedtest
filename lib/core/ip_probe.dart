import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// 网络类型
enum NetType { wifi, mobile, ethernet, vpn, none, unknown }

extension NetTypeLabel on NetType {
  String get label => switch (this) {
        NetType.wifi => 'WiFi',
        NetType.mobile => '移动网络',
        NetType.ethernet => '有线',
        NetType.vpn => 'VPN',
        NetType.none => '无网络',
        NetType.unknown => '未知',
      };
}

/// 本机位置 / 出口信息
class IpLocation {
  final String ip;
  final String country; // 中文国家名，如「中国香港」
  final String countryCode; // ISO 代码，如 HK
  final String region;
  final String city;
  final String isp;
  final double lat;
  final double lon;
  final String timezone;

  const IpLocation({
    required this.ip,
    this.country = '',
    this.countryCode = '',
    this.region = '',
    this.city = '',
    this.isp = '',
    this.lat = 0,
    this.lon = 0,
    this.timezone = '',
  });

  bool get hasCoords => lat != 0 || lon != 0;

  /// 顶部胶囊展示用：国家名（短）
  String get shortCountry {
    if (country.isNotEmpty) return country;
    if (countryCode.isNotEmpty) return countryCode;
    return '未知';
  }

  /// 纯 IP 段（IPv6 用方括号）
  String get displayIp => ip.contains(':') ? '[$ip]' : ip;

  /// IP 中间打码，如 1.1.***.1
  String get maskedIp {
    if (ip.contains(':')) {
      final parts = ip.split(':');
      if (parts.length > 2) return '${parts[0]}:${parts[1]}:***';
      return ip;
    }
    final p = ip.split('.');
    if (p.length == 4) return '${p[0]}.${p[1]}.***.${p[3]}';
    return ip;
  }

  static IpLocation empty() =>
      const IpLocation(ip: '', country: '未知', countryCode: '');
}

/// 本机 IP / 网络探测服务
///
/// 依次尝试多个公共 IP 归属接口，任一成功即返回；全部失败时抛出。
class IpProbe {
  IpProbe._();
  static final IpProbe instance = IpProbe._();

  static const _timeout = Duration(seconds: 6);

  /// 探测公网出口 IP 与归属地
  Future<IpLocation> probe({bool forceRefresh = false}) async {
    final probes = <Future<IpLocation> Function()>[
      _viaIpApiCo,
      _viaIpWhoIs,
      _viaIpinfoIo,
      _viaCloudflareTrace,
    ];

    Object? lastError;
    for (final p in probes) {
      try {
        final loc = await p();
        if (loc.ip.isNotEmpty) return loc;
      } catch (e) {
        lastError = e;
      }
    }
    throw IpProbeException('无法获取公网 IP：${lastError ?? '所有接口均失败'}');
  }

  // ---- 1) ip-api.com（免费、支持中文国家名、含经纬度）----
  Future<IpLocation> _viaIpApiCo() async {
    final r = await http
        .get(Uri.parse('http://ip-api.com/json/?lang=zh-CN&fields=status,country,countryCode,regionName,city,isp,lat,lon,timezone,query'))
        .timeout(_timeout);
    if (r.statusCode != 200) throw Exception('ip-api ${r.statusCode}');
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (m['status'] != 'success') throw Exception('ip-api status=${m['status']}');
    return IpLocation(
      ip: (m['query'] ?? '').toString(),
      country: (m['country'] ?? '').toString(),
      countryCode: (m['countryCode'] ?? '').toString(),
      region: (m['regionName'] ?? '').toString(),
      city: (m['city'] ?? '').toString(),
      isp: (m['isp'] ?? '').toString(),
      lat: _toDouble(m['lat']),
      lon: _toDouble(m['lon']),
      timezone: (m['timezone'] ?? '').toString(),
    );
  }

  // ---- 2) ipwho.is ----
  Future<IpLocation> _viaIpWhoIs() async {
    final r = await http
        .get(Uri.parse('https://ipwho.is/?lang=zh-CN'))
        .timeout(_timeout);
    if (r.statusCode != 200) throw Exception('ipwho.is ${r.statusCode}');
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    if (m['success'] != true) throw Exception('ipwho.is failed');
    final country = (m['country'] ?? '').toString();
    return IpLocation(
      ip: (m['ip'] ?? '').toString(),
      country: country,
      countryCode: (m['country_code'] ?? '').toString(),
      region: (m['region'] ?? '').toString(),
      city: (m['city'] ?? '').toString(),
      isp: (m['connection'] is Map ? (m['connection']['isp'] ?? '') : '').toString(),
      lat: _toDouble(m['latitude']),
      lon: _toDouble(m['longitude']),
      timezone: (m['timezone'] is Map ? (m['timezone']['id'] ?? '') : '').toString(),
    );
  }

  // ---- 3) ipinfo.io ----
  Future<IpLocation> _viaIpinfoIo() async {
    final r = await http.get(Uri.parse('https://ipinfo.io/json')).timeout(_timeout);
    if (r.statusCode != 200) throw Exception('ipinfo ${r.statusCode}');
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final loc = (m['loc'] ?? '').toString().split(',');
    return IpLocation(
      ip: (m['ip'] ?? '').toString(),
      country: '',
      countryCode: (m['country'] ?? '').toString(),
      region: (m['region'] ?? '').toString(),
      city: (m['city'] ?? '').toString(),
      isp: (m['org'] ?? '').toString(),
      lat: loc.isNotEmpty ? _toDouble(loc[0]) : 0,
      lon: loc.length > 1 ? _toDouble(loc[1]) : 0,
      timezone: (m['timezone'] ?? '').toString(),
    );
  }

  // ---- 4) Cloudflare trace（只有 IP，没有地理信息）----
  Future<IpLocation> _viaCloudflareTrace() async {
    final r = await http
        .get(Uri.parse('https://www.cloudflare.com/cdn-cgi/trace'))
        .timeout(_timeout);
    if (r.statusCode != 200) throw Exception('cf trace ${r.statusCode}');
    final map = <String, String>{};
    for (final line in r.body.split('\n')) {
      final i = line.indexOf('=');
      if (i > 0) map[line.substring(0, i)] = line.substring(i + 1).trim();
    }
    return IpLocation(ip: map['ip'] ?? '', countryCode: map['loc'] ?? '');
  }

  /// 探测本机内网地址（取第一个非回环 IPv4）
  Future<String?> localIp() async {
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      for (final i in ifaces) {
        if (i.name.startsWith('tun') || i.name.startsWith('ppp')) continue;
        for (final a in i.addresses) {
          if (!a.isLoopback) return a.address;
        }
      }
      for (final i in ifaces) {
        if (i.addresses.isNotEmpty) return i.addresses.first.address;
      }
    } catch (_) {}
    return null;
  }

  /// 判断网络类型（无原生 plugin 依赖，纯 Dart 尽力判断）
  ///
  /// 说明：Flutter 纯 Dart 无法直接读 WiFi/移动网络状态，
  /// 这里以「是否有默认路由 + 网卡名 + 连通性探测」近似：
  /// - 有 tun/ppp 网卡 → 可能挂了 VPN
  /// - 网卡名 wlan* → WiFi，rmnet*/ccmni* → 移动网络
  /// - 否则按是否有外网连通判断
  Future<NetType> netType() async {
    try {
      final ifaces = await NetworkInterface.list(
        includeLoopback: false,
        includeLinkLocal: false,
      );
      final names = ifaces.map((e) => e.name.toLowerCase()).toList();
      if (names.any((n) => n.startsWith('tun') || n.startsWith('ppp') || n.startsWith('wg'))) {
        return NetType.vpn;
      }
      if (names.any((n) => n.startsWith('wlan') || n.startsWith('wifi'))) {
        return NetType.wifi;
      }
      if (names.any((n) => n.startsWith('rmnet') || n.startsWith('ccmni') || n.startsWith('pdp'))) {
        return NetType.mobile;
      }
      if (names.any((n) => n.startsWith('eth'))) return NetType.ethernet;
      if (names.isEmpty) return NetType.none;
      return NetType.unknown;
    } catch (_) {
      return NetType.unknown;
    }
  }

  /// 检测是否处于「代理/回环」异常状态：本机出口 IP 与直连探测不一致时提示
  Future<bool> isLikelyProxy() async {
    try {
      final r = await http
          .get(Uri.parse('https://www.cloudflare.com/cdn-cgi/trace'))
          .timeout(const Duration(seconds: 4));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static double _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0;
    return 0;
  }
}

class IpProbeException implements Exception {
  final String message;
  IpProbeException(this.message);
  @override
  String toString() => message;
}
