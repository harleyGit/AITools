#!/usr/bin/env bash
# WHAT: 选择 Bash 解释器；HOW: 使用 env 查找 bash；WHY: 兼容不同安装路径。

# WHAT: 获取待确认目录；HOW: 使用第一个位置参数并以当前目录兜底；WHY: 未提供参数也有确定的只读行为。
target_dir=${1:-.}
# WHAT: 检查用户输入是否指向目录；HOW: 用 -d 判断且保护路径空格；WHY: 无效路径不应报告成功。
if [[ ! -d "$target_dir" ]]; then
    # WHAT: 报告无效目录；HOW: 用固定格式将路径写到标准错误；WHY: 保持标准输出可供调用方消费。
    printf '目录不存在：%s\n' "$target_dir" >&2
    # WHAT: 结束失败调用；HOW: 返回一作为进程退出码；WHY: 自动化调用方必须知道输入不合格。
    exit 1
# WHAT: 结束输入校验；HOW: 在打印正常结果之前闭合分支；WHY: 只有通过验证才能输出成功消息。
fi

# WHAT: 报告确认的目录；HOW: 用 printf 对路径做字面输出；WHY: 避免路径中的反斜杠等字符被解释。
printf '目录有效：%s\n' "$target_dir"
