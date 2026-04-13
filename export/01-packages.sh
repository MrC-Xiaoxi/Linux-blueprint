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
        dnf repoquery --userinstalled --qf '%{name}' > "$BLUEPRINT_DIR/pkglist-dnf.txt" 2>/dev/null
        official_count=$(wc -l < "$BLUEPRINT_DIR/pkglist-dnf.txt")
        log "DNF 仓库包已导出 ($official_count 个)"
        ;;
    zypper)
        zypper search -i | grep '^i' | awk '{print $3}' > "$BLUEPRINT_DIR/pkglist-zypper.txt"
        official_count=$(wc -l < "$BLUEPRINT_DIR/pkglist-zypper.txt")
        log "Zypper 仓库包已导出 ($official_count 个)"
        ;;
    *)
        warn "未知的包管理器，跳过软件包导出"
        ;;
esac
