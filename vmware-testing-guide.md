# VMware 环境下测试 linux-blueprint 的完整指南

本指南将指导你如何在 VMware 虚拟机中安全地测试 `linux-blueprint` 脚本的导出和恢复功能。为了模拟最真实的场景，我们将准备两台虚拟机（或使用快照功能）。

## 准备工作：创建两台 Linux 虚拟机

在 VMware 中安装任意支持的 Linux 发行版：
1. 下载最新的 ISO 镜像（如 Ubuntu, Fedora, EndeavourOS 等）。
2. 在 VMware 中创建一个新的虚拟机，分配至少 2GB 内存和 20GB 硬盘空间。网络类型选择“NAT”。
3. 启动并完成安装（建议选择你日常使用的桌面环境，例如 KDE 或 GNOME）。
4. **强烈建议**：在安装完成后，立即在 VMware 中为这个“刚装好”的纯净状态打一个快照（例如命名为 `Fresh Install`）。这可以让你省去安装第二台虚拟机的时间。

---

## 阶段一：在源系统（旧系统）测试导出功能

### 1. 模拟真实环境
启动虚拟机，我们先在里面制造一些数据，模拟长期使用的状态。

打开终端，执行以下操作：
```bash
# 1. 安装几个显眼的官方包
sudo pacman -S --noconfirm htop fastfetch vim

# 2. 从 AUR 安装一个包 (假设你已经安装了 yay)
yay -S --noconfirm cmatrix

# 3. 创建一些假的个人脚本
mkdir -p ~/scripts
echo 'echo "Hello from old system"' > ~/scripts/hello.sh
chmod +x ~/scripts/hello.sh

# 4. 修改或者创建一些 dotfiles
echo 'alias ll="ls -l"' >> ~/.bashrc
mkdir -p ~/.config/my-app
echo "app_theme=dark" > ~/.config/my-app/config.ini
```

### 2. 拷贝并运行导出脚本
将本宿主机上的 `linux-blueprint` 文件夹弄进你的虚拟机里。可以通过以下方式：
- **VMware 共享文件夹**：开启 VMware Tools 的共享文件夹。
- **Git**：把这个项目 push 到仓库，然后在虚拟机里 `git clone`。
- **拖拽/复制粘贴**：如果安装了 open-vm-tools，直接把文件夹拖进去。

进入虚拟机的 `linux-blueprint` 目录并运行导出：
```bash
cd ~/path/to/linux-blueprint
# 导出全部配置
bash export-blueprint.sh
```

### 3. 检查导出结果
导出完成后，使用 `ls -l` 查看当前目录下是否生成了以下文件和文件夹：
- `blueprint-manifest.json`（源系统环境画像）
- `pkglist-pacman.txt`（其他发行版对应 `pkglist-apt.txt` / `pkglist-dnf.txt` / `pkglist-zypper.txt`）
- `pkglist-aur.txt`（Arch 系）与 `pkglist-flatpak.txt`（若装有 Flatpak 应用）
- `dotfiles_backup.tar.gz`
- `scripts/` (里面应该有你刚才创建的 hello.sh)
- `system-configs/`

### 4. 把蓝图拿出来
为了把这份"旧系统"的蓝图搬到"新系统"，你需要把**目前这个包含了所有数据的 `linux-blueprint` 整个文件夹**拷贝出来到你的宿主机（Windows），或者上传到网盘、U盘里备用。

---

## 阶段二：在目标系统（新系统）测试恢复功能

### 1. 准备新系统
在 VMware 中：
如果你之前打了快照，直接将虚拟机**恢复到原来打的 `Fresh Install` 快照**。这就相当于一台全新刚装好的电脑了。
如果没打快照，你需要新建并全新安装一台同样发行版的 Linux 虚拟机。

### 2. 检查新系统的初始状态
你可以先验证一下那些东西确实不存在：
```bash
fastfetch # 应该提示 command not found
cat ~/scripts/hello.sh # 应该提示没有那个文件或目录
cat ~/.config/my-app/config.ini # 应该提示没有那个文件或目录
```

### 3. 载入蓝图并运行恢复
1. 把你在**阶段一、第4步**保存下来那个包含了导出数据的 `linux-blueprint` 完整文件夹，重新拷贝进这台新的（或者快照回退的）虚拟机里，比如放到主目录 `~/linux-blueprint`。
2. 进入目录并执行恢复：

```bash
cd ~/linux-blueprint

# 运行恢复程序
bash restore.sh
```
恢复过程中可能需要你输入 sudo 密码，脚本会依次执行安装包、恢复配置文件等操作。如果有错误会有红色 `[❌]` 提示。

### 4. 验证恢复结果
重启一次虚拟机或直接注销重新登录让所有配置（尤其是 dotfiles 和环境变量）生效。

打开终端，检查：
```bash
# 测试官方包和 AUR 包是否回来了
fastfetch
cmatrix -V

# 测试个人脚本
~/scripts/hello.sh

# 测试 dotfiles
cat ~/.config/my-app/config.ini
alias | grep ll
```

如果你看到的数据和你当初在旧系统第一步里伪造的一模一样，说明：**导出和恢复测试完美成功！**

---

## ⚠️ VMware 测试小贴士

1. **AUR 下载慢或构建报错**：你在测试时的如果因为网络原因 `yay` 克隆特别慢导致报错，可以在测试前临时切一下 ArchlinuxCN 或者某些大学的 yay 镜像源。
2. **快照是神器**：在做测试（修改脚本、反复跑、找 BUG）时，强烈建议你随时善用 VMware 的 `拍摄快照` 功能。一旦由于包依赖冲突弄坏了虚拟机，点一下回退就救回来了，不用重装几十分钟。
