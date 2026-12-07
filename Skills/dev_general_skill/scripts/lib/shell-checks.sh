#!/usr/bin/env bash
# WHAT: 固定 Shell 校验库的解释器；HOW: 从 env 查找 Bash；WHY: 库与校验入口使用相同的兼容下限。
# 运行状态由 common.sh 及本文件的调度函数初始化。
# shellcheck disable=SC2154

# WHAT: 识别应检查的脚本；HOW: 同时读取扩展名、可执行位和首行解释器；WHY: 不能靠改后缀逃避语言门禁。
dg_script_kind() {
    # WHAT: 归一文件名并取得首行特征；HOW: 使用 C locale 转小写且限制读入的字节数；WHY: 不因二进制资源体积或后缀大小写漏检。
    local file=$1 name first executable
    # WHAT: 获取小写文件名；HOW: 只处理路径最后一段；WHY: 目录名称不决定脚本语言。
    name=$(printf '%s' "${file##*/}" | LC_ALL=C tr '[:upper:]' '[:lower:]') || return 1
    # WHAT: 检查禁止的自动化脚本扩展；HOW: 对已知解释型脚本直接分类；WHY: 即使没有 shebang 或执行位也不允许。
    case "$name" in
        # WHAT: 返回非 Shell 脚本类别；HOW: 匹配常见解释器和脚本资源后缀；WHY: 只允许受控的 Shell 自动化实现。
        *.py | *.pyw | *.rb | *.pl | *.pm | *.js | *.mjs | *.cjs | *.ts | *.tsx | *.lua | *.php | *.ps1 | *.bat | *.cmd | *.fish | *.awk)
            # WHAT: 报告禁止的脚本类别；HOW: 用固定字面值输出；WHY: 是否有执行位或解释器不改变后缀违规。
            printf '%s\n' prohibited
            # WHAT: 跳过其他解释器探测；HOW: 立即返回已知分类；WHY: 不再读取已判定的自动化文件内容。
            return
            # WHAT: 限定此分支的范围；HOW: 终止已判定的 case 项；WHY: 其他文件才会继续走首行检查。
            ;;
            # WHAT: 结束后缀预筛；HOW: 闭合 case；WHY: 没命中的文件仍检查真实解释器。
    esac
    # WHAT: 读取固定长度的首行样本；HOW: 截取前二百五十六字节并只输出 shebang；WHY: 不把图片、二进制或余下行当作命令。
    first=$(LC_ALL=C head -c 256 "$file" | LC_ALL=C awk 'NR==1&&/^#!/ {print}') || return 1
    # WHAT: 解析可接受的解释器；HOW: 精确匹配有文档支持的 shebang；WHY: 不接受 env -S 或附带的任意解释器选项。
    case "$first" in
        # WHAT: 分类常规 Bash；HOW: 要求使用从 PATH 选择的标准行；WHY: 统一兼容约定。
        '#!/usr/bin/env bash') printf '%s\n' bash ;;
        # WHAT: 分类 POSIX Shell；HOW: 接受系统 sh 或 env sh；WHY: 短小跨平台脚本可不依赖 Bash。
        '#!/bin/sh' | '#!/usr/bin/env sh') printf '%s\n' posix ;;
        # WHAT: 分类显式 Zsh；HOW: 识别兼容约定；WHY: 能报告此方言尚缺严格 AST 校验而非误判 Bash。
        '#!/bin/zsh' | '#!/usr/bin/env zsh') printf '%s\n' zsh ;;
        # WHAT: 拒绝其他 shebang；HOW: 任何非空且不在白名单的解释器都返回 prohibited；WHY: 改名不会绕过解释器检查。
        '#!'*) printf '%s\n' prohibited ;;
        # WHAT: 处理未显式指定解释器的文件；HOW: 根据后缀和可执行位区分缺头与普通资源；WHY: Markdown、夹具数据及静态资源不扫描为代码。
        *)
            # WHAT: 读取实际可执行位；HOW: 通过 find 匹配任一执行位并检查命令退出码；WHY: Linux 挂载上的 -x 可能误报，权限检查失败也不能静默略过。
            executable=$(find "$file" -type f \( -perm -100 -o -perm -010 -o -perm -001 \) -print) || return 1
            # WHAT: 检查缺失 shebang 的可疑文件；HOW: 匹配脚本后缀或读取文件的实际执行位；WHY: Linux 挂载下的 -x 可能与文件权限位不一致。
            if [[ "$name" == *.sh || "$name" == *.bash || "$name" == *.zsh || -n "$executable" ]]; then
                # WHAT: 标记缺少受支持解释器；HOW: 返回 no_shebang 分类；WHY: 报告可确定的语言错误。
                printf '%s\n' no_shebang
            # WHAT: 将常规资源留在脚本校验范围之外；HOW: 其他文件标为 resource；WHY: 不误判普通文档中的禁用命令示例。
            else
                # WHAT: 输出非脚本类别；HOW: 一行固定字符串；WHY: 调用者可以跳过而非声称检查过代码。
                printf '%s\n' resource
            # WHAT: 结束首行缺失分支；HOW: 闭合可疑文件判断；WHY: 当前文件得到唯一类别。
            fi
            # WHAT: 完成默认分类；HOW: 终止 case 分支；WHY: 不向后叠加不相关类别。
            ;;
            # WHAT: 结束解释器列表；HOW: 闭合 case；WHY: 所有输入都得到可解释的分类。
    esac
    # WHAT: 收束脚本分类；HOW: 关闭函数；WHY: 之后只审查已识别的 Shell 文件。
}

