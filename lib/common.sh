#!/usr/bin/env bash
#==============================================================
# 公共函数库 - 供导出和恢复脚本共用
#==============================================================

# 颜色定义
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

# 日志函数
log()  { echo -e "${GREEN}[✅]${NC} $1"; }
warn() { echo -e "${YELLOW}[⚠️]${NC} $1"; }
err()  { echo -e "${RED}[❌]${NC} $1"; }
info() { echo -e "${CYAN}[ℹ️]${NC} $1"; }

# 标题打印
print_header() {
    echo -e "\n${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}${CYAN}  $1${NC}"
    echo -e "${BOLD}${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}\n"
}

# 步骤标题
print_step() {
    echo -e "\n${YELLOW}[$1] $2${NC}"
}

# 检查是否以 root 运行
check_not_root() {
    if [[ $EUID -eq 0 ]]; then
        err "请不要用 root 运行此脚本。请以普通用户执行。"
        exit 1
    fi
}

# 检测并缓存当前操作系统的包管理器
get_package_manager() {
    if command -v pacman >/dev/null 2>&1; then echo "pacman";
    elif command -v apt-get >/dev/null 2>&1; then echo "apt";
    elif command -v dnf >/dev/null 2>&1; then echo "dnf";
    elif command -v zypper >/dev/null 2>&1; then echo "zypper";
    else echo "unknown"; fi
}
export CURRENT_PM="$(get_package_manager)"

# 获取发行版族系 (Arch/Debian/RedHat)
get_os_family() {
    case "$CURRENT_PM" in
        pacman) echo "Arch" ;;
        apt) echo "Debian" ;;
        dnf) echo "RedHat" ;;
        zypper) echo "SUSE" ;;
        *) echo "Unknown" ;;
    esac
}
export CURRENT_OS_FAMILY="$(get_os_family)"

# 检查文件是否存在且非空
file_exists_nonempty() {
    [[ -f "$1" && -s "$1" ]]
}

