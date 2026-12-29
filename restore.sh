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

# 检查 sudo 可用性并启动后台保活（防止 AUR 编译等长耗时阶段导致 sudo 超时）
if ! sudo -v; then
    err "sudo 验证失败，无法继续"
    exit 1
fi
(
    while true; do
        sleep 50
        sudo -n -v 2>/dev/null || exit 0
    done
) &
SUDO_KEEPALIVE_PID=$!
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true' EXIT INT TERM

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
run_stamp=$(date '+%Y%m%d-%H%M%S')
RUN_LOG_DIR="$BLUEPRINT_DIR/logs/restore-$run_stamp"
HANDOFF_FILE="$BLUEPRINT_DIR/AGENT-HANDOFF.md"
mkdir -p "$RUN_LOG_DIR"

success=0
failed=0
aborted_early=0
declare -A mod_status
declare -A mod_exit_code
declare -A mod_duration
declare -A mod_log_file

# 辅助函数：从 blueprint-manifest.json 读取字符串字段（零依赖）
read_manifest_field() {
    local field="$1"
    local manifest="$BLUEPRINT_DIR/blueprint-manifest.json"
    if [[ -f "$manifest" ]]; then
        grep -m1 "\"${field}\"" "$manifest" 2>/dev/null \
            | sed -E "s/.*\"${field}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\".*/\1/"
    fi
}

# 检测是否为跨发行版迁移
src_pm="$(read_manifest_field "package_manager")"
src_os_pretty="$(read_manifest_field "os_pretty_name")"
src_os_family="$(read_manifest_field "os_family")"
src_arch="$(read_manifest_field "arch")"
src_desktop="$(read_manifest_field "desktop")"
src_session="$(read_manifest_field "session_type")"

is_cross_distro=0
if [[ -n "$src_pm" && "$src_pm" != "unknown" && "$src_pm" != "$CURRENT_PM" ]]; then
    is_cross_distro=1
elif [[ ! -s "$BLUEPRINT_DIR/pkglist-${CURRENT_PM}.txt" ]]; then
    for native_pm in pacman aur apt dnf zypper; do
        if [[ -s "$BLUEPRINT_DIR/pkglist-${native_pm}.txt" ]]; then
            is_cross_distro=1
            break
        fi
    done
fi

# 辅助函数：将单类失败日志渲染到 AGENT-HANDOFF.md
render_failure_section() {
    local label="$1"
    local orig_log="$2"
    local archived_log="$3"
    if [[ -s "$orig_log" ]]; then
        local cnt
        cnt=$(wc -l < "$orig_log" | tr -d ' ')
        echo "- **${label} (${cnt} 条)**: \`${archived_log:-$orig_log}\` (原路径: \`${orig_log}\`)"
        echo '```text'
        head -n 80 "$orig_log"
        if ((cnt > 80)); then
            echo "... (共 ${cnt} 条，请读取完整日志文件)"
        fi
        echo '```'
    else
        echo "- **${label}**: 无"
    fi
    echo ""
}

