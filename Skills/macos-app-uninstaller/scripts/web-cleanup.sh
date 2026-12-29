#!/usr/bin/env bash
# WHAT: 选择 Bash；HOW: 使用 env 查找解释器；WHY: macOS 的 Bash 3.2 可以运行本脚本。

# WHAT: 保护临时文件；HOW: 用 umask 限制新文件权限；WHY: 扫描报告中包含用户路径。
umask 077
# WHAT: 捕获管道中的失败；HOW: 开启 pipefail；WHY: 前面的命令失败时不能把后续输出当成有效报告。
set -o pipefail
# WHAT: 定位清理工具；HOW: 从脚本自身路径取得绝对目录；WHY: CGI 的当前目录不一定是 Skill 根目录。
scripts=$(cd -P -- "$(dirname -- "$0")" && pwd -P) || exit 1
# WHAT: 定义错误出口；HOW: 接收一条文字消息并结束请求；WHY: 参数校验失败时必须停止后续清理。
fail() {
    # WHAT: 区分运行方式；HOW: 读取 CGI 环境标识；WHY: 浏览器需要 HTTP 状态，终端需要标准错误。
    if [[ -n ${GATEWAY_INTERFACE:-} ]]; then
        # WHAT: 输出请求错误；HOW: 先发送状态和纯文本类型，再写错误说明；WHY: 浏览器能直接展示脚本的诊断。
        printf 'Status: 400 Bad Request\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n%s\n' "$1"
    # WHAT: 处理终端错误；HOW: 使用非 CGI 分支；WHY: 命令行输出不需要 HTTP 头。
    else
        # WHAT: 报告失败；HOW: 将提示写到标准错误；WHY: 调用者可以分开保存正常结果和错误。
        printf '%s\n' "$1" >&2
    # WHAT: 结束错误分支；HOW: 关闭条件；WHY: 统一返回失败状态。
    fi
    # WHAT: 终止本次处理；HOW: 返回非零状态；WHY: 不允许校验失败后进入执行阶段。
    exit 1
    # WHAT: 完成错误函数；HOW: 闭合函数体；WHY: 其他步骤都可以复用同一出口。
}
# WHAT: 提供终端入口；HOW: 通过参数转发到对应清理脚本；WHY: 终端和网页使用同一套清理规则。
if [[ -z ${GATEWAY_INTERFACE:-} ]]; then
    # WHAT: 识别操作；HOW: 用固定名称选择子命令；WHY: 不接受任意脚本路径。
    case "${1:-}" in
        # WHAT: 选择缓存扫描；HOW: 将 junk 映射为缓存脚本；WHY: 默认只读并允许指定天数。
        junk) tool=scan-app-junk.sh ;;
        # WHAT: 选择大文件扫描；HOW: 将 files 映射为文件脚本；WHY: 只查看文件占用。
        files) tool=scan-large-files.sh ;;
        # WHAT: 选择目录扫描；HOW: 将 folders 映射为目录脚本；WHY: 目录统计具有独立的排除规则。
        folders) tool=scan-large-dirs.sh ;;
        # WHAT: 选择版本缓存；HOW: 将 pods 映射为 CocoaPods 脚本；WHY: 保留分组和近期版本的规则。
        pods) tool=prune-cocoapods-cache.sh ;;
        # WHAT: 选择应用预览；HOW: 把 uninstall 固定为只读模式；WHY: 避免在教学示例中直接触发永久删除。
        uninstall) tool=uninstall-macos-app.sh ;;
        # WHAT: 识别帮助请求；HOW: 匹配空参数和帮助选项；WHY: 便于初次使用者查阅命令。
        -h | --help | '')
            # WHAT: 显示终端示例；HOW: 用 printf 分行输出；WHY: 示例默认只预览或扫描。
            printf '%s\n' '用法：web-cleanup.sh <junk|files|folders|pods|uninstall> [参数]' '示例：web-cleanup.sh junk --days 30' '示例：web-cleanup.sh uninstall "Visual Studio Code"'
            # WHAT: 退出帮助模式；HOW: 返回零；WHY: 查询帮助无需进入扫描流程。
            exit 0
            # WHAT: 结束帮助分支；HOW: 写入分支终止符；WHY: 后面的分支处理无效参数。
            ;;
        # WHAT: 拒绝未知命令；HOW: 在默认分支返回提示；WHY: 只开放列出的清理能力。
        *) fail '未知操作，请用 --help 查看用法。' ;;
            # WHAT: 完成命令选择；HOW: 关闭 case；WHY: 后续只传递剩余选项。
    esac
    # WHAT: 去掉子命令；HOW: 用 shift 移除首个参数；WHY: 保留子脚本自己的参数顺序和空格。
    shift
    # WHAT: 为卸载强制预览；HOW: 先传 --dry-run 再传原参数；WHY: 网页适配入口的终端调用默认安全。
    if [[ "$tool" == uninstall-macos-app.sh ]]; then
        # WHAT: 运行卸载预览；HOW: 使用 Bash 执行对应文件；WHY: 复用应用路径和 Bundle ID 识别逻辑。
        exec /bin/bash "$scripts/$tool" --dry-run "$@"
    # WHAT: 结束卸载特例；HOW: 闭合条件；WHY: 其他命令可以直接传递原参数。
    fi
    # WHAT: 执行所选扫描；HOW: 用 exec 转交固定脚本和参数数组；WHY: 保留原始退出码和终端输出。
    exec /bin/bash "$scripts/$tool" "$@"
