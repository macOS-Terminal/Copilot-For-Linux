#!/usr/bin/env bash
# ============================================================================
#  Copilot For Linux
#  把 copilot.microsoft.com 封装成 Windows Copilot 风格的独立桌面应用。
#
#  原理:
#    * Chromium --app 模式   —— 无地址栏的独立窗口,像原生应用
#    * UA 伪装为 Windows Edge —— 站点返回与 Windows 客户端一致的完整 UI/功能
#    * 独立 profile          —— 登录状态持久化,与日常浏览器完全隔离
#    * 可选扩展              —— 隐藏 Cookie 横幅/推广条等 UI 精修
# ============================================================================
set -euo pipefail

readonly APP_NAME="Copilot For Linux"
readonly VERSION="1.0.0"

# --------------------------------------------------------------------------
# 默认配置(可被 ~/.config/copilot-for-linux/config 覆盖)
# --------------------------------------------------------------------------
COPILOT_URL="https://copilot.microsoft.com/"
# 伪装为 Windows 11 Edge,解锁完整 Copilot 体验;置空则用浏览器真实 UA
COPILOT_UA="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/146.0.0.0 Safari/537.36 Edg/146.0.0.0"
COPILOT_WIDTH=560
COPILOT_HEIGHT=980
COPILOT_BROWSER=""
COPILOT_EXTENSION="auto"     # auto=仅 Chromium 启用 | 1=强制 | 0=禁用
COPILOT_EXTRA_FLAGS=()
START_MAXIMIZED=0
PRINT_BROWSER=0

CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/copilot-for-linux"
CONFIG_FILE="${CONFIG_DIR}/config"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/copilot-for-linux"
PROFILE_DIR="${DATA_DIR}/profile"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"

usage() {
  cat <<EOF
$APP_NAME v$VERSION — Windows Copilot 体验,运行于 Chromium 独立窗口

用法:
  copilot-for-linux [选项]

选项:
  --sidebar          窄窗口模式(约 500px 宽),模拟 Win11 Copilot 侧边栏
  --maximize         最大化启动
  --width <N>        窗口宽度   (默认 $COPILOT_WIDTH)
  --height <N>       窗口高度   (默认 $COPILOT_HEIGHT)
  --url <URL>        覆盖起始地址 (默认 $COPILOT_URL)
  --browser <BIN>    指定浏览器可执行文件 (默认自动探测,优先 Chromium)
  --extension        强制启用 UI 精修扩展
  --no-extension     禁用 UI 精修扩展
  --reset            清除登录数据与历史会话后退出
  --new-window       新开一个窗口(等效再次运行)
  --which-browser    显示将要使用的浏览器路径后退出
  -h, --help         显示本帮助
  -v, --version      显示版本

配置文件: ~/.config/copilot-for-linux/config (首次启动时自动生成)
EOF
}

err()  { printf '%s: 错误: %s\n' "$APP_NAME" "$*" >&2; }
die()  { err "$@"; exit 1; }
warn() { printf '%s: 警告: %s\n' "$APP_NAME" "$*" >&2; }

# --------------------------------------------------------------------------
# 读取用户配置(存在则覆盖默认值;命令行参数优先级最高)
# --------------------------------------------------------------------------
if [[ -f "$CONFIG_FILE" ]]; then
  # shellcheck source=/dev/null
  if ! source "$CONFIG_FILE"; then
    die "配置文件语法有误: $CONFIG_FILE"
  fi
fi

