#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 由系统 env 查找 bash；WHY: macOS 默认 Bash 就能运行安装器。

# WHAT: 检查变量与管道；HOW: 启用 nounset 和 pipefail；WHY: 安装失败时不继续复制不完整的资源。
set -uo pipefail
# WHAT: 保护本机技能目录；HOW: 限制新建文件的默认访问权限；WHY: 备份和暂存目录只供当前用户访问。
umask 077
# WHAT: 定位源技能；HOW: 根据脚本位置向上一层解析目录；WHY: 可从任意终端目录安装当前仓库版本。
source_dir=$(cd -P -- "$(dirname -- "$0")/.." && pwd -P) || exit 1
# WHAT: 设置默认安装目录；HOW: 优先使用已配置的 Codex 目录；WHY: 支持用户自定义配置位置。
skills_dir="${CODEX_HOME:-$HOME/.codex}/skills"
# WHAT: 初始化分发包选项；HOW: 为空时使用本地源目录；WHY: 已有仓库的用户不必先生成压缩包。
archive=''
# WHAT: 定义失败提示；HOW: 把消息写入标准错误并返回非零；WHY: 便于自动调用判断安装是否完成。
fail() {
    # WHAT: 打印安装错误；HOW: 将单条消息写到标准错误；WHY: 标准输出只报告已经完成的操作。
    printf '%s\n' "$1" >&2
    # WHAT: 停止失败的安装；HOW: 用状态 1 退出；WHY: 调用者可以判断未安装成功。
    exit 1
    # WHAT: 完成失败函数；HOW: 闭合函数体；WHY: 所有阶段使用同一个报错方式。
}
# WHAT: 逐项解析命令；HOW: 在参数列表非空时进入选项分支；WHY: 支持旧 ZIP 调用与自定义安装目录。
while [[ $# -gt 0 ]]; do
    # WHAT: 分派参数；HOW: 以位置参数一作为选项键；WHY: 文件路径和命令标志应明确区分。
    case "$1" in
        # WHAT: 自定义安装位置；HOW: 接收 --skills-dir 后的绝对目录；WHY: 可用于 OpenCode 或独立验证目录。
        --skills-dir)
            # WHAT: 检查目录参数；HOW: 要求路径以 / 开头；WHY: 避免误写当前工作目录。
            [[ ${2:-} == /* ]] || fail '--skills-dir 需要绝对路径。'
            # WHAT: 保存安装路径；HOW: 将该选项的值赋给目标变量；WHY: 用户显式提供的位置优先于默认目录。
            skills_dir=$2
            # WHAT: 消耗已处理选项；HOW: 将参数指针向前移动两位；WHY: 下一轮从后续 ZIP 路径或其他选项开始。
            shift 2
            # WHAT: 完成目录选项；HOW: 结束分支；WHY: 不落入默认路径处理。
            ;;
        # WHAT: 展示安装方式；HOW: 接受短或长帮助选项；WHY: 学习用法无需改动文件。
        -h | --help)
            # WHAT: 打印命令和例子；HOW: 逐行输出本地安装及 ZIP 安装方式；WHY: 两种安装来源均可在终端单独使用。
            printf '%s\n' '用法：install-ffmpeg-tools-skill.sh [--skills-dir /目录] [分发包.zip]' '示例：bash scripts/install-ffmpeg-tools-skill.sh' "示例：bash scripts/install-ffmpeg-tools-skill.sh \"$HOME/Desktop/ffmpeg-tools-skill.zip\""
            # WHAT: 退出帮助模式；HOW: 返回 0；WHY: 不创建任何安装目录。
            exit 0
            # WHAT: 关闭帮助分支；HOW: 使用分支终止符；WHY: 后续继续处理其他输入。
            ;;
        # WHAT: 拒绝未知选项；HOW: 匹配以短横线开头的参数；WHY: 避免拼写错误时误解为压缩包路径。
        -*) fail '未知选项，请使用 --help。' ;;
        # WHAT: 读取旧式 ZIP 参数；HOW: 接受一个普通文件参数；WHY: 保留原分发安装脚本的用法。
        *)
            # WHAT: 验证压缩包；HOW: 要求只提供一个存在的文件；WHY: 避免批量写入同一个技能目录。
            [[ -z "$archive" && -f "$1" ]] || fail '请提供一个有效的 ZIP 分发包。'
            # WHAT: 解析压缩包路径；HOW: 取得绝对父目录并附上文件名；WHY: 解包阶段改变目录后仍能找到文件。
            archive="$(cd -P -- "$(dirname -- "$1")" && pwd -P)/${1##*/}"
            # WHAT: 消耗文件参数；HOW: 将参数指针移动一位；WHY: 保留其后的 --skills-dir 参数。
            shift
            # WHAT: 完成分发包选项；HOW: 结束分支；WHY: 避免重复处理同一路径。
            ;;
            # WHAT: 完成当前选项；HOW: 闭合 case；WHY: 剩余参数回到循环解析。
    esac
    # WHAT: 结束选项循环；HOW: 用 done 闭合；WHY: 现在有明确的源目录和目标位置。
done
# WHAT: 创建安装父目录；HOW: 用 mkdir -p 允许目录已存在；WHY: 首次使用时用户可能尚无 skills 目录。
mkdir -p -- "$skills_dir" || fail '无法创建技能目录。'
# WHAT: 解析安装路径；HOW: 转到父目录并取物理路径；WHY: 暂存区与安装目标必须在同一位置以便移动。
skills_dir=$(cd -P -- "$skills_dir" && pwd -P) || exit 1
# WHAT: 确定最终目标；HOW: 按 Skill 名构造目录；WHY: Codex 和 OpenCode 使用该目录名查找入口。
target="$skills_dir/ffmpeg-tools"
# WHAT: 处理自安装；HOW: 对仓库目录已位于目标的情况直接返回；WHY: 避免把当前源目录当作旧安装移动。
if [[ -z "$archive" && "$source_dir" == "$target" ]]; then
    # WHAT: 提示当前状态；HOW: 输出已存在的完整路径；WHY: 用户可以确认无须再次安装。
    printf '技能已位于 %s\n' "$target"
    # WHAT: 完成当前操作；HOW: 返回成功；WHY: 目录已经处于想要的位置。
    exit 0
# WHAT: 结束自安装检查；HOW: 闭合条件；WHY: 普通源目录继续准备副本。
fi
# WHAT: 拒绝嵌套安装；HOW: 检查目标父目录是否位于当前技能内部；WHY: 本地复制时不能递归复制自己的暂存区。
[[ -n "$archive" || ("$skills_dir" != "$source_dir" && "$skills_dir" != "$source_dir/"*) ]] || fail '请选择技能源目录之外的安装位置。'
# WHAT: 确定安装锁路径；HOW: 在技能目录中使用固定的私有目录名；WHY: 并行启动的两个安装器要互斥。
install_lock="$skills_dir/.ffmpeg-tools-install.lock"
# WHAT: 获取安装锁；HOW: 使用 mkdir 的原子创建；WHY: 避免两个进程同时移动同一份旧安装。
mkdir "$install_lock" || fail '另一个安装进程正在运行，或安装目录不可写。'
# WHAT: 初始化暂存路径；HOW: 先设置为锁目录中的固定子路径；WHY: 所有暂存对象均位于本安装器拥有的目录内。
stage="$install_lock/stage"
# WHAT: 注册退出清理；HOW: EXIT 时删除本次创建的锁目录；WHY: 同时回收中间文件并允许下次安装。
trap 'rm -rf -- "$install_lock"' EXIT
# WHAT: 创建安装暂存目录；HOW: 在目标所在文件系统创建私有子目录；WHY: 完整复制后才能替换已有安装。
mkdir "$stage" || fail '无法创建安装暂存目录。'
# WHAT: 区分来源；HOW: 根据是否指定 archive 分流；WHY: 本地仓库不需要解包工具。
if [[ -z "$archive" ]]; then
    # WHAT: 复制本地技能；HOW: 将技能目录复制到暂存位置；WHY: 校验期间原目录和旧安装都保持可用。
    cp -R -- "$source_dir" "$stage/ffmpeg-tools" || fail '无法复制技能目录。'
# WHAT: 处理分发包；HOW: 在非空 archive 时使用系统 tar；WHY: macOS 的 libarchive 可以读取 ZIP 并限制越界路径。
else
    # WHAT: 解包上传的 ZIP；HOW: 在新建暂存区以默认安全模式提取；WHY: 解包结果不直接写入现有安装。
    /usr/bin/tar -xf "$archive" -C "$stage" || fail '无法读取此 ZIP 分发包。'
# WHAT: 完成来源处理；HOW: 闭合条件分支；WHY: 两种来源使用相同的完整性检查。
fi
# WHAT: 检查技能入口；HOW: 要求存在常规的 SKILL.md 文件；WHY: 别的项目压缩包不能作为本 Skill 安装。
[[ -f "$stage/ffmpeg-tools/SKILL.md" && -f "$stage/ffmpeg-tools/scripts/compose-images.sh" ]] || fail '缺少 SKILL.md 或媒体脚本。'
# WHAT: 拒绝符号链接；HOW: 在待安装目录中查找并拒绝链接；WHY: 安装包不能引用工作区之外的文件。
[[ ! -L "$stage/ffmpeg-tools" && -z $(find "$stage/ffmpeg-tools" -type l -print -quit) ]] || fail '分发包含有符号链接。'
# WHAT: 初始化备份路径；HOW: 先使用空值；WHY: 新安装无需备份，失败时也不能恢复不存在的旧版本。
backup=''
# WHAT: 保留旧版本；HOW: 检查目标路径是否已存在；WHY: 覆盖前给用户保留可手动恢复的副本。
if [[ -e "$target" || -L "$target" ]]; then
    # WHAT: 设置唯一备份名；HOW: 用系统 UUID 拼接目录后缀；WHY: 重复安装不会覆盖以前的备份。
    backup="$target.bak.$(/usr/bin/uuidgen)"
    # WHAT: 移动旧技能；HOW: 将目标迁移到同一父目录的备份路径；WHY: 整个技能目录一次变更位置。
    mv -- "$target" "$backup" || fail '无法备份原技能。'
# WHAT: 结束备份处理；HOW: 闭合条件；WHY: 目标位置现在应当可用于安装。
fi
# WHAT: 发布新版本；HOW: 把暂存技能移到最终路径；WHY: 不把半成品暴露给技能加载器。
if ! mv -- "$stage/ffmpeg-tools" "$target"; then
    # WHAT: 尝试回退；HOW: 若曾创建备份则移回原路径；WHY: 安装失败时恢复先前可用的版本。
    [[ -z "$backup" ]] || mv -- "$backup" "$target"
    # WHAT: 输出失败状态；HOW: 给出清楚的操作诊断；WHY: 用户可核对目标和备份位置。
    fail '安装失败，请检查目标目录权限。'
# WHAT: 完成发布检查；HOW: 闭合失败分支；WHY: 之后只报告真实成功的安装。
fi
# WHAT: 显示安装位置；HOW: 打印路径和依赖说明；WHY: 工具依赖按任务单独安装。
printf '已安装到 %s\n按需准备 ffmpeg、ffprobe 和 yt-dlp，再重新加载技能。\n' "$target"
# WHAT: 显示可恢复副本；HOW: 仅在存在备份时打印其路径；WHY: 便于回退到前一个版本。
[[ -z "$backup" ]] || printf '原版本备份 %s\n' "$backup"
