<p align="center">
  <img src="assets/banner.svg" alt="CrossDesk 跨屏桌面联动横幅" width="100%">
</p>

<p align="center">
  <a href="README.md">English</a> | <strong>简体中文</strong>
  &nbsp;&middot;&nbsp;
  <a href="https://pygmalion03.github.io/CrossDesk/">在线交互式演示站</a>
  &nbsp;&middot;&nbsp;
  <a href="protocol/PROTOCOL.md">CrossDesk/2 协议规范</a>
</p>

<p align="center">
  <a href="https://github.com/Pygmalion03/CrossDesk/actions/workflows/ci.yml">
    <img src="https://github.com/Pygmalion03/CrossDesk/actions/workflows/ci.yml/badge.svg" alt="CI 构建状态">
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B%20SwiftUI-0A66C2" alt="macOS 14+ SwiftUI">
  <img src="https://img.shields.io/badge/Windows-10%2F11%20.NET%208-0D8A6A" alt="Windows 10/11 .NET 8">
  <img src="https://img.shields.io/badge/Protocol-CrossDesk%2F2%20mTLS-111318" alt="CrossDesk/2 mTLS">
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-525B6B" alt="MIT 许可证">
  </a>
</p>

**CrossDesk（跨屏桌面联动）**通过本地局域网将 macOS 笔记本与 Windows 台式机融合成一套顺滑的多屏工作站。无需折腾不稳定的硬件 KVM 切换器、各响各的音箱音量，也不必在三块屏幕间反复寻找光标：一次点击或快捷键即可自动完成共享显示器 DDC/CI 信号源切换、双机主音量同步、48 kHz 分体立体声桥接以及 Deskflow 键鼠边缘比例重映射。

---

## 原生 macOS 界面体验

CrossDesk 在 macOS 上采用原生 SwiftUI + AppKit 菜单栏面板打造，在 Windows 上则以零外部运行依赖的轻量级 .NET 8 系统托盘程序常驻后台。

<table>
  <tr>
    <td width="50%" align="center">
      <img src="assets/screenshots/main-panel-light.png" alt="CrossDesk macOS 主控制面板（浅色模式）" width="100%">
      <br>
      <sub><strong>主控制面板（浅色模式）</strong>：可视化桌面拓扑切换、统一主音量滑块、分体立体声路由与光标雷达。</sub>
    </td>
    <td width="50%" align="center">
      <img src="assets/screenshots/main-panel-dark.png" alt="CrossDesk macOS 主控制面板（深色模式）" width="100%">
      <br>
      <sub><strong>主控制面板（深色模式）</strong>：原生深色外观，以信号蓝（macOS）与精度绿（Windows）直观区分屏幕归属。</sub>
    </td>
  </tr>
</table>

<p align="center">
  <img src="assets/screenshots/setup-sheet-light.png" alt="CrossDesk 硬件配置与配对设置页" width="76%">
  <br>
  <sub><strong>硬件配置与配对设置页</strong>：自动发现 Mac 与 Windows 显示器、DDC/CI 输入码及音频设备，一键将 <code>profile.json</code> 通过 mTLS 同步至 Windows。</sub>
</p>

---

## 核心特性

| 核心能力 | 实现细节 |
| --- | --- |
| **一键跨机显示器切换** | 协同调度 Windows DDC/CI VCP `0x60` 信号源切换、Win32 显示器拓扑和 macOS CoreGraphics 显示器启停，在**日常三屏**与**Windows 双屏**之间一键丝滑切换。 |
| **双向统一主音量同步** | 在 macOS CoreAudio 与 Windows WASAPI 之间实时双向同步系统音量与静音状态；Windows 接入耳机时自动暂停同步，互不干扰。 |
| **mTLS 48 kHz 虚拟分体立体声** | 通过 Windows WASAPI 播放回环采集 48 kHz 16-bit 立体声 PCM，经双向证书钉扎 TLS 1.2 通道传输至 macOS，将左声道输出至共享显示器音箱、右声道输出至 MacBook 扬声器，支持随主音量自动补偿 dB、声道平衡、右声道增益以及 `24 / 48 / 96 ms` 缓冲调节。 |
| **无弹窗 Deskflow 键鼠联动与动态边缘比例** | 自动托管无界面 `deskflow-core`，并根据 `macBuiltInLogicalHeight / sharedLogicalHeight` 动态计算跨屏边缘高度映射比例，在不同分辨率与尺寸的显示器之间实现自然的鼠标穿越。 |
| **60 FPS 跨系统光标雷达（`Ctrl+Alt+F`）** | 无论光标当前位于 macOS 还是 Windows，均可触发高分屏 60 FPS 收缩雷达波纹定位；双击自动居中光标，`Ctrl+Alt+F10` 可一键将光标锁定在当前电脑。 |
| **硬件解耦配置与 Windows 系统托盘** | 代码内零硬编码个人显示器型号或声卡名称。macOS 端通过 `'I'` 指令实时拉取 Windows 硬件能力，配置完成后以 `'J'` 指令热更新到 Windows 系统托盘端。 |