# --------------------------------------------------------------------------
# 参数解析
# --------------------------------------------------------------------------
while (($#)); do
  case "$1" in
    --sidebar)
      COPILOT_WIDTH=500; COPILOT_HEIGHT=1040; shift ;;
    --maximize|--full)
      START_MAXIMIZED=1; shift ;;
    --width)
      [[ $# -ge 2 && $2 =~ ^[0-9]+$ ]] || die "--width 需要一个正整数参数"
      COPILOT_WIDTH="$2"; shift 2 ;;
    --height)
      [[ $# -ge 2 && $2 =~ ^[0-9]+$ ]] || die "--height 需要一个正整数参数"
      COPILOT_HEIGHT="$2"; shift 2 ;;
    --url)
      [[ $# -ge 2 ]] || die "--url 需要一个参数"
      COPILOT_URL="$2"; shift 2 ;;
    --browser)
      [[ $# -ge 2 ]] || die "--browser 需要一个参数"
      COPILOT_BROWSER="$2"; shift 2 ;;
    --extension)    COPILOT_EXTENSION=1; shift ;;
    --no-extension) COPILOT_EXTENSION=0; shift ;;
    --new-window)   shift ;;   # 同 profile 再次启动会由 Chromium 转为开新窗口
    --reset)        do_reset=1; shift ;;
    --which-browser) PRINT_BROWSER=1; shift ;;
    -h|--help)      usage; exit 0 ;;
    -v|--version)   printf '%s\n' "$VERSION"; exit 0 ;;
    *)              usage; die "未知参数: $1" ;;
  esac
done

if (( ${do_reset:-0} )); then
  echo "将删除以下目录(包含登录状态与全部历史会话):"
  echo "  $PROFILE_DIR"
  read -r -p "确认删除? [y/N] " ans || ans=""
  case "$ans" in
    y|Y|yes|YES)
      rm -rf -- "$PROFILE_DIR"
      echo "已重置。下次启动将重新生成。"
      ;;
    *)
      echo "已取消。"
      ;;
  esac
  exit 0
fi

[[ $COPILOT_WIDTH  =~ ^[0-9]+$ ]] || die "COPILOT_WIDTH 非法: $COPILOT_WIDTH"
[[ $COPILOT_HEIGHT =~ ^[0-9]+$ ]] || die "COPILOT_HEIGHT 非法: $COPILOT_HEIGHT"

# 首次启动时生成可编辑的默认配置文件
write_default_config() {
  mkdir -p -- "$CONFIG_DIR"
  cat > "$CONFIG_FILE" <<'EOF'
# Copilot For Linux 配置文件
# 删除后会按默认值重新生成;命令行参数优先级高于本文件。

# 起始 URL
#COPILOT_URL="https://copilot.microsoft.com/"

# User-Agent:伪装为 Windows Edge 以解锁完整 Copilot UI。
# 想用浏览器真实 UA 就把它置空: COPILOT_UA=""
#COPILOT_UA="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/146.0.0.0 Safari/537.36 Edg/146.0.0.0"

# 窗口默认尺寸
#COPILOT_WIDTH=560
#COPILOT_HEIGHT=980

# 浏览器(可执行文件名或绝对路径);留空则自动探测,优先 Chromium
#COPILOT_BROWSER="chromium"

# UI 精修扩展: auto=仅 Chromium 启用 | 1=强制 | 0=禁用
#COPILOT_EXTENSION="auto"

# 附加 Chromium 启动参数(空格分隔的数组)
#COPILOT_EXTRA_FLAGS=(--force-device-scale-factor=1.25)
EOF
  echo "已生成默认配置: $CONFIG_FILE"
}
[[ -f "$CONFIG_FILE" ]] || write_default_config

# --------------------------------------------------------------------------
# 浏览器探测(优先项目自带的便携 Chromium,其次系统安装的浏览器)
# --------------------------------------------------------------------------
find_browser() {
  # 1) 项目自带的便携 Chromium(fetch-chromium.sh 下载 / install.sh 部署)
  #    覆盖三种位置:仓库 vendor/、XDG 数据目录、自定义 PREFIX 安装布局
  local p
  for p in "$SCRIPT_DIR/vendor/chrome-linux/chrome" \
           "$DATA_DIR/chrome-linux/chrome" \
           "$SCRIPT_DIR/../share/copilot-for-linux/chrome-linux/chrome"; do
    if [[ -x "$p" ]]; then
      printf '%s' "$p"
      return 0
    fi
  done
  # 2) 系统安装的浏览器,优先 Chromium 系
  local candidates=(
    chromium
    chromium-browser
    ungoogled-chromium
    google-chrome-stable
    google-chrome
    brave-browser
    microsoft-edge-stable
    microsoft-edge
    vivaldi-stable
  )
  local c
  for c in "${candidates[@]}"; do
    if command -v "$c" >/dev/null 2>&1; then
      printf '%s' "$(command -v "$c")"
      return 0
    fi
  done
  return 1
}

