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

for mod in "${selected[@]}"; do
    module_script="$SCRIPT_DIR/export/${mod}.sh"
    if [[ -f "$module_script" ]]; then
        echo -e "\n${CYAN}══════════════════════════════════════════${NC}"
        echo -e "${CYAN}  运行模块: ${BOLD}$mod${NC}"
        echo -e "${CYAN}══════════════════════════════════════════${NC}"
        if bash "$module_script"; then
            ((success++))
        else
            err "模块 $mod 执行出错"
            ((failed++))
        fi
    else
        err "未找到模块: $module_script"
        ((failed++))
    fi
done

end_time=$(date +%s)
elapsed=$((end_time - start_time))

echo ""
print_header "🎉 蓝图导出完成"
echo -e "耗时: ${YELLOW}${elapsed}秒${NC}"
echo -e "成功: ${GREEN}${success}${NC}  失败: ${RED}${failed}${NC}"
echo -e "输出目录: ${YELLOW}$BLUEPRINT_DIR${NC}"
echo -e ""
echo -e "下一步："
echo -e "  1. 将整个 ${YELLOW}${BLUEPRINT_DIR}/${NC} 文件夹复制到 Ventoy U 盘数据分区"
echo -e "  2. 敏感文件 (${YELLOW}.ssh / GPG${NC}) 请手动加密备份"

# 显示蓝图目录大小
if command -v du >/dev/null 2>&1; then
    total_size=$(du -sh "$BLUEPRINT_DIR" 2>/dev/null | cut -f1)
    echo -e "\n蓝图总大小: ${YELLOW}$total_size${NC}"
fi
