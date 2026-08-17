# Copilot For Linux

把 [copilot.microsoft.com](https://copilot.microsoft.com/) 封装成 **Windows 版 Microsoft Copilot 风格的独立桌面应用**，基于 Chromium 运行，专为 Linux 设计。

无需 Electron、无需下载任何微软客户端 —— 一个启动脚本 + 桌面集成，即可在 Linux 上还原 Windows Copilot 的体验。

## 特性

- **独立应用窗口**：Chromium `--app` 模式启动，无地址栏、无标签页，和 Windows 原生应用观感一致
- **还原 Windows 完整功能/UI**：User-Agent 伪装为 Windows 11 Edge，站点会返回与 Windows 端一致的完整 Copilot 界面与功能入口（普通 Linux UA 下部分功能会被隐藏或降级）
- **登录持久化**：独立 profile 目录（`~/.local/share/copilot-for-linux/profile`），登录一次长期有效，且与日常浏览器完全隔离
- **官方原版图标**：应用图标取自 copilot.microsoft.com 官方 `favicon.svg` 矢量图，并生成 16–512px 全尺寸 PNG
- **桌面集成**：应用菜单图标、任务栏窗口分组（`WM_CLASS=Copilot`）、右键菜单动作（侧边栏模式 / 新窗口）
- **侧边栏模式**：`--sidebar` 以约 500px 宽的窄窗口启动，模拟 Win11 Copilot 侧边栏
- **UI 精修扩展（可选）**：隐藏 Cookie 横幅、应用推广条，细化滚动条，界面更接近 Windows 客户端
- **高度可配置**：窗口尺寸、UA、起始 URL、浏览器、附加启动参数全部可改

## 环境要求

- Linux x86_64（X11 或 Wayland 均可）
- **无需系统安装任何浏览器** —— 项目自带便携版 Chromium（见下）
- 少量系统库（桌面系统一般都有）：`nss atk cups libxkbcommon libdrm mesa alsa-lib gtk3`

## 自带 Chromium（推荐）

执行一次下载脚本，项目即完全自包含：

```bash
./fetch-chromium.sh          # 或: make chromium,下载约 200MB
```

- 来源为 Chromium 官方 Linux x64 快照，内置国内镜像（npmmirror）自动回退
- 解压到 `vendor/chrome-linux/`，启动器**优先使用自带版本**，找不到才回退系统浏览器
- `--force` 强制更新到最新快照；`--revision N` 指定版本
- 不想自带也可以：直接用系统 Chromium / Chrome / Brave / Edge（UI 精修扩展在非 Chromium 内核上自动禁用，其余功能不受影响）

## 快速开始

```bash
cd "Copilot For Linux"
./fetch-chromium.sh          # 下载自带 Chromium(约 200MB)
./install.sh                 # 或: make install

copilot-for-linux            # 从终端启动
# 或直接在应用菜单里找 "Copilot For Linux"
```

不安装也可以直接从仓库目录运行：`./copilot-for-linux.sh`

## 命令行参数

| 参数 | 说明 |
|---|---|
| `--sidebar` | 窄窗口模式（500×1040），模拟 Win11 Copilot 侧边栏 |
| `--maximize` | 最大化启动 |
| `--width N` / `--height N` | 自定义窗口尺寸（默认 560×980） |
| `--url URL` | 覆盖起始地址 |
| `--browser BIN` | 指定浏览器可执行文件 |
| `--extension` / `--no-extension` | 强制启用 / 禁用 UI 精修扩展 |
| `--reset` | 清除登录数据与历史会话后退出 |
| `--new-window` | 新开一个窗口 |
| `--help` / `--version` | 帮助 / 版本 |

> 提示：可以在桌面环境里把系统快捷键绑定到 `copilot-for-linux --sidebar`，
> 实现类似 Win11 侧边栏呼出的效果。

## 配置文件

首次启动会在 `~/.config/copilot-for-linux/config` 生成配置文件，可修改：

```bash
# 起始 URL
COPILOT_URL="https://copilot.microsoft.com/"

# UA 伪装;置空 COPILOT_UA="" 可恢复浏览器真实 UA
COPILOT_UA="Mozilla/5.0 (Windows NT 10.0; Win64; x64) ... Edg/146.0.0.0"

# 窗口尺寸
COPILOT_WIDTH=560
COPILOT_HEIGHT=980

# 浏览器;留空自动探测(优先 Chromium)
COPILOT_BROWSER="chromium"

# 附加启动参数
COPILOT_EXTRA_FLAGS=(--force-device-scale-factor=1.25)
```

优先级：**命令行参数 > 配置文件 > 默认值**。

## 工作原理：如何“还原” Windows 体验

Windows 上的 Copilot 应用本质上就是一个指向 copilot.microsoft.com 的 WebView 窗口。本项目用四层手段在 Linux 上复刻它：

1. **`--app` 无边框独立窗口** —— 外形上脱离浏览器，像原生应用
2. **UA 伪装为 Windows Edge** —— 站点按 UA/平台下发不同 UI，Windows Edge 身份可解锁完整 Copilot 界面与功能
3. **独立 user-data-dir** —— 持久登录、独立会话，崩溃不影响日常浏览器
4. **可选 CSS 扩展** —— 清理网页版特有的横幅/推广，观感更贴近客户端

**已知局限**（网页封装的边界）：

- `ms-copilot://` 深链、Edge 右键“Think with Copilot”等系统级集成无法实现
- 少数依赖 `navigator.platform` 等非 UA 信号的功能可能仍识别为 Linux
- 语音对话需要授予麦克风权限；Copilot 的深色模式跟随系统设置

## 故障排除

| 问题 | 解决办法 |
|---|---|
| 提示“未找到浏览器” | 运行 `./fetch-chromium.sh` 下载自带版本，或 `--browser` 指定路径 |
| 自带 Chromium 启动报库缺失 | 按提示安装依赖（Arch：`sudo pacman -S nss atk cups libxkbcommon libdrm mesa alsa-lib gtk3`） |
| 确认会使用哪个浏览器 | `copilot-for-linux --which-browser` |
| 登录状态丢失 | 确认没有用 `--reset`；确认 `~/.local/share/copilot-for-linux` 可写 |
| Wayland 下窗口模糊/尺寸不对 | 配置文件加 `COPILOT_EXTRA_FLAGS=(--force-device-scale-factor=1.5)`，或 `--ozone-platform=x11` |
| 应用菜单图标不刷新 | 注销重登，或 `gtk-update-icon-cache -f -t ~/.local/share/icons/hicolor` |
| 异常退出后显示“恢复页面” | 属 Chromium 崩溃恢复提示，正常关闭即可；顽固可 `--reset` |
| 想回到网页原生 Linux UI | 配置中置空 `COPILOT_UA=""` |

## 卸载

```bash
./uninstall.sh                # 或: make uninstall
# 彻底清理(含登录数据):
rm -rf ~/.config/copilot-for-linux ~/.local/share/copilot-for-linux
```

## 项目结构

```
Copilot For Linux/
├── copilot-for-linux.sh            # 主启动器
├── fetch-chromium.sh               # 下载自带便携 Chromium
├── install.sh / uninstall.sh       # 用户级安装/卸载
├── Makefile                        # make chromium / install / uninstall
├── vendor/                         # 自带 Chromium(fetch-chromium.sh 生成)
│   └── chrome-linux/
├── desktop/
│   └── copilot-for-linux.desktop.in# 桌面入口模板(安装时生成)
├── extension/
│   ├── manifest.json               # UI 精修扩展
│   └── content.css
└── assets/
    ├── copilot-for-linux.svg       # 应用图标(官方 Copilot 原版矢量图)
    └── icons/                      # 多尺寸 PNG(由 SVG 生成)
        └── 16.png … 512.png
```

## 免责声明

本项目为非官方的开源封装工具，与 Microsoft 无关。"Microsoft Copilot" 及相关商标归 Microsoft 所有；网页内容与服务的最终解释权归 Microsoft 所有。请遵守微软服务条款，仅供个人学习与使用。

## 许可证

[MIT](./LICENSE)
