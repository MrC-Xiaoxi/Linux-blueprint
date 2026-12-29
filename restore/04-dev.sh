#!/usr/bin/env bash
#==============================================================
# 恢复模块 04: 开发工具
# 恢复 VSCode 插件、pipx 工具（失败或因缺少前置工具跳过时写入失败日志）
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
DEV_FAIL_LOG="$HOME/dev_restore_failures.log"
rm -f "$DEV_FAIL_LOG"

# ── VSCode 插件 ──────────────────────────────────────────────
print_step "恢复" "VSCode 插件"

VSCODE_LIST="$BLUEPRINT_DIR/vscode-extensions.txt"

if file_exists_nonempty "$VSCODE_LIST"; then
    total=$(count_nonempty_lines "$VSCODE_LIST")
    if command -v code >/dev/null 2>&1; then
        info "共 $total 个 VSCode 插件待检查..."

        declare -A installed_ext_map=()
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="$(trim_line "$line")"
            [[ -z "$line" ]] && continue
            installed_ext_map["${line,,}"]=1
        done < <(code --list-extensions 2>/dev/null || true)

        installed=0
        skipped=0
        failed=0
        failed_exts=()
        while IFS= read -r raw_ext || [[ -n "$raw_ext" ]]; do
            ext="$(trim_line "$raw_ext")"
            [[ -z "$ext" || "$ext" == \#* ]] && continue

            if [[ -n "${installed_ext_map[${ext,,}]:-}" ]]; then
                ((skipped++))
                continue
            fi

            if code --install-extension "$ext" >/dev/null 2>&1; then
                ((installed++))
            else
                warn "VSCode 插件安装失败: $ext"
                ((failed++))
                failed_exts+=("$ext")
                echo "[vscode] $ext (安装失败)" >> "$DEV_FAIL_LOG"
            fi
        done < "$VSCODE_LIST"

        if ((${#failed_exts[@]} > 0)); then
            echo ""
            echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
            err "以下 ${#failed_exts[@]} 个 VSCode 插件安装失败:"
            for ext in "${failed_exts[@]}"; do
                echo -e "  ${RED}✗${NC} $ext"
            done
            echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
            info "提示: 可能是插件已下架或改名，请在 VSCode 商店中搜索或交由 AI Agent 处理"
        fi
        log "VSCode 插件恢复完成 (新装: $installed, 已有: $skipped, 失败: $failed)"
    else
        warn "未检测到 code 命令（共 $total 个插件待恢复）。请先安装 VSCode 后重跑: bash \"$BLUEPRINT_DIR/restore.sh\" 04-dev"
        echo "[vscode] 未检测到 code 命令，共 $total 个 VSCode 插件未安装（安装 VSCode 后可重跑 04-dev）" >> "$DEV_FAIL_LOG"
    fi
else
    info "vscode-extensions.txt 不存在或为空，跳过 VSCode 插件恢复"
fi

# ── pipx 工具 ────────────────────────────────────────────────
print_step "恢复" "pipx 工具"

PIPX_LIST="$BLUEPRINT_DIR/python-pipx-list.txt"

if file_exists_nonempty "$PIPX_LIST"; then
    total=$(count_nonempty_lines "$PIPX_LIST")
    if ! command -v pipx >/dev/null 2>&1; then
        info "尝试安装 pipx..."
        if [[ "$CURRENT_PM" == "pacman" ]]; then
            sudo pacman -S --needed --noconfirm python-pipx 2>/dev/null || \
            sudo pacman -S --needed --noconfirm pipx 2>/dev/null || true
        elif [[ "$CURRENT_PM" == "apt" ]]; then
            sudo DEBIAN_FRONTEND=noninteractive apt-get install -y pipx 2>/dev/null || true
        elif [[ "$CURRENT_PM" == "dnf" ]]; then
            sudo dnf install -y pipx 2>/dev/null || true
        elif [[ "$CURRENT_PM" == "zypper" ]]; then
            sudo zypper --non-interactive install -y python3-pipx 2>/dev/null || true
        fi
    fi

    if command -v pipx >/dev/null 2>&1; then
        info "共 $total 个 pipx 工具待检查..."

        declare -A installed_pipx_map=()
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="$(trim_line "$line")"
            [[ -z "$line" ]] && continue
            installed_pipx_map["$line"]=1
        done < <(pipx list --short 2>/dev/null | awk '{print $1}' || true)

        installed=0
        skipped=0
        failed=0
        failed_pipx=()
        while IFS= read -r raw_pkg || [[ -n "$raw_pkg" ]]; do
            pkg="$(trim_line "$raw_pkg")"
            [[ -z "$pkg" || "$pkg" == \#* ]] && continue

            if [[ -n "${installed_pipx_map[$pkg]:-}" ]]; then
                ((skipped++))
                continue
            fi

            if pipx install "$pkg" 2>/dev/null; then
                ((installed++))
            else
                warn "pipx 工具安装失败: $pkg"
                ((failed++))
                failed_pipx+=("$pkg")
                echo "[pipx] $pkg (安装失败)" >> "$DEV_FAIL_LOG"
            fi
        done < "$PIPX_LIST"

        # 确保 pipx 的 PATH 配置正确
        pipx ensurepath 2>/dev/null || true
        info "pipx ensurepath 已执行，请在恢复完成后重新登录或执行: source ~/.bashrc"

        if ((${#failed_pipx[@]} > 0)); then
            echo ""
            echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
            err "以下 ${#failed_pipx[@]} 个 pipx 工具安装失败:"
            for pkg in "${failed_pipx[@]}"; do
                echo -e "  ${RED}✗${NC} $pkg"
            done
            echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
            info "提示: 可能是缺少 python3-venv/编译依赖或包名变更，可交由 AI Agent 排查"
        fi
        log "pipx 工具恢复完成 (新装: $installed, 已有: $skipped, 失败: $failed)"
    else
        warn "pipx 安装失败，跳过 $total 个 pipx 工具恢复"
        echo "[pipx] pipx 未安装成功，共 $total 个 pipx 工具未恢复" >> "$DEV_FAIL_LOG"
    fi
else
    info "python-pipx-list.txt 不存在或为空，跳过 pipx 恢复"
fi