---

## 系统架构

<p align="center">
  <img src="assets/architecture.svg" alt="CrossDesk 系统架构图" width="100%">
</p>

- **局域网发现（`UDP :24802`）**：仅在同一 RFC 1918 内网子网内收发 `CrossDesk/2?` / `CrossDesk/2!` 探测包，免去手动填写静态 IP。
- **控制与音频通道（`TCP :24801`）**：基于双向钉扎 TLS 1.2+ 的持久连接，承载 48 kHz 立体声 PCM 音频帧（`n > 0`）、零分配紧凑状态/音量编码、`-100` JSON 硬件能力帧以及 `'J'` 实时配置推送。
- **键鼠桥接（`TCP :24800`）**：自动维护开启 TLS 指纹校验的 Deskflow 服务端与客户端配置，随桌面模式即时生效。

完整二进制帧格式与配置 Schema 请参阅 [`protocol/PROTOCOL.md`](protocol/PROTOCOL.md)。

---

## 快速开始

### 环境要求

- **macOS**：macOS 14+（Sonoma 或 Sequoia）、Xcode Command Line Tools（Swift 5.9+）、Python 3.10+，以及 [Deskflow](https://github.com/deskflow/deskflow)（用于键鼠联动）。
- **Windows**：Windows 10/11（x64）、[.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0)、已在 OSD 菜单中开启 DDC/CI 的共享显示器，以及 [Deskflow](https://github.com/deskflow/deskflow)（用于键鼠联动）。

### 1. 构建并安装 macOS 端

```bash
git clone https://github.com/Pygmalion03/CrossDesk.git
cd CrossDesk/macos

# 运行 Swift 单元测试
swift test

# 编译并签名原生 CrossDesk.app（产物：macos/build/CrossDesk.app）
./scripts/build-app.sh

# 可选：打包拖入 Applications 的 DMG 安装镜像
./scripts/build-dmg.sh
```

如需在配对真实硬件前直接体验原生界面，可启动演示模式：

```bash
./build/CrossDesk.app/Contents/MacOS/CrossDesk --demo --panel
```

### 2. 构建并安装 Windows 伴侣端

在 Windows 上打开 PowerShell：

```powershell
git clone https://github.com/Pygmalion03/CrossDesk.git
cd CrossDesk

# 运行 .NET 核心单元测试
dotnet test windows/CrossDesk.sln -c Release

# 生成 48 kHz 先左后右立体声校准提示音
python tools/generate-stereo-check.py --out windows/StereoCheck.wav

# 发布 Windows 伴侣程序
dotnet publish windows/src/CrossDesk.Windows/CrossDesk.Windows.csproj -c Release -r win-x64 --self-contained false
```

也可以直接运行 `windows\scripts\build-windows.ps1`，自动完成发布并附带 `StereoCheck.wav`。

### 3. 零门槛双向 mTLS 证书配对

双机通过本地钉扎的 X.509 证书互信（macOS 文件权限 `0600`，Windows 私钥存于 `Cert:\CurrentUser\My`），全程仅交换公钥 `.cer`，私钥永不离开本机。

1. **在 macOS 上生成客户端身份**：
   ```bash
   ./tools/crossdesk-pair.py init-mac
   ```
   将在 `~/Library/Application Support/CrossDesk/Pairing/` 下生成 `CrossDeskClient.identity`（`0600`）与公钥 `CrossDeskClient.cer`，并打印 SHA-256 指纹。

2. **在 Windows 上完成服务端配对**（先将 `CrossDeskClient.cer` 复制到 Windows）：
   ```powershell
   .\windows\scripts\pair-windows.ps1 -ClientCertPath .\CrossDeskClient.cer
   ```
   脚本会将 `CrossDeskClient.cer` 安装至 `%LOCALAPPDATA%\CrossDesk\Pairing\`，在 `Cert:\CurrentUser\My` 生成不可导出的 RSA-2048 服务端证书，并导出公钥 `CrossDeskServer.cer`。

3. **在 macOS 上导入 Windows 服务端公钥**：
   ```bash
   ./tools/crossdesk-pair.py import-server /path/to/CrossDeskServer.cer
   ./tools/crossdesk-pair.py status
   ```
   核对两端显示的 SHA-256 指纹完全一致，且 `status` 显示 `READY` 即可连接。

> **离线或测试环境**：可执行 `./tools/crossdesk-pair.py bundle-gen --out-dir ./pairing-bundle` 一键在指定目录生成完整的双端自签配对文件包。

### 4. 首次运行硬件配置

1. 启动 Windows 端 **CrossDesk**（常驻系统托盘）与 macOS 端 **CrossDesk.app**（菜单栏图标）。
2. 在 macOS 面板点击右上角齿轮按钮打开**设置页**，应用会自动枚举本机与 Windows 端的显示器、DDC/CI 支持状态、音频设备及 Deskflow 屏幕名。
3. 选择你的**共享显示器**、**Windows 主屏**、**Mac / Windows 对应的 DDC/CI 输入码**以及**音频输出设备**。
4. 点击**保存并同步到 Windows**，配置会写入本地 `profile.json` 并通过 mTLS 即时同步至 Windows 端。

如需手动编辑或参考完整字段，请查看 [`protocol/profile.example.json`](protocol/profile.example.json)。

---

## 全局快捷键

| 快捷键 | 功能说明 |
| --- | --- |
| `Ctrl+Alt+M` | 在**日常三屏**与**Windows 双屏**之间切换桌面模式 |
| `Ctrl+Alt+F` | 在当前鼠标所在系统上触发 **60 FPS 光标雷达**高亮 |
| `Ctrl+Alt+F ×2` | 400 ms 内双击：高亮并**将光标居中**到当前主显示器 |
| `Ctrl+Alt+F10` | **锁定 / 解锁**光标在当前电脑（临时暂停 Deskflow 边缘跨屏） |

---

## DDC/CI VCP `0x60` 信号源输入码参考

使用前请确保已在共享显示器的实体按键 OSD 菜单中开启 **DDC/CI**。CrossDesk 内置 VESA MCCS VCP `0x60` 常用输入码，同时支持自定义任意十六进制值（`0x00` 至 `0xFF`）：

| 视频接口 | 十进制 | 十六进制 |
| --- | --- | --- |
| DisplayPort 1 | `15` | `0x0F` |
| DisplayPort 2 | `16` | `0x10` |
| HDMI 1 | `17` | `0x11` |
| HDMI 2 | `18` | `0x12` |
| USB-C / DP Alt 模式 | `27` | `0x1B` |

更多接口编码请参阅 [`protocol/PROTOCOL.md`](protocol/PROTOCOL.md#74-ddcci-vcp-0x60-input-source-codes)。

---

## 安全与隐私模型

- **双向钉扎 mTLS 1.2+**：双端严格按字节比对叶证书 DER 内容（`CrossDeskServer.cer` 与 `CrossDeskClient.cer`），并禁用外部网络证书链拉取。
- **仅限 RFC 1918 私有局域网**：UDP 发现与 TCP 控制通道严格拒绝非内网地址（仅允许 `10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`）。
- **零云端中转、零遥测**：无需账号登录，不连接任何第三方服务器，不采集任何使用数据。
- **绝不访问麦克风**：Windows 音频转发仅使用播放端 WASAPI Render Loopback（`AUDCLNT_STREAMFLAGS_LOOPBACK`），不申请也不打开录音权限。
- **仅属主可读的凭据存储**：macOS 端证书与 `profile.json` 严格使用 `0600` 权限保存；Windows 服务端私钥存于当前用户证书存储 `Cert:\CurrentUser\My`。

安全漏洞反馈方式请见 [`SECURITY.md`](SECURITY.md)。

---

## 参与贡献与开源协议

欢迎提交 Issue 与 Pull Request！贡献前请参阅 [`CONTRIBUTING.md`](CONTRIBUTING.md) 与 [`CHANGELOG.md`](CHANGELOG.md)。

本项目基于 [MIT 许可证](LICENSE) 开源 &copy; 2026 Pygmalion03。
