#!/bin/bash
# CFST Flutter 版 —— 无 Gradle 打包脚本（aarch64 / proot 环境专用）
#
# 背景：本机为 aarch64 + proot，Gradle 的编译守护进程无法 fork、SDK 自带
# aapt2/zipalign 为 x86-64，导致 Gradle 构建每步假死。本脚本绕开 Gradle，
# 全部使用 原生 arm64 或 纯 Java 工具：
#   aapt2   -> Ubuntu 打包的原生 aarch64 版
#   zipalign-> Ubuntu 打包的原生 aarch64 版
#   javac/d8/apksigner/keytool -> JDK / build-tools 的纯 Java 包装
#
# 用法: ./pkg.sh            完整打包（含 flutter bundle）
#       ./pkg.sh --no-bundle  跳过 flutter bundle（仅重打壳，改 Java/资源时用）
set -euo pipefail

ROOT=/root/work/cfst_flutter_new
OUT=$ROOT/out
WORK=$OUT/work
BT=/opt/sdk/android/build-tools/36.0.0
AAPT2=/opt/aapt2-native/aapt2
ZIPALIGN=/tmp/za/usr/lib/android-sdk/build-tools/debian/zipalign
ANDROID_JAR=/opt/sdk/android/platforms/android-36/android.jar
PKG=com.dsh.cfst
VER_NAME=2.0.0
VER_CODE=200
MIN_SDK=24
TARGET_SDK=36

export JAVA_HOME=/opt/jdk17
export PATH=/opt/jdk17/bin:$PATH
export FLUTTER_ROOT=/opt/sdk/flutter
export PUB_HOSTED_URL=https://pub.flutter-io.cn
export FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn

M2=/root/.gradle/caches/modules-2/files-2.1

log(){ echo -e "\033[32m[pkg]\033[0m $*"; }

rm -rf "$WORK"; mkdir -p "$WORK"/{flat,gen,classes,dex,apk,res,lib,assets}

# ---------- 0. flutter bundle（Dart -> flutter_assets） ----------
if [ "${1:-}" != "--no-bundle" ]; then
  log "flutter build bundle (android-arm64)"
  (cd "$ROOT" && /opt/sdk/flutter/bin/cache/dart-sdk/bin/dart \
     /opt/sdk/flutter/bin/cache/flutter_tools.snapshot \
     build bundle --target-platform android-arm64 > "$WORK/bundle.log" 2>&1) \
     || { tail -20 "$WORK/bundle.log"; exit 1; }
fi
ASSETS=$ROOT/build/flutter_assets
[ -d "$ASSETS" ] || { echo "缺少 flutter_assets，先跑 flutter build bundle"; exit 1; }

