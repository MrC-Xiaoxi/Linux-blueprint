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

for item in \
    ".config" \
    ".bashrc" \
    ".zshrc" \
    ".profile" \
    ".xprofile" \
    ".zprofile" \
    ".gitconfig" \
    ".vimrc" \
    ".themes" \
    ".icons" \
    ".local/share/applications" \
    ".local/share/gnome-shell/extensions" \
    ".local/share/icons"
do
    if [[ -e "$HOME/$item" ]]; then
        mkdir -p "$BACKUP_DIR/$(dirname "$item")"
        cp -a "$HOME/$item" "$BACKUP_DIR/$item" 2>/dev/null || true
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

# ── 恢复 GNOME / dconf 桌面配置（如果存在）────────────────────
DCONF_FILE="$BLUEPRINT_DIR/dconf-settings.ini"
if file_exists_nonempty "$DCONF_FILE"; then
    if command -v dconf >/dev/null 2>&1; then
        # 先备份目标系统当前 dconf 设置以便回退
        dconf dump / > "$BACKUP_DIR/dconf-settings.ini" 2>/dev/null || rm -f "$BACKUP_DIR/dconf-settings.ini"
        if dconf load / < "$DCONF_FILE" 2>/dev/null; then
            log "dconf 桌面配置已恢复（主题/光标/扩展设置建议注销或重启后完全生效）"
        else
            warn "当前会话无法写入 dconf（可能处于纯 TTY 或缺少 D-Bus 会话）"
            info "登录桌面后可手动执行: dconf load / < \"$DCONF_FILE\""
        fi
    else
        info "目标系统未检测到 dconf，跳过 dconf-settings.ini 恢复"
    fi
fi
