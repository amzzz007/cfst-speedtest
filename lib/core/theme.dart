import 'package:flutter/material.dart';

/// CFST Flutter 版配色 —— 浅色 + 浅橙色主题
class CfstColors {
  CfstColors._();

  // ===== 背景层次（浅色）=====
  static const bg = Color(0xFFFDF8F3); // 页面底色（米白带暖调）
  static const surface = Color(0xFFFFFFFF); // 卡片面
  static const surfaceAlt = Color(0xFFFBF3EA); // 次级面（导航栏等）
  static const card = Color(0xFFFFFFFF); // 卡片
  static const cardTop = Color(0xFFFFFBF7); // 卡片渐变顶部
  static const fieldBg = Color(0xFFF7EEE4); // 输入框底色

  // ===== 品牌橙 =====
  static const primary = Color(0xFFF59B4B); // 主色（浅橙）
  static const primaryDeep = Color(0xFFE8823A); // 按下/强调
  static const primarySoft = Color(0xFFE07B39); // 文字强调（深一点保证对比度）
  static const primaryTint = Color(0xFFFFF1E3); // 浅橙底
  static const navActive = Color(0xFFF59B4B); // 导航选中

  // ===== 头部渐变（浅橙）=====
  static const headerTop = Color(0xFFFFD9B5);
  static const headerMid = Color(0xFFFFE8D2);
  static const headerBottom = Color(0xFFFDF8F3);

  // ===== 语义色 =====
  static const mint = Color(0xFF2BA98A); // 速度/成功
  static const warning = Color(0xFFE89B2E);
  static const danger = Color(0xFFD9534F);
  static const info = Color(0xFF4A90D9);

  // ===== 文本 =====
  static const textPrimary = Color(0xFF2E2A26); // 主文字（暖黑）
  static const textSecondary = Color(0xFF6B6259); // 次要文字
  static const textTertiary = Color(0xFF9A9086); // 弱文字
  static const textOnPrimary = Color(0xFFFFFFFF); // 橙底上的文字
  static const divider = Color(0x14000000);

  // ===== 地图（浅色）=====
  static const mapBg = Color(0xFFFDF8F3); // 海洋底色
  static const landFill = Color(0xFFF0E4D6); // 陆地填充（暖米色）
  static const landStroke = Color(0xFFDCCBB8); // 陆地描边

  // ===== 地区热度（浅橙 → 深橙）=====
  static const regionLight = Color(0xFFFFC98F); // IP 少
  static const regionDeep = Color(0xFFE2701F); // IP 多
  static const selfPin = Color(0xFF4A90D9); // 本机位置（蓝，便于区分）

  // ===== 数量标签 =====
  static const badgeBg = Color(0xFFE8823A);
  static const badgeText = Color(0xFFFFFFFF);

  // ===== 卡片阴影 =====
  static const shadow = Color(0x0F8A6A4A);
}

class CfstTheme {
  CfstTheme._();

  static ThemeData light() {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: CfstColors.bg,
      colorScheme: base.colorScheme.copyWith(
        primary: CfstColors.primary,
        onPrimary: CfstColors.textOnPrimary,
        secondary: CfstColors.primarySoft,
        surface: CfstColors.surface,
        onSurface: CfstColors.textPrimary,
        error: CfstColors.danger,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: CfstColors.textPrimary,
        displayColor: CfstColors.textPrimary,
      ),
      dividerTheme: const DividerThemeData(
        color: CfstColors.divider,
        thickness: 1,
        space: 1,
      ),
      sliderTheme: SliderThemeData(
        trackHeight: 6,
        activeTrackColor: CfstColors.primary,
        inactiveTrackColor: const Color(0xFFF0E5D9),
        thumbColor: CfstColors.primary,
        overlayColor: CfstColors.primary.withValues(alpha: 0.14),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
      ),
      // Switch 主题：
      // 之前 thumbColor 在选中态用白色、trackColor 用浅橙，两者对比不足，
      // 加上 trackOutlineColor 被设为透明，开启态的轨道会糊成一大块橙色，
      // 视觉上拇指球"消失"。这里改成深橙轨道 + 纯白拇指 + 描边，保证可辨识。
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Colors.white
              : const Color(0xFFFFFFFF),
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? CfstColors.primaryDeep
              : const Color(0xFFE0D3C4),
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? CfstColors.primaryDeep
              : const Color(0xFFCFC0AF),
        ),
        thumbIcon: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? const Icon(Icons.check, size: 12, color: CfstColors.primaryDeep)
              : null,
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: CfstColors.surfaceAlt,
        contentTextStyle: TextStyle(color: CfstColors.textPrimary),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: CfstColors.surface,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: CfstColors.bg,
        foregroundColor: CfstColors.textPrimary,
        elevation: 0,
        centerTitle: false,
      ),
    );
  }
}

/// 统一圆角 / 间距 token
class CfstRadius {
  CfstRadius._();
  static const double card = 20;
  static const double chip = 12;
  static const double button = 14;
  static const double navActive = 14;
}

class CfstGap {
  CfstGap._();
  static const double page = 18;
  static const double section = 16;
  static const double card = 12;
}
