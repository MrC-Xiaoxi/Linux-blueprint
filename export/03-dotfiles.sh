#!/usr/bin/env bash
#==============================================================
# 导出模块 03: 用户配置 (dotfiles)
# 打包用户配置文件到 tar.gz
# 默认不包含 .ssh，避免私钥明文放 U 盘
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
mkdir -p "$BLUEPRINT_DIR"

print_step "导出" "用户配置 (dotfiles)"

# ── 收集需要备份的项目 ───────────────────────────────────────
backup_items=()

# 核心配置文件
for item in \
    ".bashrc" \
    ".zshrc" \
    ".profile" \
    ".xprofile" \
    ".zprofile" \
    ".gitconfig" \
    ".vimrc"
do
    [[ -e "$HOME/$item" ]] && backup_items+=("$item")
done

# 配置目录
for item in \
    ".config" \
    ".local/share/applications" \
    "Pictures/Wallpapers"
do
    [[ -e "$HOME/$item" ]] && backup_items+=("$item")
done

if ((${#backup_items[@]} == 0)); then
    warn "未找到可打包的用户配置项，跳过 dotfiles 打包"
    exit 0
fi

info "将打包以下项目: ${backup_items[*]}"

# ── 排除规则 ─────────────────────────────────────────────────
# 排除各种缓存、临时文件、大型浏览器数据
EXCLUDE_PATTERNS=(
    # 通用缓存
    '--exclude=.config/*/Cache/*'
    '--exclude=.config/*/CachedData/*'
    '--exclude=.config/*/CachedExtensions/*'
    '--exclude=.config/*/GPUCache/*'
    '--exclude=.config/*/Service Worker/*'
    '--exclude=.cache/*'
    '--exclude=.local/share/Trash/*'
    '--exclude=.local/share/flatpak/*'
    # 浏览器数据（体积大、机器相关）
    '--exclude=.config/google-chrome/*'
    '--exclude=.config/chromium/*'
    '--exclude=.config/BraveSoftware/*'
    '--exclude=.config/microsoft-edge/*'
    '--exclude=.mozilla/*'
    # VSCode 大型缓存
    '--exclude=.config/Code/CachedExtensionVSIXs/*'
    '--exclude=.config/Code/logs/*'
    '--exclude=.config/Code/CachedProfilesData/*'
    # Node modules（不应备份）
    '--exclude=node_modules'
    # 其他大文件
    '--exclude=*.sqlite'
    '--exclude=*.sqlite-wal'
    '--exclude=*.sqlite-shm'
)

tar -czf "$BLUEPRINT_DIR/dotfiles_backup.tar.gz" \
    "${EXCLUDE_PATTERNS[@]}" \
    -C "$HOME" \
    "${backup_items[@]}"

backup_size=$(du -sh "$BLUEPRINT_DIR/dotfiles_backup.tar.gz" | cut -f1)
log "dotfiles 已打包到 dotfiles_backup.tar.gz (大小: $backup_size)"
