import 'package:flutter/material.dart';

import '../core/colo_regions.dart';
import '../core/theme.dart';

/// 机场三字码 → 国旗（emoji）
///
/// 用区域指示符（Regional Indicator）合成国旗 emoji，无需图片资源。
/// 三字码先映射到两位国家码（如 HKG→HK、NRT→JP），再拼成 emoji。
class FlagFor {
  FlagFor._();

  /// IATA 机场码前两位 → ISO 国家码的修正表
  /// （大多数情况下机场码前两位就是国家码，这里是例外）
  static const Map<String, String> _codeToCountry = {
    // 中国
    'HKG': 'HK', 'MFM': 'MO', 'TPE': 'TW', 'KHH': 'TW',
    // 日本
    'NRT': 'JP', 'HND': 'JP', 'KIX': 'JP', 'ITM': 'JP', 'FUK': 'JP',
    'CTS': 'JP', 'NGO': 'JP', 'OKA': 'JP',
    // 韩国
    'ICN': 'KR', 'GMP': 'KR', 'PUS': 'KR',
    // 东南亚
    'SIN': 'SG', 'KUL': 'MY', 'BKK': 'TH', 'DMK': 'TH', 'CGK': 'ID',
    'DPS': 'ID', 'MNL': 'PH', 'CEB': 'PH', 'SGN': 'VN', 'HAN': 'VN',
    'PNH': 'KH', 'RGN': 'MM',
    // 南亚
    'DEL': 'IN', 'BOM': 'IN', 'MAA': 'IN', 'BLR': 'IN', 'CCU': 'IN',
    'CMB': 'LK', 'KHI': 'PK', 'DAC': 'BD', 'KTM': 'NP',
    // 中东
    'DXB': 'AE', 'AUH': 'AE', 'DOH': 'QA', 'RUH': 'SA', 'JED': 'SA',
    'KWI': 'KW', 'BAH': 'BH', 'MCT': 'OM', 'TLV': 'IL', 'AMM': 'JO',
    'BEY': 'LB', 'BGW': 'IQ', 'IKA': 'IR', 'IST': 'TR',
    // 欧洲
    'LHR': 'GB', 'LGW': 'GB', 'STN': 'GB', 'MAN': 'GB', 'DUB': 'IE',
    'CDG': 'FR', 'ORY': 'FR', 'AMS': 'NL', 'BRU': 'BE', 'FRA': 'DE',
    'MUC': 'DE', 'BER': 'DE', 'DUS': 'DE', 'HAM': 'DE', 'VIE': 'AT',
    'ZRH': 'CH', 'GVA': 'CH', 'MXP': 'IT', 'LIN': 'IT', 'FCO': 'IT',
    'MAD': 'ES', 'BCN': 'ES', 'LIS': 'PT', 'OPO': 'PT', 'ATH': 'GR',
    'WAW': 'PL', 'PRG': 'CZ', 'BUD': 'HU', 'OTP': 'RO', 'SOF': 'BG',
    'BEG': 'RS', 'ZAG': 'HR', 'CPH': 'DK', 'ARN': 'SE', 'OSL': 'NO',
    'HEL': 'FI', 'KEF': 'IS', 'LED': 'RU', 'SVO': 'RU', 'DME': 'RU',
    'KBP': 'UA',
    // 北美
    'LAX': 'US', 'SFO': 'US', 'SJC': 'US', 'OAK': 'US', 'SEA': 'US',
    'PDX': 'US', 'SAN': 'US', 'LAS': 'US', 'PHX': 'US', 'DEN': 'US',
    'DFW': 'US', 'IAH': 'US', 'ORD': 'US', 'MSP': 'US', 'DTW': 'US',
    'ATL': 'US', 'MIA': 'US', 'MCO': 'US', 'IAD': 'US', 'DCA': 'US',
    'BWI': 'US', 'PHL': 'US', 'EWR': 'US', 'JFK': 'US', 'LGA': 'US',
    'BOS': 'US', 'HNL': 'US', 'GUM': 'GU',
    'YYZ': 'CA', 'YVR': 'CA', 'YUL': 'CA', 'YYC': 'CA',
    'MEX': 'MX', 'CUN': 'MX', 'GDL': 'MX',
    // 南美
    'GRU': 'BR', 'GIG': 'BR', 'EZE': 'AR', 'SCL': 'CL', 'LIM': 'PE',
    'BOG': 'CO', 'UIO': 'EC', 'CCS': 'VE', 'MVD': 'UY', 'ASU': 'PY',
    'VVI': 'BO',
    // 大洋洲
    'SYD': 'AU', 'MEL': 'AU', 'BNE': 'AU', 'PER': 'AU', 'ADL': 'AU',
    'AKL': 'NZ', 'CHC': 'NZ', 'WLG': 'NZ', 'NAN': 'FJ',
    // 非洲
    'JNB': 'ZA', 'CPT': 'ZA', 'DUR': 'ZA', 'CAI': 'EG', 'NBO': 'KE',
    'LOS': 'NG', 'ACC': 'GH', 'CMN': 'MA', 'ALG': 'DZ', 'TUN': 'TN',
    'ADD': 'ET', 'DAR': 'TZ', 'MRU': 'MU', 'TNR': 'MG',
    // 中亚 / 高加索
    'NQZ': 'KZ', 'ALA': 'KZ', 'TAS': 'UZ', 'GYD': 'AZ', 'TBS': 'GE',
    'EVN': 'AM', 'UUS': 'RU',
  };

  /// 三字码 → 国旗 emoji；未知返回空字符串
  static String emoji(String code) {
    final c = code.trim().toUpperCase();
    final cc = _codeToCountry[c] ?? _guess(c);
    if (cc == null || cc.length != 2) return '';
    const base = 0x1F1E6; // 'A'
    final a = cc.codeUnitAt(0) - 0x41 + base;
    final b = cc.codeUnitAt(1) - 0x41 + base;
    return String.fromCharCodes([a, b]);
  }

  /// 兜底猜测：机场码前两位常见即国家码
  static String? _guess(String code) {
    if (code.length < 2) return null;
    final two = code.substring(0, 2);
    if (two.codeUnits.every((u) => u >= 0x41 && u <= 0x5A)) return two;
    return null;
  }
}

/// 地区码徽标：半透明国旗铺底 + 三字码
class FlagBadge extends StatelessWidget {
  final String code;
  final bool showName;

  const FlagBadge({super.key, required this.code, this.showName = false});

  @override
  Widget build(BuildContext context) {
    final reg = lookupColo(code);
    final flag = FlagFor.emoji(code);

    return ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 半透明国旗背景层
          if (flag.isNotEmpty)
            Positioned.fill(
              child: FittedBox(
                fit: BoxFit.cover,
                child: Opacity(
                  opacity: 0.22,
                  child: Text(
                    flag,
                    style: const TextStyle(fontSize: 40),
                  ),
                ),
              ),
            ),
          // 底色（浅橙）
          Positioned.fill(
            child: ColoredBox(
              color: CfstColors.primaryTint.withValues(alpha: flag.isEmpty ? 1 : 0.55),
            ),
          ),
          // 文字
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  code.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: CfstColors.primaryDeep,
                  ),
                ),
                if (showName && reg != null)
                  Text(
                    reg.nameZh,
                    style: const TextStyle(
                      fontSize: 8.5,
                      height: 1.2,
                      color: CfstColors.textTertiary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