# 生成 AI Agent 交接报告（完整绝对路径，支持 CLI / IDE / 桌面端 Agent 直接接管）
generate_agent_handoff() {
    local finished_at
    finished_at="$(date -Iseconds 2>/dev/null || date '+%Y-%m-%dT%H:%M:%S')"

    # 归档各类失败日志到本次运行日志目录（保留 $HOME 原文件兼容）
    local pkg_fail_copy="" aur_fail_copy="" fp_fail_copy="" dev_fail_copy=""
    if [[ -s "$HOME/pkg_restore_failures.log" ]]; then
        pkg_fail_copy="$RUN_LOG_DIR/pkg_restore_failures.log"
        cp -f "$HOME/pkg_restore_failures.log" "$pkg_fail_copy" 2>/dev/null || true
    fi
    if [[ -s "$HOME/aur_restore_failures.log" ]]; then
        aur_fail_copy="$RUN_LOG_DIR/aur_restore_failures.log"
        cp -f "$HOME/aur_restore_failures.log" "$aur_fail_copy" 2>/dev/null || true
    fi
    if [[ -s "$HOME/flatpak_restore_failures.log" ]]; then
        fp_fail_copy="$RUN_LOG_DIR/flatpak_restore_failures.log"
        cp -f "$HOME/flatpak_restore_failures.log" "$fp_fail_copy" 2>/dev/null || true
    fi
    if [[ -s "$HOME/dev_restore_failures.log" ]]; then
        dev_fail_copy="$RUN_LOG_DIR/dev_restore_failures.log"
        cp -f "$HOME/dev_restore_failures.log" "$dev_fail_copy" 2>/dev/null || true
    fi

    # 尝试更新 logs/restore-latest 软链（FAT32/exFAT 等不支持软链的分区自动跳过）
    ln -sfn "$RUN_LOG_DIR" "$BLUEPRINT_DIR/logs/restore-latest" 2>/dev/null || true

    local dst_os_pretty dst_arch dst_kernel dst_desktop dst_session dst_hostname
    dst_os_pretty="$(get_os_pretty_name)"
    dst_arch="$(get_arch)"
    dst_kernel="$(get_kernel)"
    dst_desktop="$(get_desktop_env)"
    dst_session="$(get_session_type)"
    dst_hostname="$(hostname 2>/dev/null || echo 'unknown')"

    {
        echo "# AGENT-HANDOFF — Linux Blueprint 恢复现场交接报告"
        echo ""
        echo "> 本文件由 \`restore.sh\` 自动生成。请先阅读同目录下的 \`${BLUEPRINT_DIR}/AGENTS.md\`，再结合本报告排查并完成剩余迁移。"
        echo ""
        echo "## 1. 关键路径"
        echo ""
        echo "- **蓝图根目录**: \`${BLUEPRINT_DIR}\`"
        echo "- **Agent 操作手册**: \`${BLUEPRINT_DIR}/AGENTS.md\`"
        echo "- **本次运行日志目录**: \`${RUN_LOG_DIR}\`"
        if [[ -f "$BLUEPRINT_DIR/blueprint-manifest.json" ]]; then
            echo "- **源系统画像**: \`${BLUEPRINT_DIR}/blueprint-manifest.json\`"
        else
            echo "- **源系统画像**: （未检测到 \`blueprint-manifest.json\`，可能由旧版本导出）"
        fi
        echo "- **生成时间**: \`${finished_at}\`"
        echo "- **是否跨发行版迁移**: $( ((is_cross_distro)) && echo "是（需要关注包名映射与跨系替代方案）" || echo "否（同包管理器族系）" )"
        if ((aborted_early)); then
            echo "- **运行状态**: ⚠️ 用户在中途选择停止，后续模块尚未执行"
        fi
        echo ""
        echo "## 2. 源系统 vs 目标系统"
        echo ""
        echo "| 维度 | 源系统 (导出机) | 目标系统 (当前机) |"
        echo "|---|---|---|"
        echo "| 发行版 | ${src_os_pretty:-未知} | ${dst_os_pretty} |"
        echo "| 包管理器 / 族系 | ${src_pm:-未知} (${src_os_family:-未知}) | ${CURRENT_PM} (${CURRENT_OS_FAMILY}) |"
        echo "| CPU 架构 | ${src_arch:-未知} | ${dst_arch} |"
        echo "| 桌面环境 / 会话 | ${src_desktop:-未知} / ${src_session:-未知} | ${dst_desktop} / ${dst_session} |"
        echo "| 主机名 / 内核 | - | ${dst_hostname} / ${dst_kernel} |"
        echo ""
        echo "## 3. 模块执行结果"
        echo ""
        echo "| 模块 | 状态 | 退出码 | 耗时 | 日志路径 |"
        echo "|---|---|---|---|---|"
        for mod in "${selected[@]}"; do
            local st="${mod_status[$mod]:-not_run}"
            local rc="${mod_exit_code[$mod]:--}"
            local dur="${mod_duration[$mod]:--}"
            local lf="${mod_log_file[$mod]:--}"
            if [[ "$lf" != "-" ]]; then
                lf="\`${lf}\`"
            fi
            echo "| \`${mod}\` | ${st} | ${rc} | ${dur} | ${lf} |"
        done
        echo ""
        echo "## 4. 软件包与开发工具失败记录"
        echo ""
        render_failure_section "官方仓库失败包" "$HOME/pkg_restore_failures.log" "$pkg_fail_copy"
        render_failure_section "AUR 失败包" "$HOME/aur_restore_failures.log" "$aur_fail_copy"
        render_failure_section "Flatpak 失败应用" "$HOME/flatpak_restore_failures.log" "$fp_fail_copy"
        render_failure_section "开发工具 (VSCode / pipx) 失败或跳过项" "$HOME/dev_restore_failures.log" "$dev_fail_copy"
        echo "## 5. 蓝图内可用包清单"
        echo ""
        local found_pkglist=0
        for f in "$BLUEPRINT_DIR"/pkglist-*.txt; do
            if [[ -s "$f" ]]; then
                found_pkglist=1
                local cnt
                cnt=$(count_nonempty_lines "$f")
                echo "- \`${f}\` (${cnt} 行)"
            fi
        done
        if ((found_pkglist == 0)); then
            echo "- 未发现非空的 \`pkglist-*.txt\`"
        fi
        echo ""
        echo "## 6. 保守策略与待复核项"
        echo ""
        if [[ -f "$BLUEPRINT_DIR/system-configs/hosts" ]]; then
            echo "- **\`/etc/hosts\` 未自动覆盖**：旧系统备份位于 \`${BLUEPRINT_DIR}/system-configs/hosts\`，请按需对比合并自定义条目。"
        fi
        if [[ -f "$BLUEPRINT_DIR/system-configs/hostname" ]]; then
            echo "- **\`/etc/hostname\`**：旧主机名记录在 \`${BLUEPRINT_DIR}/system-configs/hostname\`。"
        fi
        if [[ -s "$BLUEPRINT_DIR/system-configs/system-services.txt" ]]; then
            echo "- **旧系统级 systemd 服务清单**：\`${BLUEPRINT_DIR}/system-configs/system-services.txt\`（可按需核对哪些系统服务需要在新机启用）。"
        fi
        if [[ -s "$BLUEPRINT_DIR/system-configs/user-services.txt" ]]; then
            echo "- **旧用户级 systemd 服务清单**：\`${BLUEPRINT_DIR}/system-configs/user-services.txt\`（可按需核对哪些用户服务需要启用）。"
        fi
        echo "- **敏感凭据需用户手动迁移**：\`~/.ssh\`、\`~/.gnupg\`、浏览器同步、密码管理器、Wi-Fi 密码。"
    } > "$HANDOFF_FILE"
}

