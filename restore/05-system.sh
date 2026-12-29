#!/usr/bin/env bash
#==============================================================
# 恢复模块 05: 系统配置、个人脚本与清理
# 恢复 /etc 配置、个人脚本，执行可选清理
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

if ! sudo -v; then
    err "sudo 验证失败"
    exit 1
fi

# ── 个人脚本 ─────────────────────────────────────────────────
print_step "恢复" "个人脚本"

if [[ -d "$BLUEPRINT_DIR/scripts" ]] && [[ -n "$(ls -A "$BLUEPRINT_DIR/scripts" 2>/dev/null)" ]]; then
    if ! command -v rsync >/dev/null 2>&1; then
        warn "rsync 未安装，使用 cp 替代"
        mkdir -p "$HOME/scripts"
        cp -a "$BLUEPRINT_DIR/scripts/." "$HOME/scripts/"
    else
        mkdir -p "$HOME/scripts"
        rsync -a "$BLUEPRINT_DIR/scripts/" "$HOME/scripts/"
    fi
    find "$HOME/scripts" -type f -name "*.sh" -exec chmod +x {} \;
    script_count=$(find "$HOME/scripts" -type f | wc -l)
    log "个人脚本已恢复到 ~/scripts ($script_count 个文件)"
else
    info "未找到 scripts/ 或目录为空，跳过"
fi

# ── 系统配置恢复 ─────────────────────────────────────────────
print_step "恢复" "系统基础配置"

SYSCONF="$BLUEPRINT_DIR/system-configs"

# 覆盖 /etc 下配置文件前统一创建首次 .blueprint.bak 备份
backup_and_copy_etc() {
    local src="$1"
    local dst="$2"
    if [[ -f "$dst" && ! -f "${dst}.blueprint.bak" ]]; then
        sudo cp -a "$dst" "${dst}.blueprint.bak"
    fi
    sudo cp "$src" "$dst"
}

# 恢复基础系统配置文件
# 注意: /etc/hosts 不再无条件覆盖，避免与新机器的 hostname 冲突导致 sudo 解析卡顿
declare -A sys_files=(
    ["environment"]="/etc/environment"
    ["vconsole.conf"]="/etc/vconsole.conf"
)

# hostname 需要特殊确认（新机器可能使用不同名称）
if [[ -f "$SYSCONF/hostname" ]]; then
    old_hostname="$(trim_line "$(cat "$SYSCONF/hostname")")"
    current_hostname="$(trim_line "$(cat /etc/hostname 2>/dev/null || hostname)")"
    if [[ -n "$old_hostname" && "$old_hostname" != "$current_hostname" ]]; then
        info "旧系统 hostname: $old_hostname,  当前 hostname: $current_hostname"
        if [[ "${BLUEPRINT_NOCONFIRM:-}" != "1" ]]; then
            read -rp "是否恢复旧 hostname '$old_hostname'？[y/N] " hn_confirm
            case "$hn_confirm" in
                [yY]|[yY][eE][sS])
                    backup_and_copy_etc "$SYSCONF/hostname" /etc/hostname
                    log "hostname 已恢复为: $old_hostname"
                    ;;
                *)
                    info "保留当前 hostname: $current_hostname"
                    ;;
            esac
        else
            info "非交互模式，保留当前 hostname: $current_hostname"
        fi
    else
        info "hostname 与当前一致 ($current_hostname)，无需恢复"
    fi
fi

restore_errors=0

for src_name in "${!sys_files[@]}"; do
    dst="${sys_files[$src_name]}"
    src="$SYSCONF/$src_name"
    if [[ -f "$src" ]]; then
        if [[ -f "$dst" || -d "$(dirname "$dst")" ]]; then
            if backup_and_copy_etc "$src" "$dst"; then
                log "已恢复: $dst"
            else
                err "恢复失败: $dst"
                ((restore_errors++))
            fi
        else
            info "目标系统不支持/未找到 $dst 路径，跳过恢复"
        fi
    else
        info "备份中未找到 $src_name，跳过"
    fi
done

# /etc/hosts 采用保守策略：仅提示用户按需手动合并
if [[ -f "$SYSCONF/hosts" ]]; then
    info "旧系统 hosts 已备份在: $SYSCONF/hosts（默认不覆盖 /etc/hosts，以免与新主机名冲突；如有自定义条目请手动合并）"
fi

# locale 跨发行版特殊处理（覆盖前均保留 .blueprint.bak）
if [[ -f "$SYSCONF/locale.conf" && -d "/etc" ]]; then
    if [[ "$CURRENT_PM" == "apt" ]]; then
        backup_and_copy_etc "$SYSCONF/locale.conf" /etc/default/locale
        log "已恢复: /etc/default/locale (从 locale.conf 转换)"
    else
        backup_and_copy_etc "$SYSCONF/locale.conf" /etc/locale.conf
        log "已恢复: /etc/locale.conf"
    fi
