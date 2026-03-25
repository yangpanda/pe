# Windows PE 自动部署系统

这是一个基于 iPXE 和 Windows PE 的网络启动自动部署系统，用于通过网络将 Windows 系统快速部署到目标计算机。

## 项目概述

本项目实现了一个完整的 Windows 系统网络部署解决方案：

- **网络启动**: 使用 iPXE 从网络加载 Windows PE 环境
- **自动部署**: Windows PE 启动后自动下载并执行部署脚本
- **驱动管理**: 支持根据硬件型号自动匹配和注入驱动程序
- **无人值守**: 通过 unattend.xml 实现 OOBE 阶段自动化
- **软件自动安装**: 系统首次启动到桌面后自动使用 winget 安装常用软件

部署流程：目标机器通过 PXE/iPXE 启动 → 加载 Windows PE → 自动分区 → 下载 Windows 镜像 → 应用镜像 → 注入驱动 → 配置启动 → 重启进入系统 → 首次启动自动安装常用软件

## 项目结构

```
.
├── drivers/
│   └── manifest.json          # 驱动清单，记录各机型对应的驱动下载地址
├── ipxe/
│   └── menu.ipxe              # iPXE 启动菜单配置
├── packages/
│   └── wget.exe               # 下载工具（用于 WinPE 环境）
└── winpe/
    ├── create-pe.bat          # WinPE 镜像构建脚本
    ├── deploy.ps1             # 主部署脚本
    ├── Inject-Drivers.ps1     # 驱动下载与注入脚本
    ├── Install-Software.ps1   # 首次启动软件自动安装脚本
    ├── startnet.cmd           # WinPE 启动入口脚本
    ├── diskpart.txt           # 磁盘分区配置
    ├── unattend.xml           # Windows 无人值守安装配置
    └── README-SoftwareInstall.md  # 软件自动安装说明文档
```

### 各目录说明

| 目录 | 用途 |
|------|------|
| `drivers/` | 存放驱动配置文件，目前仅包含 `manifest.json` 清单文件。实际的驱动包存储在 NAS 服务器上 |
| `ipxe/` | iPXE 启动相关配置，`menu.ipxe` 定义了启动菜单 |
| `packages/` | 部署所需的工具程序，`wget.exe` 用于在 WinPE 环境中下载文件 |
| `winpe/` | WinPE 相关脚本和配置文件，是部署流程的核心 |

## 技术栈

- **Windows ADK** (Assessment and Deployment Kit): 用于构建和定制 WinPE 镜像
- **iPXE**: 网络启动固件，用于从网络加载 WinPE
- **PowerShell**: 部署脚本的主要编写语言
- **DISM** (Deployment Image Servicing and Management): Windows 镜像管理和驱动注入
- **WIMBoot**: 用于网络加载 WinPE 镜像

## 构建流程

### 环境要求

- Windows 10/11 系统
- 安装 Windows ADK 和 Windows PE 附加组件
- 默认 ADK 安装路径: `C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\`

### 构建 WinPE 镜像

在已安装 ADK 的 Windows 机器上运行：

```batch
# 编辑 winpe/create-pe.bat 中的路径和配置（如需修改）
# 然后执行构建脚本
cd winpe
create-pe.bat
```

构建脚本会执行以下操作：
1. 初始化 ADK 环境变量
2. 使用 `copype` 创建 amd64 架构的 WinPE 工作目录
3. 挂载 `boot.wim` 镜像
4. 添加 WinPE 可选组件包：
   - WinPE-WMI: WMI 支持
   - WinPE-SecureStartup: 安全启动支持
   - WinPE-NetFx: .NET Framework 支持
   - WinPE-Scripting: 脚本支持
   - WinPE-PowerShell: PowerShell 支持
5. 复制 `wget.exe` 到 WinPE 系统目录
6. 注入 `drivers/` 目录中的驱动程序
7. 提交更改并生成 ISO 镜像 `WinPE_amd64.iso`

### 部署到服务器

构建完成后，将以下文件部署到 NAS/Web 服务器的对应目录：

```
<web_root>/
├── wimboot/
│   └── wimboot                 # iPXE wimboot 引导程序
├── winpe/
│   ├── BCD                     # WinPE 启动配置数据（从构建输出复制）
│   ├── boot.sdi                # 启动软盘镜像（从构建输出复制）
│   ├── boot.wim                # WinPE 镜像（从构建输出复制）
│   ├── deploy.ps1              # 主部署脚本
│   ├── Inject-Drivers.ps1      # 驱动注入脚本
│   ├── Install-Software.ps1    # 首次启动软件自动安装脚本
│   ├── startnet.cmd            # WinPE 启动脚本
│   ├── diskpart.txt            # 分区配置
│   └── unattend.xml            # 无人值守配置
├── drivers/
│   └── manifest.json           # 驱动清单
└── images/
    └── win11/25H2/Pro/
        └── install.wim         # Windows 安装镜像（需自行准备）