# ---------- 1. 收集依赖 jar / aar ----------
log "收集依赖"
DEPS_FILE=$ROOT/tools/deps.txt
: > "$WORK/jars.txt"; : > "$WORK/aars.txt"
while read -r coord; do
  g=${coord%%:*}; rest=${coord#*:}; a=${rest%%:*}; v=${rest#*:}
  f=$(find "$M2/$g/$a/$v" -name "$a-$v.aar" 2>/dev/null | head -1) || true
  if [ -n "$f" ]; then echo "$f" >> "$WORK/aars.txt"; continue; fi
  f=$(find "$M2/$g/$a/$v" -name "$a-$v.jar" 2>/dev/null | head -1) || true
  if [ -z "$f" ]; then
    # Kotlin 多平台库的类在 -jvm 变体里；bom/metadata 无 jar 可跳过
    f=$(find "$M2/$g/$a-jvm/$v" -name "$a-jvm-$v.jar" 2>/dev/null | head -1) || true
  fi
  if [ -n "$f" ]; then echo "$f" >> "$WORK/jars.txt"; continue; fi
  echo "-- 跳过(无 jar 产物): $coord" >&2
done < "$DEPS_FILE"
log "jars=$(wc -l < "$WORK/jars.txt") aars=$(wc -l < "$WORK/aars.txt")"

# ---------- 2. 解包 aar：classes.jar + res ----------
log "解包 aar"
: > "$WORK/aar_classes.txt"; : > "$WORK/aar_res.txt"
i=0
while read -r aar; do
  i=$((i+1)); d="$WORK/aar$i"; mkdir -p "$d"
  python3 - "$aar" "$d" <<'PY'
import zipfile,sys,os
z=zipfile.ZipFile(sys.argv[1]); d=sys.argv[2]
z.extractall(d)
cj=os.path.join(d,'classes.jar')
if os.path.exists(cj):
    with zipfile.ZipFile(cj) as z2: z2.extractall(os.path.join(d,'classes'))
PY
  [ -d "$d/classes" ] && echo "$d/classes" >> "$WORK/aar_classes.txt"
  [ -d "$d/res" ] && echo "$d/res" >> "$WORK/aar_res.txt"
done < "$WORK/aars.txt"

# ---------- 3. aapt2 compile 所有 res ----------
log "aapt2 compile"
: > "$WORK/flats.txt"
compile_dir(){
  local src=$1 out=$2
  "$AAPT2" compile --dir "$src" -o "$out" 2>>"$WORK/aapt2c.err" || { echo "aapt2 compile 失败: $src"; tail -5 "$WORK/aapt2c.err"; exit 1; }
  echo "$out" >> "$WORK/flats.txt"
}
n=0
while read -r r; do n=$((n+1)); compile_dir "$r" "$WORK/flat/aar$n.zip"; done < "$WORK/aar_res.txt"
compile_dir "$ROOT/android/app/src/main/res" "$WORK/flat/app.zip"

# ---------- 4. 处理 manifest 占位符 ----------
log "处理 manifest"
python3 - "$ROOT/android/app/src/main/AndroidManifest.xml" "$WORK/AndroidManifest.xml" <<PY
import sys,re
s=open(sys.argv[1]).read()
s=s.replace('\${applicationName}','android.app.Application')
# 顶层 manifest 标签注入 package / 权限 / debuggable / startup provider
s=s.replace('<manifest ', '<manifest package="$PKG" ',1)
s=s.replace('<application', '''<uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
    <application android:debuggable="true"''',1)
s=s.replace('</activity>','''</activity>
        <provider
            android:name="androidx.startup.InitializationProvider"
            android:authorities="$PKG.androidx-startup"
            android:exported="false">
            <meta-data
                android:name="androidx.lifecycle.ProcessLifecycleInitializer"
                android:value="androidx.startup" />
        </provider>''',1)
open(sys.argv[2],'w').write(s)
PY

# ---------- 5. aapt2 link ----------
log "aapt2 link"
LINK_ARGS=()
while read -r f; do LINK_ARGS+=(-R "$f"); done < "$WORK/flats.txt"
# link 用 AGP 版 aapt2（经 qemu 单次调用约 5s）：
# Debian 原生 aapt2 2.19 解析不了新版 android.jar 的资源表
AAPT2_LINK=/opt/aapt2-shim/aapt2q
"$AAPT2_LINK" link -o "$WORK/base.apk" \
  -I "$ANDROID_JAR" \
  --manifest "$WORK/AndroidManifest.xml" \
  --java "$WORK/gen" \
  --min-sdk-version "$MIN_SDK" --target-sdk-version "$TARGET_SDK" \
  --version-code "$VER_CODE" --version-name "$VER_NAME" \
  --auto-add-overlay "${LINK_ARGS[@]}" 2>"$WORK/aapt2l.err" \
  || { echo "aapt2 link 失败"; tail -20 "$WORK/aapt2l.err"; exit 1; }

# ---------- 6. javac ----------
log "javac"
CP="$ANDROID_JAR"
while read -r j; do CP="$CP:$j"; done < "$WORK/jars.txt"
EJ=$(grep flutter_embedding "$WORK/jars.txt" | head -1)
CP="$CP:$EJ"
find "$WORK/gen" "$ROOT/android/app/src/main/java" -name "*.java" > "$WORK/srcs.txt"
javac -nowarn -source 17 -target 17 \
  -classpath "$ANDROID_JAR:$CP" -d "$WORK/classes" @"$WORK/srcs.txt" 2>"$WORK/javac.err" \
  || { echo "javac 失败"; tail -20 "$WORK/javac.err"; exit 1; }

# ---------- 7. d8 ----------
log "d8"
mkdir -p "$WORK/dex"
{
  echo "$WORK/classes"
  cat "$WORK/jars.txt"
  cat "$WORK/aar_classes.txt"
} > "$WORK/d8_inputs.txt"
"$BT/d8" --release --min-api "$MIN_SDK" --lib "$ANDROID_JAR" \
  --output "$WORK/dex" @"$WORK/d8_inputs.txt" \
  2>"$WORK/d8.err" || { echo "d8 失败"; tail -20 "$WORK/d8.err"; exit 1; }

# ---------- 8. 组装 APK ----------
log "组装"
mkdir -p "$WORK/apk/lib/arm64-v8a" "$WORK/apk/assets"
cp -r "$ASSETS" "$WORK/apk/assets/flutter_assets"
# 引擎 so + 测速引擎 so
EJAR=$(grep "arm64_v8a_debug" "$WORK/jars.txt" | head -1)
python3 - "$EJAR" "$WORK/apk/lib/arm64-v8a" <<'PY'
import zipfile,sys,os
z=zipfile.ZipFile(sys.argv[1]); dst=sys.argv[2]
for n in z.namelist():
    if n.startswith('lib/arm64-v8a/') and n.endswith('.so'):
        data=z.read(n)
        open(os.path.join(dst,os.path.basename(n)),'wb').write(data)
        os.chmod(os.path.join(dst,os.path.basename(n)),0o755)
PY
cp "$ROOT/android/app/src/main/jniLibs/arm64-v8a/libcfst.so" "$WORK/apk/lib/arm64-v8a/"
python3 - "$WORK/base.apk" "$WORK/dex" "$WORK/apk" "$OUT/cfst-debug-unsigned.apk" <<'PY'
import zipfile,sys,os,shutil
base,dexdir,extra,out=sys.argv[1:5]
zin=zipfile.ZipFile(base)
zout=zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED)
for i in zin.infolist():
    zout.writestr(i, zin.read(i.filename))
