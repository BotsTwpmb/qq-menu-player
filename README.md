<div align="center">

# QQ Menu Player

一款简洁的 macOS QQ 音乐菜单栏迷你播放器。

无需切回 QQ 音乐主窗口，即可查看当前歌曲、同步歌词并完成常用播放操作。

![macOS](https://img.shields.io/badge/macOS-15.0%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-6.2%2B-F05138?logo=swift&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-blue.svg)

</div>

## 功能

- 在菜单栏显示专辑封面、歌曲名、同步歌词和播放状态。
- 支持上一首、播放/暂停、下一首。
- 点击或拖动进度条调整 QQ 音乐播放位置。
- 展开面板显示封面、歌手、专辑和三行同步歌词。
- 只读显示当前歌曲是否在 QQ 音乐“我喜欢”歌单中。
- 详情面板默认点击外部自动收起，也可通过图钉按钮保持显示。
- 支持开机自启动、菜单栏歌词显示和暂停后自动收缩设置。
- 播放时展开为短长条，暂停 15 秒后自动收成单图标。

## 系统要求

- Apple Silicon Mac。
- macOS 15.0 或更高版本。
- macOS SDK 15.0 或更高版本（Xcode 或 Command Line Tools 均可）。
- QQ 音乐 macOS 客户端；当前主要在 QQ 音乐 10.3.x 上验证。

## 从源码构建

项目使用 Swift Package Manager。克隆仓库并进入项目目录后执行以下命令。Homebrew 和 vendoring 步骤仅用于构建，生成的 App 本身不依赖 Homebrew。

```bash
brew install swift media-control
zsh scripts/vendor_media_control.sh
zsh scripts/build_app.sh
zsh scripts/smoke_test.sh
open dist/QQMenuPlayer.app
```

构建产物位于 `dist/QQMenuPlayer.app`。

`vendor_media_control.sh` 固定获取 `media-control 0.7.7`，并在解包前校验 SHA-256。生成的 `Vendor/MediaControl/` 和 `dist/` 不会提交到 Git。

> 当前构建使用本地 ad-hoc 签名，尚未进行 Apple notarization。首次启动时，macOS 可能要求在“系统设置 → 隐私与安全性”中确认打开。

## 使用方法

1. 打开 QQ 音乐并开始播放。
2. 启动 `QQMenuPlayer.app`。
3. 点击菜单栏左侧的封面、歌曲信息或歌词，打开详情面板。
4. 点击菜单栏最右侧按钮可直接播放或暂停，不会打开详情面板。
5. 在详情面板中控制上一首、播放/暂停、下一首，或点击、拖动进度条。
6. 点亮图钉后，详情面板不会因点击外部而收起；再次点击菜单栏播放器仍可关闭。
7. 从详情面板右上角的“更多”菜单进入设置。

## 设置

- **开机时自动启动**：通过 macOS `SMAppService` 注册登录项；若系统要求批准，可从设置页跳转到“登录项”。
- **显示同步歌词**：关闭后，菜单栏歌词区域改为显示歌手信息。
- **暂停 15 秒后收成图标**：关闭后，暂停歌曲仍保持长条显示。

设置使用 `UserDefaults` 保存在本机，修改后立即生效。

## 歌词与降级策略

歌词优先从 QQ 音乐 Web 接口获取，并使用 LRCLIB 作为后备来源。应用会缓存成功获取的同步歌词；临时网络失败会自动重试。

以下场景不会导致应用退出：

- 当前歌曲没有同步歌词。
- 网络暂时不可用。
- QQ 音乐未运行或没有正在播放的歌曲。
- 封面缺失。
- QQ 音乐数据库路径或结构发生变化。
- 系统媒体桥接暂时不可用。

界面会显示“正在获取歌词”“暂未找到歌词”或相应的不可用状态。

## 隐私

- 不读取或保存 QQ 登录凭证。
- 不上传播放历史，不包含分析统计或用户追踪。
- QQ 音乐数据库始终使用 SQLite read-only 和 `query_only` 模式，不写入、不迁移。
- “我喜欢”状态仅在本机查询，并且是只读的。
- 歌词查询只会发送歌名、歌手、专辑和歌曲时长。
- App 不申请 Accessibility 或 Automation 权限。

## 项目结构

```text
Sources/
├── QQMenuPlayer/
│   ├── Domain/       # 播放快照与领域模型
│   ├── Favorites/    # “我喜欢”只读查询
│   ├── Lyrics/       # 歌词提供器、解析与缓存
│   ├── Media/        # MediaRemote 桥接
│   ├── MenuBar/      # 菜单栏状态机
│   ├── Player/       # 播放状态编排
│   ├── Settings/     # 持久化偏好
│   └── UI/           # 菜单栏和详情界面
└── QQMenuPlayerApp/  # macOS App 入口与窗口生命周期
```

## 测试与验证

```bash
PATH="/opt/homebrew/opt/swift/bin:$PATH" swift test --disable-sandbox
zsh scripts/build_app.sh
zsh scripts/smoke_test.sh
codesign --verify --deep --strict --verbose=2 dist/QQMenuPlayer.app
```

## 已知限制

- 当前仅验证 Apple Silicon 和 macOS 26。
- “我喜欢”状态只读，不能添加或取消喜欢。
- 暂不支持搜索、播放队列、音量、播放模式、桌面歌词和自动更新。
- 当前构建没有 Developer ID 签名、公证或 Mac App Store 分发。
- MediaRemote 与 QQ 音乐本地数据库结构都不是稳定的公开 API；系统或 QQ 音乐升级后可能需要更新适配器。

## 第三方组件

媒体控制桥接基于 `media-control / mediaremote-adapter 0.7.7`。完整版权和 BSD 3-Clause License 信息见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 参与贡献

欢迎通过 Issue 报告兼容性问题或提出建议。提交代码前请确保测试、构建、smoke test 和签名验证全部通过，并保持改动聚焦。

## License

本项目使用 [MIT License](LICENSE)。

## 免责声明

QQ Menu Player 是非官方开源项目，与腾讯或 QQ 音乐不存在隶属、授权或合作关系。“QQ 音乐”及相关商标归其权利人所有。
