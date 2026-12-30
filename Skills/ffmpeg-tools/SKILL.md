---
name: ffmpeg-tools
description: 当用户要求拼接已有图片、生成一图一页的 A4 PDF、下载已授权的视频或将本地视频转为 QuickTime 兼容 MP4 时使用。
---

# FFmpeg 工具

命令从本技能目录执行，也可以用脚本绝对路径。每个脚本的参数、完整示例和分发安装方式见 [终端手册](scripts/README.md)。图片输入支持 JPG/JPEG、PNG、BMP、WebP、TIFF，也可传第一层目录或中英文逗号列表。文件路径与 URL 均用引号包住。先核对输入和目标位置，给结果使用新的路径。

| 任务 | 命令入口 | 依赖 |
| --- | --- | --- |
| 拼图 | `bash scripts/compose-images.sh --mode grid --cols 2 --output montage.png a.png b.png` | `ffmpeg`、`ffprobe` |
| A4 PDF | `bash scripts/images-to-a4-pdf.sh --output print.pdf ./images` | `ffmpeg` |
| 本地视频 | `bash scripts/download-video.sh --url './source.mp4' --output video.mp4` | `ffmpeg`、`ffprobe` |
| 已授权的公开 MP4 | `bash scripts/download-video.sh --url 'https://example.com/video.mp4' --output video.mp4` | `curl`、`ffmpeg`、`ffprobe` |
| 已授权的网页视频与流媒体 | 同一视频脚本，传具体链接 | `yt-dlp`、`ffmpeg`、`ffprobe` |

## 图片处理

- 拼图最少两张，`--mode h` 或 `--mode v` 选择横排或竖排。需要白底时加 `--bg white`。格子小于原图时加 `--resize contain` 等比缩小，核对最终尺寸、顺序及背景。PNG 无损，JPEG 的 `--jpg-quality` 越小质量越高。`--compress match` 尝试接近输入体积。
- PDF 默认 A4 竖版、300 DPI、白底。按文件名自然排序并去重，`--order input` 可保留显式输入顺序。用 `--orientation landscape` 选择横版，并核对页数、页序与纸张尺寸。各脚本的跳过或错误提示需要转告用户。

## 视频处理

- 只处理用户提供、授权访问或授权下载的来源。脚本使用默认 TLS 校验。遇到证书失败时报告来源或证书问题。
- 网页下载优先选择 1080P 及以下可用画质，不存在时使用来源提供的最高画质。QuickTime 兼容模式优先复制 H.264 和 AAC，需要转码时使用 CRF 24 的 H.264；`--quicktime off` 保留输入编码。来源未提供 1080P 时保持实际尺寸并如实报告，不做拉伸。先确认容器和实际编解码器，检查 `ffprobe`，确保结果非空。
- 登录态仅在用户明确授权且来源可信时使用。`--cookies-from-browser` 读取浏览器登录态，`--cookies` 接受 Netscape 格式文件。回复和日志避免包含 Cookie 内容、签名 URL 或认证信息。

## 网页与技能安装

`bash scripts/web-media.sh <collage|pdf|video> ...` 也可直接执行，子命令选中同一组脚本。HG 工具箱的浏览器入口由仓库 `HGOperation_web/hgStart.command` 启动。移植或分发本 Skill 时，按终端手册使用 `bash scripts/install-ffmpeg-tools-skill.sh`，依赖工具按需安装。[终端手册](scripts/README.md)