# dex
for f in sorted(os.listdir(dexdir)):
    if f.endswith('.dex'):
        zout.write(os.path.join(dexdir,f), f, zipfile.ZIP_STORED)
# 追加内容
for root,_,files in os.walk(extra):
    for fn in files:
        p=os.path.join(root,fn)
        arc=os.path.relpath(p,extra).replace(os.sep,'/')
        comp=zipfile.ZIP_STORED if arc.endswith(('.so','.dex')) else zipfile.ZIP_DEFLATED
        zout.write(p,arc,comp)
zout.close()
PY

# ---------- 9. zipalign + 签名 ----------
log "zipalign + 签名"
KS=$ROOT/tools/cfst.keystore
if [ ! -f "$KS" ]; then
  mkdir -p "$ROOT/tools"
  keytool -genkeypair -v -keystore "$KS" -alias cfst -keyalg RSA -keysize 2048 \
    -validity 10000 -storepass cfst1234 -keypass cfst1234 \
    -dname "CN=CFST, OU=Dev, O=CFST, L=SZ, ST=GD, C=CN" > /dev/null 2>&1
fi
"$ZIPALIGN" -f -p 4 "$OUT/cfst-debug-unsigned.apk" "$OUT/cfst-aligned.apk"
"$BT/apksigner" sign --ks "$KS" --ks-pass pass:cfst1234 --key-pass pass:cfst1234 \
  --out "$OUT/cfst-debug.apk" "$OUT/cfst-aligned.apk"
rm -f "$OUT/cfst-debug-unsigned.apk" "$OUT/cfst-aligned.apk" "$OUT/cfst-aligned.apk.idsig"
log "完成: $OUT/cfst-debug.apk"
ls -la "$OUT/cfst-debug.apk"
