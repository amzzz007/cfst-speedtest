# CFST 测速 · Flutter 重构版

CloudflareST（[masgzy/CloudflareST](https://github.com/masgzy/CloudflareST)，基于 [XIU2/CloudflareSpeedTest](https://github.com/XIU2/CloudflareSpeedTest) 修改）的 Flutter 图形界面重构版。

界面参照 `speedtest-ui.html` 设计稿重做：暖紫渐变头部 + 「国家 · IP」玻璃胶囊 + 墨卡托世界地图 + 定位脉冲点 + 测速卡片，底部为 **首页 / 结果 / 参数 / 设置** 四个导航页。

## 功能

- **本机 IP 探测**：公网出口 IP、归属国家/城市、运营商、经纬度（多接口 fallback：ip-api → ipwho.is → ipinfo → Cloudflare trace），并在世界地图上定位打点
- **网络类型识别**：WiFi / 移动网络 / 有线 / VPN（基于网卡名与路由推断，无需原生插件）
- **测速引擎**：复用上游 Go 引擎（v2.3.5-mod-3.6）二进制，以子进程方式运行并解析 stdout 进度、读取 CSV 结果
- **25 项参数全支持**：与命令行参数一一对应，分组展示、滑动即存
- **结果页**：按速度 / 延迟 / 丢包排序，单行复制、全部复制、CSV 导出
- **设置页**：IP 数据源编辑、引擎状态、运行日志、内置教程（3 分钟上手 / 参数说明 / 常见问题 / 复制格式）

## 构建

### GitHub Actions（推荐）

推送到 `main` 或 `master` 分支，或在 Actions 页面手动触发 `Build APK`，几分钟后即可在 **Artifacts** 下载 `cfst-apk`。

打 `v*` 标签时会自动创建 Release 并附加 APK。

### 本地构建

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```

产物：`build/app/outputs/flutter-apk/app-release.apk`

## 测速引擎

App 依赖 `android/app/src/main/jniLibs/arm64-v8a/libcfst.so` —— 这就是上游 Go 引擎（arm64 可执行文件）。

启动子进程时使用它，因此 Android 会把 `jniLibs` 里的文件解到 `nativeLibraryDir`（应用私有、可执行），无需 root。

> 若仓库中未包含该文件，请从 [CloudflareST Releases](https://github.com/masgzy/CloudflareST/releases) 下载 `cfst_linux_arm64`，重命名为 `libcfst.so` 放入该目录。

## 目录结构

```
lib/
  main.dart                  入口
  core/
    theme.dart               配色与主题 token
    params.dart              25 项参数定义 + 命令行生成
    models.dart              SpeedResult / RunProgress
    ip_probe.dart            本机 IP、网络类型探测
    engine.dart              引擎子进程管理与输出解析
    app_state.dart           全局状态
    prefs.dart               纯 Dart 键值持久化
  features/
    root_shell.dart          底部导航容器
    home_page.dart           首页（地图 + 测速）
    results_page.dart        结果页
    params_page.dart         参数页
    settings_page.dart       设置页
  widgets/
    header_gradient.dart     渐变头部 + 位置胶囊
    world_map.dart           墨卡托世界地图 + 脉冲定位
    progress_ring.dart       环形进度
    tab_bar.dart             底部导航
    common.dart              通用组件
assets/data/
  world.json                 世界地图轮廓（压缩后的 GeoJSON）
  ip.txt / ipv6.txt          Cloudflare 官方 IP 段
```

## 许可

测速引擎遵循 GPL-3.0。本项目仅用于网络测速与选路；Cloudflare CDN 明文禁止以代理方式滥用，请自行评估并承担使用风险。
