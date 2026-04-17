#!/usr/bin/env bash
#==============================================================
# Linux 蓝图恢复 - 主入口
# 用法: 在全新安装好的系统中，以普通用户执行:
#   bash restore.sh                       # 恢复全部
#   bash restore.sh 03-dotfiles 04-dev    # 只运行指定模块
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

check_not_root

export BLUEPRINT_DIR="$SCRIPT_DIR"

print_header "Linux 蓝图恢复"
echo -e "蓝图目录: ${YELLOW}$BLUEPRINT_DIR${NC}"
echo -e "用户主目录: ${YELLOW}$HOME${NC}"

# 检查 sudo 可用性
if ! sudo -v; then
    err "sudo 验证失败，无法继续"
    exit 1
fi

# 所有恢复模块（有序）
ALL_MODULES=(
    "01-packages"
    "02-aur"
    "03-dotfiles"
    "04-dev"
    "05-system"
)

# 如果有参数，只运行指定模块；否则运行全部
if [[ $# -gt 0 ]]; then
    selected=("$@")
    info "选择性恢复: ${selected[*]}"
else
    selected=("${ALL_MODULES[@]}")
    info "完整恢复: 全部 ${#ALL_MODULES[@]} 个模块"
fi

echo ""
echo -e "${YELLOW}即将运行以下恢复模块:${NC}"
for mod in "${selected[@]}"; do
    echo -e "  • $mod"
done
echo ""

# 交互确认（除非设置了 BLUEPRINT_NOCONFIRM）
if [[ "${BLUEPRINT_NOCONFIRM:-}" != "1" ]]; then
    read -rp "确认继续？[Y/n] " confirm
    case "$confirm" in
        [nN]|[nN][oO])
            info "已取消"
            exit 0
            ;;
    esac
fi

start_time=$(date +%s)
success=0
failed=0

for mod in "${selected[@]}"; do
    module_script="$SCRIPT_DIR/restore/${mod}.sh"
    if [[ -f "$module_script" ]]; then
        echo -e "\n${CYAN}══════════════════════════════════════════${NC}"
        echo -e "${CYAN}  运行模块: ${BOLD}$mod${NC}"
        echo -e "${CYAN}══════════════════════════════════════════${NC}"
        if bash "$module_script"; then
            ((success++))
        else
            err "模块 $mod 执行出错 (退出码: $?)"
            ((failed++))
            
            # 询问是否继续
            if [[ "${BLUEPRINT_NOCONFIRM:-}" != "1" ]]; then
                read -rp "是否继续执行剩余模块？[Y/n] " cont
                case "$cont" in
                    [nN]|[nN][oO])
                        info "已停止"
                        exit 1
                        ;;
                esac
            fi
        fi
    else
        err "未找到模块: $module_script"
        ((failed++))
    fi
done

end_time=$(date +%s)
elapsed=$((end_time - start_time))

echo ""
print_header "🎉 环境恢复完成"
echo -e "耗时: ${YELLOW}${elapsed}秒${NC}"
echo -e "成功: ${GREEN}${success}${NC}  失败: ${RED}${failed}${NC}"
echo -e ""

# 检查并显示失败日志
has_failures=0
for logfile in "$HOME/pkg_restore_failures.log" "$HOME/aur_restore_failures.log"; do
    if [[ -s "$logfile" ]]; then
        has_failures=1
        fail_count=$(wc -l < "$logfile")
        warn "发现 $fail_count 条安装失败记录: $logfile"
    fi
done

echo -e ""
echo -e "建议下一步："
echo -e "  1. ${YELLOW}重启系统${NC}: sudo reboot"
echo -e "  2. ${YELLOW}检查失败服务${NC}: systemctl --failed"
if ((has_failures)); then
    echo -e "  3. ${YELLOW}查看安装失败的包${NC}: cat ~/pkg_restore_failures.log ~/aur_restore_failures.log 2>/dev/null"
fi
echo -e "  4. ${YELLOW}手动恢复敏感配置${NC}: .ssh / GPG / 证书"
echo -e ""
echo -e "单独重跑某个模块："
echo -e "  bash restore.sh 03-dotfiles"
echo -e "  bash restore.sh 04-dev"
