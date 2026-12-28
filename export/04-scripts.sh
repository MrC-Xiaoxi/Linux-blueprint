#!/usr/bin/env bash
#==============================================================
# 导出模块 04: 个人脚本
# 复制 ~/scripts 到蓝图目录
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
mkdir -p "$BLUEPRINT_DIR/scripts"

print_step "导出" "个人脚本"

if [[ -d "$HOME/scripts" && -n "$(ls -A "$HOME/scripts" 2>/dev/null)" ]]; then
    if command -v rsync >/dev/null 2>&1; then
        rsync -a "$HOME/scripts/" "$BLUEPRINT_DIR/scripts/"
    else
        warn "未检测到 rsync，使用 cp -a 替代"
        cp -a "$HOME/scripts/." "$BLUEPRINT_DIR/scripts/"
    fi
    script_count=$(find "$BLUEPRINT_DIR/scripts" -type f | wc -l)
    log "个人脚本已复制 ($script_count 个文件)"
else
    warn "未找到 ~/scripts 或目录为空，跳过"
fi
