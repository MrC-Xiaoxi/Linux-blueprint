#!/usr/bin/env bash
#==============================================================
# 恢复模块 01: 官方软件包
# 升级系统并安装官方仓库软件包
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

print_step "恢复" "系统软件包 ($CURRENT_PM)"

if ! sudo -v; then
    err "sudo 验证失败"
    exit 1
fi

# 寻找对应的包列表文件
PKGLIST="$BLUEPRINT_DIR/pkglist-${CURRENT_PM}.txt"

if ! file_exists_nonempty "$PKGLIST"; then
    warn "未找到对应当前系统的包列表文件 ($PKGLIST)"
    info "如果是跨发行版恢复（例如之前是 pacman 现在是 apt），软件包无法自动转换。"
    info "请人工查看导出的旧配置后手动安装必备软件。"
    exit 0
fi

total=$(wc -l < "$PKGLIST")
info "检测到同架构系统，匹配到包列表共 $total 个条目，正在分析..."

# 通用过滤逻辑
to_install=()
skipped=0
valid_pkgs=()
failed_pkgs=()
installed_ok=0
FAIL_LOG="$HOME/pkg_restore_failures.log"
: > "$FAIL_LOG"

case "$CURRENT_PM" in
    pacman)
        info "正在同步软件源并更新系统 (pacman -Syu)..."
        if ! sudo pacman -Syu --noconfirm; then
            warn "系统更新遇到问题，将继续尝试安装软件包..."
        fi

        installed_pkgs=$(pacman -Qq 2>/dev/null)
        while IFS= read -r pkg || [[ -n "$pkg" ]]; do
            [[ -z "$pkg" || "$pkg" =~ ^[[:space:]]*# ]] && continue
            if echo "$installed_pkgs" | grep -qx "$pkg"; then ((skipped++)); continue; fi
            to_install+=("$pkg")
        done < "$PKGLIST"
        
        info "需要新安装 ${#to_install[@]} 个包..."
        for pkg in "${to_install[@]}"; do
            if pacman -Si "$pkg" >/dev/null 2>&1; then
                valid_pkgs+=("$pkg")
            else
                warn "仓库中不存在: $pkg"
                failed_pkgs+=("$pkg")
                echo "$pkg (仓库中不存在)" >> "$FAIL_LOG"
            fi
        done
        
        if ((${#valid_pkgs[@]} > 0)); then
            if sudo pacman -S --needed --noconfirm "${valid_pkgs[@]}"; then
                installed_ok=${#valid_pkgs[@]}
            else
                warn "pacman 批量安装遭遇错误，正在切换为逐个安装模式以定位失败的包..."
                actually_installed=0
                for pkg in "${valid_pkgs[@]}"; do
                    if sudo pacman -S --needed --noconfirm "$pkg" >/dev/null 2>&1; then
                        ((actually_installed++))
                    else
                        warn "安装失败: $pkg"
                        failed_pkgs+=("$pkg")
                        echo "$pkg (安装失败)" >> "$FAIL_LOG"
                    fi
                done
                installed_ok=$actually_installed
                info "逐个安装完成 (成功: $actually_installed, 失败: ${#failed_pkgs[@]})"
            fi
        fi
        ;;
        
    apt)
        sudo apt-get update >/dev/null 2>&1
        installed_pkgs=$(dpkg-query -f '${binary:Package}\n' -W 2>/dev/null)
        while IFS= read -r pkg || [[ -n "$pkg" ]]; do
            [[ -z "$pkg" || "$pkg" =~ ^[[:space:]]*# ]] && continue
            if echo "$installed_pkgs" | grep -qx "$pkg"; then ((skipped++)); continue; fi
            to_install+=("$pkg")
        done < "$PKGLIST"
        
        info "需要新安装 ${#to_install[@]} 个包..."
        for pkg in "${to_install[@]}"; do
            if apt-cache show "$pkg" >/dev/null 2>&1; then
                valid_pkgs+=("$pkg")
            else
                warn "仓库中不存在: $pkg"
                failed_pkgs+=("$pkg")
                echo "$pkg (仓库中不存在)" >> "$FAIL_LOG"
            fi
        done

        if ((${#valid_pkgs[@]} > 0)); then
            if sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "${valid_pkgs[@]}"; then
                installed_ok=${#valid_pkgs[@]}
            else
                warn "apt 批量安装遭遇错误，正在切换为逐个安装模式以定位失败的包..."
                actually_installed=0
                for pkg in "${valid_pkgs[@]}"; do
                    if sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$pkg" >/dev/null 2>&1; then
                        ((actually_installed++))
                    else
                        warn "安装失败: $pkg"
                        failed_pkgs+=("$pkg")
                        echo "$pkg (安装失败)" >> "$FAIL_LOG"
                    fi
                done
                installed_ok=$actually_installed
                info "逐个安装完成 (成功: $actually_installed, 失败: ${#failed_pkgs[@]})"
            fi
        fi
        ;;
        
    dnf)
        installed_pkgs=$(dnf repoquery --installed --qf '%{name}' 2>/dev/null)
        while IFS= read -r pkg || [[ -n "$pkg" ]]; do
            [[ -z "$pkg" || "$pkg" =~ ^[[:space:]]*# ]] && continue
            if echo "$installed_pkgs" | grep -qx "$pkg"; then ((skipped++)); continue; fi
            to_install+=("$pkg")
        done < "$PKGLIST"
        
        info "需要新安装 ${#to_install[@]} 个包..."
        for pkg in "${to_install[@]}"; do
            if dnf info "$pkg" >/dev/null 2>&1; then
                valid_pkgs+=("$pkg")
            else
                warn "仓库中不存在: $pkg"
                failed_pkgs+=("$pkg")
                echo "$pkg (仓库中不存在)" >> "$FAIL_LOG"
            fi
        done

        if ((${#valid_pkgs[@]} > 0)); then
            if sudo dnf install -y "${valid_pkgs[@]}"; then
                installed_ok=${#valid_pkgs[@]}
            else
                warn "dnf 批量安装遭遇错误，正在切换为逐个安装模式以定位失败的包..."
                actually_installed=0
                for pkg in "${valid_pkgs[@]}"; do
                    if sudo dnf install -y "$pkg" >/dev/null 2>&1; then
                        ((actually_installed++))
                    else
                        warn "安装失败: $pkg"
                        failed_pkgs+=("$pkg")
                        echo "$pkg (安装失败)" >> "$FAIL_LOG"
                    fi
                done
                installed_ok=$actually_installed
                info "逐个安装完成 (成功: $actually_installed, 失败: ${#failed_pkgs[@]})"
            fi
        fi
        ;;
        
    zypper)
        installed_pkgs=$(rpm -qa --qf '%{name}\n' 2>/dev/null)
        while IFS= read -r pkg || [[ -n "$pkg" ]]; do
            [[ -z "$pkg" || "$pkg" =~ ^[[:space:]]*# ]] && continue
            if echo "$installed_pkgs" | grep -qx "$pkg"; then ((skipped++)); continue; fi
            to_install+=("$pkg")
        done < "$PKGLIST"
        
        info "需要新安装 ${#to_install[@]} 个包..."
        for pkg in "${to_install[@]}"; do
            if zypper info "$pkg" >/dev/null 2>&1; then
                valid_pkgs+=("$pkg")
            else
                warn "仓库中不存在: $pkg"
                failed_pkgs+=("$pkg")
                echo "$pkg (仓库中不存在)" >> "$FAIL_LOG"
            fi
        done

        if ((${#valid_pkgs[@]} > 0)); then
            if sudo zypper install -y "${valid_pkgs[@]}"; then
                installed_ok=${#valid_pkgs[@]}
            else
                warn "zypper 批量安装遭遇错误，正在切换为逐个安装模式以定位失败的包..."
                actually_installed=0
                for pkg in "${valid_pkgs[@]}"; do
                    if sudo zypper install -y "$pkg" >/dev/null 2>&1; then
                        ((actually_installed++))
                    else
                        warn "安装失败: $pkg"
                        failed_pkgs+=("$pkg")
                        echo "$pkg (安装失败)" >> "$FAIL_LOG"
                    fi
                done
                installed_ok=$actually_installed
                info "逐个安装完成 (成功: $actually_installed, 失败: ${#failed_pkgs[@]})"
            fi
        fi
        ;;
esac

# ── 失败汇总 ─────────────────────────────────────────────────
if ((${#failed_pkgs[@]} > 0)); then
    echo ""
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    err "以下 ${#failed_pkgs[@]} 个系统软件包安装失败:"
    for pkg in "${failed_pkgs[@]}"; do
        echo -e "  ${RED}✗${NC} $pkg"
    done
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    info "完整失败列表已保存到: $FAIL_LOG"
    info "提示: 你可以尝试使用 Flatpak / Snap / AppImage 等方式手动安装这些软件"
    log "软件包恢复结束 (新装: $installed_ok, 已有/跳过: $skipped, 失败: ${#failed_pkgs[@]})"
else
    rm -f "$FAIL_LOG"
    log "软件包恢复完成 (新装: $installed_ok, 已有/跳过: $skipped, 全部成功 ✅)"
fi

