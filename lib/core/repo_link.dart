import 'dart:io';

import 'package:flutter/services.dart';

/// 仓库地址与「打开外部链接」能力
///
/// Android 上通过原生 MethodChannel 发出 ACTION_VIEW Intent——
/// Flutter 侧直接 Process.run('am', ...) 会被 SELinux 拦截（untrusted_app），
/// 必须由 Java 侧的 startActivity 完成。
class RepoLink {
  RepoLink._();

  /// 项目仓库
  static const String repoUrl = 'https://github.com/amzzz007/cfst-speedtest';

  /// 首次启动弹窗是否已展示过（持久化键）
  static const String prefKey = 'star_prompt_shown_v1';

  /// 与 MainActivity 里注册的通道名保持一致
  static const MethodChannel _channel =
      MethodChannel('com.dsh.cfstflutter/url');

  /// 用系统浏览器打开 [url]
  ///
  /// 返回 true 表示已成功发出 Intent。失败时调用方可提示用户手动复制地址。
  static Future<bool> open(String url) async {
    // Android：走原生通道
    if (Platform.isAndroid) {
      try {
        final ok = await _channel.invokeMethod<bool>('openUrl', {'url': url});
        if (ok == true) return true;
      } catch (_) {
        // 通道不可用时继续尝试下面的兜底
      }
    }
    // 桌面 / 兜底
    try {
      if (Platform.isMacOS) {
        return (await Process.run('open', [url])).exitCode == 0;
      }
      if (Platform.isLinux) {
        return (await Process.run('xdg-open', [url])).exitCode == 0;
      }
      if (Platform.isWindows) {
        return (await Process.run('cmd', ['/c', 'start', url])).exitCode == 0;
      }
    } catch (_) {}
    return false;
  }

  /// 把地址写入剪贴板（打开失败时的兜底）
  static Future<void> copyUrl() async {
    await Clipboard.setData(const ClipboardData(text: repoUrl));
  }
}