print_agent_handoff_prompt() {
    echo ""
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}${YELLOW}🤖 AI Agent 接管与排障提示${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "蓝图目录位置: ${YELLOW}${BLUEPRINT_DIR}${NC}"
    echo -e "交接报告路径: ${YELLOW}${HANDOFF_FILE}${NC}"
    echo -e "本次日志目录: ${YELLOW}${RUN_LOG_DIR}${NC}"
    echo ""
    echo -e "你可以直接复制下面这段话，发送给任意 AI Agent（桌面端 / IDE / CLI 均可）："
    echo ""
    echo -e "${GREEN}蓝图目录位于：${BLUEPRINT_DIR}${NC}"
    echo -e "${GREEN}请先阅读 ${BLUEPRINT_DIR}/AGENTS.md 和 ${HANDOFF_FILE}，排查本次迁移中的失败项和跨系统差异，给出修复计划并在我确认后完成剩余迁移。${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
}

for mod in "${selected[@]}"; do
    module_script="$SCRIPT_DIR/restore/${mod}.sh"
    if [[ -f "$module_script" ]]; then
        echo -e "\n${CYAN}══════════════════════════════════════════${NC}"
        echo -e "${CYAN}  运行模块: ${BOLD}$mod${NC}"
        echo -e "${CYAN}══════════════════════════════════════════${NC}"
        mod_start=$(date +%s)
        mod_raw_log="$RUN_LOG_DIR/${mod}.raw.log"
        mod_clean_log="$RUN_LOG_DIR/${mod}.log"

        bash "$module_script" 2>&1 | tee "$mod_raw_log"
        mod_rc=${PIPESTATUS[0]}

        mod_end=$(date +%s)
        mod_duration["$mod"]="$((mod_end - mod_start))s"
        mod_exit_code["$mod"]="$mod_rc"
        strip_ansi_file "$mod_raw_log" "$mod_clean_log"
        rm -f "$mod_raw_log"
        mod_log_file["$mod"]="$mod_clean_log"

        if ((mod_rc == 0)); then
            ((success++))
            mod_status["$mod"]="success"
        else
            err "模块 $mod 执行出错 (退出码: $mod_rc)"
            ((failed++))
            mod_status["$mod"]="failed"
            
            # 询问是否继续
            if [[ "${BLUEPRINT_NOCONFIRM:-}" != "1" ]]; then
                read -rp "是否继续执行剩余模块？[Y/n] " cont
                case "$cont" in
                    [nN]|[nN][oO])
                        aborted_early=1
                        generate_agent_handoff
                        print_agent_handoff_prompt
                        info "已停止"
                        exit 1
                        ;;
                esac
            fi
        fi
    else
        err "未找到模块: $module_script"
        ((failed++))
        mod_status["$mod"]="missing"
        mod_exit_code["$mod"]="127"
        mod_duration["$mod"]="0s"
    fi