# WHAT: 完成终端入口；HOW: 关闭判断；WHY: 只有 CGI 请求才进入浏览器协议。
fi

# WHAT: 检查本机来源；HOW: 比对 Host 和请求路径；WHY: 只允许本机工具箱配置的固定接口。
[[ ${HTTP_HOST:-} == 127.0.0.1:47831 && -z ${PATH_INFO:-} ]] || fail '请求地址无效。'
# WHAT: 设置工具目录；HOW: 采用启动器传来的固定 PATH；WHY: CGI 进程也能找到 macOS 系统命令。
export PATH="$HG_PATH"
# WHAT: 定位当前用户；HOW: 使用启动器记录的主目录；WHY: 扫描范围随登录用户确定。
user_dir="$HG_USER_HOME"
# WHAT: 处理会话查询；HOW: 识别固定的 session 地址；WHY: 仅向本机页面返回当前会话和应用名称。
if [[ "$SCRIPT_NAME" == /api/session ]]; then
    # WHAT: 检查会话请求；HOW: 要求 GET 和自定义网页标记；WHY: 普通跨站链接不能触发此接口。
    [[ "$REQUEST_METHOD" == GET && ${HTTP_X_HG_CLIENT:-} == web && (-z ${HTTP_ORIGIN:-} || $HTTP_ORIGIN == http://127.0.0.1:47831) ]] || fail '会话请求无效。'
    # WHAT: 返回会话头；HOW: 用响应头发送 UUID 并标明二进制正文；WHY: 应用路径可以用空字节分隔。
    printf 'Content-Type: application/octet-stream\r\nX-HG-Session: %s\r\n\r\n' "$HG_SESSION"
    # WHAT: 遍历应用目录；HOW: 依次检查系统应用和用户应用入口；WHY: 只展示可供用户选择的安装位置。
    for root in /Applications "$user_dir/Applications"; do
        # WHAT: 跳过缺失目录；HOW: 检查目录存在且没有符号链接；WHY: 部分用户没有个人应用目录。
        [[ -d "$root" && ! -L "$root" ]] || continue
        # WHAT: 返回应用路径；HOW: 用 find 检索三层内的应用包并停止向内递归；WHY: 避免把内部辅助程序当成独立应用。
        /usr/bin/find -P "$root" -mindepth 1 -maxdepth 3 -type d -iname '*.app' -prune -print0 2>/dev/null
        # WHAT: 完成目录枚举；HOW: 闭合循环；WHY: 已返回的路径由网页按名称排序。
    done
    # WHAT: 完成会话查询；HOW: 以成功状态结束；WHY: 会话请求无需读取清理参数。
    exit 0
# WHAT: 结束会话分支；HOW: 闭合条件；WHY: 剩余请求需要验证执行权限。
fi
# WHAT: 验证页面身份；HOW: 核对请求方法、Origin 和会话标识；WHY: 拒绝外部网页伪造的删除请求。
[[ "$REQUEST_METHOD" == POST && ${HTTP_ORIGIN:-} == http://127.0.0.1:47831 && ${HTTP_X_HG_SESSION:-} == "$HG_SESSION" ]] || fail '请从本机工具箱重新打开页面。'
# WHAT: 限定请求体；HOW: 只接受不超过 64 KiB 的 JSON；WHY: 清理参数不需要上传文件。
[[ ${CONTENT_TYPE:-} == application/json && ${CONTENT_LENGTH:-} =~ ^[1-9][0-9]{0,4}$ && $CONTENT_LENGTH -le 65536 ]] || fail '清理请求格式无效。'
# WHAT: 创建任务工作区；HOW: 由 mktemp 在服务目录下产生唯一目录；WHY: 每次请求拥有独立的参数和报告。
work=$(mktemp -d "$HG_RUNTIME/cleanup.XXXXXXXX") || fail '无法创建临时目录。'
# WHAT: 安排临时文件清理；HOW: 在 EXIT 时仅移除本次请求目录；WHY: 执行失败也能清除临时资料。
trap 'rm -rf -- "$work"' EXIT
# WHAT: 读取请求正文；HOW: 将 CGI 标准输入保存到临时文件；WHY: 使用系统 plutil 逐字段读取 JSON。
cat >"$work/request" || fail '无法读取请求。'
# WHAT: 检查 JSON 语法；HOW: 让 plutil 读取后尝试转换并丢弃输出；WHY: macOS 的 lint 模式不能直接检查 JSON。
/usr/bin/plutil -convert xml1 -o /dev/null "$work/request" >/dev/null || fail '请求内容无效。'
# WHAT: 读取单个字段；HOW: 指定键和预期类型并提取原始值；WHY: 不把用户提交内容展开成命令行代码。
field() {
    # WHAT: 输出字段值；HOW: 用 plutil 的 raw 和 expect 选项读取固定文件；WHY: 数字、数组和字符串有不同的校验规则。
    /usr/bin/plutil -extract "$1" raw -expect "${2:-string}" -o - "$request" 2>/dev/null
    # WHAT: 结束字段函数；HOW: 闭合函数体；WHY: 预览与执行阶段可共用读取逻辑。
}
# WHAT: 选择请求文件；HOW: 默认使用本次提交的正文；WHY: 执行阶段必须先查验确认信息。
request="$work/request"
# WHAT: 初始化工作状态；HOW: 预设空计划号和零目标数；WHY: 只读扫描不应产生可执行计划。
plan='' count=0 magpie=0 action=preview
# WHAT: 区分执行请求；HOW: 判断固定接口名称；WHY: 执行时必须加载之前的预览参数。
if [[ "$SCRIPT_NAME" == /api/cleanup/execute ]]; then
    # WHAT: 验证用户确认；HOW: 比较提交内容与 DELETE；WHY: 只有明确确认后才允许执行。
    [[ $(field confirmation) == DELETE ]] || fail '请输入 DELETE 确认永久删除。'
    # WHAT: 获取预览编号；HOW: 从请求中读取服务器生成的 UUID；WHY: 客户端只需要提交编号和选项序号。
    plan=$(field id) || fail '缺少清单编号。'
    # WHAT: 限制清单路径；HOW: 仅匹配标准 UUID 字符和长度；WHY: 防止通过路径片段访问其他目录。
    [[ "$plan" =~ ^[A-F0-9-]{36}$ ]] || fail '清单编号无效。'
    # WHAT: 验证时效；HOW: 读取预览目录的修改时间并比较当前秒数；WHY: 超过十分钟的清单需要重新扫描。
    stamp=$(/usr/bin/stat -f %m "$HG_RUNTIME/$plan" 2>/dev/null) || fail '清单已执行或不存在，请重新预览。'
    # WHAT: 检查预览年龄；HOW: 用 Unix 时间差比较 600 秒；WHY: 避免长期保存过期的清理授权。
    (($(date +%s) - stamp <= 600)) || fail '清单已过期，请重新扫描。'
    # WHAT: 消耗本次授权；HOW: 将计划目录移动到请求独占目录；WHY: 同一编号无法再次提交。
    mv "$HG_RUNTIME/$plan" "$work/preview" || fail '清单已被使用。'
    # WHAT: 切换参数来源；HOW: 使用预览时保存的参数和校验清单；WHY: 执行请求不能替换应用或清理范围。
    request="$work/preview/request" action=execute
# WHAT: 校验预览路由；HOW: 在非执行分支判断固定路径；WHY: 其他地址不能调用脚本。
elif [[ "$SCRIPT_NAME" != /api/cleanup/preview ]]; then
    # WHAT: 拒绝错误路由；HOW: 输出失败提示；WHY: 所有清理动作必须有明确入口。
    fail '未知清理请求。'
# WHAT: 完成请求模式检查；HOW: 闭合判断；WHY: 可以读取已核准的参数。
fi
# WHAT: 读取清理类型；HOW: 提取 type 字符串；WHY: 仅允许固定的清理类别。
type=$(field type) || fail '请先选择清理工具。'
# WHAT: 准备参数数组；HOW: 初始化为空并按类型追加元素；WHY: 含空格的路径始终作为单独参数传递。
args=()
# WHAT: 选择实际执行工具；HOW: 使用 case 固定映射；WHY: 禁止从请求中指定可执行文件。
case "$type" in
    # WHAT: 选择缓存和日志；HOW: 匹配 junk 请求；WHY: 只有此模式支持按序号勾选。
    junk)
        # WHAT: 设置缓存工具；HOW: 指向 Skill 内固定脚本；WHY: 网页与终端共用候选分类和敏感项限制。
        tool=scan-app-junk.sh
        # WHAT: 读取未更新时间；HOW: 用空值表示不限制天数；WHY: 与原脚本的全部时间模式一致。
        days=$(field days) || fail '缺少扫描天数。'
        # WHAT: 添加天数参数；HOW: 仅在有值时传给脚本验证；WHY: 空值不应被当成零天。
        [[ -z "$days" ]] || args+=(--days "$days")
        # WHAT: 结束缓存选项；HOW: 闭合分支；WHY: 其他模式不使用该参数。
        ;;
    # WHAT: 识别应用卸载；HOW: 匹配 uninstall；WHY: 单独处理应用名称与残留标识。
    uninstall)
        # WHAT: 指定卸载工具；HOW: 使用统一的主卸载脚本；WHY: 保持专属数据规则和预览清单校验。
        tool=uninstall-macos-app.sh
        # WHAT: 获取目标；HOW: 读取输入的名称或完整路径；WHY: 必须先明确要处理的应用。
        name=$(field name) || fail '请输入应用名称或路径。'
        # WHAT: 核对识别方式；HOW: 比较 kind 字段；WHY: 仅核实过的 ID 才可用于残留处理。
        case "$(field kind)" in
            # WHAT: 指定残留标识；HOW: 用 --bundle-id 传递字符串；WHY: 由原脚本检查标识格式和已安装状态。
            bundle)
                # WHAT: 验证 ID 写法；HOW: 检查以点分隔的字母数字标识；WHY: Bundle ID 模式不能被路径参数替换。
                [[ "$name" =~ ^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$ ]] || fail '请输入已核实的 Bundle ID。'
                # WHAT: 保存 Bundle ID 参数；HOW: 放入参数数组；WHY: 卸载脚本从此使用残留模式处理。
                args=(--bundle-id "$name")
                # WHAT: 结束 ID 分支；HOW: 闭合匹配；WHY: 避免进入普通名称处理。
                ;;
            # WHAT: 指定应用名称；HOW: 在目标前加入 -- 结束选项；WHY: 名称中即使有短横线也不会被解释成开关。
            app) args=(-- "$name") ;;
            # WHAT: 拒绝未知方式；HOW: 使用默认失败分支；WHY: 不能把未验证的输入当成应用。
            *) fail '请选择应用识别方式。' ;;
                # WHAT: 完成目标选择；HOW: 关闭内部 case；WHY: 后续统一检查路径边界。
        esac
        # WHAT: 检查绝对路径；HOW: 对含斜杠的输入核对物理路径与应用目录；WHY: 网页只能卸载用户或系统应用目录内的程序。
        if [[ "$name" == */* ]]; then
            # WHAT: 展开用户目录；HOW: 用 Bash 的前缀替换处理 ~/；WHY: 支持从终端复制的用户路径。
            name=${name/#\~\//"$user_dir/"}
            # WHAT: 获取真实应用路径；HOW: 用 cd -P 和 pwd -P 解析目录；WHY: 识别链接及上级目录跳转。
            real=$(cd -P -- "$name" 2>/dev/null && pwd -P) || fail '应用路径不可用。'
            # WHAT: 约束应用位置；HOW: 同时核对真实路径和允许的根目录；WHY: 避免通过链接访问其他位置。
            [[ "$real" == "$name" && ("$name" == /Applications/* || "$name" == "$user_dir/Applications/"*) ]] || fail '请选择应用程序目录中的真实应用。'
            # WHAT: 保存校验结果；HOW: 使用已确认的物理路径构造参数；WHY: 预览和执行都能定位同一个应用。
            args=(-- "$real")
        # WHAT: 结束应用路径判断；HOW: 闭合条件；WHY: 纯名称交给原脚本定位。
        fi
        # WHAT: 结束卸载模式；HOW: 终止分支；WHY: 后续不再处理其他工具的参数。
        ;;
    # WHAT: 识别只读磁盘扫描；HOW: 合并 files 和 folders 的选项处理；WHY: 两者有相同的阈值和目录参数。
    files | folders)
        # WHAT: 确定扫描脚本；HOW: 默认查找文件；WHY: 两种模式各自使用原有扫描逻辑。
        tool=scan-large-files.sh
        # WHAT: 切换目录模式；HOW: 对 folders 选择目录脚本；WHY: 目录大小需要累计子目录占用。
        [[ "$type" != folders ]] || tool=scan-large-dirs.sh
        # WHAT: 限定扫描类型；HOW: 仅接受预览请求；WHY: 扫描报告不能转成删除任务。
        [[ "$action" == preview ]] || fail '大文件和目录仅支持只读扫描。'
        # WHAT: 读取根目录；HOW: 提取 root；WHY: 用户需要明确扫描范围。
        root=$(field root) || fail '请选择扫描目录。'
        # WHAT: 展开用户目录；HOW: 将单个 ~ 替换为当前用户目录；WHY: 默认只扫描当前用户空间。
        [[ "$root" != '~' ]] || root="$user_dir"
        # WHAT: 展开子目录；HOW: 替换开头的 ~/；WHY: 保留其余路径中的空格和中文。
        root=${root/#\~\//"$user_dir/"}
        # WHAT: 解析扫描位置；HOW: 使用物理路径并拒绝失效目录；WHY: 确保排除项与根目录按同一规则比较。
        real=$(cd -P -- "$root" 2>/dev/null && pwd -P) || fail '扫描目录不可用。'
        # WHAT: 核实扫描边界；HOW: 只允许主目录及应用目录的真实路径；WHY: 不能借符号链接访问其他用户空间。
        [[ "$real" == "$root" && ("$root" == "$user_dir" || "$root" == "$user_dir/"* || "$root" == /Applications || "$root" == /Applications/*) ]] || fail '请在用户主目录或应用目录内选择真实路径。'
        # WHAT: 读取阈值；HOW: 提取 threshold 字符串；WHY: 只接受正整数 MB。
        threshold=$(field threshold) || fail '请输入大小阈值。'
        # WHAT: 检查数值范围；HOW: 限制为一至七位数字并校验上限；WHY: 避免大小计算溢出。
        [[ "$threshold" =~ ^[1-9][0-9]{0,6}$ && "$threshold" -le 1000000 ]] || fail '大小阈值应为 1 至 1000000 MB。'
        # WHAT: 组织扫描参数；HOW: 用数组分别传递根目录和阈值；WHY: 文件名中的空格不会使参数错位。
        args=(--root "$root" --threshold-mb "$threshold")
        # WHAT: 读取可选排除路径；HOW: 缺失时使用空值；WHY: 没有排除项时无需添加开关。
        exclude=$(field exclude) || exclude=''
        # WHAT: 处理排除目录；HOW: 仅在非空时解析；WHY: 不能误把空路径当成当前目录。
        if [[ -n "$exclude" ]]; then
            # WHAT: 展开排除路径；HOW: 替换用户主目录前缀；WHY: 支持典型的 ~/Downloads 写法。
            exclude=${exclude/#\~\//"$user_dir/"}
            # WHAT: 验证排除位置；HOW: 获取物理目录并比对原路径；WHY: 避免因链接导致排除失效。
            real=$(cd -P -- "$exclude" 2>/dev/null && pwd -P) || fail '排除目录不可用。'
            # WHAT: 限定排除子树；HOW: 核对真实路径位于扫描目录中；WHY: 排除项必须属于当前扫描范围。
            [[ "$exclude" == "$real" && "$exclude" == "$root/"* ]] || fail '排除项必须是扫描目录内的真实子目录。'
            # WHAT: 追加排除选项；HOW: 将路径交给原脚本；WHY: 由扫描器在遍历之前排除对应子树。
            args+=(--exclude "$exclude")
        # WHAT: 结束排除选项；HOW: 闭合条件；WHY: 无排除项也能开始扫描。
        fi
        # WHAT: 完成磁盘模式；HOW: 结束分支；WHY: 不添加可执行清理选项。
        ;;
    # WHAT: 选择旧版本裁剪；HOW: 匹配 pods；WHY: 保留缓存与 podspec 的配对规则。
    pods)
        # WHAT: 指定裁剪脚本；HOW: 使用 Skill 的 CocoaPods 工具；WHY: 不能把整个缓存目录当成普通缓存删除。
        tool=prune-cocoapods-cache.sh
        # WHAT: 获取保留天数；HOW: 读取 days；WHY: 近期使用的版本应优先保留。
        days=$(field days) || fail '请输入保留天数。'
        # WHAT: 获取保留数；HOW: 提取 keep；WHY: 原脚本会限制每组最少保留两项或三项。
        keep=$(field keep) || fail '请选择最低保留数。'
        # WHAT: 指定报告位置；HOW: 在临时目录内分配独立日志路径；WHY: 网页预览无需在桌面写入日志。
        args=(--days "$days" --keep "$keep" --report "$work/report.log")
        # WHAT: 完成裁剪参数；HOW: 结束分支；WHY: 后续统一核对预览计划。
        ;;
    # WHAT: 拒绝非法类型；HOW: 使用 case 默认分支；WHY: 不允许调用任意命令。
    *) fail '未知清理工具。' ;;
        # WHAT: 结束工具选择；HOW: 关闭 case；WHY: 所有路径都必须使用已选定的工具。
esac

# WHAT: 指定预览文件位置；HOW: 根据操作阶段选择本次目录或已确认的目录；WHY: 脚本执行时必须复用原始清单。
manifest="$work/plan"
# WHAT: 处理执行请求；HOW: 先从已领取的计划中加载记录；WHY: 只有预览产生的目标可以进入删除流程。
if [[ "$action" == execute ]]; then
    # WHAT: 选择已有清单；HOW: 使用领取后的临时路径；WHY: 防止重用原始计划编号。
    manifest="$work/preview/plan"
    # WHAT: 确认目标存在；HOW: 只接受完整的预览记录；WHY: 执行时不能生成新的授权清单。
    [[ -s "$manifest" ]] || fail '未找到预览清单。'
    # WHAT: 转达网页确认；HOW: 按工具为参数数组添加 --yes；WHY: 用户已输入 DELETE 且已领取一次性清单。
    if [[ "$type" == uninstall ]]; then
        # WHAT: 指定已确认的卸载；HOW: 将 --yes 放在应用名称和 -- 之前；WHY: 保留 -- 之后的内容作为单个软件名称。
        args=(--yes "${args[@]}")
    # WHAT: 处理缓存执行；HOW: 使用缓存脚本自己的执行选项；WHY: 这些入口在没有 --execute 时只预览。
    else
        # WHAT: 开启已授权执行；HOW: 同时传入 --execute 与 --yes；WHY: 不需要再从 CGI 标准输入请求确认。
        args+=(--execute --yes)
    # WHAT: 完成执行模式设置；HOW: 闭合条件；WHY: 后续按清单限制具体目标。
    fi
    # WHAT: 处理缓存勾选；HOW: 只在 junk 模式解析选中序号；WHY: 浏览器不能直接发送待删路径。
    if [[ "$type" == junk ]]; then
        # WHAT: 读取本次确认字段；HOW: 临时切换到执行请求文件；WHY: 勾选项在预览后由用户决定。
        request="$work/request"
        # WHAT: 统计选中项；HOW: 提取数组长度；WHY: 拒绝空列表，防止清理脚本自动选择全部目标。
        selected=$(field selected array) || fail '请选择普通缓存或日志。'
        # WHAT: 检查选中项数量；HOW: 限制单次执行最多 500 项；WHY: 控制传给系统的参数列表大小。
        ((selected > 0 && selected <= 500)) || fail '每次请选择 1 至 500 个项目。'
        # WHAT: 初始化序号集合；HOW: 以 Bash 索引数组记录选中标志；WHY: 按原扫描顺序重建清单。
        choices=()
        # WHAT: 读取用户选项；HOW: 逐项读取 JSON 整数；WHY: 拒绝伪造的字符串和负数。
        for ((i = 0; i < selected; i++)); do
            # WHAT: 取得一个序号；HOW: 使用数组下标提取整数；WHY: 指向预览中已经存在的记录。
            index=$(field "selected.$i" integer) || fail '选择编号无效。'
            # WHAT: 验证序号；HOW: 只接受有限长度的十进制正数或零；WHY: 防止把外部输入作为 Bash 算术表达式。
            [[ "$index" =~ ^(0|[1-9][0-9]{0,5})$ ]] || fail '选择编号无效。'
            # WHAT: 标记该项；HOW: 把受校验下标对应的值设为 1；WHY: 后续扫描按照原始顺序逐项匹配。
            choices[index]=1
            # WHAT: 结束序号读取；HOW: 闭合循环；WHY: 所有选择都已进入索引集合。
        done
        # WHAT: 初始化记录游标；HOW: 从零开始计数；WHY: 与网页上的数组序号一致。
        i=0
        # WHAT: 遍历预览记录；HOW: 每次读取四个空字节分隔的字段；WHY: 文件名中的空格和竖线不影响边界。
        while IFS= read -r -d '' category; do
            # WHAT: 读取大小；HOW: 从同一条记录读取第二个字段；WHY: 将磁盘占用纳入复核。
            IFS= read -r -d '' size || fail '缓存记录不完整。'
            # WHAT: 读取路径；HOW: 保留文件名原始字符；WHY: 删除范围必须与预览一致。
            IFS= read -r -d '' path || fail '缓存记录不完整。'
            # WHAT: 读取指纹；HOW: 获取设备号、inode 和时间；WHY: 发现已被替换的文件。
            IFS= read -r -d '' fingerprint || fail '缓存记录不完整。'
            # WHAT: 核对选择；HOW: 检查对应序号是否标记；WHY: 只处理用户勾选的目标。
            if [[ ${choices[i]:-0} == 1 ]]; then
                # WHAT: 核验可删范围；HOW: 只接受普通缓存和日志；WHY: 敏感项仍需使用原脚本的终端确认。
                [[ "$category" == cache && ! "$path" =~ [[:cntrl:]] ]] || fail '所选项目不能通过网页删除。'
                # WHAT: 写入选中清单；HOW: 保留原始四字段格式；WHY: 清理脚本将用该文件逐字节复核。
                printf '%s\0%s\0%s\0%s\0' "$category" "$size" "$path" "$fingerprint" >>"$work/selected" || fail '无法保存确认记录。'
                # WHAT: 追加精确路径；HOW: 使用独立的 --select 参数；WHY: 防止删除未选项目。
                args+=(--select "$path")
                # WHAT: 计算有效选择；HOW: 递增真实匹配数；WHY: 重复或超出范围的编号需要拒绝。
                count=$((count + 1))
            # WHAT: 结束单项处理；HOW: 闭合条件；WHY: 未选项不进入删除清单。
            fi
            # WHAT: 移动到下一项；HOW: 递增数组下标；WHY: 与网页候选列表顺序保持同步。
            i=$((i + 1))
            # WHAT: 结束记录读取；HOW: 将整组循环输入指向预览文件；WHY: 保留循环内构造的参数数组。
        done <"$manifest"
        # WHAT: 核验完整匹配；HOW: 比较选中数量与真实数量；WHY: 不能静默忽略错误序号。
        [[ "$count" -eq "$selected" ]] || fail '选择项与预览不一致。'
        # WHAT: 使用选中项清单；HOW: 将复核路径切换到精确子集；WHY: 原扫描中未勾选的项目不应被删除。
        manifest="$work/selected"
    # WHAT: 结束缓存选择；HOW: 关闭条件；WHY: 其他类型使用整份计划。
    fi
# WHAT: 准备应用预览；HOW: 在非执行模式下为卸载添加 --dry-run；WHY: 卸载脚本默认会执行删除。
elif [[ "$type" == uninstall ]]; then
    # WHAT: 限定预览模式；HOW: 把只读选项放在所有参数之前；WHY: 即使应用名称以短横线开头也能正确处理。
    args=(--dry-run "${args[@]}")
# WHAT: 完成动作准备；HOW: 闭合条件；WHY: 接下来按固定选项启动脚本。
fi
# WHAT: 传递用户范围；HOW: 为卸载脚本指定当前用户目录；WHY: CGI 和终端的默认环境可能不同。
export TARGET_USER_HOME="$user_dir"
# WHAT: 传递工作目录；HOW: 将 TMPDIR 指向本次私有目录；WHY: 临时计划随请求生命周期清理。
export TMPDIR="$work"
# WHAT: 选择清单协议；HOW: 根据脚本类型配置各自的参数和环境；WHY: 保持命令行的默认行为。
case "$type" in
    # WHAT: 设置应用清单；HOW: 加入 --web-plan 路径；WHY: 原脚本可以校验目标身份和指纹。
    uninstall) args=(--web-plan "$manifest" "${args[@]}") ;;
    # WHAT: 设置版本裁剪；HOW: 指向本机 CocoaPods 缓存并传递清单；WHY: 只扫描授权用户的标准位置。
    pods)
        # WHAT: 指定标准缓存目录；HOW: 用 --cache 传入固定路径；WHY: 避免扫描项目自己的 Pods 文件夹。
        args+=(--cache "$user_dir/Library/Caches/CocoaPods/Pods")
        # WHAT: 配置复核清单；HOW: 导出 HG_WEB_PLAN；WHY: 版本计划须与确认时一致。
        export HG_WEB_PLAN="$manifest"
        # WHAT: 结束版本配置；HOW: 关闭分支；WHY: 其他工具不复用该参数。
        ;;
    # WHAT: 准备缓存扫描；HOW: 匹配 junk 类型；WHY: 需要区分记录导出和执行校验。
    junk)
        # WHAT: 定位扫描目录；HOW: 传递当前用户主目录；WHY: 不允许网页指定任意清理根目录。
        args+=(--home "$user_dir")
        # WHAT: 判断是否只读；HOW: 按动作选择清单环境变量；WHY: 预览生成记录，执行比对记录。
        if [[ "$action" == preview ]]; then
            # WHAT: 导出原始候选；HOW: 指定空字节记录文件；WHY: 避免从终端显示文字推断路径。
            export HG_WEB_SCAN="$manifest"
        # WHAT: 处理确认执行；HOW: 选择非预览分支；WHY: 原始扫描清单必须保持只读。
        else
            # WHAT: 指定勾选清单；HOW: 传递精确子集文件；WHY: 再次识别分类或指纹变化。
            export HG_WEB_PLAN="$manifest"
        # WHAT: 完成缓存选项；HOW: 闭合条件；WHY: 两种模式只设置一种协议。
        fi
        # WHAT: 结束缓存配置；HOW: 关闭分支；WHY: 只读文件扫描不需要清单。
        ;;
        # WHAT: 完成执行配置；HOW: 闭合 case；WHY: 现在可以运行白名单内的工具。
esac
# WHAT: 执行清理命令；HOW: 以 Bash 和参数数组运行指定脚本并合并报告；WHY: 网页能同时显示成功、失败及跳过信息。
/bin/bash "$scripts/$tool" "${args[@]}" >"$work/report" 2>&1 || fail "$(cat "$work/report")"
# WHAT: 预设返回报告；HOW: 指向脚本的原始终端输出；WHY: 只读扫描和执行报告无需二次解释。
body="$work/report"
# WHAT: 识别预览结果；HOW: 只在 preview 阶段处理计划文件；WHY: 执行报告不能再次用于删除。
if [[ "$action" == preview && -f "$manifest" ]]; then
    # WHAT: 读取预览摘要；HOW: 按各脚本输出的计划格式计数；WHY: 空计划不提供执行按钮。
    case "$type" in
        # WHAT: 处理缓存记录；HOW: 将候选文件作为响应正文；WHY: 网页按原始字段显示路径和大小。
        junk)
            # WHAT: 返回候选记录；HOW: 选用空字节分隔的文件；WHY: 保留显示文本中的特殊字符。
            body="$manifest"
            # WHAT: 遍历原始记录；HOW: 逐次读取分类及另外三个空字节字段；WHY: macOS 的 awk 不支持以空字节作为记录分隔符。
            while IFS= read -r -d '' category && IFS= read -r -d '' _ && IFS= read -r -d '' path && IFS= read -r -d '' _; do
                # WHAT: 统计可清理记录；HOW: 仅普通缓存且路径无控制字符时递增；WHY: 查看项不能生成有删除权限的清单。
                [[ "$category" != cache || "$path" =~ [[:cntrl:]] ]] || count=$((count + 1))
                # WHAT: 完成候选计数；HOW: 从原文件重定向循环输入；WHY: 不把二进制记录装进 Shell 变量。
            done <"$manifest"
            # WHAT: 完成缓存摘要；HOW: 结束分支；WHY: 其余类型继续使用文字报告。
            ;;
        # WHAT: 处理卸载计划；HOW: 读取 Bundle ID 和目标数量；WHY: Magpie 需要额外的恢复提示。
        uninstall)
            # WHAT: 读取应用标识；HOW: 读取首个空字节分隔字段；WHY: 只根据真实 Bundle ID 触发提醒。
            IFS= read -r -d '' bundle <"$manifest" || fail '卸载计划不完整。'
            # WHAT: 标识 Magpie；HOW: 比较已识别的 Bundle ID；WHY: 提醒先恢复接入的 Agent 配置。
            [[ "$bundle" != com.yetone.magpie ]] || magpie=1
            # WHAT: 统计清单字段；HOW: 只保留空字节并按字节计数；WHY: 清单头有两个字段，之后每项包含路径和指纹。
            fields=$(LC_ALL=C tr -cd '\000' <"$manifest" | wc -c) || fail '无法读取卸载清单。'
            # WHAT: 计算目标数；HOW: 扣除两个身份字段后除以二；WHY: 每组路径及指纹表示一个目标。
            count=$(((fields - 2) / 2))
            # WHAT: 完成卸载摘要；HOW: 关闭分支；WHY: 预览报告仍展示完整路径。
            ;;
        # WHAT: 计算缓存版本数；HOW: 统计独立计划的行数；WHY: 每行对应一个计划删除的版本。
        pods) count=$(wc -l <"$manifest" | tr -d ' ') ;;
            # WHAT: 完成摘要处理；HOW: 关闭 case；WHY: 统一决定是否生成可执行编号。
    esac
    # WHAT: 检查待处理目标；HOW: 比较计数是否大于零；WHY: 空计划不应获得执行权限。
    if ((count > 0)); then
        # WHAT: 生成计划编号；HOW: 使用系统 uuidgen；WHY: 每份预览都能独立确认且只消费一次。
        plan=$(/usr/bin/uuidgen) || fail '无法创建清单编号。'
        # WHAT: 创建计划目录；HOW: 在会话工作区内建立独立文件夹；WHY: 不与其他预览共享数据。
        mkdir "$HG_RUNTIME/$plan" || fail '无法保存清单。'
        # WHAT: 保留预览依据；HOW: 复制参数和记录到专属目录；WHY: 浏览器提交确认时无需发送文件路径。
        cp "$request" "$manifest" "$HG_RUNTIME/$plan/" || fail '无法保存清单记录。'
    # WHAT: 完成编号创建；HOW: 闭合条件；WHY: 只读结果仍可下载。
    fi
# WHAT: 结束预览处理；HOW: 关闭分支；WHY: 预览与执行共用响应格式。
fi
# WHAT: 发送结果元数据；HOW: 用响应头传递类型、计划号和数量；WHY: 正文可以保留原始脚本输出和路径边界。
printf 'Content-Type: application/octet-stream\r\nX-HG-Plan: %s\r\nX-HG-Count: %s\r\nX-HG-Magpie: %s\r\n\r\n' "$plan" "$count" "$magpie"
# WHAT: 发送结果正文；HOW: 用 cat 输出报告或候选记录；WHY: 不需要把任意文件名拼接到 JSON 或 HTML 中。
cat "$body"
