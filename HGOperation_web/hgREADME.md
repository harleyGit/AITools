# HG 工具箱

双击 `hgStart.command`，或在 `HGOperation_web` 目录执行 `./hgStart.command`。启动器使用 macOS 自带的 Apache 和 Bash，在 `http://127.0.0.1:47831/HGMain.html` 打开页面。终端保持运行期间页面可以调用脚本，按 `Ctrl+C` 可停止服务。无需启动 Node.js。

```bash
./hgStart.command --help
./hgStart.command --check
./hgStart.command --no-open
```

`--check` 检查本机服务配置，`--no-open` 启动服务并在终端显示地址。直接打开 `HGMain.html` 仍可进行浏览器内的重复文件检查和图片缩放，其他功能在启动服务后使用。

## 网页和终端入口

| 页面 | 网页操作 | 实际调用 |
| --- | --- | --- |
| 文件清理 | 缓存与日志、应用卸载、大文件、大目录、CocoaPods | [macOS 清理 Skill](../Skills/macos-app-uninstaller/scripts/README.md) |
| 图片处理 | 拖放和排序图片、拼图、A4 PDF、本地 MP4、公开 HTTPS MP4 直链或 B 站视频页 | [FFmpeg 媒体 Skill](../Skills/ffmpeg-tools/scripts/README.md) |

在 `HGOperation_web` 目录可通过相邻 Skill 的脚本直接操作，不需要先启动网页。

```bash
bash ../Skills/macos-app-uninstaller/scripts/web-cleanup.sh junk --days 30
bash ../Skills/macos-app-uninstaller/scripts/delete-mac-app.sh --dry-run "Visual Studio Code"
bash ../Skills/ffmpeg-tools/scripts/web-media.sh collage --mode v --output strip.png 1.png 2.png
```

网页清理先生成预览，确认时输入 `DELETE`。清单可使用一次，十分钟后需要重新预览。大文件、大目录和需核实的缓存候选供查看。移到废纸篓使用终端的 `delete-mac-app.sh` 或 `--trash`。

视频下载优先选用当前账号可访问的最高分辨率。QuickTime 兼容模式优先使用同分辨率的 H.264 和 AAC，必要时才转码。表格显示实际输出尺寸，视频预览按字节范围读取。B 站匿名下载的画质可能低于网页标称画质。需要高清时，展开「获取 B 站高清画质」，选择本人授权的 Netscape 格式登录文件（TXT，最大 1 MB）。本次下载只使用 B 站的登录信息，处理结束后清理临时副本。网页单文件上限为 512 MiB。

媒体功能使用已安装的 FFmpeg。网页下载公开 B 站视频和终端处理视频页时需要 `yt-dlp`。在「图片处理 → 视频处理」粘贴已获授权的 B 站视频页地址，保留 `p` 参数选择分 P，点击「处理视频」。三种处理结果在「图片处理」下方的 HGTable 中显示。点击缩略图查看图片、PDF 或播放视频，点击下载将成品保存到桌面。点击「清理缓存」删除所选结果及缩略图。临时文件位于 `src/runtime/hg-web.XXXXXXXX/`，成品保留到手动清理或按 `Ctrl+C` 正常停止工具箱。关闭网页后服务仍在运行，刷新页面可重新查看缓存。维护表格源码时，在 `HGOperation_web` 目录运行 `npm install` 和 `npm run build` 更新浏览器资源。两个 Skill 的脚本和测试沿用各自的文件夹，可以直接在终端运行。
