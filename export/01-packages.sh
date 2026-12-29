#!/usr/bin/env bash
#==============================================================
# 导出模块 01: 软件包列表
# 导出官方仓库包和 AUR 包列表
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
mkdir -p "$BLUEPRINT_DIR"

print_step "导出" "软件包列表 ($CURRENT_PM)"

case "$CURRENT_PM" in
    pacman)
        pacman -Qqen > "$BLUEPRINT_DIR/pkglist-pacman.txt"
        official_count=$(wc -l < "$BLUEPRINT_DIR/pkglist-pacman.txt")
        log "官方仓库包已导出 ($official_count 个)"

        pacman -Qqem > "$BLUEPRINT_DIR/pkglist-aur.txt"
        aur_count=$(wc -l < "$BLUEPRINT_DIR/pkglist-aur.txt")
        log "AUR/外部包已导出 ($aur_count 个)"
        ;;
    apt)
        apt-mark showmanual > "$BLUEPRINT_DIR/pkglist-apt.txt"
        official_count=$(wc -l < "$BLUEPRINT_DIR/pkglist-apt.txt")
        log "APT 仓库包已导出 ($official_count 个)"
        ;;
    dnf)
        if dnf repoquery --userinstalled --qf '%{name}\n' > "$BLUEPRINT_DIR/pkglist-dnf.txt"; then
            official_count=$(wc -l < "$BLUEPRINT_DIR/pkglist-dnf.txt")
            log "DNF 仓库包已导出 ($official_count 个)"
        else
            warn "DNF 包列表导出失败，请检查当前 dnf 版本支持的 repoquery 参数"
        fi
        ;;
    zypper)
        # 仅导出用户显式安装的包 (状态为 i+)，按 | 分隔符提取包名列
        zypper se --installed-only | awk -F'|' '$1 ~ /^[[:space:]]*i\+/ {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); if ($2 != "") print $2}' > "$BLUEPRINT_DIR/pkglist-zypper.txt"
        official_count=$(wc -l < "$BLUEPRINT_DIR/pkglist-zypper.txt")
        log "Zypper 仓库包已导出 ($official_count 个)"
        ;;
    *)
        warn "未知的包管理器，跳过软件包导出"
        ;;
esac

# ── Flatpak 跨发行版应用 ──────────────────────────────────────
if command -v flatpak >/dev/null 2>&1; then
    print_step "导出" "Flatpak 应用列表"
    flatpak list --app --columns=application 2>/dev/null \
        | awk 'NF && $1 != "Application" {print $1}' \
        | sort -u > "$BLUEPRINT_DIR/pkglist-flatpak.txt" || : > "$BLUEPRINT_DIR/pkglist-flatpak.txt"
    flatpak_count=$(count_nonempty_lines "$BLUEPRINT_DIR/pkglist-flatpak.txt")
    if ((flatpak_count > 0)); then
        log "Flatpak 应用已导出 ($flatpak_count 个)"
    else
        rm -f "$BLUEPRINT_DIR/pkglist-flatpak.txt"
        info "未检测到已安装的 Flatpak 应用"
    fi
fi
