#!/bin/zsh
# LEX 发布：Archive → Developer ID 导出（Xcode 自动签名）→ 公证 → 装订 → DMG
#
# 前置（只需做一次）：
#   1. Xcode → Settings → Accounts 登录付费团队（DEVELOPMENT_TEAM）
#   2. 保存公证凭证：xcrun notarytool store-credentials lex-notary
#
# 用法：
#   ./release.sh             # 构建 + 公证 + 打包到 dist/
#   ./release.sh --github    # 同上，并创建/更新 GitHub Release 上传 DMG + zip
#   LEX_BUILD_NUMBER=2 ./release.sh        # 覆盖 build 号
#   LEX_NOTARY_PROFILE=xxx ./release.sh    # 自定义 notarytool profile
set -euo pipefail
cd "$(dirname "$0")"

PROFILE="${LEX_NOTARY_PROFILE:-lex-notary}"
DIST_DIR="dist"

# ── 1. 团队 / 版本 ──────────────────────────────────────────────
TEAM_ID="${LEX_TEAM_ID:-$(awk -F': *' '/^ *DEVELOPMENT_TEAM:/ {print $2; exit}' project.yml)}"
if [[ -z "$TEAM_ID" ]]; then
  echo "project.yml 中未找到 DEVELOPMENT_TEAM"
  exit 1
fi
VERSION=$(awk -F'"' '/MARKETING_VERSION:/ {print $2; exit}' project.yml)
BUILD_NUMBER="${LEX_BUILD_NUMBER:-$(awk -F'"' '/CURRENT_PROJECT_VERSION:/ {print $2; exit}' project.yml)}"
echo "==> 团队: $TEAM_ID  版本: $VERSION ($BUILD_NUMBER)"

# ── 2. 公证凭证 ──────────────────────────────────────────────────
if ! xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1; then
  echo "公证凭证 profile「$PROFILE」不可用。先保存一次："
  echo "  xcrun notarytool store-credentials $PROFILE --apple-id <你的 Apple ID> --team-id $TEAM_ID"
  echo "（app-specific password 在 account.apple.com → Sign-In and Security → App-Specific Passwords 生成）"
  exit 1
fi

# ── 3. Archive + Developer ID 导出（Xcode 自动签名 / 远程签名）──
xcodegen generate
OUT="build/release"
rm -rf "$OUT/Lex.xcarchive" "$OUT/export"
mkdir -p "$OUT"

echo "==> Archive..."
xcodebuild -project Lex.xcodeproj -scheme Lex -configuration Release \
  -derivedDataPath "$OUT/dd" \
  -archivePath "$OUT/Lex.xcarchive" \
  -destination 'generic/platform=macOS' \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  -allowProvisioningUpdates archive >"$OUT/archive.log" 2>&1 \
  || { echo "Archive 失败:"; tail -30 "$OUT/archive.log"; exit 1; }

cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key>
	<string>developer-id</string>
	<key>signingStyle</key>
	<string>automatic</string>
	<key>teamID</key>
	<string>${TEAM_ID}</string>
	<key>signingCertificate</key>
	<string>Developer ID Application</string>
</dict>
</plist>
EOF

echo "==> 导出 Developer ID 签名包..."
xcodebuild -exportArchive \
  -archivePath "$OUT/Lex.xcarchive" \
  -exportPath "$OUT/export" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" \
  -allowProvisioningUpdates >"$OUT/export.log" 2>&1 \
  || { echo "Export 失败:"; tail -30 "$OUT/export.log"; exit 1; }

APP="$OUT/export/Lex.app"
[[ -d "$APP" ]] || { echo "导出失败，未找到 $APP"; exit 1; }
# Xcode 导出可能带 FinderInfo 等扩展属性，去掉后再校验
xattr -cr "$APP"
lipo -info "$APP/Contents/MacOS/Lex"

# ── 4. 校验签名 ──────────────────────────────────────────────────
codesign --verify --deep --strict --verbose=2 "$APP"
SIGN_INFO=$(codesign -dv --verbose=4 "$APP" 2>&1)
if ! echo "$SIGN_INFO" | grep -q 'Authority=Developer ID Application'; then
  echo "签名不是 Developer ID Application:"; echo "$SIGN_INFO" | grep Authority || true; exit 1
