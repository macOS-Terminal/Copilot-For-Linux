#!/usr/bin/env bash
# ============================================================================
#  Copilot For Linux 卸载脚本
#  默认保留 ~/.config 下的配置与登录数据,末尾提示如何彻底清理。
# ============================================================================
set -euo pipefail

PREFIX="${PREFIX:-${HOME}/.local}"

rm -f -- \
  "$PREFIX/bin/copilot-for-linux" \
  "$PREFIX/share/applications/copilot-for-linux.desktop" \
  "$PREFIX/share/icons/hicolor/scalable/apps/copilot-for-linux.svg"
for s in 16 32 48 64 128 256 512; do
  rm -f -- "$PREFIX/share/icons/hicolor/${s}x${s}/apps/copilot-for-linux.png"
done
rm -rf -- "$PREFIX/share/copilot-for-linux"

command -v update-desktop-database >/dev/null 2>&1 && \
  update-desktop-database -q "$PREFIX/share/applications" || true

echo "已卸载 Copilot For Linux。"
echo "如需连配置和登录数据一起清除,请手动执行:"
echo "  rm -rf ~/.config/copilot-for-linux ~/.local/share/copilot-for-linux"
