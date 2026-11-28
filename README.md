<div align="center">

<img src="docs/icon.svg" width="120" alt="CFST 测速图标">

# CFST 测速

**Cloudflare 优选 IP 测速工具 · Flutter 安卓版**

从 Cloudflare 全球网络中测出对你最快的那几个 IP，用来加速你的网站、代理节点或 DNS。

[![Build APK](https://github.com/amzzz007/cfst-speedtest/actions/workflows/build.yml/badge.svg)](https://github.com/amzzz007/cfst-speedtest/actions/workflows/build.yml)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Android%208.0%2B-3DDC84.svg)](#)
[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B.svg)](https://flutter.dev)

</div>

---

## 它解决什么问题

Cloudflare 在全球有 300 多个机房，但**你的网络到不同 IP 的速度天差地别**。有些绕美延迟 300ms，有些直连香港只有 30ms。

CFST 测速会：

1. 从 Cloudflare 官方 IP 段中抽样出几千个候选 IP
2. 逐个测 TCP 握手延迟，筛出快的那批
3. 按你要的数量做下载测速，排出最终榜单

拿到结果后，把 `IP:端口` 填进你的 hosts、代理节点或 DNS 脚本即可。

## 功能

### 测速

- **TCPing / HTTPing 两种模式** — TCPing 最快最省流量；HTTPing 能直接拿到机房三字码（HKG、NRT、LAX…）
- **25 项参数全支持** — 与上游命令行参数一一对应，分组展示、滑动即存、单项可恢复默认
- **多端口并发** — 443 / 2053 / 2087 / 2096 / 8443 可多选，每个端口各测一遍
- **地区筛选** — 多选香港、东京、新加坡等常用机房
- **实时进度** — 结构化事件驱动，进度环平滑补间，可用 IP 数实时增长
- **优雅停止** — 中途停止会结算已测结果，不会丢弃数据

### 结果

- 按速度 / 延迟 / 丢包率排序，默认展示前 10 条
- 每条结果是 `IP:端口 #备注` 格式，`#` 之后是注释，任何工具都只读前面的地址
- 点击复制单条，或一次性复制全部、导出 CSV

### 本机网络

- **公网 IP 探测** — 出口 IP、归属国家 / 城市、运营商、经纬度（四级接口兜底）
- **世界地图定位** — 墨卡托投影，本机位置标记 + 测速结果的机房分布热力
- **网络类型识别** — WiFi / 移动网络 / 有线 / VPN
- **连通性自检** — 直连 Cloudflare 边缘 IP，一眼看出是网络问题还是引擎问题

### 界面

浅色 + 浅橙主题，底部四页导航：**首页 / 结果 / 参数 / 设置**。

## 界面预览

<div align="center">

<img src="docs/icon.png" width="96" alt="图标">

<sub>浅色 + 浅橙主题 · 底部四页导航：首页 / 结果 / 参数 / 设置</sub>

</div>

## 下载安装

前往 [Releases](https://github.com/amzzz007/cfst-speedtest/releases/latest) 下载最新的 `app-release.apk`，传到手机安装即可。

- 需要 Android 8.0（API 26）及以上
- 仅支持 arm64-v8a
- 安装包约 13 MB

> 未上架应用商店，安装时系统可能提示「未知来源」，属正常现象。

## 快速上手

1. **打开 App** — 首页会自动探测你的公网 IP 并在世界地图上定位
2. **点「开始测速」** — 默认只测延迟，手机 WiFi 下约 1~2 分钟
3. **看结果** — 首页下方按延迟升序排列，点任意一行即复制

### 结果怎么用

拿到 `103.21.244.211:443` 这样的结果后，常见用法：

| 场景 | 做法 |
|---|---|
| 网站加速 | 把你的 CF 域名解析到这个 IP（或 CNAME 优选） |
| 代理节点 | 节点地址填优选 IP，端口填对应端口，SNI 保持原域名不变 |
| 路由器 / 软路由 | 写进 hosts 或 DDNS 脚本，配合定时任务自动更新 |
| 只想看线路质量 | 看机房码分布：HKG/SIN 多说明亚洲线路好，全 LAX 说明绕美 |

## 参数说明

<details>
<summary><b>目标参数</b></summary>

| 参数 | 说明 |
|---|---|
| `-tp` 测速端口 | 可多选。CF 常用 443 / 2053 / 2087 / 2096 / 8443 |
| `-url` 延迟测速地址 | 仅 HTTPing 模式和 `-getcolo` 使用，必须是 CF 托管域名 |
| `-durl` 下载测速地址 | 下载测速实际下载的文件，必须 CF 托管且能直连 |
| `-ipv6` | 使用内置 IPv6 段 |
</details>

<details>
<summary><b>测试参数</b></summary>

| 参数 | 默认 | 说明 |
|---|---|---|
| `-n` 延迟测速线程 | 200 | 并发数。手机建议 50~300，过高易被判定扫描 |
| `-t` 延迟测速次数 | 4 | 每个 IP 测几次取平均 |
| `-tn` 可用数量提前结束 | 0 | 凑够 N 个可用 IP 就结束延迟测速 |
| `-dn` 下载测速数量 | 10 | 延迟最低的前 N 个进入下载测速 |
| `-dt` 下载测速时间 | 10 | 单个 IP 最多下载多少秒 |
| `-dd` 只测延迟 | **开** | 跳过下载测速，速度快数倍 |
| `-httping` 测速模式 | TCPing | HTTPing 能拿到机房码，但更像扫描 |
| `-cfcolo` 匹配地区 | 全部 | 多选，如 HKG、NRT、SIN |
| `-qn` 总测速 IP 数量 | 0 | 从 IP 段均匀采样，如 1000 |
| `-pi` 每次 ping 间隔 | 0 | 单 IP 每次测速的间隔毫秒数 |
| `-timeout` 程序超时 | 0 | 整个程序最多跑多少秒 |
</details>

<details>
<summary><b>过滤参数</b></summary>

| 参数 | 默认 | 说明 |
|---|---|---|
| `-tl` 平均延迟上限 | 9999 | 只保留低于该延迟的 IP。9999 为不过滤 |
| `-tll` 平均延迟下限 | 0 | 排除延迟低得反常的假 IP |
| `-tlr` 丢包率上限 | 1.00 | 0 表示不允许丢包 |
| `-sl` 下载速度下限 | 0 | 达到该速度才保留 |
</details>

<details>
<summary><b>结果参数</b></summary>

| 参数 | 默认 | 说明 |
|---|---|---|
| `-p` 结果展示条数 | 10 | 0 为全部显示 |
| `-sp` 显示端口 | 开 | 结果里显示 `IP:PORT` |
| `-zs` 综合排序 | 关 | 按速度 + 延迟 + 丢包综合评分排序 |
| `-debug` 调试输出 | 关 | 把失败原因写进运行日志 |
</details>

## 常见问题

<details>
<summary><b>测出来可用 IP 是 0 个</b></summary>

按顺序排查：

1. **跑一次「设置 → 网络自检」** — 会直连 6 个 Cloudflare 边缘 IP，直接告诉你通不通
2. **关掉代理 / VPN** — v2rayNG、Clash、Proton 等会接管全部流量，测速数据没有参考意义（App 已自动清除代理环境变量，但系统级 VPN 仍会影响）
3. **放宽延迟上限** — 蜂窝网络延迟普遍 190ms+，把 `-tl` 调到 9999 看真实分布
4. **降低线程数** — `-n` 调到 50，避免被运营商限速
</details>

<details>
<summary><b>结果速度全是 0.00 MB/s</b></summary>

说明开了「只测延迟」（`-dd`，默认开启），速度列恒为 0 是正常的。

关掉「只测延迟」才会做下载测速。但注意默认的下载地址在你的网络下可能带宽不足，测出的速度会偏低。
</details>

<details>
<summary><b>机房码全是 N/A</b></summary>

TCPing 模式不产生 HTTP 请求，本来就没有机房码。三个办法：

- 勾选「强制获取地区码 `-getcolo`」
- 改用 HTTPing 模式
- 不关心的话直接忽略
</details>

<details>
<summary><b>中途停止后没有结果</b></summary>

从 2.5.0 起已修复。引擎收到停止请求后会结算已测结果并输出，不会丢弃数据。
</details>

<details>
<summary><b>应用无法安装 / 闪退</b></summary>

- 确认是 Android 8.0+ 且为 arm64 设备
- 与旧版「CFST 安卓版」共存（包名不同：`com.dsh.cfstflutter`）
- 若提示签名冲突，先卸载同名旧包
</details>

## 自行构建

### GitHub Actions（推荐）

推送到 `main` 分支，或在 Actions 页面手动触发 `Build APK`，几分钟后从 Artifacts 下载。

打 `v*` 标签会自动创建 Release 并附加 APK。

### 本地构建

```bash
flutter pub get
flutter build apk --release --target-platform android-arm64
```

产物：`build/app/outputs/flutter-apk/app-release.apk`

## 项目结构

```
lib/
├── main.dart                 入口
├── core/
│   ├── theme.dart            浅色 + 浅橙主题
│   ├── params.dart           25 项参数定义与命令行生成
│   ├── models.dart           SpeedResult / RunProgress
│   ├── engine.dart           测速引擎封装（gui-engine 协议）
│   ├── ip_probe.dart         公网 IP / 网络类型探测
│   ├── net_diag.dart         连通性自检
│   ├── colo_regions.dart     机场码 → 经纬度 / 国家
│   ├── app_state.dart        全局状态
│   └── prefs.dart            纯 Dart 键值持久化
├── features/
│   ├── root_shell.dart       底部导航容器
│   ├── home_page.dart        首页（地图 + 测速）
│   ├── results_page.dart     结果页
│   ├── params_page.dart      参数页
│   └── settings_page.dart    设置页
└── widgets/
    ├── world_map.dart        墨卡托地图 + 机房热力
    ├── header_gradient.dart  渐变头部 + 位置胶囊
    ├── progress_ring.dart    环形进度
    ├── flag_badge.dart       地区码 + 半透明国旗
    ├── tab_bar.dart          底部导航
    └── common.dart           通用组件
```

## 技术说明

**测速引擎**复用了上游 Go 引擎，以子进程方式运行，通过 `gui-engine` 子命令获取结构化 JSON 事件：

```json
{"type":"progress","phase":"ping","done":508,"total":5955,"usable":27}
{"type":"result","result":[{"display":"103.21.244.211:443","delay_ms":92.1,...}]}
{"type":"done"}
```

停止测速通过**哨兵文件**实现——写入 `STOP` 文件后引擎会结算已测结果，这是引擎原生支持的优雅退出方式。

引擎二进制以 `jniLibs` 打包（Android 10+ 只允许从 `nativeLibraryDir` 执行），并通过 `extractNativeLibs=true` 确保安装时正确解压。

## 致谢

本项目站在这些项目的肩膀上：

- [XIU2/CloudflareSpeedTest](https://github.com/XIU2/CloudflareSpeedTest) — 测速核心的原始实现
- [masgzy/CloudflareST](https://github.com/masgzy/CloudflareST) — 本项目使用的引擎分支（v2.3.5-mod-3.6）
- [GuangYu-yu/CloudflareST-Rust](https://github.com/GuangYu-yu/CloudflareST-Rust) — 功能与设计参考
- [Natural Earth](https://www.naturalearthdata.com/) — 世界地图数据
- [Kubai Icons](https://github.com/kubai087/kubai-icons) — 图标设计规范参考

## 许可

[GPL-3.0](LICENSE)

测速引擎遵循 GPL-3.0 协议。本项目仅用于网络测速与选路，**Cloudflare CDN 明文禁止以代理方式滥用**，请遵守服务条款，自行承担使用风险。
