# 媒体脚本终端手册

从 `Skills/ffmpeg-tools` 目录执行以下示例。也可将 `scripts/` 下的路径换成绝对路径，从其他目录运行。文件名或 URL 包含空格、`&`、`?` 等字符时，用引号包住整个参数。`--help` 可以列出当前入口支持的参数。

| 文件 | 用途 | 依赖 |
| --- | --- | --- |
| [compose-images.sh](compose-images.sh) | 拼接并保存图片 | Bash、`ffmpeg`、`ffprobe` |
| [images-to-a4-pdf.sh](images-to-a4-pdf.sh) | 每图一页的 A4 PDF | Bash、`ffmpeg` |
| [download-video.sh](download-video.sh) | 下载或处理 MP4 | Bash、`ffmpeg`、`ffprobe`、`curl`。网页视频和流媒体需要 `yt-dlp` |
| [web-media.sh](web-media.sh) | 网页与终端的公共入口 | 终端使用与目标工具相同的依赖。网页接口还使用 macOS 的 `plutil` |
| [install-ffmpeg-tools-skill.sh](install-ffmpeg-tools-skill.sh) | 安装本 Skill 或 ZIP 分发包 | Bash、macOS `tar` 和系统文件工具 |
| [media-common.sh](media-common.sh) | 路径解析、文件发布、参数检查等共用函数 | 由各处理入口加载 |

macOS 上如需安装媒体命令，可按用到的功能选择 `brew install ffmpeg` 或 `brew install yt-dlp`。

## 拼接图片

```bash
bash scripts/compose-images.sh --mode grid --cols 3 --bg white \
    --output "$HOME/Desktop/grid.png" 1.png 2.png 3.png 4.png

bash scripts/compose-images.sh --mode v --cell 1280x720 --resize contain \
    --bg white --output "$HOME/Desktop/strip.jpg" 1.png 2.png
```

- `--mode grid` 可指定列数，`h` 为横向一行，`v` 为竖向一列。至少需要两张图片。支持 JPEG、PNG、WebP、BMP、TIFF，可逐个传路径、传目录或使用中英文逗号分隔列表。目录只读第一层。
- 默认用输入图中的最大宽高作格子尺寸。在 `--cell` 较小的时候，`--resize contain` 会等比缩小后居中填充。`--compress match` 尝试接近输入体积，`--jpg-quality 1` 代表较高 JPEG 质量。
- 默认输出到桌面。显式提供一个新文件名能更容易找到结果，也能避免同一秒重复运行时的重名。

## 一图一页的 A4 PDF

```bash
bash scripts/images-to-a4-pdf.sh --output "$HOME/Desktop/print.pdf" ./images

bash scripts/images-to-a4-pdf.sh --order input --orientation landscape \
    --dpi 200 --margin 80 --output "$HOME/Desktop/photo-sequence.pdf" 3.png 1.png 2.png
```

默认 A4 竖版、300 DPI、白底，每张图片独占一页，按文件名自然排序，例如 `1.png`、`2.png`、`10.png`。`--order input` 适合需要按指定顺序打印的场景。`--margin` 以 300 DPI 下的像素为基准，脚本会按实际 DPI 换算。渲染时会读取图片方向并保持比例，结果默认保存为当前目录的 `images-a4-one-per-page.pdf`。

## 下载和处理视频

仅处理用户提供、授权下载或授权访问的来源。以下 `example.com` 是占位地址。

```bash
bash scripts/download-video.sh --url 'https://example.com/video.mp4' \
    --output "$HOME/Desktop/video.mp4"

bash scripts/download-video.sh --url './source.mp4' --quicktime off \
    --output "$HOME/Desktop/source-remuxed.mp4"
```

默认将不兼容的编码转为 H.264 视频和 AAC 音频。`--quicktime off` 保留输入编码。输出必须与输入不同，目录权限不足时应选择当前用户可写的位置。普通 HTTPS 下载遵循证书校验。网页和流媒体 URL 由 `yt-dlp` 处理，是否能下载以及实际画质取决于来源。只有在明确获得登录态授权时，才在终端使用 `--cookies-from-browser` 或 `--cookies`。

下载 B 站分 P 时，给整个 URL 加引号。以下示例只下载第 5 分 P，输出路径须为新文件。

```bash
bash scripts/download-video.sh --url 'https://www.bilibili.com/video/BV1Yn7D6kE2a/?p=5' \
    --output "$HOME/Desktop/BV1Yn7D6kE2a-P5.mp4"
```

脚本先在 `PATH` 中查找 `yt-dlp`，找不到时检查 `~/.local/bin/yt-dlp`。两个位置都缺少该工具时，可用 `brew install yt-dlp` 安装。可执行 `ffprobe -v error -show_streams './video.mp4'` 检查编码、轨道和分辨率。不要把脚本输出中的认证链接、签名参数或 Cookie 内容发给其他人。

## 从公共入口调用

```bash
bash scripts/web-media.sh collage --mode h --output collage.png 1.png 2.png
bash scripts/web-media.sh pdf --output a4.pdf 1.png 2.png
bash scripts/web-media.sh video --url ./source.mp4 --output movie.mp4
```

终端子命令后面的参数直接交给对应媒体脚本。HG 工具箱使用同一个入口的 CGI 模式，上传文件保存在会话的私有临时目录。网页支持 PNG 或 JPEG 拼接、A4 PDF、本地 MP4、公开 HTTPS MP4 直链和 B 站视频页。图片最多 24 张，上传请求总量最多 100 MB。公开直链需要公网 IPv4 并直接返回文件，远程视频单文件上限为 512 MiB。

启动 HG 工具箱后，在「图片处理 → 视频处理」粘贴已获授权的 B 站视频页地址，选择输出方式，点「处理视频」。完成后可预览并点击「下载文件」。支持 `https://www.bilibili.com/video/BV…/` 和 `https://www.bilibili.com/video/av…/`，分 P 由 `p` 指定，省略时默认第一集。网页使用 `yt-dlp` 匿名下载，其他站点的网页链接、Cookie 参数和流媒体入口在终端使用。

## 安装或分发 Skill

```bash
bash scripts/install-ffmpeg-tools-skill.sh --help
bash scripts/install-ffmpeg-tools-skill.sh
bash scripts/install-ffmpeg-tools-skill.sh "$HOME/Desktop/ffmpeg-tools-skill.zip"
```

默认复制本目录中的 Skill 到 Codex 技能目录。`--skills-dir /绝对路径` 用于指定其他客户端的技能目录或隔离练习目录。分发包需包含顶层 `ffmpeg-tools/` 及其 `SKILL.md` 和 `scripts/`。替换已有安装时，旧目录会以 `.bak.<编号>` 保存在旁边。安装脚本仅复制技能文件，FFmpeg 和 yt-dlp 由用户按需准备。安装后重新加载客户端的技能列表。

## 阅读公共函数

```bash
bash scripts/media-common.sh --help
bash scripts/web-media.sh --help
```

直接运行 `media-common.sh` 会显示使用说明。处理脚本通过 `source` 加载它的函数，例如 `media_prepare_output` 创建独立临时目录，`media_publish` 在所有步骤成功后发布结果。读代码时先看入口的选项解析，再跟着 `WHAT`、`HOW`、`WHY` 查看输入校验、临时文件和结果写入。
