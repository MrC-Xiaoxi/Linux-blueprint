# 🐧 Linux Blueprint

![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Platform](https://img.shields.io/badge/platform-Arch%20%7C%20Debian%20%7C%20Fedora%20%7C%20SUSE-lightgrey.svg)
![Bash](https://img.shields.io/badge/language-Bash-4EAA25.svg)

**Linux Blueprint** (Linux 蓝图系统) 是一个轻量级、声明式的桌面 Linux 环境备份与恢复框架。它采用**「确定性脚本一键迁移 + AI Agent 兜底排障」**双层设计：既支持同发行版的一键复刻（如 Arch → Arch、Ubuntu → Ubuntu），也支持跨发行版的配置与开发工具迁移；当一键恢复遇到报错、依赖冲突或跨系包名差异时，会自动生成完整现场交接报告，交给任意 AI Agent 安全补齐剩余环境。

## 🌟 核心特性 (Key Features)

- 📦 **多包管理器与 Flatpak 适配**: 自动识别 `pacman`, `apt`, `dnf`, `zypper` 并支持 `Flatpak` 跨发行版应用；内存级批量仓库预检，批量安装失败时自动降级为逐个安装并输出失败汇总。
- 🔄 **安全跨环境迁移**: 同系自动恢复系统包列表；跨系时自动跳过异构原生包，并直接恢复跨发行版通用的 Flatpak 应用、用户配置与开发工具。
- 🤖 **AI Agent 接管兜底**: 导出自动生成源系统画像 `blueprint-manifest.json`，恢复自动落盘去色日志与 `AGENT-HANDOFF.md` 交接报告；遇到失败或跨系包名差异时，一键复制完整路径指令交给任意 AI Agent 排查补齐。
- ⚙️ **模块化声明式设计**: 支持全量运行，也可按需单独执行任意导出/恢复模块。
- 🛠️ **保守安全策略**: 恢复 dotfiles 与系统配置前自动备份原文件，`/etc/hostname` 与 `/etc/hosts` 采用保守策略，避免破坏新系统环境。

## 📂 目录结构 (Structure)

```text
linux-blueprint/
├── AGENTS.md                    # AI Agent 迁移与排障 SOP 手册
├── export-blueprint.sh          # 导出主入口脚本（同时生成 blueprint-manifest.json）
├── restore.sh                   # 恢复主入口脚本（落盘日志并生成 AGENT-HANDOFF.md）
├── lib/
│   └── common.sh                # 公共函数库 (Library functions)
├── export/                      # 导出模块目录
│   ├── 01-packages.sh           # 系统包列表 + Flatpak 应用导出
│   ├── 02-dev.sh                # VSCode 插件 + pipx 工具导出
│   ├── 03-dotfiles.sh           # 用户配置打包压缩
│   ├── 04-scripts.sh            # 个人脚本导出
│   └── 05-system.sh             # 系统配置 + systemd 服务导出
└── restore/                     # 恢复模块目录
    ├── 01-packages.sh           # 系统包列表 + Flatpak 应用恢复
    ├── 02-aur.sh                # AUR 助手及包恢复 (仅 Arch 系)
    ├── 03-dotfiles.sh           # 用户配置解压
    ├── 04-dev.sh                # VSCode + pipx 恢复
    └── 05-system.sh             # 系统配置 + locale 生成
```

## 🚀 使用指南 (Installation & Usage)

### 📤 导出源系统 (旧系统)

1. 克隆或下载本仓库到你想备份的电脑。
2. 进入目录，运行导出脚本：

```bash
# 导出全部配置 (推荐)
bash export-blueprint.sh

# 按需模块导出示例
bash export-blueprint.sh 01-packages
bash export-blueprint.sh 03-dotfiles 02-dev
```
导出后，当前目录将生成包含所有配置数据的文件和压缩包（如 `dotfiles_backup.tar.gz` 等），**请妥善保存包含这些数据的整个 `linux-blueprint` 文件夹！**

### 📥 恢复到新系统

1. 将上一步带数据的完整目录拷贝到新的 Linux 系统中。
2. 运行恢复脚本：

```bash
# 恢复全部配置
bash restore.sh

# 按需模块恢复示例
bash restore.sh 03-dotfiles
bash restore.sh 04-dev

# 无交互模式（跳过所有确认提示，适用于自动化装机）
BLUEPRINT_NOCONFIRM=1 bash restore.sh
```

3. **（可选）失败排查 / 跨发行版收尾**：如果存在未安装成功的包、模块出错或跨发行版迁移，直接复制终端末尾打印的**完整路径交接指令**，粘贴给任意 AI Agent（桌面端 / IDE / CLI 均可）即可自动接管排查并补齐。

## ⚠️ 包版本与跨环境迁移的说明 (Compatibility Notes)

当你在进行跨平台迁移，甚至**跨大版本的同系统迁移**时（例如从较新系统 Ubuntu 24.04 迁移到较稳定保守的 Debian 12，或者从滚动的 Arch Linux 迁移到 Ubuntu），极大概率会遇到部分软件包**安装失败**或**无法找齐**的情况。这属于正常现象，通常由以下原因导致：

1. **包源的版本差异**：你在上游系统（如 Arch）导出的较新版本的软件，在较老或注重稳定性的下游系统（如 Debian）软件源库中可能根本还未收录。
2. **各大系统包名分歧**：不同发行版对同一软件可能有不同包命名规范（比如 `apache2` 对比 `httpd`，或者某些 `-dev` 与 `-devel` 的后缀差异）。对于重名冲突和不存在的包，Blueprint 的包管理器会自动选择跳过（容错过滤），以保障整体恢复进程不被打断，但相应的软件就会漏装。

> **💡 恢复建议**：如果在蓝图工具自动恢复结束后，你发现某些自己常用的核心软件不见了，除了手动用 Flatpak / Snap / AppImage 补齐，也可以直接交给下方介绍的 **AI Agent 接管模式** 自动排查与映射。

## 🤖 AI Agent 接管与排障补全 (Agentic Recovery)

一键脚本保持纯 Bash、零外部依赖，不需要任何 API Key 即可独立运行。为了解决纯脚本难以处理的**跨发行版包名映射**、**依赖冲突排障**和**系统配置合并**，框架会自动沉淀三份交接产物：

- `blueprint-manifest.json`：导出时生成的源系统环境画像（发行版、包管理器、架构、桌面环境、Wayland/X11、Shell 及导出数量）。
- `logs/restore-<时间戳>/`：恢复时每个模块去色后的完整运行日志与失败包清单副本。
- `AGENT-HANDOFF.md`：恢复结束（或中途停止）时自动生成的现场交接单，汇总源/目标差异、失败模块、日志绝对路径与保守跳过项。

当检测到模块失败、包安装失败或跨发行版迁移时，`restore.sh` 会在终端直接打印**包含当前目录完整绝对路径的一键复制指令**：

```text
蓝图目录位于：/你的/实际/蓝图绝对路径
请先阅读 /你的/实际/蓝图绝对路径/AGENTS.md 和 /你的/实际/蓝图绝对路径/AGENT-HANDOFF.md，排查本次迁移中的失败项和跨系统差异，给出修复计划并在我确认后完成剩余迁移。
```

无论你使用的是桌面端、IDE 插件还是 CLI 形态的 AI Agent（如 Antigravity、Claude Code、Codex、Cursor、OpenCode 等），直接复制粘贴即可让 Agent 依据 [AGENTS.md](AGENTS.md) 的标准流程与安全红线（不碰 `/etc/fstab`、引导项、敏感凭据，批量改动前先确认）完成剩余迁移。

## 🛡️ 安全说明 (Security Disclosures)

本系统遵循最小权限和安全第一的原则。以下高度敏感的信息**不会**被默认备份，以免你在分享或转移配置时发生泄露：

- `~/.ssh` 密钥对与 `~/.gnupg` GPG 证书。
- 浏览器配置文件 (Chrome / Chromium / Brave / Edge / Firefox)。
- `~/.config` 下常见的凭据、Token 与登录态目录（`gh`、`rclone`、`gcloud`、`aws`、`Bitwarden`、`1Password`、`discord`、`Slack`、`Signal`、`syncthing/*.pem`、`Code/User/globalStorage`）。
- NetworkManager 保存的 Wi-Fi 密码。

> **系统配置保守策略**: 恢复模块在覆盖 `/etc/environment` 等文件前会自动生成 `.blueprint.bak` 备份；`/etc/hostname` 默认保留新机器主机名，`/etc/hosts` 仅保存备份供参考而不直接覆盖，避免与新主机名冲突导致 `sudo` 解析异常。

> **最佳实践**: 建议使用 1Password / Bitwarden 等密码管理器或原生的浏览器同步功能来维护凭据信息。如确实需要调整备份/排除项，请编辑 `export/03-dotfiles.sh` 中的路径列表。

## 🤝 贡献说明

欢迎提交 Pull Request 以添加更多发行版包管理器的支持，或优化现有代码逻辑。

## 📄 许可证 (License)

本项目基于 [MIT License](LICENSE) 开源。

##  作者的碎碎念

这是我在使用vmware里运行Endeavouros做一些实验和测试，之后懒得重新下一堆软件和依赖包安装到我的新的准系统的工作站里，想要把直接把系统包括依赖整个打包扔到u盘里，结果做了一个晚上进系统直接黑屏连命令行都进不去气笑了之后产生的项目。使用opus4.6模型辅助编写，我只是个普通的大学生，编码能力有限，还请大佬们多多提出意见，谢谢力。
后日谈：感谢google，我用剩下的5%额度的Neon重新修改重写了一下这个项目，让他支持agent的读取和使用。