```

## 部署流程详解

### 1. 网络启动阶段 (iPXE)

目标机器通过 PXE 启动进入 iPXE 后，加载 `menu.ipxe`：

- 显示启动菜单：Windows PE / 本地启动
- 选择 Windows PE 后，iPXE 通过 wimboot 加载 WinPE 镜像

### 2. WinPE 初始化阶段 (startnet.cmd)

WinPE 启动后自动执行 `startnet.cmd`：

```batch
wpeinit                        # 初始化 WinPE
wpeutil waitfornetwork         # 等待网络就绪
wget ...                       # 下载主部署脚本 deploy.ps1
powershell ... deploy.ps1      # 执行部署脚本
```

### 3. 主部署阶段 (deploy.ps1)

1. **下载辅助脚本**: 获取 `Inject-Drivers.ps1` 和 `diskpart.txt`
2. **磁盘分区**: 执行 `diskpart` 创建 GPT 分区布局：
   - EFI 系统分区 (300MB, FAT32, 盘符 S:)
   - MSR 保留分区 (16MB)
   - Windows 主分区 (NTFS, 盘符 W:)
3. **下载镜像**: 从服务器下载 `install.wim`
4. **应用镜像**: 使用 `dism /Apply-Image` 将镜像应用到 W: 盘
5. **放置无人值守配置**: 下载 `unattend.xml` 到 `W:\Windows\Panther\`
6. **驱动注入**: 调用 `Inject-Drivers.ps1` 交互式选择并注入驱动
7. **配置启动**: 使用 `bcdboot` 配置 UEFI 启动项
8. **重启**: 部署完成，重启进入 Windows

### 4. 驱动注入阶段 (Inject-Drivers.ps1)

这是一个交互式脚本，执行流程：

1. **硬件检测**: 读取当前机器的制造商信息
2. **获取清单**: 从服务器下载 `drivers/manifest.json`
3. **智能筛选**: 根据检测到的制造商自动筛选匹配的驱动包
4. **交互选择**: 显示可用驱动列表，用户选择型号：
   - 显示索引号、制造商、设备型号
   - 支持手动输入 URL (选项 99)
   - 支持取消 (选项 0)
5. **下载驱动**: 使用 wget 下载选中的驱动包 ZIP 文件
6. **解压驱动**: 使用 .NET ZipFile 类解压驱动包
7. **注入驱动**: 使用 `dism /add-driver` 将驱动注入到离线系统
8. **清理**: 删除临时文件

## 配置文件说明

### drivers/manifest.json

驱动清单文件，定义各机型的驱动包下载地址：

```json
{
  "models": [
    {
      "id": "设备型号",
      "manufacturer": "制造商",
      "driver_url": "驱动包下载URL"
    }
  ]
}
```

### winpe/diskpart.txt

磁盘分区配置，默认创建 GPT 分区：

```
select disk 0                  # 选择第一块磁盘
clean                          # 清除磁盘
convert gpt                    # 转换为 GPT 格式
create partition efi size=300  # EFI 系统分区
format fs=fat32 quick label="System"
assign letter=S
create partition msr size=16   # Microsoft 保留分区
create partition primary       # Windows 主分区
format fs=ntfs quick label="Windows"
assign letter=W
```

### winpe/unattend.xml

Windows 无人值守安装配置，控制 OOBE 阶段行为：

- 隐藏 EULA 页面
- 隐藏本地账户创建页面
- 隐藏 OEM 注册页面
- 隐藏在线账户登录页面
- 隐藏无线网络设置页面
- 关闭隐私设置
- 自动创建本地管理员账户 (用户名: admin)
- **首次启动自动运行软件安装脚本**（通过 `FirstLogonCommands` 配置）

### winpe/Install-Software.ps1

系统首次启动到桌面时自动运行的软件安装脚本：

**默认安装的软件：**

| 软件 | winget ID |
|------|-----------|
| 微信 | `Tencent.WeChat` |
| 企业微信 | `Tencent.WeCom` |
| Bandizip | `Bandisoft.Bandizip` |
| QQ | `Tencent.QQ.NT` |
| 搜狗输入法 | `Sogou.SogouInput` |
| 腾讯会议 | `Tencent.TencentMeeting` |

**工作原理：**
1. 脚本被复制到 `C:\Windows\Setup\Scripts\Install-Software.ps1`
2. 系统首次登录时通过 `FirstLogonCommands` 自动执行
3. 检查并安装 winget（如未安装）
4. 使用 winget 依次安装配置的软件
5. 生成日志文件 `C:\Windows\Temp\SoftwareInstall.log`

**自定义软件列表：**
编辑 `$SoftwareList` 变量，添加或删除软件：

```powershell
$SoftwareList = @(
    @{ Name = "软件名称"; Id = "winget软件ID" }
)
```

**查找软件 ID：**
```powershell
winget search 软件名称
```

### ipxe/menu.ipxe

iPXE 启动菜单配置：

```ipxe
set base_url http://192.168.100.213:18088

