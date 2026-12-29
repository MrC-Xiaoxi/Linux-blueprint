#!/usr/bin/env bash
#==============================================================
# Linux 蓝图导出 - 主入口
# 用法: 普通用户执行
#   bash export-blueprint.sh                    # 导出全部
#   bash export-blueprint.sh 01-packages 03-dotfiles  # 只运行指定模块
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

check_not_root

export BLUEPRINT_DIR="$SCRIPT_DIR"

print_header "Linux 蓝图导出"

mkdir -p "$BLUEPRINT_DIR"/{scripts,system-configs}

# 所有导出模块（有序）
ALL_MODULES=(
    "01-packages"
    "02-dev"
    "03-dotfiles"
    "04-scripts"
    "05-system"
)

# 如果有参数，只运行指定模块；否则运行全部
if [[ $# -gt 0 ]]; then
    selected=("$@")
else
    selected=("${ALL_MODULES[@]}")
fi

start_time=$(date +%s)
success=0
failed=0
declare -A mod_status

for mod in "${selected[@]}"; do
    module_script="$SCRIPT_DIR/export/${mod}.sh"
    if [[ -f "$module_script" ]]; then
        echo -e "\n${CYAN}══════════════════════════════════════════${NC}"
        echo -e "${CYAN}  运行模块: ${BOLD}$mod${NC}"
        echo -e "${CYAN}══════════════════════════════════════════${NC}"
        if bash "$module_script"; then
            ((success++))
            mod_status["$mod"]="success"
        else
            err "模块 $mod 执行出错"
            ((failed++))
            mod_status["$mod"]="failed"
        fi
    else
        err "未找到模块: $module_script"
        ((failed++))
        mod_status["$mod"]="missing"
    fi
done

end_time=$(date +%s)
elapsed=$((end_time - start_time))

# 生成源系统画像清单，供恢复脚本与 AI Agent 跨系统迁移参考
MANIFEST_FILE="$BLUEPRINT_DIR/blueprint-manifest.json"
exported_at="$(date -Iseconds 2>/dev/null || date '+%Y-%m-%dT%H:%M:%S')"
src_hostname="$(hostname 2>/dev/null || echo 'unknown')"
src_os_id="$(get_os_id)"
src_os_pretty="$(get_os_pretty_name)"
src_arch="$(get_arch)"
src_kernel="$(get_kernel)"
src_desktop="$(get_desktop_env)"
src_session="$(get_session_type)"
src_shell="${SHELL:-unknown}"

count_pacman=$(count_nonempty_lines "$BLUEPRINT_DIR/pkglist-pacman.txt")
count_aur=$(count_nonempty_lines "$BLUEPRINT_DIR/pkglist-aur.txt")
count_apt=$(count_nonempty_lines "$BLUEPRINT_DIR/pkglist-apt.txt")
count_dnf=$(count_nonempty_lines "$BLUEPRINT_DIR/pkglist-dnf.txt")
count_zypper=$(count_nonempty_lines "$BLUEPRINT_DIR/pkglist-zypper.txt")
count_flatpak=$(count_nonempty_lines "$BLUEPRINT_DIR/pkglist-flatpak.txt")
count_vscode=$(count_nonempty_lines "$BLUEPRINT_DIR/vscode-extensions.txt")
count_pipx=$(count_nonempty_lines "$BLUEPRINT_DIR/python-pipx-list.txt")
count_scripts=0
if [[ -d "$BLUEPRINT_DIR/scripts" ]]; then
    count_scripts=$(find "$BLUEPRINT_DIR/scripts" -type f 2>/dev/null | wc -l | tr -d ' ')
fi
has_dotfiles="false"
[[ -s "$BLUEPRINT_DIR/dotfiles_backup.tar.gz" ]] && has_dotfiles="true"

{
    printf '{\n'
    printf '  "schema_version": 1,\n'
    printf '  "exported_at": "%s",\n' "$(json_escape "$exported_at")"
    printf '  "source_system": {\n'
    printf '    "hostname": "%s",\n' "$(json_escape "$src_hostname")"
    printf '    "os_id": "%s",\n' "$(json_escape "$src_os_id")"
    printf '    "os_pretty_name": "%s",\n' "$(json_escape "$src_os_pretty")"
    printf '    "os_family": "%s",\n' "$(json_escape "$CURRENT_OS_FAMILY")"
    printf '    "package_manager": "%s",\n' "$(json_escape "$CURRENT_PM")"
    printf '    "arch": "%s",\n' "$(json_escape "$src_arch")"
    printf '    "kernel": "%s",\n' "$(json_escape "$src_kernel")"
    printf '    "desktop": "%s",\n' "$(json_escape "$src_desktop")"
    printf '    "session_type": "%s",\n' "$(json_escape "$src_session")"
    printf '    "shell": "%s"\n' "$(json_escape "$src_shell")"
    printf '  },\n'
    printf '  "modules": {\n'
    mod_idx=0
    mod_total=${#selected[@]}
    for mod in "${selected[@]}"; do
        ((mod_idx++))
        comma=","
        ((mod_idx == mod_total)) && comma=""
        printf '    "%s": "%s"%s\n' "$(json_escape "$mod")" "$(json_escape "${mod_status[$mod]:-unknown}")" "$comma"
    done
    printf '  },\n'
    printf '  "artifacts": {\n'
    printf '    "pkglist_pacman_count": %s,\n' "$count_pacman"
    printf '    "pkglist_aur_count": %s,\n' "$count_aur"
    printf '    "pkglist_apt_count": %s,\n' "$count_apt"
    printf '    "pkglist_dnf_count": %s,\n' "$count_dnf"
    printf '    "pkglist_zypper_count": %s,\n' "$count_zypper"
    printf '    "pkglist_flatpak_count": %s,\n' "$count_flatpak"
    printf '    "vscode_extensions_count": %s,\n' "$count_vscode"
    printf '    "pipx_packages_count": %s,\n' "$count_pipx"
    printf '    "scripts_count": %s,\n' "$count_scripts"
    printf '    "has_dotfiles_archive": %s\n' "$has_dotfiles"
    printf '  }\n'
    printf '}\n'
} > "$MANIFEST_FILE"

echo ""
print_header "🎉 蓝图导出完成"
echo -e "耗时: ${YELLOW}${elapsed}秒${NC}"
echo -e "成功: ${GREEN}${success}${NC}  失败: ${RED}${failed}${NC}"
echo -e "输出目录: ${YELLOW}$BLUEPRINT_DIR${NC}"
echo -e "系统画像: ${YELLOW}$MANIFEST_FILE${NC}"
echo -e ""
echo -e "下一步："
echo -e "  1. 将整个 ${YELLOW}${BLUEPRINT_DIR}/${NC} 文件夹复制到 Ventoy U 盘数据分区"
echo -e "  2. 敏感文件 (${YELLOW}.ssh / GPG${NC}) 请手动加密备份"

# 显示蓝图目录大小
if command -v du >/dev/null 2>&1; then
    total_size=$(du -sh "$BLUEPRINT_DIR" 2>/dev/null | cut -f1)
    echo -e "\n蓝图总大小: ${YELLOW}$total_size${NC}"
fi
