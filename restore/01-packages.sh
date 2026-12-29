#!/usr/bin/env bash
#==============================================================
# 恢复模块 01: 官方软件包与 Flatpak 应用
# 升级系统、批量预检并安装官方仓库软件包及跨发行版 Flatpak 应用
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

FAIL_LOG="$HOME/pkg_restore_failures.log"
FLATPAK_FAIL_LOG="$HOME/flatpak_restore_failures.log"
rm -f "$FAIL_LOG" "$FLATPAK_FAIL_LOG"

declare -A installed_map=()
declare -A avail_map=()

load_installed_map() {
    installed_map=()
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="$(trim_line "$line")"
        [[ -z "$line" ]] && continue
        installed_map["$line"]=1
    done
}

load_avail_map() {
    avail_map=()
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="$(trim_line "$line")"
        [[ -z "$line" ]] && continue
        avail_map["$line"]=1
    done
}

# 寻找对应的系统包列表文件
PKGLIST="$BLUEPRINT_DIR/pkglist-${CURRENT_PM}.txt"

if ! file_exists_nonempty "$PKGLIST"; then
    warn "未找到对应当前包管理器的包列表文件 ($PKGLIST)"
    info "如果是跨发行版恢复（例如源系统为 pacman 而当前为 apt），系统原生包将跳过自动套用，可稍后交由 AI Agent 语义映射。"
