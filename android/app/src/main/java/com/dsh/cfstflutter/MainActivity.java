package com.dsh.cfstflutter;

import android.content.Intent;
import android.net.Uri;

import androidx.annotation.NonNull;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/**
 * 主 Activity。
 *
 * 额外注册一个 MethodChannel，用于「用系统浏览器打开链接」——
 * Flutter 侧无法可靠地启动 Intent（am 命令受 SELinux 限制），
 * 必须由原生侧发出 ACTION_VIEW。
 */
public class MainActivity extends FlutterActivity {

    private static final String CHANNEL = "com.dsh.cfstflutter/url";

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);

        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler((call, result) -> {
                    if (!"openUrl".equals(call.method)) {
                        result.notImplemented();
                        return;
                    }
                    final String url = call.argument("url");
                    if (url == null || url.isEmpty()) {
                        result.error("EMPTY_URL", "url is empty", null);
                        return;
                    }
                    try {
                        Intent intent = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                        startActivity(intent);
                        result.success(true);
                    } catch (Exception e) {
                        result.error("OPEN_FAILED", String.valueOf(e.getMessage()), null);
                    }
                });
    }
}