menu 群晖 PXE 菜单
item winpe    Windows PE
item local    本地启动
```

**注意**: 需要修改 `base_url` 为实际的服务器地址。

## 网络架构

```
┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│   目标计算机     │────▶│   DHCP/TFTP     │────▶│  iPXE 服务器     │
│  (PXE 启动)     │     │  (提供 iPXE)    │     │ (menu.ipxe)    │
└─────────────────┘     └─────────────────┘     └────────┬────────┘
                                                         │
                                                         ▼
                                              ┌─────────────────┐
                                              │   Web/NAS 服务器  │
                                              │ (WinPE/镜像/驱动) │
                                              └─────────────────┘
```

## 代码风格指南

### PowerShell 脚本规范

- 使用 UTF-8 编码保存
- 参数必须定义 `[CmdletBinding()]` 或使用 `param()` 块
- 使用 `$ErrorActionPreference = "Stop"` 确保错误时停止执行
- 所有外部命令调用后检查 `$LASTEXITCODE`
- 使用函数封装可复用逻辑（如 `Write-Header`, `Write-Step`）
- 日志输出使用颜色区分级别：
  - 绿色 `[+]` 表示成功/步骤
  - 黄色 `[!]` 表示警告
  - 红色 `[X]` 表示错误
  - 青色用于标题分隔线

### Batch 脚本规范

- 使用 `call` 调用其他批处理脚本以保持执行流程
- 路径使用双引号包裹以防止空格问题
- 脚本末尾使用 `pause` 便于查看执行结果（构建脚本）

### 配置文件规范

- JSON 文件使用 2 空格缩进
- XML 文件保持 Windows 标准命名空间声明
- 所有 URL 统一使用末尾不带 `/` 的格式，代码中自行拼接路径

## 安全注意事项

1. **网络传输**: 当前使用 HTTP 明文传输，建议在可信局域网内使用
2. **默认账户**: `unattend.xml` 中配置了默认管理员账户 `admin`，生产环境应修改或使用更安全的认证方式
3. **磁盘清理**: `diskpart.txt` 中的 `clean` 命令会清除目标磁盘所有数据，请确保正确选择目标机器
4. **驱动来源**: 仅从官方或可信渠道获取驱动程序，避免供应链攻击
5. **服务器安全**: 确保 NAS/Web 服务器的访问控制，防止未授权的镜像或驱动注入

## 故障排查

### WinPE 无法启动

- 检查 iPXE 中的 `base_url` 配置是否正确
- 确认 BCD、boot.sdi、boot.wim 文件存在于服务器
- 检查服务器日志确认文件是否被请求

### 部署过程中断

- 检查网络连接稳定性
- 查看 X:\ 或 W:\ 盘是否有足够空间
- 检查服务器上 `install.wim` 是否完整

### 驱动注入失败

- 确认 `manifest.json` 格式正确
- 检查驱动包 ZIP 文件是否可正常下载
- 验证驱动包内是否包含有效的 .inf 驱动文件
- 检查目标系统盘是否有足够空间解压驱动

### 软件自动安装失败

- **检查网络连接**: 首次启动需要联网下载 winget 和软件
- **查看日志**: 检查 `C:\Windows\Temp\SoftwareInstall.log`
- **手动安装 winget**: 如果自动安装失败，可手动下载安装 [App Installer](https://apps.microsoft.com/detail/9NBLGGH4NNS1)
- **检查软件 ID**: 确认 `Install-Software.ps1` 中的软件 ID 正确且存在于 winget 仓库

### 系统启动失败

- 确认 BIOS 设置为 UEFI 模式（当前配置不支持 Legacy BIOS）
- 检查 `bcdboot` 命令是否成功执行
- 验证 EFI 分区是否正确创建

## 扩展与定制

### 添加新的机型驱动

1. 将驱动打包为 ZIP 文件，上传到 NAS 服务器
2. 在 `drivers/manifest.json` 中添加新条目
3. 提交更改，下次部署时即可选择新机型

### 修改分区方案

编辑 `winpe/diskpart.txt`，例如：
- 调整 EFI 分区大小
- 添加数据分区
- 修改为 MBR/Legacy BIOS 分区方案（需要同时修改 bcdboot 参数）

### 修改无人值守配置

使用 Windows 系统映像管理器 (SIM) 工具编辑 `unattend.xml`，可配置：
- 时区、语言设置
- 产品密钥
- 更多用户账户选项
- 首次登录脚本

## 相关文档

- [Windows ADK 文档](https://docs.microsoft.com/en-us/windows-hardware/get-started/adk-install)
- [WinPE 参考](https://docs.microsoft.com/en-us/windows-hardware/manufacture/desktop/winpe-intro)
- [DISM 命令行参考](https://docs.microsoft.com/en-us/windows-hardware/manufacture/desktop/dism---deployment-image-servicing-and-management-technical-reference-for-windows)
- [iPXE 文档](https://ipxe.org/)
- [Windows 应答文件参考](https://docs.microsoft.com/en-us/windows-hardware/customize/desktop/unattend/)
