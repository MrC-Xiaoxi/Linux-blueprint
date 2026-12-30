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

# 统计文件中非空且非 # 注释的行数
count_nonempty_lines() {
    local file="$1"
    if [[ -f "$file" ]]; then
        # grep -c 在匹配数为 0 时会输出 0 但退出码为 1，不能再接 || echo 0，
        # 否则会输出两行 "0"，导致写入 blueprint-manifest.json 的计数变成非法 JSON。
        local count=""
        count=$(grep -cve '^[[:space:]]*\(#\|$\)' "$file" 2>/dev/null) || true
        echo "${count:-0}"
    else
        echo 0
    fi
}

# 纯 Bash JSON 字符串转义（零外部依赖）
json_escape() {
    local s="${1-}"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\t'/\\t}"
    s="${s//$'\r'/}"
    s="${s//$'\n'/\\n}"
    printf '%s' "$s"
}

# 读取 /etc/os-release 指定键值
get_os_release_field() {
    local key="$1"
    local val=""
    if [[ -r /etc/os-release ]]; then
        val=$(grep -m1 "^${key}=" /etc/os-release 2>/dev/null | cut -d= -f2-)
        val="${val%\"}"
        val="${val#\"}"
        val="${val%\'}"
        val="${val#\'}"
    fi
    printf '%s' "${val:-unknown}"
}

get_os_id()          { get_os_release_field "ID"; }
get_os_pretty_name() { get_os_release_field "PRETTY_NAME"; }
get_arch()           { uname -m 2>/dev/null || echo "unknown"; }
get_kernel()         { uname -r 2>/dev/null || echo "unknown"; }
get_desktop_env()    { printf '%s' "${XDG_CURRENT_DESKTOP:-unknown}"; }
get_session_type()   { printf '%s' "${XDG_SESSION_TYPE:-unknown}"; }

# 去除字符串首尾空白与 Windows 回车符 \r（纯 Bash，零子进程）
trim_line() {
    local s="${1-}"
    s="${s%$'\r'}"
    s="${s#"${s%%[![:space:]]*}"}"
    s="${s%"${s##*[![:space:]]}"}"
    printf '%s' "$s"
}

# 去除日志文件中的 ANSI 颜色转义符，方便 AI Agent 直接阅读
strip_ansi_file() {
    local src="$1"
    local dst="$2"
    if [[ -f "$src" ]]; then
        sed -E 's/\x1B\[[0-9;]*[[:alpha:]]//g; s/\r//g' "$src" > "$dst"
    fi
}