elif [[ -f "$SYSCONF/default_locale" && -d "/etc" ]]; then
    if [[ "$CURRENT_PM" != "apt" ]]; then
        backup_and_copy_etc "$SYSCONF/default_locale" /etc/locale.conf
        log "已恢复: /etc/locale.conf (从 default_locale 转换)"
    else
        backup_and_copy_etc "$SYSCONF/default_locale" /etc/default/locale
        log "已恢复: /etc/default/locale"
    fi
fi

if [[ -f "$SYSCONF/locale.gen" && -f "/etc/locale.gen" ]]; then
    backup_and_copy_etc "$SYSCONF/locale.gen" /etc/locale.gen
    info "正在重新生成 locale..."
    if command -v locale-gen >/dev/null 2>&1; then
        sudo locale-gen
        log "locale 已重新生成"
    else
        warn "locale-gen 命令不存在，跳过自动生成"
    fi
fi

# ── 系统服务提示（不自动启用，仅显示差异）────────────────────
print_step "信息" "systemd 服务差异"

if [[ -f "$SYSCONF/system-services.txt" ]]; then
    info "以下是旧系统中启用的系统服务（仅供参考，不会自动启用）:"
    echo -e "${CYAN}──────────────────────────────────────────${NC}"

    declare -A current_sys_svc_map=()
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="$(trim_line "$line")"
        [[ -z "$line" ]] && continue
        current_sys_svc_map["$line"]=1
    done < <(systemctl list-unit-files --state=enabled --no-legend --no-pager 2>/dev/null | awk '{print $1}' || true)
    
    while IFS= read -r raw_svc || [[ -n "$raw_svc" ]]; do
        svc="$(trim_line "$raw_svc")"
        [[ -z "$svc" ]] && continue
        if [[ -n "${current_sys_svc_map[$svc]:-}" ]]; then
            echo -e "  ${GREEN}✓${NC} $svc (已启用)"
        else
            echo -e "  ${YELLOW}○${NC} $svc (未启用)"
        fi
    done < "$SYSCONF/system-services.txt"

    echo -e "${CYAN}──────────────────────────────────────────${NC}"
    info "如需启用某个服务: sudo systemctl enable --now <service>"
fi

# 用户级服务差异
if [[ -f "$SYSCONF/user-services.txt" ]]; then
    info "以下是旧系统中启用的用户级服务:"
    echo -e "${CYAN}──────────────────────────────────────────${NC}"

    declare -A current_user_svc_map=()
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="$(trim_line "$line")"
        [[ -z "$line" ]] && continue
        current_user_svc_map["$line"]=1
    done < <(systemctl --user list-unit-files --state=enabled --no-legend --no-pager 2>/dev/null | awk '{print $1}' || true)

    while IFS= read -r raw_svc || [[ -n "$raw_svc" ]]; do
        svc="$(trim_line "$raw_svc")"
        [[ -z "$svc" ]] && continue
        if [[ -n "${current_user_svc_map[$svc]:-}" ]]; then
            echo -e "  ${GREEN}✓${NC} $svc (已启用)"
        else
            echo -e "  ${YELLOW}○${NC} $svc (未启用)"
        fi
    done < "$SYSCONF/user-services.txt"

    echo -e "${CYAN}──────────────────────────────────────────${NC}"
    info "如需启用某个用户服务: systemctl --user enable --now <service>"
fi

# ── 可选清理（保守策略）───────────────────────────────────────
print_step "可选" "系统清理"

# 注意：刚恢复完不建议立刻清理，所以这里只做提示
orphans=""
cleanup_cmd=""

case "$CURRENT_PM" in
    pacman)
        orphans=$(pacman -Qdtq 2>/dev/null || true)
        cleanup_cmd="sudo pacman -Rns \$(pacman -Qdtq)"
        ;;
    apt)
        orphans=$(apt-get -s autoremove 2>/dev/null | awk '/^Remv/ {print $2}' || true)
        cleanup_cmd="sudo apt-get autoremove"
        ;;
    dnf)
        orphans=$(dnf repoquery --unneeded -q 2>/dev/null || true)
        cleanup_cmd="sudo dnf autoremove"
        ;;
    zypper)
        orphans=$(zypper packages --unneeded 2>/dev/null | awk -F'|' '$1 ~ /^[[:space:]]*i/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $3); if ($3 != "") print $3}' || true)
        cleanup_cmd="sudo zypper remove --clean-deps"
        ;;
esac

if [[ -n "$cleanup_cmd" ]]; then
    orphan_count=$(printf '%s\n' "$orphans" | grep -c '[^[:space:]]' || true)
    if (( orphan_count > 0 )); then
        info "发现约 $orphan_count 个孤立依赖包"
        info "如需清理，请手动运行: $cleanup_cmd"
        warn "建议在系统稳定使用一段时间后再清理孤立包"
    else
        log "未发现孤立依赖"
    fi
fi

if ((restore_errors > 0)); then
    err "系统配置恢复过程中有 $restore_errors 个错误"
    exit 1
else
    log "系统配置恢复完成"
fi
