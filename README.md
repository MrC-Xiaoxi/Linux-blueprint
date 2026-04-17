# 🐧 Linux Blueprint

![License](https://img.shields.io/badge/license-MIT-blue.svg)
![Platform](https://img.shields.io/badge/platform-Arch%20%7C%20Debian%20%7C%20Fedora%20%7C%20SUSE-lightgrey.svg)
![Bash](https://img.shields.io/badge/language-Bash-4EAA25.svg)

<<<<<<< HEAD
**Linux Blueprint** (Linux 蓝图系统) 是一个强大的、声明式的桌面 Linux 环境备份与恢复框架。它不仅让你能够随时为系统打上快照，最重要的是，它原生支持**跨发行版恢复**。你不仅可以进行同系统的无缝无脑迁移（如 Ubuntu 到 Ubuntu、Arch 到 Arch 等），甚至可以做到从 Arch 导出环境，然后在 Ubuntu 或 Fedora 等完全不同体系的平台上跨系恢复你的个人配置和通用包！
=======
**Linux Blueprint** (Linux 蓝图系统) 是一个强大的、声明式的桌面 Linux 环境备份与恢复框架。它不仅让你能够随时为系统打上快照，最重要的是，它原生支持**跨发行版恢复**。你不仅可以进行同系统的无缝无脑迁移（如 Ubuntu 到 Ubuntu、Arch 到 Arch 等），甚至可以做到从 Arch 导出环境，然后在 Ubuntu 或 Fedora 等完全不同体系的平台上跨系恢复你的个人配置和通用包。
>>>>>>> fb7d8689267152095e81cb5a13ae4e66ba1426b1

## 🌟 核心特性 (Key Features)

- 📦 **智能包管理器识别**: 自动适配 `pacman`, `apt`, `dnf`, `zypper`。
- 🔄 **跨发行版恢复**: 自动过滤不支持的包，保障异构系统环境恢复的安全。
- ⚙️ **声明式配置**: 备份点定义明确，模块化设计。
- 🛠️ **全方位防护**: 备份个人脚本、VSCode 插件、pipx 环境、系统 dotfiles 和各类服务配置。

## 📂 目录结构 (Structure)

```text
linux-blueprint/
├── export-blueprint.sh          # 导出主入口脚本 (Export script)
├── restore.sh                   # 恢复主入口脚本 (Restore script)
├── lib/
│   └── common.sh                # 公共函数库 (Library functions)
├── export/                      # 导出模块目录
│   ├── 01-packages.sh           # 自动适配包列表导出
│   ├── 02-dev.sh                # VSCode 插件 + pipx 工具导出
│   ├── 03-dotfiles.sh           # 用户配置打包压缩
│   ├── 04-scripts.sh            # 个人脚本导出
│   └── 05-system.sh             # 系统配置 + systemd 服务导出
└── restore/                     # 恢复模块目录
    ├── 01-packages.sh           # 自动适配包列表恢复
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

## ⚠️ 包版本与跨环境迁移的说明 (Compatibility Notes)

当你在进行跨平台迁移，甚至**跨大版本的同系统迁移**时（例如从较新系统 Ubuntu 24.04 迁移到较稳定保守的 Debian 12，或者从滚动的 Arch Linux 迁移到 Ubuntu），极大概率会遇到部分软件包**安装失败**或**无法找齐**的情况。这属于正常现象，通常由以下原因导致：

1. **包源的版本差异**：你在上游系统（如 Arch）导出的较新版本的软件，在较老或注重稳定性的下游系统（如 Debian）软件源库中可能根本还未收录。
2. **各大系统包名分歧**：不同发行版对同一软件可能有不同包命名规范（比如 `apache2` 对比 `httpd`，或者某些 `-dev` 与 `-devel` 的后缀差异）。对于重名冲突和不存在的包，Blueprint 的包管理器会自动选择跳过（容错过滤），以保障整体恢复进程不被打断，但相应的软件就会漏装。

> **💡 恢复建议**：如果在蓝图工具自动恢复结束后，你发现某些自己常用的核心软件不见了，请尝试在目标系统手动以更通用的方式去获取它们（例如去官网下载 deb/rpm，或者使用 Flatpak、Snap、AppImage 等跨发行版分发格式）。

## 🛡️ 安全说明 (Security Disclosures)

本系统遵循最小权限和安全第一的原则。以下高度敏感的信息**不会**被默认备份，以免你在分享或转移配置时发生泄露：

- `~/.ssh` 密钥对。
- `~/.gnupg` GPG 证书。
- 浏览器配置文件 (User Profiles)。
- NetworkManager 保存的 Wi-Fi 密码。

> **最佳实践**: 建议使用 1Password / Bitwarden 等密码管理器或原生的浏览器同步功能来维护这些凭据信息。如确实需要备份 `~/.ssh`，请手动修改 `export/03-dotfiles.sh` 中的备份路径白名单。

## 🤝 贡献说明

欢迎提交 Pull Request 以添加更多发行版包管理器的支持，或优化现有代码逻辑。

## 📄 许可证 (License)

本项目基于 [MIT License](LICENSE) 开源。

##  作者的碎碎念

这是我在使用vmware里运行Endeavouros做一些实验和测试，之后懒得重新下一堆软件和依赖包安装到我的新的准系统的工作站里，想要把直接把系统包括依赖整个打包扔到u盘里，结果做了一个晚上进系统直接黑屏连命令行都进不去气笑了之后产生的项目。使用opus4.6模型辅助编写，我只是个普通的大学生，编码能力有限，还请大佬们多多提出意见，谢谢力。
