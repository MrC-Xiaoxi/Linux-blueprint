#!/usr/bin/env bash
#==============================================================
# 恢复模块 04: 开发工具
# 恢复 VSCode 插件、pipx 工具
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

# ── VSCode 插件 ──────────────────────────────────────────────
print_step "恢复" "VSCode 插件"

VSCODE_LIST="$BLUEPRINT_DIR/vscode-extensions.txt"

if file_exists_nonempty "$VSCODE_LIST"; then
    if command -v code >/dev/null 2>&1; then
        total=$(wc -l < "$VSCODE_LIST")
        info "共 $total 个 VSCode 插件待安装..."

        installed=0
        failed=0
        failed_exts=()
        while IFS= read -r ext || [[ -n "$ext" ]]; do
            [[ -z "$ext" ]] && continue
            if code --install-extension "$ext" --force >/dev/null 2>&1; then
                ((installed++))
            else
                warn "VSCode 插件安装失败: $ext"
                ((failed++))
                failed_exts+=("$ext")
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
            info "提示: 可能是插件已下架或改名，请在 VSCode 商店中手动搜索替代插件"
        fi
        log "VSCode 插件恢复完成 (成功: $installed, 失败: $failed)"
    else
        warn "未检测到 code 命令。请先安装 VSCode，之后可单独运行此模块"
        info "单独运行: bash restore/04-dev.sh"
    fi
else
    info "vscode-extensions.txt 不存在或为空，跳过 VSCode 插件恢复"
fi

# ── pipx 工具 ────────────────────────────────────────────────
print_step "恢复" "pipx 工具"

PIPX_LIST="$BLUEPRINT_DIR/python-pipx-list.txt"

if file_exists_nonempty "$PIPX_LIST"; then
    if ! command -v pipx >/dev/null 2>&1; then
        info "尝试安装 pipx..."
        if [[ "$CURRENT_PM" == "pacman" ]]; then
            sudo pacman -S --needed --noconfirm python-pipx 2>/dev/null || \
            sudo pacman -S --needed --noconfirm pipx 2>/dev/null || true
        elif [[ "$CURRENT_PM" == "apt" ]]; then
            sudo apt-get install -y pipx 2>/dev/null || true
        elif [[ "$CURRENT_PM" == "dnf" ]]; then
            sudo dnf install -y pipx 2>/dev/null || true
        elif [[ "$CURRENT_PM" == "zypper" ]]; then
            sudo zypper install -y python3-pipx 2>/dev/null || true
        fi
    fi

    if command -v pipx >/dev/null 2>&1; then
        total=$(wc -l < "$PIPX_LIST")
        info "共 $total 个 pipx 工具待安装..."

        installed=0
        failed=0
        failed_pipx=()
        while IFS= read -r pkg || [[ -n "$pkg" ]]; do
            [[ -z "$pkg" ]] && continue
            [[ "$pkg" =~ ^[[:space:]]*# ]] && continue

            if pipx install "$pkg" 2>/dev/null; then
                ((installed++))
            else
                warn "pipx 工具安装失败: $pkg"
                ((failed++))
                failed_pipx+=("$pkg")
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
            info "提示: 可尝试使用 pip install --user 或者检查包名是否变更"
        fi
        log "pipx 工具恢复完成 (成功: $installed, 失败: $failed)"
    else
        warn "pipx 安装失败，跳过 pipx 工具恢复"
    fi
else
    info "python-pipx-list.txt 不存在或为空，跳过 pipx 恢复"
fi
