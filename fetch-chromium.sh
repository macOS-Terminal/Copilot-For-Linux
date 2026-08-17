#!/usr/bin/env bash
# ============================================================================
#  为 Copilot For Linux 下载自带的便携版 Chromium(Linux x64 官方快照)
#  下载后项目完全自包含,不再依赖系统安装任何浏览器。
#
#  用法:
#    ./fetch-chromium.sh                # 下载/更新到最新快照
#    ./fetch-chromium.sh --force        # 强制重新下载
#    ./fetch-chromium.sh --revision N   # 下载指定 revision
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"
VENDOR_DIR="$SCRIPT_DIR/vendor"
STAMP_FILE="$VENDOR_DIR/REVISION"
PLATFORM="Linux_x64"

# 官方源 + 国内镜像回退
MIRRORS=(
  "https://commondatastorage.googleapis.com/chromium-browser-snapshots"
  "https://registry.npmmirror.com/-/binary/chromium-browser-snapshots"
)

FORCE=0
REVISION=""

die() { printf 'fetch-chromium: 错误: %s\n' "$*" >&2; exit 1; }

usage() {
  cat <<'EOF'
fetch-chromium.sh — 下载自带的便携版 Chromium(Linux x64)

用法:
  fetch-chromium.sh [选项]

选项:
  --force           已是最新也强制重新下载
  --revision <N>    下载指定 revision(默认取最新)
  -h, --help        显示本帮助
EOF
}

while (($#)); do
  case "$1" in
    --force)    FORCE=1; shift ;;
    --revision)
      [[ $# -ge 2 && $2 =~ ^[0-9]+$ ]] || die "--revision 需要一个正整数参数"
      REVISION="$2"; shift 2 ;;
    -h|--help)  usage; exit 0 ;;
    *)          usage; die "未知参数: $1" ;;
  esac
done

[[ "$(uname -m)" == "x86_64" ]] || die "便携包仅支持 x86_64(当前: $(uname -m))"
command -v curl >/dev/null 2>&1 || die "需要 curl,请先安装"

if command -v unzip >/dev/null 2>&1; then
  HAVE_UNZIP=1
else
  command -v python3 >/dev/null 2>&1 || die "解压需要 unzip 或 python3,请先安装其一"
  HAVE_UNZIP=0
fi

# --------------------------------------------------------------------------
# 确定 revision 与可用镜像
# --------------------------------------------------------------------------
# 获取某镜像的最新 revision:先试 LAST_CHANGE 纯文本,
# 失败则解析目录列表 JSON(部分镜像不提供 LAST_CHANGE)。
get_latest_revision() {
  local m="$1" rev listing
  rev="$(curl -fsSL --retry 2 --connect-timeout 12 "$m/$PLATFORM/LAST_CHANGE" 2>/dev/null || true)"
  if [[ "$rev" =~ ^[0-9]+$ ]]; then
    printf '%s' "$rev"
    return 0
  fi
  listing="$(curl -fsSL --retry 2 --connect-timeout 12 "$m/$PLATFORM/" 2>/dev/null || true)"
  if [[ -n "$listing" ]]; then
    rev="$(printf '%s' "$listing" \
           | grep -oE '"name":"[0-9]+/"' | grep -oE '[0-9]+' | sort -n | tail -1)"
    if [[ -n "$rev" ]]; then
      printf '%s' "$rev"
      return 0
    fi
  fi
  return 1
}

MIRROR=""
if [[ -z "$REVISION" ]]; then
  echo "==> 查询最新 Chromium 快照版本..."
  for m in "${MIRRORS[@]}"; do
    if REVISION="$(get_latest_revision "$m")"; then
      MIRROR="$m"
      break
    fi
  done
  [[ -n "$MIRROR" ]] || die "无法获取最新版本号,请检查网络,或用 --revision 指定"
else
  for m in "${MIRRORS[@]}"; do
    if curl -fsSIL --connect-timeout 12 \
         "$m/$PLATFORM/$REVISION/chrome-linux.zip" >/dev/null 2>&1; then
      MIRROR="$m"
      break
    fi
  done
  [[ -n "$MIRROR" ]] || die "所有镜像上都不存在 revision $REVISION"
fi

echo "==> 使用镜像: $MIRROR"
echo "==> Chromium 快照 revision: $REVISION"

if [[ $FORCE -eq 0 && -f "$STAMP_FILE" ]] \
   && [[ "$(cat "$STAMP_FILE")" == "$REVISION" ]] \
   && [[ -x "$VENDOR_DIR/chrome-linux/chrome" ]]; then
  echo "已是该版本,无需更新(使用 --force 强制重新下载)。"
  exit 0
fi

URL="$MIRROR/$PLATFORM/$REVISION/chrome-linux.zip"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf -- "$TMP_DIR"' EXIT

echo "==> 下载 chrome-linux.zip(约 170-200MB,请稍候)..."
curl -fL --retry 3 --progress-bar -o "$TMP_DIR/chrome-linux.zip" "$URL"

echo "==> 解压到 $VENDOR_DIR/chrome-linux ..."
rm -rf -- "$VENDOR_DIR/chrome-linux"
mkdir -p -- "$VENDOR_DIR"
if (( HAVE_UNZIP )); then
  unzip -q "$TMP_DIR/chrome-linux.zip" -d "$VENDOR_DIR"
else
  python3 - "$TMP_DIR/chrome-linux.zip" "$VENDOR_DIR" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    z.extractall(sys.argv[2])
PY
fi
chmod 0755 "$VENDOR_DIR/chrome-linux/chrome"
for f in chrome_crashpad_handler chrome_sandbox; do
  [[ -f "$VENDOR_DIR/chrome-linux/$f" ]] && chmod 0755 "$VENDOR_DIR/chrome-linux/$f"
done
printf '%s\n' "$REVISION" > "$STAMP_FILE"

# --------------------------------------------------------------------------
# 检查运行所需的系统库
# --------------------------------------------------------------------------
MISSING="$(ldd "$VENDOR_DIR/chrome-linux/chrome" 2>/dev/null | grep 'not found' || true)"
if [[ -n "$MISSING" ]]; then
  echo "警告: 缺少以下系统库,Chromium 可能无法启动:"
  printf '%s\n' "$MISSING"
  cat <<'EOF'
可按发行版安装常见依赖:
  Arch / CachyOS : sudo pacman -S nss atk cups libxkbcommon libdrm mesa alsa-lib gtk3
  Debian / Ubuntu: sudo apt install libnss3 libatk1.0-0 libatk-bridge2.0-0 libcups2 libxkbcommon0 libgbm1 libasound2
  Fedora         : sudo dnf install nss atk cups-libs libxkbcommon libdrm mesa-libgbm alsa-lib
EOF
else
  echo "==> 系统库依赖完整。"
fi

echo
echo "完成 ✔ 自带 Chromium: $VENDOR_DIR/chrome-linux/chrome (revision $REVISION)"
