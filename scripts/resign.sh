#!/usr/bin/env bash
# ============================================================
# 重签一份未签名 IPA
#
# 免费账号签出来的 App **7 天后就打不开**（证书到期，不是 App 坏了）。
# 到期后唯一的办法是重新签一次再装一遍 —— 数据不丢：本体在服务端，
# 本地那份快照在 Application Support 里，重装不会被覆盖（同一 bundle id）。
#
# 这个脚本只在 macOS 上能跑（要 codesign）。Windows 上没有对应命令行，
# 走 Sideloadly 界面即可，步骤见 README「7 天后过期怎么办」。
#
# 用法：
#   ./scripts/resign.sh TravelApp-unsigned.ipa [输出目录]
#   CODESIGN_IDENTITY="Apple Development: you@example.com (XXXXXXXXXX)" ./scripts/resign.sh ...
# ============================================================
set -euo pipefail

IPA="${1:?用法: resign.sh <TravelApp-unsigned.ipa> [输出目录]}"
OUT_DIR="${2:-$(dirname "$IPA")}"
IDENTITY="${CODESIGN_IDENTITY:-}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  cat >&2 <<'MSG'
这个脚本只能在 macOS 上跑（需要 codesign + Xcode 命令行工具）。

Windows 上的做法（免费账号、7 天到期后重来一遍）：
  1. 打开 Sideloadly，把 TravelApp-unsigned.ipa 拖进去
  2. Apple 账号填你的 Apple ID（高级选项里勾 Anisette Authentication）
  3. 点 Start，成功后手机上信任证书：
     设置 → 通用 → VPN与设备管理 → 开发者 App → 信任
  4. 装好后不需要重新登录：会话 Cookie 在系统里，数据在服务端 + 本地快照
MSG
  exit 1
fi

if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning \
    | awk -F'"' '/Apple Development|iPhone Developer/ {print $2; exit}')"
fi
if [[ -z "$IDENTITY" ]]; then
  echo "没找到可用的签名证书。先在 Xcode 里登录 Apple ID（Settings → Accounts），" >&2
  echo "或者用 CODESIGN_IDENTITY=\"...\" 指定。" >&2
  exit 1
fi
echo "签名身份：$IDENTITY"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

unzip -q "$IPA" -d "$WORK"
APP="$(find "$WORK/Payload" -maxdepth 1 -name '*.app' | head -1)"
if [[ -z "$APP" ]]; then
  echo "这个 IPA 里没有 Payload/*.app，不是可重签的包" >&2
  exit 1
fi
echo "目标：$(basename "$APP")"

# 描述文件：有就换上（免费账号的描述文件同样 7 天）
if [[ -n "${PROVISION:-}" ]]; then
  cp "$PROVISION" "$APP/embedded.mobileprovision"
  echo "已注入描述文件：$(basename "$PROVISION")"
fi

# 先签嵌套的框架/动态库，再签外层 —— 顺序反了外层签名会失效。
# 现在这个 App 没有扩展，留着是为了以后加 Widget 时不会踩。
if [[ -d "$APP/Frameworks" ]]; then
  find "$APP/Frameworks" \( -name '*.framework' -o -name '*.dylib' \) -print0 \
    | while IFS= read -r -d '' item; do
        codesign --force --sign "$IDENTITY" --timestamp=none "$item"
      done
fi

codesign --force --sign "$IDENTITY" --timestamp=none "$APP"
codesign --verify --deep --strict --verbose=2 "$APP" 2>&1 | tail -3

OUT="$OUT_DIR/$(basename "${IPA%-unsigned.ipa}")-resigned.ipa"
rm -f "$OUT"
(cd "$WORK" && zip -qry "$OUT" Payload)

echo "已重签：$OUT"
echo "装上之后还是 7 天 —— 到期重复这一步即可，数据不会丢。"
