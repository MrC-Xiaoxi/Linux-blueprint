# AGENTS.md — Linux Blueprint AI Agent 迁移与排障手册

本文件供任意 AI Agent（Claude Code、Codex、Antigravity、Cursor、OpenCode 等）在接管 **Linux Blueprint** 迁移任务时阅读。

当 `restore.sh` 一键恢复出现失败、部分软件包未安装、或处于**跨发行版迁移**场景时，你的目标是：**基于现有蓝图产物与恢复日志，安全、完整地帮用户排查问题并补齐剩余系统环境**。

---

## 1. 蓝图目录与文件地图

蓝图目录（下称 `<BLUEPRINT_DIR>`）包含脚本本体与导出/恢复产物：

### 静态脚本（可单独重跑）
- `export-blueprint.sh`：源系统导出入口
- `restore.sh`：目标系统恢复入口，支持按模块重跑：
  ```bash
  bash "<BLUEPRINT_DIR>/restore.sh" <模块名>
  # 例：bash "<BLUEPRINT_DIR>/restore.sh" 04-dev
  # 无交互模式：BLUEPRINT_NOCONFIRM=1 bash "<BLUEPRINT_DIR>/restore.sh" 04-dev
  ```
- `restore/01-packages.sh`：官方仓库软件包恢复（`pacman` / `apt` / `dnf` / `zypper`）与跨发行版 Flatpak 应用恢复
- `restore/02-aur.sh`：AUR 助手与 AUR 包恢复（仅 Arch 系）
- `restore/03-dotfiles.sh`：用户配置解压恢复（覆盖前会备份到 `~/.blueprint_backup_<时间戳>`）
- `restore/04-dev.sh`：VSCode 插件与 `pipx` 工具恢复
- `restore/05-system.sh`：个人脚本（`~/scripts`）、`/etc/environment`、`vconsole.conf`、`locale` 与 systemd 服务检查

### 动态产物（Agent 核心上下文）
- `blueprint-manifest.json`：源系统环境画像（发行版、包管理器、架构、桌面环境、Wayland/X11、Shell、导出产物数量）
- `AGENT-HANDOFF.md`：最近一次 `restore.sh` 的现场交接报告（源/目标对比、各模块退出码、日志路径、失败包清单、保守跳过的系统配置）
- `logs/restore-<时间戳>/`：各模块去色后的完整运行日志（`<模块>.log`）及失败包副本
- `pkglist-pacman.txt` / `pkglist-aur.txt` / `pkglist-apt.txt` / `pkglist-dnf.txt` / `pkglist-zypper.txt` / `pkglist-flatpak.txt`：源系统包与 Flatpak 应用清单
- `vscode-extensions.txt` / `python-pipx-list.txt`：开发工具清单
- `dotfiles_backup.tar.gz`：用户配置压缩包（含 GNOME 扩展、主题、图标等）；若有 GNOME/dconf 桌面，还会生成 `dconf-settings.ini`
- `scripts/`：源系统 `~/scripts` 备份
- `system-configs/`：源系统 `/etc/environment`、`vconsole.conf`、`locale.conf`、`hostname`、`hosts`、`system-services.txt`、`user-services.txt` 等

---

## 2. 标准接管流程 (SOP)

请严格按以下顺序开展排查，不要盲目修改系统：

### 第一步：先读交接现场，建立全局认知
1. 读取 `<BLUEPRINT_DIR>/AGENT-HANDOFF.md`（若存在）和 `<BLUEPRINT_DIR>/blueprint-manifest.json`。
2. 如果 `AGENT-HANDOFF.md` 不存在（说明用户尚未运行 `restore.sh`，希望你直接引导迁移）：
   - 先核对源系统（`blueprint-manifest.json`）与当前目标系统环境（`/etc/os-release`、`uname -m`、包管理器、桌面环境）。
   - 向用户说明哪些模块可直接调用 `restore.sh <模块>`，哪些部分需要你做跨发行版处理。
3. 只针对 `AGENT-HANDOFF.md` 中标记为**失败 / 有失败包 / 跨发行版跳过**的模块，阅读对应的 `logs/restore-<时间戳>/<模块>.log` 及 `pkg_restore_failures.log` / `aur_restore_failures.log` / `flatpak_restore_failures.log` / `dev_restore_failures.log`。

### 第二步：分类制定修复计划（先给方案，确认后再执行）
把发现的问题按以下四类整理成清晰清单，**在执行批量安装、卸载冲突包或 `sudo` 系统改动前，先向用户展示计划并征得确认**：

