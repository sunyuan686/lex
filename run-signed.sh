#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")"

IDENTITY=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')
if [[ -z "${IDENTITY}" ]]; then
  echo "未找到 Apple Development 证书。请打开 Xcode → Settings → Accounts 登录，并确认已有 Development 证书。"
  exit 1
fi

# 固定路径：同一 Bundle ID + 同一 Team + 同一安装位置，屏幕录制授权可复用
APP_DST="${HOME}/Applications/LEX.app"
mkdir -p "${HOME}/Applications"

xcodegen generate
xcodebuild -project Lex.xcodeproj -scheme Lex -configuration Debug -derivedDataPath build \
  -destination 'platform=macOS,arch=arm64' \
  DEVELOPMENT_TEAM=6H43LM8996 \
  CODE_SIGNING_ALLOWED=NO build

APP_SRC="build/Build/Products/Debug/Lex.app"
rm -rf "$APP_DST"
ditto --norsrc --noextattr "$APP_SRC" "$APP_DST"

TMP_ENT=$(mktemp /tmp/lex-ent.XXXXXX.plist)
/usr/bin/plutil -create xml1 "$TMP_ENT"
/usr/libexec/PlistBuddy -c "Add :com.apple.security.app-sandbox bool false" "$TMP_ENT"
/usr/libexec/PlistBuddy -c "Add :com.apple.security.get-task-allow bool true" "$TMP_ENT"

codesign --force --sign "$IDENTITY" -o runtime \
  --entitlements "$TMP_ENT" \
  --timestamp=none \
  "$APP_DST"
rm -f "$TMP_ENT"

# 校验必须是团队签名，不能是 adhoc
SIGN_INFO=$(codesign -dv --verbose=2 "$APP_DST" 2>&1)
if echo "$SIGN_INFO" | grep -q 'Signature=adhoc'; then
  echo "签名失败：仍是 adhoc，权限无法固定"
  exit 1
fi
if ! echo "$SIGN_INFO" | grep -q 'TeamIdentifier=6H43LM8996'; then
  echo "签名失败：TeamIdentifier 不是 6H43LM8996"
  echo "$SIGN_INFO"
  exit 1
fi

pkill -f 'Contents/MacOS/Lex' 2>/dev/null || true
sleep 0.3
open "$APP_DST"

echo "已安装并启动（固定路径）: $APP_DST"
echo "$SIGN_INFO" | grep -E 'Authority|TeamIdentifier|Identifier=' || true
echo "屏幕录制请只授权这一份：${APP_DST}"
