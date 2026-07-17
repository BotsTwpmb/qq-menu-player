# QQ Menu Player

QQ Menu Player 是一个面向 macOS 26 和 QQ 音乐 10.3.x 的原生菜单栏迷你播放器。播放时显示短长条，暂停 15 秒后收缩成单图标；点击后可查看封面、三行同步歌词、可点击或拖动的进度、上一首/播放暂停/下一首，以及只读的“我喜欢”状态。设置页支持开机自启动、菜单栏歌词显示和暂停后的自动收缩。

## 构建

当前开发机的系统 Command Line Tools 组件版本不一致，因此本项目优先使用 Homebrew 的隔离 Swift 6.3 toolchain。Homebrew 和下方的 vendoring 步骤只用于从源码构建，不是成品 App 的运行依赖。

```bash
brew install swift media-control
zsh scripts/vendor_media_control.sh
zsh scripts/build_app.sh
zsh scripts/smoke_test.sh
```

生成结果：`dist/QQMenuPlayer.app`。

`vendor_media_control.sh` 固定获取 media-control 0.7.6，并在解包前校验 SHA-256；生成的 `Vendor/MediaControl` 不提交到 Git。只使用已经打包好的 App 时不需要安装 Homebrew。

## 使用

1. 打开 QQ 音乐并开始播放。
2. 双击或用 `open dist/QQMenuPlayer.app` 启动本 App。
3. 播放时菜单栏会展开并以高对比度显示当前歌词；暂停 15 秒后自动收缩。
4. 点击菜单栏内容打开控制浮层；默认点击外部或再次点击可关闭。点亮图钉按钮后，浮层会保持显示，直到再次点击菜单栏播放器或关闭固定。
5. 点击进度轨道可快速跳转，拖动滑块可精确调整播放位置。
6. 在详情页右上角“更多”菜单中打开设置；修改会立即生效并保存在本机。

首次运行若 macOS 阻止本地 ad-hoc 签名 App，可在“系统设置 → 隐私与安全性”中确认打开。App 不申请 Accessibility 或 Automation 权限。

## 隐私与降级

- QQ 音乐数据库始终以 SQLite read-only + `query_only` 打开，不写入、不迁移。
- 不读取或保存 QQ 登录凭证，不上传播放历史，不包含分析统计。
- 歌词只向 QQ 音乐公开接口和 LRCLIB 发送歌名、歌手、专辑与时长，并缓存到本机 Caches 目录。
- 数据库不可读或匹配歧义时显示灰色未知心形，不把未知误报为未喜欢。
- 无歌词、无封面、离线、QQ 音乐关闭或媒体 helper 失败时，其他可用功能继续工作并显示明确降级状态。

## v0.1 限制

- 仅支持 Apple Silicon + macOS 26。
- 心形为只读状态，不能添加或取消喜欢。
- 不包含搜索、队列、音量、播放模式、桌面歌词、自动更新、公证或 Mac App Store 分发。
- MediaRemote 与 QQ 音乐本地结构都不是稳定公开 API，系统或 QQ 音乐升级后可能需要更新适配器。

## 验证

```bash
/opt/homebrew/opt/swift/Swift-6.3.xctoolchain/usr/bin/swift test --disable-sandbox
zsh scripts/build_app.sh
zsh scripts/smoke_test.sh
codesign --verify --deep --strict --verbose=2 dist/QQMenuPlayer.app
```