# 保留 jq 表达式中的字面 $，不要从环境替换。
# shellcheck disable=SC2016
# WHAT: 核查命令 AST 中的实际解释器和兼容性；HOW: 解析静态命令词、常见委派及字面 Shell 片段；WHY: 文档或打印文本中的关键词不算执行。
dg_check_calls() {
    # WHAT: 准备语法树查询及递归参数；HOW: 保留文件名、方言和外层代码所在行；WHY: 内嵌片段的相对行号不能冒充文件行号。
    local file=$1 dialect=$2 ast=$3 origin=${4:-} depth=${5:-0} filter calls entry line kind nested rc=0
    # WHAT: 限制分析嵌套层数；HOW: 超过十二层直接报违规；WHY: 不可信输入不能无限递归消耗校验资源。
    if ((depth > 12)); then
        # WHAT: 报告难以静态核对的嵌套；HOW: 以外层代码行定位；WHY: 必检内容不能静默跳过。
        dg_violate 1 DG-003 "$file" '内嵌 Shell 过深，请拆为独立受检脚本。' "$origin"
        # WHAT: 返回违规；HOW: 结束当前递归；WHY: 下一层未被验证。
        return 1
    # WHAT: 完成递归保护；HOW: 闭合深度分支；WHY: 合理的嵌套仍可解析。
    fi
    # WHAT: 从 AST 还原静态 Shell 词；HOW: 区分单引号、双引号、字面与动态展开；WHY: 引号拼接或反斜杠不能隐藏解释器。
    filter='def basename: split("/")|last; def lit: if .Type=="Lit" then .Value|gsub("\\\\(?<c>.)";.c) elif .Type=="SglQuoted" and (.Dollar!=true) then .Value elif .Type=="DblQuoted" and (.Dollar!=true) and all(.Parts[]?;.Type=="Lit") then [.Parts[]?.Value|gsub("\\\\(?<c>[\\\\\"$`])";.c)]|join("") else null end; def word: [.Parts[]?|lit] | if any(.[];.==null) then null else join("") end;'
    # WHAT: 识别自动化解释器和禁止后缀；HOW: 只对命令名或实际脚本文件的路径使用正则；WHY: 不匹配普通参数里的 Python 文案。
    filter+=' def foreign: test("^(python(w)?([0-9.]+)?|pypy([0-9.]+)?|node(js)?|deno|ruby([0-9.]+)?|perl([0-9.]+)?|php([0-9.]+)?|lua(jit)?([0-9.]+)?|pwsh|powershell|bun|tsx|ts-node|fish|uvx|npx|bunx|pipx|expect|osascript)$";"i"); def ext: test("\\.(pyw?|rb|pl|pm|[cm]?js|tsx?|lua|php|ps1|bat|cmd|fish|awk)$";"i");'
    # WHAT: 解析常见委派器的前置选项；HOW: 按需要参数的选项和普通开关逐个剥离；WHY: 只审查最终会被执行的命令词。
    filter+=' def skip($valued;$env): .[0] as $first | if length==0 or $first==null then . elif $first=="--" then .[1:] elif ($valued|index($first))!=null then .[2:]|skip($valued;$env) elif ($first|startswith("-")) or ($env and ($first|test("^[a-zA-Z_][a-zA-Z0-9_]*="))) then .[1:]|skip($valued;$env) else . end;'
    # WHAT: 识别直接调用、环境包装及受限动态执行；HOW: 对常见包装解包，对不可静态核实的分发拒绝；WHY: 未知命令不是借用任意非 Shell 解释器的通行证。
    filter+=' def classify($depth): if $depth>16 then {kind:"dynamic"} elif length==0 then empty elif .[0]==null then {kind:"dynamic"} else (.[0]|basename) as $cmd | .[1:] as $a | if ($cmd|foreign or ext) or ($cmd=="npm" and $a[0]=="exec") or (($cmd=="pnpm" or $cmd=="yarn") and $a[0]=="dlx") or (($cmd|test("^(uv|poetry|pipenv)$")) and any($a[]; .=="run" or .=="exec" or .=="tool")) then {kind:"foreign"}'
    # WHAT: 区分仅查询的命令及真正的委派；HOW: 跳过 command -v/-V，并识别环境拆分、提权与批量执行；WHY: 合法的工具探测不当作执行。
    filter+=' elif $cmd=="command" and ($a[0]=="-v" or $a[0]=="-V") then empty elif $cmd=="env" and any($a[]; type=="string" and (startswith("-S") or startswith("--split-string"))) then {kind:"dynamic"} elif (["env","exec","builtin","command","sudo","nohup","nice","xargs","timeout"]|index($cmd))!=null then ($a|skip((if $cmd=="env" then ["-u","--unset","-C","--chdir"] elif $cmd=="exec" then ["-a"] elif $cmd=="sudo" then ["-u","-g","-p","-C"] elif $cmd=="nice" then ["-n"] elif $cmd=="xargs" then ["-n","-P","-I","-R","-L","-s","-a","-d"] elif $cmd=="timeout" then ["-k","-s","--kill-after","--signal"] else [] end); $cmd=="env") | if $cmd=="timeout" then .[1:] else . end | classify($depth+1))'
    # WHAT: 检查 find 的 exec 操作和 Shell 二次解释；HOW: 提取 find 执行的第一个参数或 shell 的静态 -c；WHY: 不能通过批处理或 Bash 间接传给其他解释器。
    filter+=' elif $cmd=="find" then ($a|to_entries[]|select(.value=="-exec" or .value=="-execdir" or .value=="-ok" or .value=="-okdir") | .key as $i | ($a[$i+1:] | .[:(index(";")//index("+")//length)]) | classify($depth+1)) elif $cmd=="eval" or $cmd=="alias" then {kind:"dynamic"}'
    # WHAT: 审查退出或信号处理器；HOW: 将 trap 的字面处理器当作片段再解析；WHY: 延迟执行的输入同样不能绕过语言门禁。
    filter+=' elif $cmd=="trap" then (if ($a|length)==0 or $a[0]=="-" or $a[0]=="-l" or $a[0]=="-p" then empty elif $a[0]==null then {kind:"dynamic"} else {kind:"inline",script:$a[0],dialect:(if $bash then "bash" else "posix" end)} end)'
    # WHAT: 解析已知 Shell 的代码入口；HOW: 区分版本、脚本文件、静态 -c 和动态标准输入；WHY: 后两种读取方式不能在没有证据时通过。
    filter+=' elif (["bash","sh","zsh"]|index($cmd))!=null then if $a[0]=="--version" or $a[0]=="--help" then empty else ([range(0; $a|length) | select(. as $i | ($a[$i]|type=="string" and test("^-[A-Za-z]*c[A-Za-z]*$")) and all($a[:$i][]; type=="string" and startswith("-")))][0] // null) as $c | if $c!=null then if ($a[$c+1]|type)=="string" then {kind:"inline",script:$a[$c+1],dialect:(if $cmd=="sh" then "posix" elif $cmd=="zsh" then "zsh" else "bash" end)} else {kind:"dynamic"} end else ($a|skip(["-O","+O","-o","+o","--rcfile","--init-file"]; false)) as $operand | if ($operand|length)==0 or $operand[0]=="-" then {kind:"dynamic"} elif ($operand[0]|type=="string" and ext) then {kind:"foreign"} else empty end end end'
    # WHAT: 安全处理 source 和较新内建；HOW: 识别非 Shell 源文件及 Bash 4 才引入的常见命令；WHY: 语言和兼容性是不同类型的诊断。
    filter+=' elif ($cmd=="source" or $cmd==".") and any($a[:1][]; type=="string" and ext) then {kind:"foreign"} elif $bash and (["mapfile","readarray","coproc"]|index($cmd))!=null then {kind:"compat"} else empty end end;'
    # WHAT: 遍历语法节点并记录具体位置；HOW: 查询调用、特性与重定向的 AST 节点；WHY: 注释、字符串和业已授权的业务测试不误判。
    filter+=' def suffix: if .Type=="DblQuoted" and .Parts[-1]!=null then .Parts[-1]|lit else lit end; .. | objects | . as $n | if .Type=="CallExpr" and ((.Args//[])|length)>0 then ([.Args[]|word]|classify(0)) + {line:$n.Pos.Line} elif $bash and .Type=="DeclClause" and any(.Args[]?; .Value != null and (.Value|word|type=="string" and test("^[+-][A-Za-z]*[An]"))) then {kind:"compat",line:.Pos.Line} elif $bash and ((.Type=="BinaryCmd" and .Op==13) or .Type=="CoprocClause" or (.Type=="ParamExp" and ((.Exp.Op//0)>=80 and (.Exp.Op//0)<=83)) or (.Type=="UnaryTest" and .Op==110)) then {kind:"compat",line:.Pos.Line} elif has("OpPos") and has("Word") and (["54","56","64","65"]|index($n.Op|tostring))!=null and (.Word.Parts[-1]|suffix|type=="string" and ext) then {kind:"foreign",line:.Pos.Line} else empty end'
    # WHAT: 查询不执行代码的语法树；HOW: 以 JSON 提供 AST、用已知表达式求违规列表；WHY: 动态执行不会在验证过程中发生。
    calls=$(jq -c --argjson bash "$([[ "$dialect" == bash ]] && printf true || printf false)" "$filter" <<<"$ast") || bootstrap_error '无法分析 Shell 语法树'
    # WHAT: 处理每个实际命令问题；HOW: 逐行消费 JSON 并递归检查已知 -c；WHY: 集中记录语言与兼容性错误。
    while IFS= read -r entry; do
        # WHAT: 略过空发现列表；HOW: 检查读到的行是否为空；WHY: 无问题的语法树不产生诊断。
        [[ -n "$entry" ]] || continue
        # WHAT: 获取触发解析的文件行；HOW: 递归时沿用外层行号，原文件取 AST 行；WHY: 定位能跳转到实际脚本。
        line=${origin:-$(jq -er '.line' <<<"$entry")}
        # WHAT: 读取归类；HOW: 从记录中提取 kind；WHY: 按规则编号产生准确报告。
        kind=$(jq -er '.kind' <<<"$entry") || bootstrap_error '无法提取命令类别'
        # WHAT: 分派静态语言问题；HOW: 为禁止解释器、动态输入和兼容性提供独立消息；WHY: 让修复者知道应如何重构。
        case "$kind" in
            # WHAT: 指出非 Shell 自动化执行；HOW: 在语法位置记录 DG-003；WHY: 文件中出现关键词不等于该诊断。
            foreign) dg_violate 1 DG-003 "$file" '发现禁止的非 Shell 解释器、脚本或自动化包装。' "$line" ;;
            # WHAT: 拒绝不可核实的二次执行；HOW: 把 eval、动态命令或脚本标准输入定位到调用；WHY: 不能证明其只运行受控 Shell。
            dynamic) dg_violate 1 DG-003 "$file" '动态执行不可验证，请使用显式命令或受检 Shell 文件。' "$line" ;;
            # WHAT: 指出 Bash 3.2 不支持的构造；HOW: 在实际调用或声明位置记录 DG-007；WHY: 平台工具链不能被静默升级。
            compat) dg_violate 1 DG-007 "$file" '使用了要求较新 Bash 的语法或内建。' "$line" ;;
            # WHAT: 审查 Shell -c 中的静态脚本；HOW: 用对应方言重新解析且绝不执行；WHY: 找到外层语法树看不到的命令。
            inline)
                # WHAT: 识别命令指定的片段方言；HOW: 读取已标准化的标识；WHY: 不用 Bash 规则误审 POSIX 脚本。
                local nested_dialect
                # WHAT: 取出片段方言；HOW: 从诊断记录读取；WHY: 它只会是受支持的固定枚举值。
                nested_dialect=$(jq -er '.dialect' <<<"$entry") || bootstrap_error '无法读取内嵌方言'
                # WHAT: 获取片段的 AST；HOW: 从 JSON 取文本供 shfmt 解析；WHY: 不使用 shell -c 运行不可信输入。
                if [[ "$nested_dialect" != zsh ]] && nested=$(jq -r '.script' <<<"$entry" | shfmt -ln="$nested_dialect" -tojson 2>/dev/null); then
                    # WHAT: 递归审查片段内命令；HOW: 保留外层定位并递增深度；WHY: 同一语言约束应用在任意静态嵌套层。
                    dg_check_calls "$file" "$nested_dialect" "$nested" "$line" "$((depth + 1))" || rc=1
                    # WHAT: 结束已处理的片段；HOW: 跳到下一条记录；WHY: 合法静态嵌套本身不算违规。
                    continue
                # WHAT: 结束片段解析判定；HOW: 闭合条件；WHY: 下面只处理无法解析的内容。
                fi
                # WHAT: 报告片段无法核验；HOW: 使用外层命令行及语法规则编号；WHY: 裸 Shell -c 不应绕过语法验证。
                dg_violate 1 DG-007 "$file" '内嵌 Shell 片段的语法或方言不可校验。' "$line"
                # WHAT: 完成内嵌错误分支；HOW: 终止当前 case 项；WHY: 将错误计入当前脚本的校验状态。
                ;;
                # WHAT: 结束命令类别分派；HOW: 闭合 case；WHY: 任一实际违规都由后续退出状态保留。
        esac
        # WHAT: 标记当前脚本语言检查失败；HOW: 记录本次返回值；WHY: 最后一条成功检查不能抹去较早的失败。
        rc=1
        # WHAT: 从 AST 发现列表读入；HOW: 通过 here-string 保持循环在当前 Shell；WHY: 返回值准确包含全部命令结果。
    done <<<"$calls"
    # WHAT: 返回命令检查结果；HOW: 使用累积状态；WHY: 上层可以单独报告 shell_language。
    return "$rc"
    # WHAT: 结束命令语言检查；HOW: 闭合函数；WHY: 注释验证复用语法树而不是重解释命令。
}