done

end_time=$(date +%s)
elapsed=$((end_time - start_time))

# 检查并显示失败日志
has_failures=0
for logfile in \
    "$HOME/pkg_restore_failures.log" \
    "$HOME/aur_restore_failures.log" \
    "$HOME/flatpak_restore_failures.log" \
    "$HOME/dev_restore_failures.log"
do
    if [[ -s "$logfile" ]]; then
        has_failures=1
        fail_count=$(wc -l < "$logfile")
        warn "发现 $fail_count 条未完成/失败记录: $logfile"
    fi
done

# 生成交接报告
generate_agent_handoff

echo ""
print_header "🎉 环境恢复完成"
echo -e "耗时: ${YELLOW}${elapsed}秒${NC}"
echo -e "成功: ${GREEN}${success}${NC}  失败: ${RED}${failed}${NC}"
echo -e "蓝图目录: ${YELLOW}${BLUEPRINT_DIR}${NC}"
echo -e "运行日志: ${YELLOW}${RUN_LOG_DIR}${NC}"
echo -e "交接报告: ${YELLOW}${HANDOFF_FILE}${NC}"
echo -e ""

if ((failed > 0 || has_failures == 1 || is_cross_distro == 1)); then
    print_agent_handoff_prompt
fi

echo -e ""
echo -e "建议下一步："
echo -e "  1. ${YELLOW}重启系统${NC}: sudo reboot"
echo -e "  2. ${YELLOW}检查失败服务${NC}: systemctl --failed"
if ((has_failures)); then
    echo -e "  3. ${YELLOW}查看未完成/失败项${NC}: cat ~/*_restore_failures.log 2>/dev/null"
fi
echo -e "  4. ${YELLOW}手动恢复敏感配置${NC}: .ssh / GPG / 证书"
echo -e ""
echo -e "单独重跑某个模块："
echo -e "  bash restore.sh 03-dotfiles"
echo -e "  bash restore.sh 04-dev"
