#!/usr/bin/env bash
# ============================================================================
#  Copilot For Linux 安装脚本(用户级安装,无需 root)
#  默认安装到 ~/.local,可用环境变量 PREFIX=/usr 改为系统级(需 root)
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" >/dev/null 2>&1 && pwd)"

PREFIX="${PREFIX:-${HOME}/.local}"
BIN_DIR="$PREFIX/bin"
DATA_DIR="$PREFIX/share/copilot-for-linux"
ICON_DIR="$PREFIX/share/icons/hicolor/scalable/apps"
DESKTOP_DIR="$PREFIX/share/applications"

main() {
  local f
  for f in copilot-for-linux.sh \
           desktop/copilot-for-linux.desktop.in \
           assets/copilot-for-linux.svg \
           extension/manifest.json; do
    [[ -f "$SCRIPT_DIR/$f" ]] || { echo "缺少文件: $SCRIPT_DIR/$f" >&2; exit 1; }
  done

  echo "==> 安装 Copilot For Linux 到 $PREFIX ..."

  install -Dm755 "$SCRIPT_DIR/copilot-for-linux.sh" "$BIN_DIR/copilot-for-linux"

  rm -rf -- "$DATA_DIR/extension"
  install -d "$DATA_DIR"
  cp -r -- "$SCRIPT_DIR/extension" "$DATA_DIR/extension"

  if [[ -x "$SCRIPT_DIR/vendor/chrome-linux/chrome" ]]; then
    echo "==> 部署自带 Chromium 到 $DATA_DIR/chrome-linux (优先硬链接以节省磁盘)..."
    rm -rf -- "$DATA_DIR/chrome-linux"
    if ! cp -al -- "$SCRIPT_DIR/vendor/chrome-linux" "$DATA_DIR/chrome-linux" 2>/dev/null; then
      # 跨文件系统硬链接会失败并留下残缺目录,清掉后用真实拷贝
      rm -rf -- "$DATA_DIR/chrome-linux"
      cp -a -- "$SCRIPT_DIR/vendor/chrome-linux" "$DATA_DIR/chrome-linux"
    fi
  fi

  install -Dm644 "$SCRIPT_DIR/assets/copilot-for-linux.svg" \
                  "$ICON_DIR/copilot-for-linux.svg"
  # 多尺寸位图图标(由官方 favicon.svg 生成)
  local png size
  for png in "$SCRIPT_DIR"/assets/icons/*.png; do
    [[ -f "$png" ]] || continue
    size="$(basename -- "$png" .png)"
    install -Dm644 "$png" \
      "$PREFIX/share/icons/hicolor/${size}x${size}/apps/copilot-for-linux.png"
  done

  install -d "$DESKTOP_DIR"
  sed -e "s|@BINDIR@|$BIN_DIR|g" \
      "$SCRIPT_DIR/desktop/copilot-for-linux.desktop.in" \
      > "$DESKTOP_DIR/copilot-for-linux.desktop"
  chmod 644 "$DESKTOP_DIR/copilot-for-linux.desktop"

  command -v update-desktop-database >/dev/null 2>&1 && \
    update-desktop-database -q "$DESKTOP_DIR" || true
  command -v gtk-update-icon-cache >/dev/null 2>&1 && \
    gtk-update-icon-cache -q -t -f "$PREFIX/share/icons/hicolor" || true

  echo
  echo "安装完成 ✔"
  echo "  命令:   $BIN_DIR/copilot-for-linux"
  echo "  菜单:   应用列表中的 \"Copilot For Linux\""
  echo "  侧边栏: $BIN_DIR/copilot-for-linux --sidebar"
  if [[ -x "$DATA_DIR/chrome-linux/chrome" ]]; then
    echo "  浏览器: 使用自带的便携 Chromium(无需系统安装)"
  fi
  case ":$PATH:" in
    *":$BIN_DIR:"*) ;;
    *) echo "  提示:   $BIN_DIR 不在 PATH 中,建议在 ~/.bashrc 或 ~/.zshrc 里添加:" \
            "export PATH=\"$BIN_DIR:\$PATH\"" ;;
  esac
  if [[ ! -x "$DATA_DIR/chrome-linux/chrome" ]] \
     && ! command -v chromium >/dev/null 2>&1 \
     && ! command -v chromium-browser >/dev/null 2>&1; then
    echo "  警告: 无自带 Chromium 且系统未安装,可运行 ./fetch-chromium.sh 下载,"
    echo "         或安装系统 Chromium (sudo pacman -S chromium / sudo apt install chromium)"
  fi
}

main "$@"
