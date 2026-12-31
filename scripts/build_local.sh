#!/usr/bin/env bash
# 【v2.18.62】本地 Mac 一键打包未签名 IPA（与 GitHub Actions 编译参数一致）
# 用法：把整个仓库拷到 Mac，终端执行：bash scripts/build_local.sh
# 产物：仓库根目录 GPSTracker_v<版本>_本地.ipa（直接用 TrollStore 安装）
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
echo "==> 项目目录: $ROOT"
echo "==> Xcode: $(xcodebuild -version | tr '\n' ' ')"

# project.yml 是 YAML，直接从文件读取版本号
VER=$(grep -E 'MARKETING_VERSION:' project.yml | head -1 | sed -E 's/.*"([^"]+)".*/\1/')
BUILD=$(grep -E 'CURRENT_PROJECT_VERSION:' project.yml | head -1 | sed -E 's/.*"([^"]+)".*/\1/')
echo "==> 目标版本: $VER (build $BUILD)"

# 1) XcodeGen：优先用现成的，否则拉官方预编译 zip，失败再降级 brew
if ! command -v xcodegen >/dev/null 2>&1; then
  D="$TMPDIR/xcodegen_local"
  mkdir -p "$D"
  if curl -fsSL --retry 3 -o "$D/xcodegen.zip" \
       "https://github.com/yonaskolb/XcodeGen/releases/download/2.49.1/xcodegen.zip"; then
    unzip -qo "$D/xcodegen.zip" -d "$D/pkg"
    BIN=$(find "$D/pkg" -type f -name xcodegen | head -1)
    test -n "$BIN"
    chmod +x "$BIN"
    export PATH="$(dirname "$BIN"):$PATH"
    echo "==> XcodeGen: $("$BIN" --version)"
  else
    echo "==> 预编译包下载失败，改用 brew install xcodegen"
    brew install xcodegen
  fi
else
  echo "==> XcodeGen: $(xcodegen --version)（已安装）"
fi

xcodegen generate

# 2) 高德 SDK（失败则降级为无巡航 SDK 的工程，其余功能正常）
if command -v pod >/dev/null 2>&1; then
  COCOAPODS_DISABLE_STATS=true pod install --no-repo-update || echo "==> pod install 失败，降级无高德 SDK 编译"
else
  echo "==> 未安装 CocoaPods，跳过高德 SDK（可先执行 sudo gem install cocoapods）"
fi

# 3) 无签名 Release 编译（-O 优化，不生成 debug.dylib）
if [ -f GPSTracker.xcworkspace/contents.xcworkspacedata ]; then
  TARGET="-workspace GPSTracker.xcworkspace -scheme GPSTracker"
else
  TARGET="-project GPSTracker.xcodeproj -scheme GPSTracker"
fi

xcodebuild $TARGET \
  -sdk iphoneos \
  -configuration Release \
  -derivedDataPath build \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  COMPILER_INDEXES=NO \
  SWIFT_COMPILATION_MODE=incremental \
  ONLY_ACTIVE_ARCH=YES \
  build

APP=$(find build/Build/Products/Release-iphoneos -maxdepth 1 -name "*.app" | head -1)
test -n "$APP"
ACT_V=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Info.plist")
ACT_B=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$APP/Info.plist")
echo "==> 编译产物: $ACT_V (build $ACT_B)"
if [ "$ACT_V" != "$VER" ] || [ "$ACT_B" != "$BUILD" ]; then
  echo "❌ 产物版本与 project.yml 不一致，已中止" >&2
  exit 1
fi
if find "$APP" -name '*.debug.dylib' | grep -q .; then
  echo "❌ 检测到 debug.dylib（-Onone 调试包），已中止" >&2
  exit 1
fi

# 4) 打包未签名 IPA
OUT="$ROOT/GPSTracker_v${VER}_build${BUILD}_本地.ipa"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/Payload"
cp -R "$APP" "$TMP/Payload/"
(cd "$TMP" && zip -qry "$OUT" Payload)
echo "==> 完成: $OUT ($(du -h "$OUT" | cut -f1))"
echo "==> 用 TrollStore 安装即可；若提示签名，请先安装 Dopamine/越狱环境。"
