# Omnibili

<p align="center">
  轻量、流畅、高度可定制的第三方哔哩哔哩（Bilibili）Windows 桌面客户端<br/>
  基于 <strong>Flutter Desktop</strong> 与 <strong>libmpv (media_kit)</strong> 打造
</p>

<p align="center">
  <a href="https://github.com/luckvyrth/Omnibili/releases">
    <img src="https://img.shields.io/github/v/release/luckvyrth/Omnibili?style=flat-square&label=Release" alt="Release"/>
  </a>
  <a href="https://github.com/luckvyrth/Omnibili/blob/main/LICENSE">
    <img src="https://img.shields.io/github/license/luckvyrth/Omnibili?style=flat-square" alt="License"/>
  </a>
  <img src="https://img.shields.io/badge/Platform-Windows%2010%2F11%20x64-0078D6?style=flat-square&logo=windows" alt="Windows"/>
  <img src="https://img.shields.io/badge/Flutter-Desktop-02569B?style=flat-square&logo=flutter" alt="Flutter"/>
  <img src="https://img.shields.io/badge/Built%20with-Vibe%20Coding-FA7298?style=flat-square" alt="Vibe Coding"/>
</p>

---

## 关于本作（Vibe Coding 声明）

**创作者**：[@luckvyrth](https://github.com/luckvyrth) & **反重力 4（Antigravity）**

> **本项目完全通过 Vibe Coding（AI 辅助对话式编程）探索打造而成。**  
> 编写初衷是想在 Windows 上拥有一个启动轻快、界面通透顺眼、功能又贴合个人习惯的第三方 B 站桌面客户端。由于作者以个人需求驱动、通过 Vibe Coding 方式快速迭代实现，代码架构、工程规范与部分边缘场景细节难免仍有不足之处，**还请各位大佬和社区朋友多多包涵**！  
> 如果你在使用或阅读代码时发现 Bug、性能隐患或更好的优化思路，非常欢迎通过 **Issue** 或 **Pull Request** 一起交流完善。

---

## 界面效果展示（UI Showcase）

### 1. 深色首页推荐流 & 宽幅对齐搜索与 B 站热搜榜
- 左侧极简导航栏支持折叠、拖拽排序与浅/深色一键切换；顶部搜索胶囊聚焦时**自适应向左展开**，下方搜索历史与 1~10 名双列 B 站热搜浮层通过 `LayerLink` 实现**左右边缘像素级对齐**。

![Omnibili 首页与搜索联动](docs/screenshots/01_home_search_dark.png)

### 2. 浅色沉浸播放器、PBP 高能波形进度条与视频简介三连
- 基于 `libmpv` 打造的无边框沉浸播放界面，底部进度条支持 **PBP 高能波形曲线**、清晰度/倍速/音频模式/独立播放窗/行内弹幕发送，并支持叠加 **SponsorBlock 空降片段标记**；右侧面板可一键三连、稍后再看与浏览相关推荐。

![Omnibili 播放器与 PBP 高能进度条](docs/screenshots/02_player_pbp_light.png)

### 3. 弹幕字幕叠加与评论区楼中楼
- 实时弹幕渲染叠加高对比度外挂/双语字幕显示，右侧评论区支持按热度/时间排序、楼中楼展开与 **5 档智能相对时间**（秒前 / 分钟前 / 小时前 / 天前 / 同年省略年份的 `MM-DD`），时间与 IP 属地之间保留舒适留白间距。

![Omnibili 弹幕与评论区楼中楼](docs/screenshots/03_player_comments_light.png)

### 4. 浅色晴空（Airy Daylight）8 大分区偏好设置中心
- 右侧悬浮锚点导航涵盖 **账号与常规、外观与界面、播放与交互、性能与解码、网络与 CDN、扩展模块、备份与同步、关于与更新** 共 8 大分区，支持液态玻璃实时预览、主题强调色自定义、7 套内置字体与独立快捷键二级页面。

![Omnibili 浅色设置中心](docs/screenshots/04_settings_light.png)

---

## 核心特性详解

### 1. 原生级桌面播放与弹幕引擎
- **高性能视频内核**：底层采用 `media_kit` (`libmpv`)，支持 `D3D11VA` 等硬件解码模式切换、画面色彩微调与音视频滤镜。
- **PBP 高能进度条与章节**：支持视频高能波形图与官方看点章节展示，悬停预览顺滑跟手。
- **独立多播放窗口**：可在设置中配置 1~5 个独立播放窗口（或单窗口模式），支持开新窗自动暂停其余窗口，并接入 Windows SMTC 系统媒体控制中心。
- **完整弹幕系统**：支持实时渲染、顶部/底部/滚动屏蔽、关键词与正则过滤、同屏行内发送弹幕，以及自定义快捷键二级配置页。

### 2. 全站内容生态与「听视频」模式
- **多维度视频流**：首页推荐、热门、排行榜、每周必看、入站必刷、番剧（PGC）、直播间与上下滑动刷视频模式。
- **纯音频后台「听视频」**：专为边工作边听播客、技术分享、音乐合集打造的轻量音频播放视图。
- **完整社交互动**：支持图文动态流、UP 主空间、评论区楼中楼回复与点赞、三连（点赞/投币/收藏）、稍后再看、消息中心、私信及扫码登录。
- **纯净模式（Pure Mode）**：可一键隐藏首页推荐流，启动后直达关注动态，减少信息干扰。

### 3. 插件与内容净化中心
- **空降助手（SponsorBlock）**：对接 BilibiliSponsorBlock 社区数据源，自动在进度条上标注恰饭、片头片尾、无偿/互动提醒片段，支持自动跳过与一键撤销跳过。
- **Anime4K / MPV 着色器**：内置多套 Anime4K GLSL 超分辨率与降噪着色器，支持导入本地 `.glsl` 并实时对比画质。
- **离线缓存与无损下载**：支持视频与弹幕离线缓存，支持 AV1/HEVC/AVC 与 Hi-Res 音质选择及弹幕导出（XML / ASS）。
- **多规则内容净化**：支持隐藏商业推广卡片、按时长/播放量过滤低质短片、评论区带货词净化，以及远程过滤规则订阅。

### 4. 外观定制、网络与桌面生态
- **双主题与液态玻璃**：支持跟随系统 / 浅色 / 深色切换，支持调节液态玻璃模糊强度与透明度（也可关闭毛玻璃切换至零模糊高帧模式）。
- **高度个性化**：提供 25+ 预设强调色与自定义 RGB 调色盘、7 套内置优质中文字体（如 `LXGW WenKai`、`MiSans`、`HarmonyOS Sans`、`Alibaba PuHuiTi`、`Noto Serif CJK SC` 等）、侧边栏导航排序与显隐定制。
- **网络与同步**：支持自定义代理分流、CDN 节点测速优选、WebDAV 配置云端备份与恢复、系统托盘驻留、内置运行诊断日志以及 GitHub Releases 自动检查更新。

---

## 项目架构概览

```text
Omnibili/
├── assets/
│   ├── fonts/                 # 内置字体与图标字体
│   ├── icons/bili/            # 统一管理的 SVG 图标库
│   └── shaders/anime4k/       # Anime4K GLSL 实时超分着色器
├── lib/
│   ├── core/
│   │   ├── bus/               # 事件总线 (OmniEventBus)
│   │   ├── desktop/           # 托盘、多窗 IPC、SMTC、更新检查
│   │   ├── filter/            # 内容净化引擎与远程规则订阅
│   │   ├── models/            # 视频、评论、用户、快捷键等不可变模型
│   │   ├── network/           # B 站 WBI 签名、API 封装、代理与 CDN 优选
│   │   ├── offline/           # 离线缓存与本地弹幕解析
│   │   ├── player/            # media_kit 封装、弹幕管线、定时关闭
│   │   ├── plugin_api/        # 模块生命周期与零侵入插件上下文
│   │   ├── state/             # AppController 全局状态与持久化
│   │   └── sync/              # WebDAV 云备份与恢复
│   ├── modules/               # 内置扩展模块 (SponsorBlock / Downloader / MpvShaders)
│   └── ui/
│       ├── pages/             # 推荐、动态、听视频、刷视频、番剧、直播、播放器、插件、设置等页面
│       ├── shell/             # 无边框桌面外壳与全局搜索
│       ├── theme/             # 液态玻璃主题与 Design Tokens
│       └── widgets/           # 播放器控件、评论区、弹窗与设置组件
└── test/                      # 240 项单元与集成 Widget 测试
```

---

## 下载与使用

1. 前往本仓库 [Releases](https://github.com/luckvyrth/Omnibili/releases) 页面，下载最新的 Windows 便携版压缩包（`.zip`）。
2. 解压至任意非系统受限目录，双击运行 `omnibili.exe` 即可使用。
3. 支持通过左侧底部「扫码登录」登录自己的哔哩哔哩账号。

> **升级提示**：覆盖更新新版本程序前，请先完全退出正在运行中的旧版 `omnibili.exe`（注意检查右下角系统托盘图标）。

---

## 本地构建与开发

### 环境要求
- **操作系统**：Windows 10 / 11 (x64)
- **Flutter SDK**：兼容 Dart SDK `^3.13.7`
- **C++ 编译工具链**：Visual Studio 2022（安装时勾选「使用 C++ 的桌面开发」）

### 构建命令
```bash
# 1. 克隆仓库
git clone https://github.com/luckvyrth/Omnibili.git
cd Omnibili

# 2. 安装依赖
flutter pub get

# 3. 调试运行
flutter run -d windows

# 4. 代码静态检查与全量测试
flutter analyze
flutter test

# 5. 构建 Windows Release 版本
flutter build windows --release
```

构建完成后，可执行文件与运行库位于 `build/windows/x64/runner/Release/`。

---

## 常见问题（FAQ）

<details>
<summary><strong>1. 运行时视频黑屏、卡顿或无法解码怎么办？</strong></summary>

可前往 **设置 → 性能与解码** 中切换硬件解码模式（如从 `auto` / `d3d11va` 切换为软件解码或兼容模式），或临时关闭 Anime4K 高负载着色器后重试。
</details>

<details>
<summary><strong>2. 为什么部分高画质视频需要登录后才能观看？</strong></summary>

受 B 站服务端接口限制，1080P+ / 4K / 高帧率等清晰度与部分接口需登录账号并校验大会员权限后方可拉取。
</details>

<details>
<summary><strong>3. 如何备份自己的快捷键、过滤规则与界面设置？</strong></summary>

可在 **设置 → 备份与同步** 中配置个人 WebDAV 服务地址，一键将本地偏好设置与规则备份至云端或跨设备恢复。
</details>

---

## 致谢与第三方声明

Omnibili 的实现离不开开源社区的共同积累，在此向下列项目与作者致以诚挚敬意：

- **AI 协作与开发伙伴**：
  - **反重力 4（Antigravity）** — 深度参与了本项目的架构设计、界面打磨、功能实现与测试验证全流程
- **灵感与开源社区项目**：
  - [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) — 优秀的开源第三方哔哩哔哩客户端，为本项目的接口协议与桌面交互设计提供了重要启发
  - [BiliPai](https://github.com/jay3-yy/BiliPai) — 优秀的开源第三方哔哩哔哩客户端参考项目
  - **BilibiliSponsorBlock** 社区 — 为视频恰饭与片头片尾空降功能提供众包片段数据支持
- **核心开源组件**：
  - [Flutter](https://flutter.dev/) — 跨平台 UI 框架
  - [media_kit](https://github.com/media-kit/media-kit) & [mpv](https://mpv.io/) — 高性能跨平台音视频播放引擎
  - [Anime4K](https://github.com/bloc97/Anime4K) — 开源实时动漫超分辨率 GLSL 着色器
  - `dio`、`flutter_svg`、`window_manager`、`tray_manager`、`flex_color_picker`、`qr_flutter` 等优秀社区包
- **字体与图标声明**：
  - 本项目内置多款开源/免费商用字体（如 `LXGW WenKai`、`LXGW Neo XiHei Plus`、`Noto Serif CJK SC`、`HarmonyOS Sans`、`MiSans`、`Alibaba PuHuiTi` 等）及哔哩哔哩风格界面图标，相关字体与图标版权均归各自原作者及权利方所有。

---

## 免责声明

- 本项目为**非官方第三方开源客户端**，与哔哩哔哩（Bilibili）官方没有任何隶属、授权或合作关系。
- 本项目仅供个人学习、技术研究与交流使用，**严禁用于任何商业盈利或违反平台规则与法律法规的用途**。
- 软件所展示的所有视频、音频、弹幕、评论、直播与图文内容，其版权均归哔哩哔哩及对应原作者所有。
- 若本项目不慎侵犯了您的合法权益，请通过 GitHub Issue 告知，我们将在核实后第一时间处理或下架相关内容。

---

## 开源协议

本项目基于 [GNU General Public License v3.0 (GPL-3.0)](./LICENSE) 协议开源。基于本项目的任何二次修改与分发，均须遵循相同开源协议并保持源码开放。