# 注释表达式中的 $ 和字段由 jq/awk 解析。
# shellcheck disable=SC2016
# WHAT: 核对逐行注释；HOW: 用 AST 识别真实注释再用 awk 对物理行建立覆盖；WHY: 引号和 Here Document 里的伪注释不计。
dg_comment_file() {
    # WHAT: 准备评论类型及诊断变量；HOW: 使用当前文件、已解析 AST 和独立结果变量；WHY: 语法失败不能误报注释覆盖。
    local file=$1 ast=$2 filter markers="$dg_tmp/comment-lines" violations line code rc=0
    # WHAT: 判定三维中文说明格式；HOW: 分别对 WHAT、HOW、WHY 匹配中文字符并允许中英文分号；WHY: 任一维度空白或只有标记都不合格。
    filter='def han: type=="string" and test("\\p{Han}"); def combined: [capture("^(?:L(?<offset>[1-9][0-9]*)\\s+)?WHAT:\\s*(?<what>.+?)\\s*[；;]\\s*HOW:\\s*(?<how>.+?)\\s*[；;]\\s*WHY:\\s*(?<why>.+)$")][0] | select(.what|han) | select(.how|han) | select(.why|han);'
    # WHAT: 把 AST 注释按结构归类；HOW: 区分合并型、映射型、分项及普通注释；WHY: 覆盖算法只需处理小型行号记录。
    filter+=' [..|objects|select(has("Hash") and has("Text"))|[.Hash.Line,(.Text|sub("^\\s+";"")|. as $t | ([combined][0]) as $c | if $c.offset then "L"+$c.offset elif $c then "combined" elif ($t|test("^(WHAT|HOW|WHY):.*\\p{Han}")) and (($t|test("(HOW|WHY):"))|not) and ($t|startswith("WHAT:")) then "WHAT" elif ($t|test("^HOW:.*\\p{Han}")) and (($t|contains("WHY:"))|not) then "HOW" elif ($t|test("^WHY:.*\\p{Han}")) then "WHY" elif ($t|test("^(L[0-9]+\\s+)?(WHAT|HOW|WHY):")) then "invalid" else "comment" end)]] | unique[] | @tsv'
    # WHAT: 汇总 AST 识别出的真实注释行；HOW: 只传给覆盖扫描受控行号与类别；WHY: 多行字面内容不能伪造关联。
    jq -r "$filter" <<<"$ast" >"$markers" || bootstrap_error '无法读取 Shell 注释'
    # L1 WHAT: 启动物理行扫描；HOW: 让 awk 分别读标记文件和源文件；WHY: macOS awk 不接受用赋值传入多行文本。
    # L2 WHAT: 将每个 AST 标记索引到物理行；HOW: 仅从第一个输入按字段读取行号与类型；WHY: 第二个输入无需自行判断 Shell 引号。
    # L3 WHAT: 存储源行及真实独立注释；HOW: 用 FNR 保存源文件行号，前缀无代码才记注释；WHY: 行尾注释和 Here Document 文本不能替代注释块。
    # L4 WHAT: 核对第一行解释器说明；HOW: 检查第二行属于合并型注释；WHY: 不能在 shebang 前写其他行。
    # L5 WHAT: 读取连续的相对映射注释块；HOW: 从首个 L 编号收集到下一逻辑部分；WHY: 多行内容不能插入真正的 Shell 注释。
    # L6 WHAT: 对照映射目标；HOW: 以块尾为基准核对顺序、范围、空行和重复；WHY: 无效映射不能伪造对任意代码的覆盖。
    # L7 WHAT: 发现特意声明但缺少维度的注释；HOW: 依据 invalid 类别定位；WHY: 不把格式错误降格为普通备注。
    # L8 WHAT: 为每个非空代码行要求独立覆盖；HOW: 接受映射、紧邻合并块或三段块，并排除解释器注释复用；WHY: 同一注释不能替下一行解释。
    violations=$(awk '
        FILENAME==ARGV[1] { tag[$1]=$2; next }
        { total=FNR; source[FNR]=$0; if($0~/^[[:blank:]]*#/ && FNR in tag) note[FNR]=tag[FNR] }
        END { if(source[1]~/^#!/ && note[2]!="combined") print "1 DG-005"
            for(i=2;i<=total;i++) if(note[i]~/^L[0-9]+$/) { start=i; last=0; while(note[i]~/^L[0-9]+$/) i++
                for(j=start;j<i;j++){ offset=substr(note[j],2)+0; k=i+offset-1; if(offset<=last || k>total || source[k]!~/[^[:space:]]/ || note[k]!="" || covered[k]) print j,"DG-005"; else covered[k]=1; last=offset } i-- }
            for(i=2;i<=total;i++) if(note[i]=="invalid") print i,"DG-005"
            for(i=2;i<=total;i++) if(source[i]~/[^[:space:]]/ && note[i]=="" && !covered[i] && !(i>3 && note[i-1]=="combined") && !(note[i-3]=="WHAT" && note[i-2]=="HOW" && note[i-1]=="WHY")) print i,"DG-004" }' "$markers" "$file") || bootstrap_error '无法计算注释覆盖'
    # WHAT: 转换覆盖问题为标准诊断；HOW: 按行号及规则逐条记录；WHY: 用户不需要从格式差分反推注释错误。
    while read -r line code; do
        # WHAT: 忽略空发现结果；HOW: 检查行号非空；WHY: 无违规时不生成空路径消息。
        [[ -n "$line" ]] || continue
        # WHAT: 区分格式或映射错误与漏覆盖；HOW: 通过规则号选择简短说明；WHY: 对应修复手段不同。
        if [[ "$code" == DG-005 ]]; then
            # WHAT: 报告三维说明不合格；HOW: 用实际或 shebang 行定位；WHY: 需要补齐中文维度或修正行号映射。
            dg_violate 1 "$code" "$file" 'Shebang、WHAT/HOW/WHY 格式或多行映射不符合规范。' "$line"
        # WHAT: 处理未被有效注释覆盖的代码；HOW: 使用漏覆盖诊断；WHY: 功能可运行不等于符合逐行要求。
        else
            # WHAT: 报告缺少逐行说明；HOW: 指向未覆盖代码行；WHY: 可直接补充紧邻注释或映射。
            dg_violate 1 "$code" "$file" '此非空代码行缺少有效的逐行注释。' "$line"
        # WHAT: 完成问题分类；HOW: 闭合条件；WHY: 所有记录纳入同一个检查结果。
        fi
        # WHAT: 保存当前脚本注释失败；HOW: 将返回状态置一；WHY: 报告全部违规后仍返回失败。
        rc=1
        # WHAT: 将 awk 结果交给 Bash 状态循环；HOW: 读取 here-string；WHY: 变量更新不会丢在子进程。
    done <<<"$violations"
    # WHAT: 返回注释覆盖结果；HOW: 使用累积退出值；WHY: 独立语义复核不能由此假定通过。
    return "$rc"
    # WHAT: 结束覆盖扫描；HOW: 闭合函数；WHY: 调度器另行记录 comment_semantics。
}

# WHAT: 核对单个脚本的语法、语言、注释和静态格式；HOW: 共用一次 AST 并分别记录可执行检查；WHY: 错误不会遮蔽独立检查的证据。
dg_shell_one() {
    # WHAT: 保存文件、方言与分析状态；HOW: 定义局部值并使用调用者的聚合状态；WHY: 同一文件无需重复读取语法树。
    local file=$1 dialect=$2 ast findings line code level tool_rc=0
    # WHAT: 统计实际脚本数；HOW: 只在识别为 Shell 时递增；WHY: Markdown-only 包应标记检查不适用。
    ((scripts += 1))
    # WHAT: 安排必须用到的解析器；HOW: 检查 shfmt 命令与方言支持；WHY: 不能把未知语法当作 Bash 通过。
    if [[ "$dialect" == zsh ]] || ! command -v shfmt >/dev/null; then
        # WHAT: 报告缺少所需 AST 工具；HOW: 给出工具退出码与脚本定位；WHY: 不提供有歧义的语法或注释判定。
        dg_violate 7 TOOL "$file" "缺少 $dialect 的静态解析器（Bash/POSIX 需要 shfmt）。"
        # WHAT: 标记依赖解析的检查停在工具门禁；HOW: 将该批检查的 blocked 标志置一；WHY: 已检查的个别文件不代表整批通过。
        parser_blocked=1
        # WHAT: 停止本文件的 AST 工作；HOW: 回到文件遍历；WHY: 其他文件可能仍可校验。
        return
    # WHAT: 完成方言检查；HOW: 闭合条件；WHY: 下面可以安全调用合适的 Shell 语法检查。
    fi
    # WHAT: 同时执行实际解释器的无执行语法检查和 AST 解析；HOW: 按 Bash 或 POSIX 选择 -n，然后用 shfmt 产出树；WHY: 独立解析器不应掩盖实际工具链语法限制。
    if { [[ "$dialect" == bash ]] && ! bash --noprofile --norc -n "$file"; } 2>/dev/null ||
        # WHAT: 校验 POSIX 语法及读取 AST；HOW: 对 sh 使用 -n 再调用静态解析器；WHY: 指令永远不通过运行目标来确认。
        { [[ "$dialect" == posix ]] && ! sh -n "$file"; } 2>/dev/null || ! ast=$(shfmt -ln="$dialect" -tojson <"$file" 2>/dev/null); then
        # WHAT: 报告无法解析的 Shell；HOW: 记录真实失败且不回显源代码；WHY: 不泄露不可信文件内容或把后续静态检查说成通过。
        dg_violate 1 DG-007 "$file" 'Shell 语法检查或 AST 解析失败。'
        # WHAT: 保留脚本语法及依赖检查状态；HOW: 标记语法 failed，并标记其他 AST 检查受阻；WHY: 解析失败时无法确定命令和注释。
        syntax=failed parser_blocked=1
        # WHAT: 停止对该脚本的后续解析；HOW: 返回扫描循环；WHY: 无法建立可信 AST。
        return
    # WHAT: 完成实际语法检查；HOW: 闭合错误分支；WHY: 正常分支已取得可分析的树。
    fi
    # WHAT: 在语言模式之外按需检查注释；HOW: 只对 all 或 comments 运行覆盖算法；WHY: 单项校验不做未请求的分析。
    if [[ "$dg_mode" != shell ]] && ! dg_comment_file "$file" "$ast"; then
        # WHAT: 保留非空行覆盖失败；HOW: 更新注释汇总状态；WHY: 多脚本检查必须全部满足。
        coverage=failed
    # WHAT: 完成注释检查选择；HOW: 闭合条件；WHY: 单项注释模式可以结束。
    fi
    # WHAT: 判断是否还应进行语言和静态分析；HOW: 注释模式到此返回；WHY: 避免加载无关工具。
    [[ "$dg_mode" == comments ]] && return 0
    # WHAT: 审查实际解释器调用；HOW: 将已解析树交给命令扫描；WHY: 通过扩展名校验不表示没有内嵌外语脚本。
    dg_check_calls "$file" "$dialect" "$ast" || language=failed
    # WHAT: 核对 UTF-8、LF 和缩进；HOW: 用 jq 字节往返、回车检测及 shfmt 差分只读检查；WHY: 避开 macOS iconv 在多字节缓冲边界的误报。
    if ! (jq -Rsej 'select(index("\u0000")==null)' "$file" | cmp -s "$file" -) || LC_ALL=C grep -q $'\r' "$file" || ! shfmt -ln="$dialect" -i 4 -ci -d "$file" >/dev/null 2>&1; then
        # WHAT: 报告编码或格式不符；HOW: 记录完整相对路径与统一规则；WHY: 维护者可用本框架参数重现并调整。
        dg_violate 1 DG-007 "$file" '格式要求 UTF-8、LF 且通过 shfmt -i 4 -ci -d。'
        # WHAT: 保留格式失败；HOW: 将独立 format 状态置 failed；WHY: 不与语法失败混为一谈。
        format=failed
    # WHAT: 完成编码与格式检查；HOW: 闭合条件；WHY: 静态分析状态单独核对。
    fi
    # WHAT: 探测 ShellCheck；HOW: 缺失时区分严格交付与诊断模式；WHY: 必检工具不能静默略过。
    if ! command -v shellcheck >/dev/null; then
        # WHAT: 保存静态分析没有执行；HOW: 记录 blocked 标志；WHY: 不用格式检查替代 ShellCheck。
        static_skipped=1
        # WHAT: 对严格使用者报告环境阻塞；HOW: 仅在严格标记开启时返回需要工具的错误；WHY: 开发期仍可单独查看已有结果。
        if ((dg_strict)); then
            # WHAT: 记录缺失工具；HOW: 使用统一工具错误及实际文件路径；WHY: 严格交付不能跳过检查。
            dg_violate 7 TOOL "$file" '严格模式需要 ShellCheck。'
        # WHAT: 完成严格缺失规则；HOW: 闭合条件；WHY: 两个模式都不冒充已运行分析。
        fi
        # WHAT: 不调用不存在的工具；HOW: 返回上层文件遍历；WHY: 其余语法与注释结果仍有效。
        return
    # WHAT: 完成 ShellCheck 准入检查；HOW: 闭合条件；WHY: 下方才能请求真实工具输出。
    fi
    # WHAT: 运行 ShellCheck 不读取用户配置；HOW: 只分析目标并保留格式化诊断和退出码；WHY: 不执行或跟随目标的外部 source。
    findings=$(shellcheck --norc --format=json "$file" 2>/dev/null) || tool_rc=$?
    # WHAT: 区分告警与工具运行失败；HOW: 检查 ShellCheck 退出值；WHY: 运行失败不应被解释为没有问题。
    if ((tool_rc > 1)); then
        # WHAT: 报告工具自身失败；HOW: 标为内部错误并标记静态检查未通过；WHY: 没有可用分析结果。
        dg_violate 8 TOOL "$file" 'ShellCheck 无法完成分析。'
        # WHAT: 标记静态分析阻塞；HOW: 把工具失败持久化；WHY: 其他脚本通过不改变这一点。
        static=blocked
        # WHAT: 停止解析可能不完整的输出；HOW: 直接返回；WHY: 不把损坏 JSON 混入报告。
        return
    # WHAT: 完成工具失败分支；HOW: 闭合条件；WHY: 还需报告真实的静态诊断。
    fi
    # WHAT: 脱敏提取 ShellCheck 定位；HOW: 只保留行号、编号与级别；WHY: 避免诊断回显脚本中可能敏感的内容。
    findings=$(jq -r '.[]|[.line,.code,.level]|@tsv' <<<"$findings") || bootstrap_error 'ShellCheck 返回了无法解析的诊断'
    # WHAT: 逐项记录 ShellCheck 诊断；HOW: 遍历提取后的行而非原文；WHY: 下游可按编号定点复现。
    while read -r line code level; do
        # WHAT: 忽略空诊断集的换行；HOW: 检查行号存在；WHY: 零问题不能产生空违规。
        [[ -n "$line" ]] || continue
        # WHAT: 保存实际的静态分析发现；HOW: 记录规则编号、级别及物理行；WHY: ShellCheck 防止常见 Shell 误用。
        dg_violate 1 DG-007 "$file" "ShellCheck SC$code ($level)。" "$line"
        # WHAT: 标为静态检查失败；HOW: 更新总体状态；WHY: 一个告警也不应当作通过。
        static=failed
        # WHAT: 遍历本文件的静态发现；HOW: 用 here-string 保留状态变量；WHY: 完成后返回聚合检查。
    done <<<"$findings"
    # WHAT: 结束单脚本检查；HOW: 关闭函数；WHY: 批量调度负责最终状态。
}

# WHAT: 扫描并汇总目标脚本检查；HOW: 先按需识别文件，再对真实脚本运行统一流程；WHY: 不扫描文档示例成违规脚本。
dg_shell_files() {
    # WHAT: 为批量脚本检查准备计数和状态；HOW: 状态默认通过但无脚本时改为不适用；WHY: 不把未执行检查写成实际通过。
    local file path kind list="$dg_tmp/files" scripts=0 language=passed syntax=passed coverage=passed format=passed static=passed parser_blocked=0 static_skipped=0
    # WHAT: 生成文件扫描快照；HOW: 单脚本直接写入，目录用带 NUL 的 find；WHY: 含空格、换行和非 ASCII 的路径不会被拆分。
    if [[ -f "$dg_target" ]]; then
        # WHAT: 保存唯一目标；HOW: 以 NUL 结尾写临时列表；WHY: 单项和目录校验走相同逻辑。
        printf '%s\0' "$dg_target" >"$list" || bootstrap_error '无法生成文件列表'
    # WHAT: 留在物理目录边界内扫描；HOW: 不跟随软链接并跳过 Git 元数据；WHY: 验证器不读其他工程。
    elif ! find "$dg_target" -name .git -prune -o \( -type f -o -type l \) -print0 >"$list"; then
        # WHAT: 报告扫描目标失败；HOW: 把列表访问错误交给统一报告；WHY: 不能用零结果冒充没有脚本。
        dg_violate 8 TOOL "$dg_target" '无法扫描目标文件。'
        # WHAT: 标记脚本扫描阻塞；HOW: 写入独立检查状态；WHY: 没有确定任何校验目标。
        dg_mark shell_scan blocked
        # WHAT: 结束此次文件遍历；HOW: 从调度函数返回；WHY: 避免消费半份快照。
        return
    # WHAT: 完成扫描输入选择；HOW: 闭合条件；WHY: 后续读取的是完整快照。
    fi
    # WHAT: 按实际路径逐个检验；HOW: 读 NUL 分隔列表并分类；WHY: 不依赖工作区命名或扩展伪装。
    while IFS= read -r -d '' file; do
        # WHAT: 排除扫描到的链接；HOW: 报告链接文件然后跳过；WHY: 链接可能隐藏目录外的自动化。
        if [[ -L "$file" ]]; then
            # WHAT: 指出未经审查的引用边界；HOW: 将软链接作为语言或目录违规；WHY: 目标中的文件不应依赖外部脚本。
            dg_violate 1 DG-002 "$file" '校验目标内不能包含符号链接。'
            # WHAT: 保存语言检查失败；HOW: 标记后立即跳到下一文件；WHY: 不能为枚举而跟随链接。
            language=failed
            # WHAT: 不读取链接指向的内容；HOW: 继续扫描下一项；WHY: 当前链接已报错。
            continue
        # WHAT: 完成链接保护；HOW: 闭合条件；WHY: 剩下的是实际文件。
        fi
        # WHAT: 获取文件类别；HOW: 调用静态解释器和后缀检测；WHY: 语法检查只适用于 Shell。
        kind=$(dg_script_kind "$file") || bootstrap_error '无法读取文件首行'
        # WHAT: 按分类决定检查动作；HOW: 跳过正常资源、拒绝不可用脚本、处理可解析 Shell；WHY: 能给出有意义的失败代码。
        case "$kind" in
            # WHAT: 非脚本不做 Shell 检查；HOW: 目录模式跳过，单文件模式报告不适用错误；WHY: 指定的脚本目标不能静默通过。
            resource)
                # WHAT: 确认是否正校验单个选定文件；HOW: 对直接指定的普通资源拒绝；WHY: 用户期待的是脚本检查。
                if [[ -f "$dg_target" ]]; then
                    # WHAT: 报告该文件不能作为脚本；HOW: 在目标路径给出规则错误；WHY: 校验没有得到符合格式的输入。
                    dg_violate 1 DG-002 "$file" '单文件目标不是受支持的 Shell 脚本。'
                    # WHAT: 将该次脚本辨认视为失败；HOW: 更新语言状态；WHY: 报告不能出现已检查通过的错觉。
                    language=failed
                # WHAT: 完成资源分支的形态判断；HOW: 闭合条件；WHY: 目录内普通资源照常略过。
                fi
                # WHAT: 结束资源类型分支；HOW: 关闭 case 项；WHY: 不将资源交给 Bash。
                ;;
            # WHAT: 拒绝非 Shell 或缺头的自动化文件；HOW: 记录违规并不运行该文件；WHY: 脚本语言准入必须早于语法分析。
            prohibited | no_shebang)
                # WHAT: 报告扩展名或 shebang 不合法；HOW: 使用语言规则编号和首行定位；WHY: 不能通过文件名伪装自动化。
                dg_violate 1 DG-003 "$file" '脚本不是受支持的 Shell，或缺少规定的 shebang。' 1
                # WHAT: 保存列举到的语言错误；HOW: 将语言校验状态置 failed；WHY: 仍可检查同目录其余脚本。
                language=failed
                # WHAT: 结束非合规类型分支；HOW: 关闭 case 项；WHY: 不再尝试解析该内容。
                ;;
            # WHAT: 进入已识别 Shell 的分析；HOW: 校验命名后按已知方言调度；WHY: 同一检查覆盖全部可支持的脚本。
            bash | posix | zsh)
                # WHAT: 验证采用统一脚本名；HOW: 允许 kebab-case 和唯一的规范模板文件名；WHY: 避免静态工具因任意后缀不能识别脚本。
                path=${file##*/}
                # WHAT: 拒绝非约定的文件名；HOW: 对照命名正则或框架模板实际路径；WHY: 文档模板例外不能被其他脚本复用。
                if [[ ! "$path" =~ ^[a-z0-9]+(-[a-z0-9]+)*\.sh$ && "$file" != "$DG_ROOT/templates/script.template.sh" ]]; then
                    # WHAT: 报告命名错误；HOW: 定位文件并告知使用 kebab-case.sh；WHY: 目录扫描应稳定发现所有脚本。
                    dg_violate 1 DG-002 "$file" 'Shell 脚本应命名为 kebab-case.sh。'
                    # WHAT: 保留命名违规；HOW: 更新语言状态；WHY: 名称不合规范即使语法正确也应失败。
                    language=failed
                # WHAT: 结束命名检查；HOW: 闭合条件；WHY: 稳定报告同文件的其他问题。
                fi
                # WHAT: 运行该脚本的全部适用检查；HOW: 传入实际文件和检测出的方言；WHY: 复用语法树且不执行目标。
                dg_shell_one "$file" "$kind"
                # WHAT: 完成脚本类型分支；HOW: 终止 case 项；WHY: 不落入其他文件类型。
                ;;
                # WHAT: 收束每个文件的分派；HOW: 闭合 case；WHY: 下轮继续消费同一文件快照。
        esac
        # WHAT: 使用快照作为循环输入；HOW: 从临时文件重定向；WHY: 当前进程保留全部状态。
    done <"$list"
    # WHAT: 为无脚本目标归一检查状态；HOW: 只将未真正运行的通过初值改为不适用；WHY: 仍保留非 Shell 或链接违规。
    if ((scripts == 0)); then
        # WHAT: 标明无 Shell 时的各核对项；HOW: 用 not_applicable 代替默认通过；WHY: Markdown 包没有脚本语义或语法结论。
        syntax=not_applicable coverage=not_applicable format=not_applicable static=not_applicable
        # WHAT: 保留扫描发现的语言违规；HOW: 仅在无违规时改为不适用；WHY: 没有 Shell 不代表目录没有被禁止的脚本。
        [[ "$language" != passed ]] || language=not_applicable
    # WHAT: 处理某个脚本缺 AST 的情况；HOW: 只把尚未失败的项改为 blocked；WHY: 已有错与未能执行都如实展示。
    elif ((parser_blocked)); then
        # WHAT: 归一因解析阻塞的相关状态；HOW: 独立保留 failed，对剩下的通过初值置 blocked；WHY: 整批不具备通过证据。
        [[ "$syntax" != passed ]] || syntax=blocked
        # WHAT: 标识未完成的调用分析；HOW: 无已知违规时写 blocked；WHY: AST 缺失意味着不能核对命令。
        [[ "$language" != passed ]] || language=blocked
        # WHAT: 标识无法计算的注释覆盖；HOW: 未失败时改为 blocked；WHY: 不能按文本猜测继承。
        [[ "$coverage" != passed ]] || coverage=blocked
        # WHAT: 标识未能执行的格式核对；HOW: 未失败时改为 blocked；WHY: 未解析文件不能达到全量格式门禁。
        [[ "$format" != passed ]] || format=blocked
        # WHAT: 标识未能执行的静态分析；HOW: 未失败时改为 blocked；WHY: 部分脚本通过不能代替全部。
        [[ "$static" != passed ]] || static=blocked
    # WHAT: 单独处理 ShellCheck 不存在；HOW: 根据严格开关表示阻塞或未验证；WHY: 静态检查缺工具不是成功。
    elif ((static_skipped)) && [[ "$static" == passed ]]; then
        # WHAT: 默认归为未验证；HOW: 为非严格诊断保存 not_verified；WHY: 调用者仍可阅读其他已执行结果。
        static=not_verified
        # WHAT: 严格交付标明阻塞；HOW: 检查严格标志并改用 blocked；WHY: 该工具是交付前置条件。
        ((dg_strict == 0)) || static=blocked
    # WHAT: 完成批量状态归一；HOW: 闭合条件；WHY: 以下只记录最终实际状态。
    fi
    # WHAT: 写入语法结果；HOW: 对所有脚本校验模式记录同一个键；WHY: 注释校验也需要可靠的词法来源。
    dg_mark shell_syntax "$syntax"
    # WHAT: 根据请求写入语言和静态证据；HOW: 注释专用模式不声明这些流程已运行；WHY: 独立 CLI 的职责保持明确。
    if [[ "$dg_mode" != comments ]]; then
        # WHAT: 输出语言审查状态；HOW: 使用统一键保存；WHY: 能与语法错误和格式错误区分。
        dg_mark shell_language "$language"
        # WHAT: 输出格式检查结果；HOW: 报告 format 终态；WHY: 缩进、编码及换行有独立证据。
        dg_mark shell_format "$format"
        # WHAT: 输出静态检查结果；HOW: 写入 ShellCheck 状态；WHY: 缺失工具无法假装为通过。
        dg_mark shell_static "$static"
    # WHAT: 完成语言与工具报告分支；HOW: 闭合条件；WHY: 注释证据由下一分支单独记录。
    fi
    # WHAT: 记录注释证据和人工门禁；HOW: 排除 shell-only，并区分有无 Shell；WHY: 自动化不能确认注释语义。
    if [[ "$dg_mode" != shell ]]; then
        # WHAT: 记录结构覆盖准确状态；HOW: 标记已通过、失败、不适用或阻塞；WHY: 语义失败不能替代结构检查。
        dg_mark comment_coverage "$coverage"
        # WHAT: 在有 Shell 时保留人工复核未执行；HOW: 按计数写 not_verified 或 not_applicable；WHY: 不伪造中文说明与代码行为一致的证据。
        if ((scripts > 0)); then
            # WHAT: 保留人工复核状态；HOW: 标成 not_verified；WHY: 需由使用者对照行为逐行确认。
            dg_mark comment_semantics not_verified
        # WHAT: 说明没有语义核对对象；HOW: 对无 Shell 目录保存不适用；WHY: 不对不存在的脚本作推断。
        else
            # WHAT: 写入语义不适用；HOW: 使用统一状态值；WHY: 报告不会要求对纯 Markdown 逐行写 Shell 注释。
            dg_mark comment_semantics not_applicable
        # WHAT: 完成语义覆盖标记；HOW: 闭合计数分支；WHY: 汇总报告保留该安全边界。
        fi
    # WHAT: 完成注释报告；HOW: 闭合请求分支；WHY: 最终由通用报告器输出。
    fi
    # WHAT: 结束脚本批量检查；HOW: 闭合函数；WHY: 统一调度继续结束当前调用。
}