1. **同发行版软件包失败**
   - 检查日志原因：包已改名/废弃、依赖冲突、软件源未启用（如 Arch `multilib`、Ubuntu `universe`、Fedora `RPM Fusion`）、GPG 密钥过期或网络问题。
   - 给出对应修复方式（换替代包、启用仓库、或改用 Flatpak / Cargo / 官方源）。
2. **跨发行版软件包迁移（核心价值）**
   - 当源包管理器与目标包管理器不同（例如 Arch → Ubuntu / Fedora）时，`01-packages` 与 `02-aur` 不会自动套用异构包清单。
   - 读取源系统 `pkglist-*.txt`（及 `pkglist-aur.txt`），**自动过滤**内核、硬件驱动、发行版专属基础包和旧桌面环境专属包（除非目标机桌面一致）。
   - 将用户真正使用的 CLI 工具、开发环境、GUI 应用整理为分组清单，映射为目标系统的等价安装方式：
     - 目标包管理器对应包名（如 `fd` → `fd-find`，`ripgrep` → `rg` 所在包，`base-devel` → `build-essential` 等）
     - 跨发行版通用渠道：`flatpak`、`cargo`、`pipx`、`npm`、官方仓库或 AppImage。
   - 让用户勾选/确认后再分批安装。
3. **开发工具与脚本模块失败 (`04-dev` / `03-dotfiles`)**
   - 若因缺少前置工具（如 `code`、`pipx`、`python3-venv`、`rsync`、`tar`）导致失败，先补齐前置依赖，再直接重跑 `bash "<BLUEPRINT_DIR>/restore.sh" 04-dev`。
   - 若 dotfiles 解压或配置导致新环境异常（如 zsh 插件缺失、字体缺失、Wayland/X11 环境变量冲突），结合源/目标桌面环境差异逐项修正。
4. **保守策略留下的系统配置 (`05-system`)**
   - `system-configs/hosts`：默认未覆盖 `/etc/hosts`。检查其中是否有用户自定义域名/局域网映射，展示 diff 后由用户决定是否追加合并。
   - `system-configs/hostname`：默认保留新机主机名，仅在用户明确要求时修改。
   - `system-configs/system-services.txt` 与 `user-services.txt`：对比目标系统已有服务，仅按需启用用户明确需要的服务（如 `docker`、`libvirtd`、`syncthing`、`bluetooth` 等），不要盲目启用全部旧服务。
   - 如需回滚被覆盖的配置，检查目标路径旁的 `*.blueprint.bak` 文件。

### 第三步：执行修复与验证
1. 分步骤执行用户确认的修复操作；能复跑原模块验证的，优先使用 `bash "<BLUEPRINT_DIR>/restore.sh" <模块>`。
2. 逐项验证：
   - 关键 CLI/应用命令是否可用（`command -v ...`）
   - 系统服务状态是否健康（`systemctl --failed`）
   - 环境变量、Shell 启动、locale 是否无报错
3. 最后给用户输出一份简洁的**迁移收尾总结**：
   - 已修复并验证通过的项目
   - 刻意跳过或替代的软件包及原因
   - 仍需用户手动处理的敏感项（如 `.ssh`、`.gnupg`、浏览器同步、密码管理器、Wi-Fi 密码、重启系统 `sudo reboot`）

---

## 3. 安全红线（必须严格遵守）

1. **禁止触碰高危系统底层**：不要修改 `/etc/fstab`、GRUB/systemd-boot 引导配置、内核启动参数、磁盘分区或直接编辑 `/etc/sudoers`（除非用户明确要求并给出具体内容）。
2. **禁止盲目覆盖网络与主机配置**：严禁直接用 `system-configs/hosts` 覆盖 `/etc/hosts`（容易破坏新机 `hostname` 解析导致 `sudo` 卡顿）。
3. **禁止隐私泄露**：不要读取、打印或上传 `~/.ssh`、`~/.gnupg`、浏览器 Cookie/配置、各类 Token/密钥文件。
4. **禁止未确认的破坏性操作**：不要未经确认卸载现有系统包、清理孤立依赖（如 `pacman -Rns` / `apt autoremove`）或覆盖用户的已有个人文件。
5. **保持可回滚**：修改任何 `/etc/*` 文件前，若尚无 `.blueprint.bak`，先创建备份。
