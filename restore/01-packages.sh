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

case "$CURRENT_PM" in
    pacman)
        installed_pkgs=$(pacman -Qq 2>/dev/null)
        while IFS= read -r pkg || [[ -n "$pkg" ]]; do
            [[ -z "$pkg" || "$pkg" =~ ^[[:space:]]*# ]] && continue
            if echo "$installed_pkgs" | grep -qx "$pkg"; then ((skipped++)); continue; fi
            to_install+=("$pkg")
        done < "$PKGLIST"
        
        info "需要新安装 ${#to_install[@]} 个包..."
        for pkg in "${to_install[@]}"; do
            pacman -Si "$pkg" >/dev/null 2>&1 && valid_pkgs+=("$pkg") || warn "仓库中不存在: $pkg"
        done
        
        if ((${#valid_pkgs[@]} > 0)); then
            if ! sudo pacman -S --needed --noconfirm "${valid_pkgs[@]}"; then
                err "pacman 批量安装遭遇部分失败"
                exit 1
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
            apt-cache show "$pkg" >/dev/null 2>&1 && valid_pkgs+=("$pkg") || warn "仓库中不存在: $pkg"
        done

        if ((${#valid_pkgs[@]} > 0)); then
            export DEBIAN_FRONTEND=noninteractive
            if ! sudo apt-get install -y "${valid_pkgs[@]}"; then
                err "apt 批量安装遭遇部分失败"
                exit 1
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
            dnf info "$pkg" >/dev/null 2>&1 && valid_pkgs+=("$pkg") || warn "仓库中不存在: $pkg"
        done

        if ((${#valid_pkgs[@]} > 0)); then
            if ! sudo dnf install -y "${valid_pkgs[@]}"; then
                err "dnf 批量安装遭遇部分失败"
                exit 1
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
            zypper info "$pkg" >/dev/null 2>&1 && valid_pkgs+=("$pkg") || warn "仓库中不存在: $pkg"
        done

        if ((${#valid_pkgs[@]} > 0)); then
            if ! sudo zypper install -y "${valid_pkgs[@]}"; then
                err "zypper 批量安装遭遇部分失败"
                exit 1
            fi
        fi
        ;;
esac

log "软件包恢复结束 (新装: ${#valid_pkgs[@]}, 已有/跳过: $skipped)"

