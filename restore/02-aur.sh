#!/usr/bin/env bash
#==============================================================
# 恢复模块 02: AUR 软件包
# 安装 AUR helper (yay) 并恢复 AUR 包
#==============================================================

set -u
set -o pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/common.sh"

check_not_root

BLUEPRINT_DIR="${BLUEPRINT_DIR:-$(cd "$SCRIPT_DIR/.." && pwd)}"
FAIL_LOG="$HOME/aur_restore_failures.log"
rm -f "$FAIL_LOG"

print_step "恢复" "AUR 软件包"

if [[ "$CURRENT_PM" != "pacman" ]]; then
    info "当前系统非 Arch 系 ($CURRENT_PM)，跳过 AUR 包恢复"
    exit 0
fi

if ! sudo -v; then
    err "sudo 验证失败"
    exit 1
fi

# ── 检测/安装 AUR helper ─────────────────────────────────────
AUR_CMD=""

if command -v yay >/dev/null 2>&1; then
    AUR_CMD="yay"
    info "已检测到 yay"
elif command -v paru >/dev/null 2>&1; then
    AUR_CMD="paru"
    info "已检测到 paru"
fi

if [[ -z "$AUR_CMD" ]]; then
    warn "未检测到 yay/paru，准备安装 yay..."
    if ! sudo pacman -S --needed --noconfirm base-devel git; then
        err "base-devel / git 安装失败，无法继续"
        exit 1
    fi

    BUILD_DIR="$(mktemp -d "$HOME/.yay-build.XXXXXX")"
    if git clone https://aur.archlinux.org/yay.git "$BUILD_DIR/yay"; then
        (
            cd "$BUILD_DIR/yay" || exit 1
            makepkg -si --noconfirm
        )
        if command -v yay >/dev/null 2>&1; then
            AUR_CMD="yay"
            log "yay 安装完成"
        else
            err "yay 安装失败"
            rm -rf "$BUILD_DIR"
            exit 1
        fi
        rm -rf "$BUILD_DIR"
    else
        err "无法克隆 yay 仓库，请检查网络"
        rm -rf "$BUILD_DIR"
        exit 1
    fi
fi

# ── 安装 AUR 包 ──────────────────────────────────────────────
PKGLIST="$BLUEPRINT_DIR/pkglist-aur.txt"

if [[ -z "$AUR_CMD" ]]; then
    err "没有可用的 AUR helper，跳过 AUR 包恢复"
    exit 1
fi

if ! file_exists_nonempty "$PKGLIST"; then
    warn "未找到或为空: pkglist-aur.txt，跳过"
    exit 0
fi

total=$(count_nonempty_lines "$PKGLIST")
info "AUR 包列表共 $total 个包，开始逐个安装..."

installed=0
skipped=0

# 一次性获取所有已安装包到关联数组（精确匹配，避免正则误判）
declare -A installed_map=()
while IFS= read -r line || [[ -n "$line" ]]; do
    line="$(trim_line "$line")"
    [[ -z "$line" ]] && continue
    installed_map["$line"]=1
done < <(pacman -Qq 2>/dev/null || true)

while IFS= read -r raw_pkg || [[ -n "$raw_pkg" ]]; do
    pkg="$(trim_line "$raw_pkg")"
    [[ -z "$pkg" || "$pkg" == \#* ]] && continue

    if [[ -n "${installed_map[$pkg]:-}" ]]; then
        ((skipped++))
        continue
    fi

    if "$AUR_CMD" -S --needed --noconfirm "$pkg"; then
        log "AUR 包已安装: $pkg"
        ((installed++))
    else
        warn "AUR 包安装失败: $pkg"
        echo "$pkg" >> "$FAIL_LOG"
    fi
done < "$PKGLIST"

if [[ -s "$FAIL_LOG" ]]; then
    fail_count=$(wc -l < "$FAIL_LOG")
    echo ""
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    err "以下 $fail_count 个 AUR 包安装失败:"
    while IFS= read -r failed_pkg; do
        echo -e "  ${RED}✗${NC} $failed_pkg"
    done < "$FAIL_LOG"
    echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    info "完整失败列表已保存到: $FAIL_LOG"
    info "提示: 可尝试手动从 AUR 网站下载 PKGBUILD 构建，或寻找替代包"
    log "AUR 软件包恢复结束 (新装: $installed, 已有: $skipped, 失败: $fail_count)"
else
    rm -f "$FAIL_LOG"
    log "AUR 软件包恢复完成 (新装: $installed, 已有: $skipped, 全部成功 ✅)"
fi
