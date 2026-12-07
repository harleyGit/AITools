---
name: ffmpeg-tools
description: 当用户要求拼接多张已有图片、从视频链接下载到本地，或把图片整理成适合 A4 打印的 PDF（默认一图一页）时使用。
---

# FFmpeg 工具

从本技能目录运行 `scripts/` 下的命令，或使用脚本绝对路径。带空格的路径和 URL 加引号。先确认输入及目标位置，选用不会覆盖输入或已有文件的输出路径；用户未指定目录时按下表默认值。完整参数以各脚本的 `--help` 为准，不为未用到的流程安装依赖。

| 任务 | 依赖 | 脚本默认输出 |
| --- | --- | --- |
| [图片拼接](#图片拼接) | `ffmpeg`、`ffprobe` | 桌面，带时间戳的 PNG |
| [视频下载](#视频下载) | 公开 MP4 直链可用 `curl`；网页和流媒体用 `yt-dlp`（或 `python3 -m yt_dlp`）；合并或本地 QuickTime 处理用 `ffmpeg`、`ffprobe` | 桌面，带时间戳的 MP4 |
| [A4 打印 PDF](#a4-打印-pdf) | `python3`、Pillow（不需要 FFmpeg） | 当前目录的 `images-a4-one-per-page.pdf` |

图片脚本接受 JPG/JPEG、PNG、BMP、WebP、TIFF 文件、只读第一层的目录，以及中英文逗号分隔的列表。

## 图片拼接

```bash
bash scripts/compose-images.sh --mode grid --cols 2 --output "$HOME/Desktop/montage.png" a.png b.png
```

- 至少两张有效图片。`grid` 默认两列，`h` / `v` 分别横排、竖排；需要白底长图时用 `--mode v --bg white`。
- 默认不缩放，居中填充到最大宽高的单元格。手工指定 `--cell WxH` 时，单元格小于原图应放大单元格，或用 `--resize contain` 等比适配，不能默认为可以裁切。
- PNG 无损；JPEG 更小但有损，`--jpg-quality` 为 1–31，数值越小质量越高，默认 3。`--compress match` 尝试接近输入总大小，不保证命中；`off` 侧重保真。
- 有明确图片顺序时按顺序逐个传入，勿依赖目录的排序与用户预期一致。核对输出尺寸、顺序和布局。

## 视频下载

- 核对来源及用户是否有权下载。现有 `scripts/download-video.sh` 的网页与直链回退分支关闭了证书校验；在本流程中只用它处理已下载的本地文件。证书校验失败时报告，不自动绕过。
- 公开 HTTPS MP4 直链可用 `curl --disable --fail --location --proto '=https' --proto-redir '=https' --output "/临时目录/video.mp4" -- "https://example.com/video.mp4"`。这条命令不使用浏览器登录态。
- 网页或 `.m3u8` 等流媒体用保留 TLS 校验的 `yt-dlp`，限制单条，优先选择 720p 及以下（回退格式可能不同）。先保存在临时目录，文件后缀以实际输出为准：

```bash
yt-dlp --ignore-config --no-playlist --no-overwrites \
  -f 'bv*[height<=720]+ba/b[height<=720]/b' --merge-output-format mp4 --embed-metadata \
  -o "/临时目录/video.%(ext)s" -- "https://example.com/video"
```

- 默认按需生成 QuickTime 兼容 MP4：把**已下载的本地文件**作为输入交给 `bash scripts/download-video.sh --url "/临时目录/video.mp4" --output "$HOME/Desktop/video.mp4"`（路径按实际下载结果填写）。兼容的 H.264 与 AAC（或无音轨）不重编码；不兼容时才转码。用户明确不要转码时，直接交付下载结果并核对容器，不改后缀假装转成 MP4。输入输出始终用不同路径。
- 仅在用户明确授权使用登录态且视频来源可信时，向保持证书校验的 `yt-dlp` 传 `--cookies-from-browser <browser>` 或 `--cookies <Netscape 格式文件>`。不读取或展示 cookies 文件内容，不在回复或共享日志暴露签名 URL 和认证信息。
- 检查文件非空，用 `ffprobe` 核对实际容器、音视频轨和编码；用户要求指定画质或播放器兼容时，不用脚本退出码替代对产物的检查。

## A4 打印 PDF

```bash
bash scripts/images-to-a4-pdf.sh --output "$HOME/Desktop/images-a4.pdf" "/图片目录"
```

- 默认 A4 竖版、300 DPI、白底、一图一页。应用 EXIF 方向，等比缩小并居中，不裁切、不拉伸。`--orientation landscape` 改横版；`--margin N` 以 300 DPI 像素计（默认 120），随 `--dpi` 缩放；`--bg` 改背景。
- 输入去重并按文件名自然排序（`1`、`2`、`10`），逗号列表也不例外。用户要求其他顺序时，给副本加序号或明确限制，不重命名原件。
- 核对页数、排序和纸张尺寸；有缺失或跳过的图片要说明。交付时给出生成文件的绝对路径。
