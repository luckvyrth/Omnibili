# Bilibili 官方图标库（SVG）

项目内置了 B 站官方矢量图标（无限高清，可任意缩放、可改色），位于 `assets/icons/bili/`。

**规则：需要 B 站风格图标（点赞、投币、收藏、转发、评论赞/踩、弹幕、播放器、等级、UP 标等）时，一律使用本图标库，不要自己手写 SVG path、不要用 Material 图标或位图代替。**

## 目录

| 目录 | 内容 |
|---|---|
| `ui/` | 349 个通用 UI 图标（官方 BDC 图标库，`_line` 线性 / `_fill` 填充成对） |
| `bilibili/` | 29 个网页版图标（点赞、投币、收藏、分享、更多、关注、播放量、评论赞/踩 `comment-like/dislike`、`danmaku-switch`、`player-play/pause`…） |
| `level/` | LV0–LV6：单色 `lvN.svg`（可改色）和官方彩色 `lvN-color.svg`（不要传 color） |
| `brand/` | UP 徽章 `up-badge`、哔哩哔哩 logo `bilibili-logo`、大会员/认证角标 `badge-*`（彩色） |
| `manifest.csv` | 全部图标清单（分类、名称、路径） |

命名：`名词_描述_样式`（ui 目录）或 `short-name`（其余目录）；后缀 `_line` 线性、`_fill` 填充、`_off` 关闭态。

## 在代码里使用

入口文件：`lib/ui/widgets/bili_icons.dart`

```dart
// 通用：name 为相对 assets/icons/bili/ 的路径（不带 .svg）
BiliSvg('ui/hand_thumbsup_line', size: 24, color: Colors.grey)
BiliSvg('level/lv5-color', height: 16)        // 彩色图标不要传 color

// 已封装好的组件（签名保持不变）
BiliLikeIcon(color: c, filled: true)
BiliCoinIcon(color: c)
BiliFavIcon(color: c)
BiliDanmakuIcon(color: c, enabled: true)
BiliLevelBadge(level: 5, height: 16)
BiliUpBadge()
```

- 单色图标内部为 `fill="currentColor"`，通过 `color` 参数（`ColorFilter srcIn`）改色。
- 彩色图标（`level/lv*-color`、`brand/badge-*`）不要传 `color`。
- 找图标：在 `manifest.csv` 里搜英文名（如 `coin`、`danmu`、`setting`、`share`）。
- 新增图标：把 `.svg` 放进对应子目录即可（`pubspec.yaml` 已按目录登记）；新增子目录需在 `pubspec.yaml` 的 `assets:` 中补一行。

## 桌面导出副本

完整库（含 PNG 预览、`index.html` 可搜索图库）在 `C:\Users\LuLuck\Desktop\icon\`，目录结构与本目录一致。
