import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// 顶部浅橙渐变区（浅色主题）
class HeaderGradient extends StatelessWidget {
  final double height;
  final String title;
  final Widget? capsule;
  final double titleTop;
  final double capsuleTop;

  const HeaderGradient({
    super.key,
    this.height = 280,
    this.title = '位置',
    this.capsule,
    this.titleTop = 72,
    this.capsuleTop = 128,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 渐变底：浅橙 → 页面底色
          Positioned.fill(
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    CfstColors.headerTop,
                    CfstColors.headerMid,
                    CfstColors.bg,
                  ],
                  stops: [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ),
          // 柔光团，增加层次
          Positioned(
            top: titleTop * 0.4,
            left: 0,
            right: 0,
            child: Center(
              child: ImageFiltered(
                imageFilter: ui.ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: Container(
                  width: 320,
                  height: 96,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(48),
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFFFC48A).withValues(alpha: 0.55),
                        const Color(0xFFFFD9B5).withValues(alpha: 0.25),
                        const Color(0xFFFFE8D2).withValues(alpha: 0),
                      ],
                      stops: const [0, 0.55, 0.9],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // 标题
          Positioned(
            top: titleTop,
            left: 0,
            right: 0,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 23,
                height: 1.1,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.4,
                color: CfstColors.textPrimary,
              ),
            ),
          ),
          // 定位胶囊
          if (capsule != null)
            Positioned(
              top: capsuleTop,
              left: 0,
              right: 0,
              child: Center(child: capsule!),
            ),
        ],
      ),
    );
  }
}

/// 「国家 · IP」胶囊（浅色玻璃效果）
class LocationPill extends StatelessWidget {
  final String country;
  final String ip;
  final bool loading;
  final bool maskIp;
  final VoidCallback? onTap;

  const LocationPill({
    super.key,
    required this.country,
    required this.ip,
    this.loading = false,
    this.maskIp = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x33E8823A)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0x148A6A4A),
                  blurRadius: 18,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (loading)
                  const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(CfstColors.primary),
                    ),
                  )
                else
                  Text(
                    country,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: CfstColors.textPrimary,
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 9),
                  child: Text(
                    '·',
                    style: TextStyle(fontSize: 16, color: CfstColors.textTertiary),
                  ),
                ),
                Text(
                  maskIp ? _mask(ip) : ip,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    color: CfstColors.primarySoft,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _mask(String ip) {
    if (ip.contains(':')) {
      final p = ip.split(':');
      if (p.length > 2) return '${p[0]}:${p[1]}:***';
      return ip;
    }
    final p = ip.split('.');
    if (p.length == 4) return '${p[0]}.${p[1]}.***.${p[3]}';
    return ip;
  }
}