if [[ -n "$COPILOT_BROWSER" ]]; then
  if command -v "$COPILOT_BROWSER" >/dev/null 2>&1; then
    BROWSER="$(command -v "$COPILOT_BROWSER")"
  elif [[ -x "$COPILOT_BROWSER" ]]; then
    BROWSER="$COPILOT_BROWSER"
  else
    die "指定的浏览器不存在或不可执行: $COPILOT_BROWSER"
  fi
else
  BROWSER="$(find_browser)" || {
    cat >&2 <<'EOF'
未找到可用的浏览器。推荐直接下载项目自带的便携版 Chromium:

  ./fetch-chromium.sh        # 在项目目录执行,下载约 200MB

或安装系统 Chromium:

  Arch / CachyOS :  sudo pacman -S chromium
  Debian / Ubuntu:  sudo apt install chromium
  Fedora         :  sudo dnf install chromium

或通过 --browser / 配置项 COPILOT_BROWSER 指定已有浏览器。
EOF
    exit 1
  }
fi

if (( PRINT_BROWSER )); then
  printf '%s\n' "$BROWSER"
  exit 0
fi

# --------------------------------------------------------------------------
# UI 精修扩展(仅 Chromium 支持 --load-extension 时默认启用)
# --------------------------------------------------------------------------
find_extension_dir() {
  local d
  for d in "$DATA_DIR/extension" \
           "$SCRIPT_DIR/extension" \
           "$SCRIPT_DIR/../share/copilot-for-linux/extension"; do
    if [[ -f "$d/manifest.json" ]]; then
      printf '%s' "$d"
      return 0
    fi
  done
  return 1
}

EXT_FLAGS=()
case "$COPILOT_EXTENSION" in
  0) ;;
  *)
    want_ext=0
    if [[ "$COPILOT_EXTENSION" == "1" ]]; then
      want_ext=1
    elif [[ "$BROWSER" == *chromium* || "$BROWSER" == */chrome-linux/chrome ]]; then
      want_ext=1
    fi
    if (( want_ext )); then
      if EXT_DIR="$(find_extension_dir)"; then
        EXT_FLAGS=(--load-extension="$EXT_DIR")
      elif [[ "$COPILOT_EXTENSION" == "1" ]]; then
        warn "未找到 UI 扩展目录,跳过加载"
      fi
    fi
    ;;
esac

# --------------------------------------------------------------------------
# 启动
# --------------------------------------------------------------------------
FLAGS=(
  --app="$COPILOT_URL"
  --user-data-dir="$PROFILE_DIR"
  --window-size="${COPILOT_WIDTH},${COPILOT_HEIGHT}"
  --class=Copilot
  --name=Copilot
  --ozone-platform-hint=auto
  --no-first-run
  --no-default-browser-check
  --autoplay-policy=no-user-gesture-required
)
[[ -n "$COPILOT_UA" ]] && FLAGS+=(--user-agent="$COPILOT_UA")
(( START_MAXIMIZED )) && FLAGS+=(--start-maximized)
(( ${#EXT_FLAGS[@]} ))          && FLAGS+=("${EXT_FLAGS[@]}")
(( ${#COPILOT_EXTRA_FLAGS[@]} )) && FLAGS+=("${COPILOT_EXTRA_FLAGS[@]}")

mkdir -p -- "$PROFILE_DIR"
exec "$BROWSER" "${FLAGS[@]}"