else
    total=$(count_nonempty_lines "$PKGLIST")
    info "匹配到系统包列表共 $total 个条目，正在快速分析..."

    to_install=()
    skipped=0
    valid_pkgs=()
    failed_pkgs=()
    installed_ok=0

    case "$CURRENT_PM" in
        pacman)
            info "正在同步软件源并更新系统 (pacman -Syu)..."
            if ! sudo pacman -Syu --noconfirm; then
                warn "系统更新遇到问题，将继续尝试安装软件包..."
            fi

            load_installed_map < <(pacman -Qq 2>/dev/null || true)
            load_avail_map < <(pacman -Slq 2>/dev/null || true)

            while IFS= read -r raw_pkg || [[ -n "$raw_pkg" ]]; do
                pkg="$(trim_line "$raw_pkg")"
                [[ -z "$pkg" || "$pkg" == \#* ]] && continue
                if [[ -n "${installed_map[$pkg]:-}" ]]; then ((skipped++)); continue; fi
                to_install+=("$pkg")
            done < "$PKGLIST"

            info "需要新安装 ${#to_install[@]} 个包..."
            for pkg in "${to_install[@]}"; do
                if [[ -n "${avail_map[$pkg]:-}" ]] || pacman -Si "$pkg" >/dev/null 2>&1; then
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
            info "正在刷新 APT 软件源索引..."
            if ! sudo apt-get update >/dev/null 2>&1; then
                warn "apt-get update 返回非零状态，将继续尝试安装软件包..."
            fi

            load_installed_map < <(dpkg-query -f '${Package}\n${binary:Package}\n' -W 2>/dev/null || true)
            load_avail_map < <(apt-cache pkgnames 2>/dev/null || true)

            while IFS= read -r raw_pkg || [[ -n "$raw_pkg" ]]; do
                pkg="$(trim_line "$raw_pkg")"
                [[ -z "$pkg" || "$pkg" == \#* ]] && continue
                if [[ -n "${installed_map[$pkg]:-}" ]]; then ((skipped++)); continue; fi
                to_install+=("$pkg")
            done < "$PKGLIST"

            info "需要新安装 ${#to_install[@]} 个包..."
            for pkg in "${to_install[@]}"; do
                if [[ -n "${avail_map[$pkg]:-}" ]] || apt-cache show "$pkg" >/dev/null 2>&1; then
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
            load_installed_map < <(rpm -qa --qf '%{name}\n' 2>/dev/null || true)
            load_avail_map < <(dnf repoquery -q --qf '%{name}\n' 2>/dev/null || true)

            while IFS= read -r raw_pkg || [[ -n "$raw_pkg" ]]; do
                pkg="$(trim_line "$raw_pkg")"
                [[ -z "$pkg" || "$pkg" == \#* ]] && continue
                if [[ -n "${installed_map[$pkg]:-}" ]]; then ((skipped++)); continue; fi
                to_install+=("$pkg")
            done < "$PKGLIST"

            info "需要新安装 ${#to_install[@]} 个包..."
            for pkg in "${to_install[@]}"; do
                if [[ -n "${avail_map[$pkg]:-}" ]] || dnf info "$pkg" >/dev/null 2>&1; then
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
            load_installed_map < <(rpm -qa --qf '%{name}\n' 2>/dev/null || true)
            load_avail_map < <(zypper --non-interactive se -t package 2>/dev/null | awk -F'|' 'NR>2 {gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); if ($2 != "" && $2 != "Name") print $2}' || true)

            while IFS= read -r raw_pkg || [[ -n "$raw_pkg" ]]; do
                pkg="$(trim_line "$raw_pkg")"
                [[ -z "$pkg" || "$pkg" == \#* ]] && continue
                if [[ -n "${installed_map[$pkg]:-}" ]]; then ((skipped++)); continue; fi
                to_install+=("$pkg")
            done < "$PKGLIST"

            info "需要新安装 ${#to_install[@]} 个包..."
            for pkg in "${to_install[@]}"; do
                if [[ -n "${avail_map[$pkg]:-}" ]] || zypper --non-interactive info "$pkg" >/dev/null 2>&1; then
                    valid_pkgs+=("$pkg")
                else
                    warn "仓库中不存在: $pkg"
                    failed_pkgs+=("$pkg")
                    echo "$pkg (仓库中不存在)" >> "$FAIL_LOG"
                fi
            done

            if ((${#valid_pkgs[@]} > 0)); then
                if sudo zypper --non-interactive install -y "${valid_pkgs[@]}"; then
                    installed_ok=${#valid_pkgs[@]}
                else
                    warn "zypper 批量安装遭遇错误，正在切换为逐个安装模式以定位失败的包..."
                    actually_installed=0
                    for pkg in "${valid_pkgs[@]}"; do
                        if sudo zypper --non-interactive install -y "$pkg" >/dev/null 2>&1; then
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

    # ── 系统包失败汇总 ─────────────────────────────────────────
    if ((${#failed_pkgs[@]} > 0)); then
        echo ""
        echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        err "以下 ${#failed_pkgs[@]} 个系统软件包安装失败:"
        for pkg in "${failed_pkgs[@]}"; do
            echo -e "  ${RED}✗${NC} $pkg"
        done
        echo -e "${RED}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
        info "完整失败列表已保存到: $FAIL_LOG"
        info "提示: 可交由 AI Agent 自动排查，或使用 Flatpak / AppImage 等方式替代安装"
        log "软件包恢复结束 (新装: $installed_ok, 已有/跳过: $skipped, 失败: ${#failed_pkgs[@]})"
    else
        rm -f "$FAIL_LOG"
        log "软件包恢复完成 (新装: $installed_ok, 已有/跳过: $skipped, 全部成功 ✅)"
    fi
fi

# ── Flatpak 跨发行版应用恢复 ─────────────────────────────────
FLATPAK_LIST="$BLUEPRINT_DIR/pkglist-flatpak.txt"

if file_exists_nonempty "$FLATPAK_LIST"; then
    print_step "恢复" "Flatpak 跨发行版应用"
    fp_total=$(count_nonempty_lines "$FLATPAK_LIST")

    if ! command -v flatpak >/dev/null 2>&1; then
        info "目标系统尚未安装 flatpak，正在尝试自动安装..."
        case "$CURRENT_PM" in
            pacman) sudo pacman -S --needed --noconfirm flatpak >/dev/null 2>&1 || true ;;
            apt)    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y flatpak >/dev/null 2>&1 || true ;;
            dnf)    sudo dnf install -y flatpak >/dev/null 2>&1 || true ;;
            zypper) sudo zypper --non-interactive install -y flatpak >/dev/null 2>&1 || true ;;
        esac
    fi

    if command -v flatpak >/dev/null 2>&1; then
        sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 \
            || flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1 \
            || true

        declare -A fp_installed_map=()
        while IFS= read -r line || [[ -n "$line" ]]; do
            line="$(trim_line "$line")"
            [[ -z "$line" ]] && continue
            fp_installed_map["$line"]=1
        done < <(flatpak list --app --columns=application 2>/dev/null || true)

        fp_to_install=()
        fp_skipped=0
        fp_failed=()
        fp_ok=0

        while IFS= read -r raw_app || [[ -n "$raw_app" ]]; do
            app="$(trim_line "$raw_app")"
            [[ -z "$app" || "$app" == \#* ]] && continue
            if [[ -n "${fp_installed_map[$app]:-}" ]]; then
                ((fp_skipped++))
                continue
            fi
            fp_to_install+=("$app")
        done < "$FLATPAK_LIST"

        info "Flatpak 应用共 $fp_total 个 (待新装: ${#fp_to_install[@]}, 已有: $fp_skipped)..."

        if ((${#fp_to_install[@]} > 0)); then
            if sudo flatpak install -y --noninteractive flathub "${fp_to_install[@]}"; then
                fp_ok=${#fp_to_install[@]}
            else
                warn "Flatpak 批量安装遇到错误，切换为逐个安装以定位失败项..."
                for app in "${fp_to_install[@]}"; do
                    if sudo flatpak install -y --noninteractive flathub "$app" >/dev/null 2>&1; then
                        ((fp_ok++))
                    else
                        warn "Flatpak 应用安装失败: $app"
                        fp_failed+=("$app")
                        echo "$app (Flatpak 安装失败)" >> "$FLATPAK_FAIL_LOG"
                    fi
                done
            fi
        fi

        if ((${#fp_failed[@]} > 0)); then
            err "共有 ${#fp_failed[@]} 个 Flatpak 应用安装失败，已记录到: $FLATPAK_FAIL_LOG"
            log "Flatpak 恢复结束 (新装: $fp_ok, 已有: $fp_skipped, 失败: ${#fp_failed[@]})"
        else
            rm -f "$FLATPAK_FAIL_LOG"
            log "Flatpak 应用恢复完成 (新装: $fp_ok, 已有: $fp_skipped, 全部成功 ✅)"
        fi
    else
        warn "flatpak 安装失败或不可用，跳过 $fp_total 个 Flatpak 应用恢复"
        echo "flatpak 未安装，共 $fp_total 个 Flatpak 应用未恢复（详见 pkglist-flatpak.txt）" >> "$FLATPAK_FAIL_LOG"
    fi
fi
