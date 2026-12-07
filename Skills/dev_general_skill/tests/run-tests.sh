#!/usr/bin/env bash
# WHAT: 选择可移植解释器；HOW: 由 env 解析 bash；WHY: 用相同任务覆盖 macOS Bash 三点二和 Linux Bash。

# WHAT: 对测试准备启用错误检查；HOW: 设置 errexit、nounset 和 pipefail；WHY: 夹具创建或工具失败不能虚报回归通过。
set -euo pipefail
# WHAT: 定位用于测试的框架；HOW: 取得当前脚本父目录的真实上一级；WHY: 测试不依赖调用者的工作目录。
root=$(CDPATH='' cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
# WHAT: 分配隔离的测试空间；HOW: 通过 mktemp 创建私有目录；WHY: 负向变更不修改安装的框架、消费者或用户配置。
scratch=$(mktemp -d "${TMPDIR:-/tmp}/dev-general-tests.XXXXXXXX")
# WHAT: 注册临时夹具收尾；HOW: EXIT 时只删除私人测试目录；WHY: 被测源和工作区均不受清理影响。
trap 'rm -rf -- "$scratch"' EXIT
# WHAT: 约定测试样例目录与统计初值；HOW: 从框架路径取得 fixtures，初始化计数；WHY: 回归可以分别报告通过及失败。
fixtures="$root/tests/fixtures" count=0 failures=0 runner_root="$root"

# WHAT: 按预期判定统一校验器的实际结果；HOW: 比较退出码并匹配 JSON 证据；WHY: 非零退出可能是环境错误而非预期违规。
expect_report() {
    # WHAT: 记录用例参数和默认退出值；HOW: 分离名字、退出码、谓词、入口与剩余 CLI 参数；WHY: 各校验器复用同一断言。
    local name=$1 want=$2 predicate=$3 entry=$4 result code=0
    # WHAT: 保留目标和其他选项；HOW: 消费断言参数；WHY: 验证器才能收到原始事件和路径。
    shift 4
    # WHAT: 执行受控校验器；HOW: 指定 JSON 格式，捕获标准输出与进程退出码；WHY: 失败样例仅由代码分析，不能实际执行。
    result=$(bash "$runner_root/scripts/validate-$entry.sh" "$@" --format json) || code=$?
    # WHAT: 计入本次已执行用例；HOW: 对总数加一；WHY: 报告数量反映真实执行。
    ((count += 1))
    # WHAT: 同时核对退出码和证据；HOW: 以 jq 运行用例固定谓词；WHY: 只匹配退出码可能掩盖真正失败原因。
    if [[ "$code" == "$want" ]] && jq -e "$predicate" <<<"$result" >/dev/null; then
        # WHAT: 输出已通过的用例标识；HOW: 使用固定格式写标准输出；WHY: 可以追踪跨平台回归。
        printf 'PASS %s\n' "$name"
    # WHAT: 报告不匹配；HOW: 输出期待及实际状态和 JSON；WHY: 可复核用例而非静默忽略失败。
    else
        # WHAT: 累加失败用例；HOW: 增加失败数而不中断其他用例；WHY: 后续独立结果仍提供诊断价值。
        ((failures += 1))
        # WHAT: 输出实际失败证据；HOW: 给出退出码和脱敏校验报告；WHY: 可直接定位未达到的断言。
        printf 'FAIL %s (expected %s, got %s): %s\n' "$name" "$want" "$code" "$result" >&2
    # WHAT: 结束该次断言；HOW: 闭合判定分支；WHY: 下一个用例沿用累计状态。
    fi
    # WHAT: 结束结果断言；HOW: 闭合函数；WHY: 调用脚本由最终汇总统一决定退出码。
}

# WHAT: 检查必须保持的旧有格式；HOW: 比较已提取文本与黄金样例；WHY: Unicode 字符、编号、类型或 emoji 变化不能被重构引入。
expect_snapshot() {
    # WHAT: 记入一个兼容性用例；HOW: 在进入字节比较前增加计数；WHY: 失败的快照同样必须计数。
    ((count += 1))
    # WHAT: 核对文件字节；HOW: 使用 cmp 比对固定样例与标准输入；WHY: 不可见字符也参与检查。
    if cmp -s "$fixtures/valid/$1.txt" - <<<"$2"; then
        # WHAT: 输出已匹配的样例名；HOW: 将快照路径标识写入结果；WHY: 便于辨别哪项原行为受保护。
        printf 'PASS %s\n' "$1"
    # WHAT: 记录格式漂移；HOW: 将失败贡献到退出码；WHY: 不能因模块其他检查通过而忽略兼容性破坏。
    else
        # WHAT: 增加失败计数；HOW: 对累计值加一；WHY: 其他原始行为仍可一并检查。
        ((failures += 1))
        # WHAT: 提示不匹配的用例；HOW: 把稳定的快照名写到标准错误；WHY: 不需要在日志重复不可见前缀。
        printf 'FAIL %s (snapshot mismatch)\n' "$1" >&2
    # WHAT: 完成当前兼容性核对；HOW: 闭合结果分支；WHY: 每个快照分别出结论。
    fi
    # WHAT: 收束快照检查；HOW: 关闭函数作用域；WHY: 独立保留实际累计值供最终汇总。
}

# WHAT: 生成不会被执行的 Shell 夹具；HOW: 将受控解释器头拼接到文本样例；WHY: 负向样例不会以可执行脚本形式留在仓库。
materialize() {
    # WHAT: 写入测试用标准解释器行和说明；HOW: 格式化 shebang 与对应的中文注释；WHY: 每个样例只改变它要测试的属性。
    printf '#!%s\n%s\n\n' "${3:-/usr/bin/env bash}" '# WHAT: 指定样例解释器；HOW: 用固定 shebang；WHY: 校验时可确定脚本方言。' >"$2"
    # WHAT: 附加正向或负向样例文本；HOW: 将数据文件字面复制到私有脚本；WHY: 不运行或展开样例层的命令。
    cat "$1" >>"$2"
    # WHAT: 结束夹具写入；HOW: 闭合函数；WHY: 外层只把已生成路径交给静态校验器。
}

# WHAT: 验证统一回复前缀；HOW: 提取原样代码标记内的内容并与快照比较；WHY: 首字符有不可见码点。
expect_snapshot reply-prefix "$(awk -F '`' '/每次面向用户的回复必须原样以/{print $2}' "$root/modules/reply/MODULE.md")"
# WHAT: 验证最终回复编号和标题；HOW: 抽取有序标题与黄金样例逐字节比较；WHY: 即使正文解释调整也不能合并或重排原有项目。
expect_snapshot output-headings "$(sed -nE 's/^([1-7]\. \*\*[^*]+\*\*).*/\1/p' "$root/modules/output/MODULE.md")"
# WHAT: 验证提交消息格式及映射；HOW: 收集模板与六种类型样例；WHY: 避免 emoji 或类型在迁移时改变。
expect_snapshot git-format "$(sed -nE '/^(<type>:|feat:|fix:|docs:|style:|refactor:|test:)/p' "$root/modules/git/MODULE.md")"
# WHAT: 校验框架自身与所有校验器；HOW: 严格扫描实际目录并核对各状态；WHY: 挂载权限或误识别不能只在小型夹具中漏掉。
expect_report framework-self 0 '.checks.structure=="passed" and .checks.contract=="passed" and .checks.dependencies=="passed" and .checks.shell_format=="passed" and .checks.shell_static=="passed" and .checks.comment_coverage=="passed"' all --target "$root" --strict

# WHAT: 搭建可用的单入口消费者；HOW: 将标准模板复制到含空格的私有路径；WHY: 验证模板本身能用且路径参数正确引用。
consumer="$scratch/consumer space"
# WHAT: 创建隔离的目标和脚本区域；HOW: 在私有根下建立两个空目录；WHY: 文档消费者与语言夹具不会互相影响。
mkdir -p "$consumer" "$scratch/shell"
# WHAT: 将入口模板作为实际 Skill 实例；HOW: 保持名称与同目录清单一致；WHY: 用真实契约而非手写替身验证新用户流程。
cp "$root/templates/SKILL.template.md" "$consumer/SKILL.md"
# WHAT: 保留一份初始声明并复制为有效清单；HOW: 从模板拷贝至实际文件名；WHY: 后续负向测试可独立恢复。
cp "$root/templates/skill-dependencies.template.yaml" "$consumer/skill-dependencies.yaml"
# WHAT: 校验消费者模板及其非默认扩展；HOW: 请求 code_review 并检查声明模块已启用；WHY: 依赖声明应能实际供其他 Skill 使用。
expect_report consumer-template 0 '.status=="passed" and .checks.structure=="passed" and .checks.dependencies=="passed" and (.load_order|index("general.code-review")!=null)' all --target "$consumer" --event code_review --strict
# WHAT: 验证默认只启用三个基础模块；HOW: 普通问答不给任务事件，并比较模块集合；WHY: 注册表扩充不能增加每轮上下文。
expect_report progressive-default 0 '.load_order|sort==["general.output","general.reply","general.security"]' dependencies --target "$consumer"
# WHAT: 校验强制事件和传递依赖；HOW: 请求 Skill 开发并比较注释与 Shell 的加载次序；WHY: 未声明的强制要求仍要继承且按依赖排序。
expect_report required-closure 0 '.load_order|(index("general.comment")<index("general.shell") and index("general.shell")<index("general.skill") and index("general.testing")!=null and index("general.document")==null)' dependencies --target "$consumer" --event skill_development
# WHAT: 验证消费者未选择的推荐能力不加载；HOW: 对模板传架构事件并检查模块缺席；WHY: 不应把所有目录定义当作每个消费者的能力。
expect_report undeclared-optional 0 '.load_order|index("general.architecture")==null' dependencies --target "$consumer" --event architecture_design

# WHAT: 创建合规 Bash 样例；HOW: 将合并、分段和映射的文案装配成静态输入；WHY: 同时防止注释内 Python 文案误判及错误执行。
materialize "$fixtures/valid/documented-shell.txt" "$scratch/shell/valid.sh"
# WHAT: 断言合规 Bash 的语言和格式通过；HOW: 运行严格 Shell 入口并核对实际检查；WHY: 只有关键工具全部运行才算正向通过。
expect_report valid-bash 0 '.checks.shell_language=="passed" and .checks.shell_static=="passed" and .checks.shell_format=="passed"' shell --target "$scratch/shell/valid.sh" --strict
# WHAT: 独立核对合规脚本逐行覆盖；HOW: 检查 coverage 通过且 semantics 保留未验证；WHY: 机器不能冒称核验了注释含义。
expect_report comment-shapes 0 '.checks.comment_coverage=="passed" and .checks.comment_semantics=="not_verified"' comments --target "$scratch/shell/valid.sh"
# WHAT: 生成 POSIX Shell 变体；HOW: 同样的可移植语句使用明确的系统 sh；WHY: 验证默认 Bash 之外的受支持方言。
materialize "$fixtures/valid/documented-shell.txt" "$scratch/shell/posix.sh" /bin/sh
# WHAT: 核对 POSIX 语法与语言分析；HOW: 对独立文件运行严格入口；WHY: 不应用 Bash 专有判断误报通用 sh。
expect_report valid-posix 0 '.checks.shell_syntax=="passed" and .checks.shell_language=="passed"' shell --target "$scratch/shell/posix.sh" --strict

# WHAT: 遍历禁止解释器和写入的不同表示；HOW: 逐个生成非执行夹具再检查 DG-003；WHY: 内嵌、延迟处理、文件遍历及重定向都不能绕过语言约束。
for example in python-inline wrapped-command find-command trap-command write-script; do
    # WHAT: 将不合规数据装配成待检查文件；HOW: 从文本样例物化对应 Shell 路径；WHY: 仓库不会暴露可执行的非合规脚本。
    materialize "$fixtures/invalid/$example.txt" "$scratch/shell/$example.sh"
    # WHAT: 确认真实的语言拒绝；HOW: 结合退出码和违规规则断言；WHY: 其他静态告警不能替代这条验收。
    expect_report "$example" 1 '.checks.shell_language=="failed" and any(.violations[];.rule_id=="DG-003" and .line>0)' shell --target "$scratch/shell/$example.sh" --strict
    # WHAT: 结束一个语言夹具；HOW: 进入下一循环项；WHY: 各包装形式独立提供回归证据。
done
# WHAT: 创建一个无内容的禁用后缀标记；HOW: 用 touch 生成空文件而不生成任何解释器代码；WHY: 验证扩展名检查不依赖内容或执行位。
touch "$scratch/shell/extension-only.py"
# WHAT: 确认禁用扩展标记被识别；HOW: 静态检查该零字节文件；WHY: 后续测试不会运行它。
expect_report forbidden-extension 1 'any(.violations[];.rule_id=="DG-003")' shell --target "$scratch/shell/extension-only.py"
# WHAT: 模拟隐藏真实解释器的未知扩展名；HOW: 仅写入禁用 shebang 和普通换行；WHY: 语言判定不能只依赖文件名。
printf '%s\n' '#!/usr/bin/env python3' >"$scratch/shell/disguised.dat"
# WHAT: 识别伪装脚本；HOW: 指定该数据文件并断言 DG-003；WHY: 没有扩展名或执行权限也不得绕过。
expect_report forbidden-shebang 1 'any(.violations[];.rule_id=="DG-003")' shell --target "$scratch/shell/disguised.dat"
# WHAT: 准备没有解释器头的可执行文件标记；HOW: 创建普通文件并设置执行位；WHY: 验证权限探测不依赖扩展名。
touch "$scratch/shell/executable"
# WHAT: 只在私有样例上设置用户执行位；HOW: 用 chmod u+x 保留其余权限；WHY: 不创建实际自动化代码也能测试分类。
chmod u+x "$scratch/shell/executable"
# WHAT: 断言执行位触发语言检查；HOW: 校验没有 shebang 的标记；WHY: 无扩展名的自动化也需要明确解释器。
expect_report executable-without-shebang 1 '.checks.shell_language=="failed" and any(.violations[];.rule_id=="DG-003")' shell --target "$scratch/shell/executable"

# WHAT: 验证注释漏行、缺维度和伪注释；HOW: 依次装配文本夹具并查看覆盖错误；WHY: 仅按行搜索哈希或关键词会漏报。
for example in missing-line missing-dimension false-comment; do
    # WHAT: 实例化当前注释反例；HOW: 仍用合法 Bash shebang；WHY: 不应由脚本语言问题替代注释检测。
    materialize "$fixtures/invalid/$example.txt" "$scratch/shell/$example.sh"
    # WHAT: 断言实际的覆盖错误；HOW: 检查语法通过且存在缺少逐行说明的规则号；WHY: 排除错误解析造成的碰巧失败。
    expect_report "$example" 1 '.checks.shell_syntax=="passed" and .checks.comment_coverage=="failed" and any(.violations[];.rule_id=="DG-004")' comments --target "$scratch/shell/$example.sh"
    # WHAT: 将缺少维度与缺解释分别验证；HOW: 只有维度反例还须出现 DG-005；WHY: 防止三维中文检查回退为存在性判断。
    if [[ "$example" == missing-dimension ]]; then
        # WHAT: 核对三维标签规则；HOW: 断言明确的 DG-005；WHY: 用户可区分漏项与整行缺失。
        expect_report comment-dimensions 1 'any(.violations[];.rule_id=="DG-005")' comments --target "$scratch/shell/$example.sh"
    # WHAT: 结束维度专项断言；HOW: 闭合案例分支；WHY: 其他缺行案例不用重复调用。
    fi
    # WHAT: 收束本次注释样例；HOW: 继续下一个文件；WHY: 保持用例互相独立。
done
# WHAT: 生成不能解析的 Bash 样例；HOW: 装配缺终止符的文本；WHY: 必须有可复现的语法拒绝。
materialize "$fixtures/invalid/bad-syntax.txt" "$scratch/shell/bad-syntax.sh"
# WHAT: 确认真正的语法失败；HOW: 检查 syntax=failed 且语言阶段未执行；WHY: 不能把解析失败称作语言安全通过。
expect_report shell-syntax 1 '.checks.shell_syntax=="failed" and .checks.shell_language=="blocked"' shell --target "$scratch/shell/bad-syntax.sh"
# WHAT: 生成 Bash 四以上的特性样例；HOW: 用关联数组声明作为探针；WHY: Linux 的新 Bash 同样需要兼容性门禁。
materialize "$fixtures/invalid/new-bash.txt" "$scratch/shell/new-bash.sh"
# WHAT: 确认识别 Bash 三点二不支持的特性；HOW: 检查真实 AST 对应的违规及语言状态；WHY: bash -n 不能单独发现所有内建兼容问题。
expect_report bash-compatibility 1 '.checks.shell_language=="failed" and any(.violations[];.line==5 and .rule_id=="DG-007")' shell --target "$scratch/shell/new-bash.sh"

# WHAT: 让消费者尝试关闭强制校验；HOW: 在临时声明中置允许覆盖；WHY: 验证框架不受低优先级配置影响。
yq -i '.policy.allow_required_override=true' "$consumer/skill-dependencies.yaml"
# WHAT: 验证覆盖策略被拒绝；HOW: 断言 DG-009 与失败码；WHY: 单项依赖解析也不能绕过全局规范。
expect_report no-required-override 1 'any(.violations[];.rule_id=="DG-009")' dependencies --target "$consumer"
# WHAT: 尝试用 YAML 重复定义覆盖原值；HOW: 在私有清单的现有 policy 下追加同名键；WHY: 能覆盖键的解析器不能偷偷选一个配置继续。
printf '  allow_required_override: false\n' >>"$consumer/skill-dependencies.yaml"
# WHAT: 拒绝有歧义的重复键；HOW: 要求契约报错而非取最后一个值；WHY: 低优先级消费者不得伪装成已校验。
expect_report duplicate-policy-key 3 '.checks.dependencies=="failed" and any(.violations[];.rule_id=="CONTRACT")' dependencies --target "$consumer"
# WHAT: 构造客户端的版本冲突；HOW: 用模板恢复声明并换成更高版本范围；WHY: 不兼容与声明格式应有不同结果。
yq '.framework.version="^2.0.0"' "$root/templates/skill-dependencies.template.yaml" >"$consumer/skill-dependencies.yaml"
# WHAT: 校验版本不兼容退出值；HOW: 确认码五及空加载计划；WHY: 调用方不能继续使用半份依赖。
expect_report incompatible-version 5 '.checks.dependencies=="failed" and .load_order==[]' dependencies --target "$consumer"
# WHAT: 写入不存在的模块 ID；HOW: 在初始版本的清单内替换扩展名；WHY: 悬空依赖应与版本冲突区分。
yq '.modules[0].id="general.nonexistent"' "$root/templates/skill-dependencies.template.yaml" >"$consumer/skill-dependencies.yaml"
# WHAT: 确认未知模块的失败类型；HOW: 断言退出码四；WHY: 不能悄悄丢弃消费者声明。
expect_report missing-module 4 '.checks.dependencies=="failed" and .load_order==[]' dependencies --target "$consumer"
# WHAT: 恢复消费者初始声明；HOW: 重新复制标准模板；WHY: 后续负向实验只隔离预期变化。
cp "$root/templates/skill-dependencies.template.yaml" "$consumer/skill-dependencies.yaml"
# WHAT: 将公共模块复制到消费者作为影子定义；HOW: 在隔离目录放相同 ID 的临时 MODULE.md；WHY: 模拟正文级覆盖而不是清单配置冲突。
cp "$root/modules/reply/MODULE.md" "$consumer/MODULE.md"
# WHAT: 阻止同名模块覆盖；HOW: 断言 DG-009 并记录消费者文件；WHY: 公共规则应只有一个定义源。
expect_report no-module-shadow 1 'any(.violations[];.rule_id=="DG-009" and .file=="MODULE.md")' dependencies --target "$consumer"
# WHAT: 移除本次故意添加的临时影子；HOW: 只删除测试目录内已知文件；WHY: 余下用例需要干净消费者。
rm -- "$consumer/MODULE.md"

# WHAT: 在可写快照中修改注册表；HOW: 复制框架并将运行入口切到临时副本；WHY: 不影响实际安装文件或工作区。
runner_root="$scratch/framework"
# WHAT: 复制已知框架目录；HOW: 保留模块、版本和校验器相对布局；WHY: 依赖解析从真实入口定位，不通过环境注入伪造路径。
cp -R "$root" "$runner_root"
# WHAT: 创建环形依赖；HOW: 让 Go 入口依赖 API，而 API 依赖 Go；WHY: 未选择的模块仍不得形成循环。
yq -i '.modules."general.go".dependencies=["general.go-api"]' "$runner_root/registry/modules.yaml"
# WHAT: 断言依赖环的可定位失败；HOW: 检查码六并核对空计划；WHY: 环不等于悬空或版本错误。
expect_report circular-dependency 6 '.checks.dependencies=="failed" and .load_order==[]' dependencies --target "$consumer"
# WHAT: 构造试图弱化演进规则的索引；HOW: 恢复原图后把 Skill 开发模块改为推荐；WHY: 改动注册表也不能取消强制校验。
yq '.modules."general.skill".enforcement="recommended"' "$root/registry/modules.yaml" >"$runner_root/registry/modules.yaml"
# WHAT: 验证演进不得降低强制要求；HOW: 断言注册表失败且读取被阻塞；WHY: 防止工具把业务策略改成默认建议。
expect_report evolution-guard 3 '.checks.registry=="failed" and .checks.dependencies=="blocked"' dependencies --target "$consumer"
# WHAT: 构造多位数版本用于真实比较；HOW: 修改副本框架版本为一、十、零；WHY: 字符串比较会错误地将十排在二之前。
yq '.framework_version="1.10.0"' "$root/registry/modules.yaml" >"$runner_root/registry/modules.yaml"
# WHAT: 与临时注册表同步版本文件；HOW: 将同一测试版本写入副本；WHY: 排除元数据漂移造成的非预期失败。
printf '%s\n' '1.10.0' >"$runner_root/VERSION"
# WHAT: 设置闭区间和开区间组合；HOW: 在声明里使用大于等于一点二，小于二；WHY: 覆盖比较器的数字顺序。
yq '.framework.version=">=1.2.0 <2.0.0"' "$root/templates/skill-dependencies.template.yaml" >"$consumer/skill-dependencies.yaml"
# WHAT: 确认一点十的次版本在期望范围内；HOW: 运行依赖校验并断言通过；WHY: 防止以文本大小计算 SemVer。
expect_report numeric-semver 0 '.framework_version=="1.10.0" and .checks.dependencies=="passed"' dependencies --target "$consumer"
# WHAT: 篡改单个模块的必填段落；HOW: 只将副本 reply 文档的 Outputs 标题改字；WHY: 数字版本通过不等于接口协议完整。
sed 's/^## Outputs$/## Missing/' "$root/modules/reply/MODULE.md" >"$runner_root/modules/reply/MODULE.md"
# WHAT: 断言章节缺失的错误位置；HOW: 用纯契约入口校验并查违规路径；WHY: 校验器应区分协议与依赖冲突。
expect_report invalid-contract 3 '.checks.contract=="failed" and any(.violations[];.file=="modules/reply/MODULE.md")' contract --target "$runner_root"
# WHAT: 模拟缺少框架注册中心；HOW: 只移开当前私有副本的索引文件；WHY: 消费者找不到公共框架时应该清楚报阻塞。
mv -- "$runner_root/registry/modules.yaml" "$runner_root/registry/unavailable.yaml"
# WHAT: 明确验证缺框架不放行；HOW: 断言退出四且依赖阶段被阻塞；WHY: 不生成假的成功顺序。
expect_report framework-missing 4 '.checks.registry=="failed" and .checks.dependencies=="blocked"' dependencies --target "$consumer"

# WHAT: 汇报实际测试总数及失败数；HOW: 输出累计计数和当前 Bash 版本；WHY: macOS 和 Linux 结果有可追溯的平台信息。
printf 'cases=%d failures=%d bash=%s\n' "$count" "$failures" "$BASH_VERSION"
# WHAT: 把回归结论交给调用者；HOW: 最后一个算术判断仅在零失败时为真；WHY: 非零失败数必须阻塞 CI 或交付。
((failures == 0))
