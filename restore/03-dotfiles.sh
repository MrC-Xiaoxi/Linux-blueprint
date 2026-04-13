#!/usr/bin/env bash
#==============================================================
# 恢复模块 03: 用户配置 (dotfiles)
# 恢复前先备份新系统的原始配置
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"

print_step "恢复" "用户配置 (dotfiles)"

ARCHIVE="$BLUEPRINT_DIR/dotfiles_backup.tar.gz"

if [[ ! -f "$ARCHIVE" ]]; then
    warn "未找到 dotfiles_backup.tar.gz，跳过"
    exit 0
fi

# ── 备份新系统的现有配置 ─────────────────────────────────────
BACKUP_DIR="$HOME/.blueprint_backup_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"

info "在恢复前，先备份新系统的原始配置到: $BACKUP_DIR"

for item in .config .bashrc .zshrc .profile .xprofile .zprofile .gitconfig .vimrc; do
    if [[ -e "$HOME/$item" ]]; then
        cp -a "$HOME/$item" "$BACKUP_DIR/" 2>/dev/null || true
    fi
done

log "新系统原始配置已备份"

# ── 解压恢复 ─────────────────────────────────────────────────
info "正在解压 dotfiles..."

# 使用 --keep-directory-symlink 避免覆盖目录软链接 (GNU tar 1.28+)
TAR_OPTS=()
if tar --keep-directory-symlink --version >/dev/null 2>&1; then
    TAR_OPTS+=(--keep-directory-symlink)
else
    warn "当前 tar 版本不支持 --keep-directory-symlink，跳过该选项"
fi

if tar -xzf "$ARCHIVE" \
    "${TAR_OPTS[@]}" \
    -C "$HOME"; then
    log "用户配置恢复完成"
    info "如需回退，原始配置在: $BACKUP_DIR"
else
    err "dotfiles 解压失败 (tar 退出码: $?)"
    info "新系统原始配置仍保留在: $BACKUP_DIR"
    exit 1
fi
