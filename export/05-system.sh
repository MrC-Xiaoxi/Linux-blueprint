#!/usr/bin/env bash
#==============================================================
# 导出模块 05: 系统基础配置
# 备份 /etc 下的关键配置文件
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
mkdir -p "$BLUEPRINT_DIR/system-configs"

print_step "导出" "系统基础配置"

# 要备份的系统配置文件
declare -A sys_files=(
    ["/etc/environment"]="environment"
    ["/etc/locale.conf"]="locale.conf"
    ["/etc/locale.gen"]="locale.gen"
    ["/etc/default/locale"]="default_locale"
    ["/etc/vconsole.conf"]="vconsole.conf"
    ["/etc/hostname"]="hostname"
    ["/etc/hosts"]="hosts"
)

backed_up=0
for src in "${!sys_files[@]}"; do
    dst="$BLUEPRINT_DIR/system-configs/${sys_files[$src]}"
    if [[ -f "$src" ]]; then
        # 用 sudo cat + 重定向，确保目标文件归当前用户所有
        if sudo cat "$src" > "$dst" 2>/dev/null; then
            log "已备份: $src"
            ((backed_up++))
        else
            warn "无法备份: $src"
        fi
    else
        info "不存在，跳过: $src"
    fi
done

# 导出已启用的 systemd 用户服务列表
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user list-unit-files --state=enabled --no-legend --no-pager 2>/dev/null \
        | awk '{print $1}' > "$BLUEPRINT_DIR/system-configs/user-services.txt" || true
    
    # 系统级启用的服务（仅记录，不自动恢复）
    systemctl list-unit-files --state=enabled --no-legend --no-pager 2>/dev/null \
        | awk '{print $1}' > "$BLUEPRINT_DIR/system-configs/system-services.txt" || true
    
    log "systemd 服务列表已导出"
fi

log "系统配置备份完成 (共 $backed_up 项)"
