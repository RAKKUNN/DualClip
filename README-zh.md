<p align="center">
  <img src="icon.png" alt="DualClip Icon" width="128" height="128">
</p>

<h1 align="center">DualClip</h1>

<p align="center">
  <a href="README.md">English</a> · <a href="README-ko.md">한국어</a> · <a href="README-ja.md">日本語</a> · <b>中文</b>
</p>

<p align="center">
  一款轻量级 macOS 菜单栏应用,提供<b>多槽位剪贴板管理</b>。<br>
  与基于历史记录的剪贴板管理器不同,DualClip 通过可自定义的键盘快捷键,让你即时访问专用剪贴板槽位。
</p>

<p align="center">
  <a href="https://rakkunn.github.io/DualClip/"><b>🌐 网站</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/RAKKUNN/DualClip/releases/latest"><b>⬇ 下载</b></a>
  &nbsp;·&nbsp;
  <a href="#安装"><b>🍺 Homebrew</b></a>
</p>

![CI](https://github.com/RAKKUNN/DualClip/actions/workflows/ci.yml/badge.svg)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)
![Universal](https://img.shields.io/badge/Universal-arm64%20%2B%20x86__64-black?logo=apple)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange)
![License: MIT](https://img.shields.io/badge/License-MIT-green)

<p align="center">
  <a href="media/DualClip.mp4"><img src="media/DualClip.gif" alt="将 Hello, 和 world. 分别复制到 A 和 B，再依次粘贴" width="840"></a><br>
  <a href="media/DualClip.mp4">观看 16 秒演示 · MP4 · 1080p</a>
</p>

## 功能特性

- **3 至 5 个槽位**：系统 A、B、C 和可选的 D、E
- **可自定义快捷键**:无硬编码键位冲突 — 自由配置你自己的快捷键
- **原子粘贴 (Atomic Paste)**:从任意槽位无缝粘贴,不会污染你的系统剪贴板
- **菜单栏弹出窗口**:一目了然地查看所有槽位内容,带预览
- **隐私优先**:槽位内容仅存于内存，名称和设置保存在本地。
- **零网络访问**:无遥测、无分析、无任何互联网通信

### 1.5.0

用 ⌘C 和 ⌥⌘C 分别复制两段内容，再用 ⌘V 和 ⌥⌘V 粘贴。连续输入会按顺序处理，发送按键前会检查目标，恢复后会核对剪贴板内容。可在设置的快捷键页面测试按键。

## 默认快捷键

| 操作 | 快捷键 |
|------|--------|
| 复制到 Slot B | ⌥⌘C |
| 从 Slot B 粘贴 | ⌥⌘V |
| 复制到 Slot C | ⌃⌘C |
| 从 Slot C 粘贴 | ⌃⌘V |

所有快捷键均可在 **Settings > Shortcuts** 中完全自定义。

## 工作原理

1. **Slot A** 自动镜像系统剪贴板 (⌘C / ⌘V)
2. **Slot B/C** 通过各自的复制快捷键独立存储内容
3. **原子粘贴**会临时交换系统剪贴板、模拟 ⌘V,然后恢复原始剪贴板 — 通常在约 200ms 内完成,可在**设置 > General** 中调整

## 系统要求

- macOS 13.0 (Ventura) 或更高版本
- Intel 或 Apple Silicon Mac — 预构建版本为通用二进制文件(`arm64` + `x86_64`)
- 辅助功能权限 (用于按键模拟)

## 安装

### Homebrew (推荐)

```bash
brew install RAKKUNN/tap/dualclip
```

### 手动下载

1. 前往[最新版本](https://github.com/RAKKUNN/DualClip/releases/latest)
2. 下载 `DualClip-x.x.x-universal.zip`
3. 解压并将 `DualClip.app` 移到 `/Applications`
4. 出现提示时授予辅助功能权限

> **说明**:从 v1.1.0 起,本应用经过 Apple 签名与公证。启动时不会出现安全警告。

### 从源码构建

```bash
# 克隆仓库
git clone https://github.com/RAKKUNN/DualClip.git
cd DualClip

# 在 Xcode 中打开
open Package.swift

# 或从命令行构建
swift build -c release
```

> **说明**:从源码构建需要 Xcode 或 Swift 5.9+ 命令行工具。

## 依赖

- [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) — 全局键盘快捷键管理 (MIT)

## 架构

```
DualClipCore/                # 库目标 — 全部应用逻辑(单元测试覆盖)
├── App/                    # 应用入口与代理
├── Models/                 # 数据模型 (SlotIdentifier, ClipboardSlot)
├── Services/               # 核心逻辑
│   ├── ClipboardManager    # NSPasteboard 轮询 (0.5 秒间隔)
│   ├── AtomicPasteService  # 剪贴板交换 + CGEvent ⌘V 模拟
│   └── AccessibilityService # 权限管理
├── Views/                  # SwiftUI 视图 (MenuBar, Settings, Onboarding)
└── Shortcuts/              # KeyboardShortcuts 集成

DualClip/                   # 可执行目标 — 仅入口点
└── main.swift

Tests/DualClipCoreTests/    # 单元测试 (@testable import DualClipCore)
```

## 安全与隐私

- **不持久化**:剪贴板数据仅存在于内存中
- **不联网**:零外部通信 — 源代码可验证
- **开源**:对安全敏感的剪贴板访问保持完全透明
- **仅辅助功能权限**:最小化权限占用

## 路线图

- [x] 安全输入框检测 (在密码框中自动禁用)
- [x] 正常退出时 RAM 清零(强制退出时不生效)
- [x] 图像 / 富文本剪贴板支持
- [x] GitHub Actions CI/CD + 公证
- [x] Homebrew Cask 分发
- [ ] Sparkle 自动更新框架
- [x] VoiceOver 无障碍支持

## 赞助

如果 DualClip 对您有用，请考虑赞助开发：

<a href="https://github.com/sponsors/RAKKUNN">
  <img src="https://img.shields.io/badge/Sponsor-%E2%9D%A4-ea4aaa?logo=github" alt="Sponsor RAKKUNN"/>
</a>

## 贡献

欢迎贡献!请先开 issue 讨论你想要做的更改。

## 许可证

[MIT](LICENSE)