fi
if ! echo "$SIGN_INFO" | grep -q "TeamIdentifier=$TEAM_ID"; then
  echo "TeamIdentifier 不是 $TEAM_ID:"; echo "$SIGN_INFO" | grep TeamIdentifier || true; exit 1
fi
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$APP/Contents/Info.plist")
APP_VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
if [[ "$APP_VERSION" != "$VERSION" ]]; then
  echo "版本不一致: 期望 $VERSION, 产物 $APP_VERSION"; exit 1
fi
echo "==> 签名完成: $BUNDLE_ID $APP_VERSION"
echo "$SIGN_INFO" | grep -E 'Authority|TeamIdentifier|Identifier=|Timestamp=' || true

# ── 5. 公证 App 并装订票据 ───────────────────────────────────────
APP_ZIP="$OUT/LEX-$VERSION.zip"
rm -f "$APP_ZIP"
ditto -c -k --keepParent "$APP" "$APP_ZIP"
echo "==> 提交 App 公证（可能需要几分钟）..."
xcrun notarytool submit "$APP_ZIP" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
echo "==> App 公证并装订完成"

# 备用 zip（与 DMG 内容相同），GitHub Release 一并上传
mkdir -p "$DIST_DIR"
ZIP="$DIST_DIR/LEX-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

# ── 6. 打包 DMG → 公证 → 装订 ────────────────────────────────────
# 本机没有 Developer ID 私钥（远程托管签名），DMG 本身不签名，直接公证并装订票据
DMG_ROOT="$OUT/dmg"
rm -rf "$DMG_ROOT"
mkdir -p "$DMG_ROOT"
ditto --norsrc --noextattr "$APP" "$DMG_ROOT/LEX.app"
ln -sfn /Applications "$DMG_ROOT/Applications"

DMG="$DIST_DIR/LEX-$VERSION.dmg"
mkdir -p "$DIST_DIR"
rm -f "$DMG"
hdiutil create -volname "LEX $VERSION" -srcfolder "$DMG_ROOT" -ov -format UDZO "$DMG" >/dev/null

echo "==> 提交 DMG 公证（可能需要几分钟）..."
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"

# ── 7. Gatekeeper 校验 ───────────────────────────────────────────
echo "==> 校验 Gatekeeper"
spctl -a -t exec -vv "$APP"
spctl -a -t open --context context:primary-signature -vv "$DMG"
shasum -a 256 "$DMG" "$ZIP"

echo ""
echo "发布完成: $DMG"
echo "用户安装: 打开 DMG → 把 LEX 拖进 Applications → 首次启动授权屏幕录制"

# ── 8. （可选）发布到 GitHub Releases ────────────────────────────
if [[ "${1:-}" == "--github" || "${LEX_GITHUB_RELEASE:-0}" == "1" ]]; then
  if ! command -v gh >/dev/null 2>&1; then
    echo "发布到 GitHub 需要 gh CLI：brew install gh && gh auth login"; exit 1
  fi
  REPO="${LEX_GITHUB_REPO:-sunyuan686/lex}"
  TAG="v$VERSION"
  if gh release view "$TAG" -R "$REPO" >/dev/null 2>&1; then
    gh release upload "$TAG" "$DMG" "$ZIP" -R "$REPO" --clobber
  else
    gh release create "$TAG" "$DMG" "$ZIP" -R "$REPO" \
      --title "LEX $VERSION" \
      --notes "## LEX $VERSION

下载 \`LEX-$VERSION.dmg\`，打开后把 LEX 拖进「应用程序」。

- **系统要求**：macOS 14.0 Sonoma 或更高版本；Apple Silicon 与 Intel 通用
- 已使用 Developer ID 签名并通过 Apple 公证，首次打开无需手动放行
- 首次使用截图 OCR 时，按提示在「系统设置 → 隐私与安全性 → 屏幕录制」中授权 LEX"
  fi
  echo "GitHub Release: $(gh release view "$TAG" -R "$REPO" --json url -q .url)"
fi
