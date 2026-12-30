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
# 说明:
#   .config 本身已递归包含 .config/autostart，这里显式列出便于阅读，重复项由下方自动去重；
#   .local/share/gnome-shell/extensions 保存用户安装的 GNOME 扩展本体；
#   .local/share/icons 保存用户级安装的图标/光标主题（如 WhiteSur-cursors）；
#   .themes / .icons 保存 WhiteSur 等第三方主题与图标/光标文件。
for item in \
    ".config" \
    ".config/autostart" \
    ".local/share/applications" \
    ".local/share/gnome-shell/extensions" \
    ".local/share/icons" \
    ".themes" \
    ".icons" \
    "Pictures/Wallpapers"
do
    [[ -e "$HOME/$item" ]] && backup_items+=("$item")
done

# 去重：去掉已被其他选中项父目录包含的子项（例如 .config/autostart ⊂ .config），
# 避免同一个文件在 tar 包中被重复写入
dedup_items=()
for item in "${backup_items[@]}"; do
    covered=false
    for other in "${backup_items[@]}"; do
        [[ "$item" == "$other" ]] && continue
        if [[ "$item" == "$other/"* ]]; then
            covered=true
            break
        fi
    done
    [[ "$covered" == false ]] && dedup_items+=("$item")
done
backup_items=("${dedup_items[@]}")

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
    # VSCode 大型缓存与全局状态（含扩展登录凭据）
    '--exclude=.config/Code/CachedExtensionVSIXs/*'
    '--exclude=.config/Code/logs/*'
    '--exclude=.config/Code/CachedProfilesData/*'
    '--exclude=.config/Code/User/globalStorage/*'
    # 敏感凭据、Token 与即时通讯登录态
    '--exclude=.config/gh/*'
    '--exclude=.config/rclone/*'
    '--exclude=.config/gcloud/*'
    '--exclude=.config/aws/*'
    '--exclude=.config/Bitwarden/*'
    '--exclude=.config/1Password/*'
    '--exclude=.config/discord/*'
    '--exclude=.config/Slack/*'
    '--exclude=.config/Signal/*'
    '--exclude=.config/syncthing/*.pem'
    # Node modules（不应备份）
    '--exclude=node_modules'
    # 其他大文件
    '--exclude=*.sqlite'
    '--exclude=*.sqlite-wal'
    '--exclude=*.sqlite-shm'
)

tar_exit=0
tar -czf "$BLUEPRINT_DIR/dotfiles_backup.tar.gz" \
    "${EXCLUDE_PATTERNS[@]}" \
    -C "$HOME" \
    "${backup_items[@]}" || tar_exit=$?

# GNU tar 退出码 1 表示打包期间有文件变动（压缩包通常仍可用），>=2 为致命错误
if ((tar_exit >= 2)); then
    err "dotfiles 打包失败 (tar 退出码: $tar_exit)"
    exit 1
elif ((tar_exit == 1)); then
    warn "打包过程中有部分文件发生变动，建议关闭正在写入配置的程序后重试"
fi

backup_size=$(du -sh "$BLUEPRINT_DIR/dotfiles_backup.tar.gz" | cut -f1)
log "dotfiles 已打包到 dotfiles_backup.tar.gz (大小: $backup_size)"

# ── GNOME / dconf 桌面设置文本导出（比直接覆盖 dconf/user 二进制更可靠）──
if command -v dconf >/dev/null 2>&1; then
    if dconf dump / > "$BLUEPRINT_DIR/dconf-settings.ini" 2>/dev/null && [[ -s "$BLUEPRINT_DIR/dconf-settings.ini" ]]; then
        log "dconf 桌面配置已导出到 dconf-settings.ini"
    else
        rm -f "$BLUEPRINT_DIR/dconf-settings.ini"
    fi
fi
