#!/usr/bin/env bash
# WHAT: 选用 Bash；HOW: 通过 env 查找解释器；WHY: 同时支持系统 Bash 和自定义安装。
# dg_* 运行状态由显式 source 的框架库赋值；单文件检查不跟踪依赖。
# shellcheck disable=SC2154

# WHAT: 检测管道中间命令失败；HOW: 启用 pipefail；WHY: 防止解析器出错后仍报告通过。
set -o pipefail
# WHAT: 屏蔽非交互式 Shell 的额外启动文件；HOW: 清除 BASH_ENV 和 ENV；WHY: 校验时不引入外部脚本。
unset BASH_ENV ENV

# WHAT: 报告校验器无法启动；HOW: 输出原因并用退出码八终止；WHY: 把基础设施问题与目标违规区分。
bootstrap_error() {
    # WHAT: 向调用者说明启动阻塞；HOW: 将简短原因写到标准错误；WHY: 不把诊断混入结构化输出。
    printf '校验器无法启动：%s\n' "$1" >&2
    # WHAT: 返回启动错误；HOW: 终止当前校验进程；WHY: 此时尚无可信的检查上下文。
    exit 8
    # WHAT: 封闭启动错误处理；HOW: 在主流程前结束函数；WHY: 下面的路径只在正常启动时解析。
}

# WHAT: 定位框架的物理根目录；HOW: 以脚本路径为准并调用 cd -P；WHY: 从任意当前目录调用都不会去目标加载代码。
DG_ROOT=$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P) || bootstrap_error '找不到框架目录'
# shellcheck source=lib/common.sh disable=SC1091
# WHAT: 加载报告及数据读取函数；HOW: 只引用框架内的固定库文件；WHY: 各校验器共享 CLI 和输出协议。
source "$DG_ROOT/scripts/lib/common.sh" || bootstrap_error '缺少 common.sh'
# shellcheck source=lib/contracts.sh disable=SC1091
# WHAT: 加载注册表与依赖实现；HOW: 引用本地 contracts 库；WHY: 结构与依赖检查共用同一解析器。
source "$DG_ROOT/scripts/lib/contracts.sh" || bootstrap_error '缺少 contracts.sh'
# shellcheck source=lib/shell-checks.sh disable=SC1091
# WHAT: 加载静态 Shell 校验实现；HOW: 引用框架的 Shell 库；WHY: 不运行待检查目标。
source "$DG_ROOT/scripts/lib/shell-checks.sh" || bootstrap_error '缺少 shell-checks.sh'

# WHAT: 解析 CLI 并准备结果上下文；HOW: 传入原始参数数组；WHY: 保留空格路径且在运行检查前拒绝无效模式。
dg_args "$@"
# WHAT: 准备基础工具和临时空间；HOW: 委托统一初始化函数；WHY: 在读取目标前确认必要前提。
dg_init

# WHAT: 运行目标目录的结构检查；HOW: 在 all 或 structure 模式执行；WHY: 单项校验器不查询无关文件。
if [[ "$dg_mode" == all || "$dg_mode" == structure ]]; then
    # WHAT: 校验 Skill 入口和文件形态；HOW: 使用已解析的目标；WHY: 不从文件名臆断消费者身份。
    dg_structure
# WHAT: 完成入口结构调度；HOW: 关闭第一段条件；WHY: 注册表检查独立报告。
fi

# WHAT: 选择依赖校验所需的数据；HOW: 在 all、contract、dependencies 模式加载注册表；WHY: 脚本单项检查不要求读取 YAML。
if [[ "$dg_mode" == all || "$dg_mode" == contract || "$dg_mode" == dependencies ]]; then
    # WHAT: 解析并核准加载索引；HOW: 以版本化契约验证；WHY: 未验证的路径或依赖不能进入后续检查。
    if dg_read_registry; then
        # WHAT: 对照模块正文和注册索引；HOW: 完整或契约模式逐个核对模块；WHY: 轻量依赖查询无需读取全部正文。
        if [[ "$dg_mode" != dependencies ]]; then
            # WHAT: 检查模块路径、声明与正文；HOW: 使用注册表中已校验的索引；WHY: 保证模块身份与实际内容一致。
            dg_modules
        # WHAT: 完成模块契约分支；HOW: 结束条件选择；WHY: 依赖图与正文是不同检查。
        fi
        # WHAT: 检查依赖及加载顺序；HOW: 除纯契约模式外调用解析器；WHY: 区分声明错误、版本冲突与环。
        if [[ "$dg_mode" != contract ]]; then
            # WHAT: 解析消费者和传递依赖；HOW: 使用当前注册表及用户指定事件；WHY: 输出真正适用的模块序列。
            dg_dependencies
        # WHAT: 完成依赖分支；HOW: 关闭当前条件；WHY: 下面只处理注册表不可用的情况。
        fi
    # WHAT: 标记注册失败影响的检查；HOW: 分支记录依赖或契约被阻塞；WHY: 不能把无法运行标作通过。
    else
        # WHAT: 标记无法读取索引的接口核对；HOW: 排除仅查依赖的模式；WHY: 请求的契约阶段必须显示没有执行。
        if [[ "$dg_mode" != dependencies ]]; then
            # WHAT: 报告契约未执行；HOW: 将 contract 置为 blocked；WHY: 没有可用索引无法校对正文。
            dg_mark contract blocked
        # WHAT: 完成契约阻塞标记；HOW: 闭合条件；WHY: 依赖阶段单独记录。
        fi
        # WHAT: 仅标记本次请求的依赖检查；HOW: 判断是否为纯契约模式；WHY: 不虚构未请求的工作。
        if [[ "$dg_mode" != contract ]]; then
            # WHAT: 记录依赖无法执行；HOW: 将状态写为 blocked；WHY: 失败原因已由注册表诊断提供。
            dg_mark dependencies blocked
        # WHAT: 结束依赖阻塞标记；HOW: 闭合条件；WHY: 保持输出仅包含适用检查。
        fi
    # WHAT: 完成注册表成功与阻塞处理；HOW: 闭合内层条件；WHY: 脚本语法仍可独立核对。
    fi
# WHAT: 结束模块相关校验范围；HOW: 闭合外层条件；WHY: 避免单项脚本模式访问消费者声明。
fi

# WHAT: 调度静态脚本校验；HOW: 按请求运行语言、语法、注释和工具检查；WHY: 文件扫描可独立于依赖结果。
if [[ "$dg_mode" == all || "$dg_mode" == shell || "$dg_mode" == comments ]]; then
    # WHAT: 校验目标脚本集合；HOW: 校验器只读、解析和静态分析；WHY: 不执行潜在有副作用的代码。
    dg_shell_files
# WHAT: 结束静态校验分支；HOW: 闭合条件；WHY: 接下来只汇总已执行的证据。
fi

# WHAT: 生成统一结果；HOW: 输出 text 或 JSON 并使用累积退出码；WHY: 调用方可以据此阻塞交付。
dg_finish
