#!/usr/bin/env bash
#==============================================================
# 导出模块 02: 开发工具配置
# 导出 VSCode 插件、pipx 工具列表
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
mkdir -p "$BLUEPRINT_DIR"

# ── VSCode 插件 ──────────────────────────────────────────────
print_step "导出" "VSCode 插件列表"

if command -v code >/dev/null 2>&1; then
    code --list-extensions > "$BLUEPRINT_DIR/vscode-extensions.txt" 2>/dev/null || true
    ext_count=$(wc -l < "$BLUEPRINT_DIR/vscode-extensions.txt")
    log "VSCode 插件列表已导出 ($ext_count 个插件)"
else
    : > "$BLUEPRINT_DIR/vscode-extensions.txt"
    warn "未检测到 code 命令，已创建空的 vscode-extensions.txt"
fi

# ── pipx 工具 ────────────────────────────────────────────────
print_step "导出" "pipx 工具列表"

if command -v pipx >/dev/null 2>&1; then
    # pipx list --short 输出格式: "package version"
    # 只提取包名（第一列），方便恢复时直接 pipx install
    pipx list --short 2>/dev/null | awk '{print $1}' > "$BLUEPRINT_DIR/python-pipx-list.txt" || : > "$BLUEPRINT_DIR/python-pipx-list.txt"
    pipx_count=$(wc -l < "$BLUEPRINT_DIR/python-pipx-list.txt")
    log "pipx 工具列表已导出 ($pipx_count 个工具)"
else
    : > "$BLUEPRINT_DIR/python-pipx-list.txt"
    warn "未检测到 pipx，已创建空的 python-pipx-list.txt"
fi
