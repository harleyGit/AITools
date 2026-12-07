#!/usr/bin/env bash
# WHAT: 声明契约校验的方言；HOW: 用 env 选择 Bash；WHY: 本库也执行框架的语法门禁。
# 输入状态来自启动器已初始化的 common.sh。
# shellcheck disable=SC2154

# WHAT: 检查 YAML 工具；HOW: 识别 Mike Farah 版本返回值并缓存；WHY: 同名工具语法不同，不重复报错。
dg_require_yq() {
    # WHAT: 只在首次请求时检测；HOW: 检查共享的结果变量是否已设定；WHY: 结构及依赖使用同一个进程和工具。
    if [[ -z "${dg_yq:-}" ]]; then
        # WHAT: 探测已安装的 yq；HOW: 从 --version 获取发行者与主版本；WHY: 防止把 Python 同名工具当成受支持实现。
        local version
        # WHAT: 读取版本短文案；HOW: 隐藏缺命令的系统信息；WHY: 下面输出一致的安装提示。
        version=$(yq --version 2>/dev/null) || version=''
        # WHAT: 核对输出是否是受支持的实现；HOW: 匹配仓库标识和 v4 前缀；WHY: 契约依赖其 YAML 语法及类型。
        if [[ "$version" == *github.com/mikefarah/yq*' version v4.'* ]]; then
            # WHAT: 缓存工具可用状态；HOW: 保存固定状态值；WHY: 后续检查不用再次启动进程。
            dg_yq=available
        # WHAT: 处理版本错误或缺失；HOW: 缓存失败并记录工具违规；WHY: 不静默改用不兼容解析器。
        else
            # WHAT: 保存工具缺失状态；HOW: 标记 unavailable；WHY: 其他依赖检查只需引用该失败。
            dg_yq=unavailable
            # WHAT: 指出安装要求；HOW: 记录工具退出码和可定位的名称；WHY: 不让解析错误掩盖基础依赖缺失。
            dg_violate 7 TOOL yq '需要 Mike Farah yq v4。'
        # WHAT: 完成工具版本筛选；HOW: 关闭分支；WHY: 两种状态由函数末尾统一返回。
        fi
    # WHAT: 完成首次探测；HOW: 结束缓存校验；WHY: 后续调用直接复用判断。
    fi
    # WHAT: 按缓存返回能否解析；HOW: 比较受控状态；WHY: 调用者可准确标记 blocked。
    [[ "$dg_yq" == available ]]
    # WHAT: 结束 YAML 工具检验；HOW: 闭合函数作用域；WHY: 数据解析不再负责查找发行版。
}

# WHAT: 安全解析单个 YAML 对象；HOW: 使用 yq 核对键唯一性再经 jq 验证文档边界；WHY: 避免重复键覆盖策略。
dg_yaml_json() {
    # WHAT: 检查输入不是间接文件；HOW: 要求可读普通文件且不是符号链接；WHY: 不随目标目录越界读取。
    [[ -f "$1" && -r "$1" && ! -L "$1" ]] || return 1
    # WHAT: 拒绝重复或非字符串的映射键；HOW: 在 JSON 转换前读取 YAML AST 的每个映射键列表；WHY: JSON 解码会丢失已覆盖的键。
    yq -o=json -I=0 '[.. | select(kind == "map") | keys | select(length != (unique | length) or ([.[] | select(tag != "!!str" or . == "<<")] | length) > 0)]' "$1" 2>/dev/null | jq -es 'length==1 and .[0]==[]' >/dev/null || return 1
    # WHAT: 输出恰好一个 JSON 对象；HOW: 遇到多文档或数组时拒绝；WHY: 不接受可隐藏第二份声明的输入。
    yq -o=json -I=0 '.' "$1" 2>/dev/null | jq -ces 'select(length==1 and (.[0]|type)=="object") | .[0]' 2>/dev/null
    # WHAT: 结束 YAML 解析器；HOW: 闭合函数；WHY: 结果仅经标准输出交给各上层校验。
}

# WHAT: 提取 Markdown frontmatter；HOW: 只读取首尾分隔线之间的内容；WHY: 正文示例不参与元数据校验。
dg_frontmatter() {
    # WHAT: 保证 Markdown 源是本地普通文件；HOW: 在提取前排除符号链接；WHY: 拒绝从授权范围之外读元数据。
    [[ -f "$1" && ! -L "$1" ]] || return 1
    # WHAT: 仅提取文件头部的第一份 YAML；HOW: awk 遇第二个分隔符即结束并核验两端；WHY: 不把正文伪标为元数据。
    awk 'NR==1{if($0!="---")exit; next} $0=="---"{closed=1; exit} {print} END{if(!closed)exit 1}' "$1" >"$dg_tmp/frontmatter.yaml" || return 1
    # WHAT: 解析提取出的元数据；HOW: 调用通用 YAML 校验；WHY: Skill 和模块对重复键都保守失败。
    dg_yaml_json "$dg_tmp/frontmatter.yaml"
    # WHAT: 结束元数据读取；HOW: 关闭函数；WHY: 后续正文校验可单独进行。
}

# WHAT: 识别框架与消费者的目录结构；HOW: 核验入口、组件及 bundle 的独立 Skill；WHY: 不允许特殊目录绕过验证。
dg_structure() {
    # WHAT: 定义结构检查状态和循环所需变量；HOW: 用局部变量分别记录入口与错误；WHY: 后续阶段不继承上次文件状态。
    local status=passed file front name names=' ' list="$dg_tmp/skills" bundle=0
    # WHAT: 先获得可用的 YAML 解析器；HOW: 失败时标记结构被阻塞；WHY: 不用文件名代替元数据检查。
    if ! dg_require_yq; then
        # WHAT: 标识结构未运行；HOW: 保存 blocked；WHY: 工具失败不应归咎于消费者。
        dg_mark structure blocked
        # WHAT: 停止当前检查；HOW: 返回调用者而非杀死总调度；WHY: 其他静态检查仍可执行。
        return
    # WHAT: 结束工具门禁；HOW: 闭合条件；WHY: 后续 frontmatter 可依赖解析工具。
    fi
    # WHAT: 枚举目标 Skill 文件；HOW: 用 NUL 分隔列表保存实际路径；WHY: bundle 各入口都要验证且支持含空格路径。
    if ! find "$dg_target" -name .git -prune -o -name SKILL.md -print0 >"$list"; then
        # WHAT: 记录扫描失败；HOW: 报框架内部或文件访问错误；WHY: 不允许不完整的文件列表通过。
        dg_violate 8 STRUCTURE "$dg_target" '无法扫描 Skill 入口。'
        # WHAT: 标记未完成结构校验；HOW: 保存 blocked；WHY: 尚不能对目录内容作有效判断。
        dg_mark structure blocked
        # WHAT: 停止处理入口列表；HOW: 返回调度；WHY: 防止把半份数据当全量。
        return
    # WHAT: 完成入口枚举；HOW: 结束扫描错误分支；WHY: 后续按同一快照检查。
    fi
    # WHAT: 区分单入口与多入口包；HOW: 无根 SKILL 且非框架时要求 bundle 清单；WHY: 文档目录不能冒充已接入的 Skill。
    if [[ "$dg_target" != "$DG_ROOT" ]] && front=$(dg_yaml_json "$dg_target/skill-dependencies.yaml") && jq -e '.skill.kind=="bundle"' <<<"$front" >/dev/null; then
        # WHAT: 记录包形态；HOW: 标记 bundle 并要求 README、不允许根 SKILL；WHY: 避免平台在根入口停止扫描子入口。
        bundle=1
        # WHAT: 核对包引导文档及其入口；HOW: 检查 README 文件和根入口不存在；WHY: 两种形态不能互相遮蔽。
        if [[ ! -f "$dg_target/README.md" || -L "$dg_target/README.md" || -e "$dg_target/SKILL.md" ]]; then
            # WHAT: 报告包形态违规；HOW: 记录缺失或不合法的引导入口；WHY: 宿主和校验器需要一致的边界。
            dg_violate 1 STRUCTURE "$dg_target" 'bundle 需要 README.md，且不能有根 SKILL.md。'
            # WHAT: 保留结构失败状态；HOW: 标记当前检查；WHY: 还要继续收集子入口问题。
            status=failed
        # WHAT: 完成包入口检查；HOW: 闭合条件；WHY: 下方仍逐一验证包内 Skill。
        fi
    # WHAT: 校验非包的根入口；HOW: 要求 SKILL.md 真实存在；WHY: 单入口消费者必须可被宿主发现。
    elif [[ ! -f "$dg_target/SKILL.md" || -L "$dg_target/SKILL.md" ]]; then
        # WHAT: 提示缺少单入口；HOW: 定位到预期的文件路径；WHY: 不是有效 bundle 时不能靠 README 替代。
        dg_violate 1 STRUCTURE "$dg_target/SKILL.md" '缺少有效的根 Skill 入口。'
        # WHAT: 记录入口失败；HOW: 更新结构状态；WHY: 仍核对扫描到的其余文件避免遗漏。
        status=failed
    # WHAT: 完成目标形态检查；HOW: 结束条件；WHY: 子发现规则与根形态分开判断。
    fi
    # WHAT: 遍历全部发现的 Skill；HOW: 从 NUL 列表逐项读取；WHY: 不假设路径不含空白。
    while IFS= read -r -d '' file; do
        # WHAT: 阻止单入口隐藏第二份 Skill；HOW: 非 bundle 时拒绝嵌套 SKILL.md；WHY: 公共模块不能被误发现为独立 Skill。
        if [[ "$bundle" == 0 && "$file" != "$dg_target/SKILL.md" ]]; then
            # WHAT: 定位多出的入口；HOW: 报告嵌套路径；WHY: 建议使用 MODULE.md 或明确的 bundle。
            dg_violate 1 STRUCTURE "$file" '单入口下不能再定义 SKILL.md。'
            # WHAT: 保留失败并读取下一条；HOW: 更新状态后 continue；WHY: 不需要解析不应存在的入口内容。
            status=failed
            # WHAT: 跳过被禁止的入口正文；HOW: 直接进下一轮；WHY: 避免重复报告同一路径。
            continue
        # WHAT: 结束嵌套检查；HOW: 关闭条件；WHY: 下面只验证应存在的入口。
        fi
        # WHAT: 校验名称和描述；HOW: 解析 YAML 并验证可移植名称及非空描述；WHY: 拼写与触发说明都是宿主发现条件。
        if ! front=$(dg_frontmatter "$file") || ! name=$(jq -er 'select(.name|type=="string" and test("\\A[a-z0-9]+([_-][a-z0-9]+)*\\z") and length<=64) | select(.description|type=="string" and test("\\S")) | .name' <<<"$front" 2>/dev/null); then
            # WHAT: 报告不合法的 Skill 元数据；HOW: 定位入口并用契约错误码记录；WHY: 不能凭缺失描述触发。
            dg_violate 3 STRUCTURE "$file" 'frontmatter 需要合法 name 和非空 description。'
            # WHAT: 标记结构失败；HOW: 更新状态并继续；WHY: 一个坏文件不应掩盖其他入口的错误。
            status=failed
            # WHAT: 跳过名称去重；HOW: 进入下一个文件；WHY: 无有效名称不能添加到已见集合。
            continue
        # WHAT: 完成单个入口元数据检查；HOW: 闭合条件；WHY: 只有有效名称用于去重。
        fi
        # WHAT: 检查名称是否重复；HOW: 用空格包围匹配已验证的名称；WHY: 不让相似子串误判为同名。
        if [[ "$names" == *" $name "* ]]; then
            # WHAT: 报告同名冲突；HOW: 指向重复入口并打印 ID；WHY: 宿主可能选中错误的正文。
            dg_violate 1 STRUCTURE "$file" "重复的 Skill 名：$name"
            # WHAT: 保留重复错误；HOW: 将检查标记为失败；WHY: 仍可报告余下冲突。
            status=failed
        # WHAT: 完成名称去重判断；HOW: 闭合条件；WHY: 每一项都加入已见集合。
        fi
        # WHAT: 记住已检查入口；HOW: 追加名称并保留分隔；WHY: 空列表也能区分 bundle 缺少入口。
        names+="$name "
        # WHAT: 消费快照中的入口路径；HOW: 将循环重定向到列表文件；WHY: 避免子进程丢失检查状态。
    done <"$list"
    # WHAT: 防止空包通过；HOW: 检查 bundle 是否没有任何有效 Skill；WHY: 只能发现 README 的目录不能作为消费者入口。
    if [[ "$bundle" == 1 && "$names" == ' ' ]]; then
        # WHAT: 报告缺少包入口；HOW: 用目录路径定位；WHY: 校验应要求真正的可调用模块。
        dg_violate 1 STRUCTURE "$dg_target" 'bundle 没有有效的 SKILL.md。'
        # WHAT: 标记空包失败；HOW: 更新汇总状态；WHY: 不允许结构检查通过。
        status=failed
    # WHAT: 完成多入口覆盖检查；HOW: 结束条件；WHY: 接下来只核对框架自身的支撑文件。
    fi
    # WHAT: 核对框架的支撑结构；HOW: 在验证入口所属框架时遍历强制文件；WHY: 发布包须带完整协议及工具。
    if [[ "$dg_target" == "$DG_ROOT" ]]; then
        # WHAT: 枚举框架规定的固定文件；HOW: 使用常量相对路径；WHY: 避免依赖目录外的其他 Skill。
        for file in VERSION CHANGELOG.md agents/openai.yaml registry/modules.yaml contracts/{module,consumer,lifecycle,validation}-contract.md policies/{global-policy,policy-priority}.md scripts/validate-{all,skill,contract,dependencies,shell,comments}.sh templates/{SKILL.template.md,MODULE.template.md,skill-dependencies.template.yaml,script.template.sh} references/{module-usage,migration-guide}.md tests/run-tests.sh; do
            # WHAT: 要求普通文件；HOW: 检查缺失或符号链接；WHY: 独立安装不能依靠外部软链接。
            if [[ ! -f "$dg_target/$file" || -L "$dg_target/$file" ]]; then
                # WHAT: 定位缺失项；HOW: 记录固定路径的结构错误；WHY: 维护者可按契约补齐。
                dg_violate 1 STRUCTURE "$file" '缺少框架必要文件或文件为符号链接。'
                # WHAT: 保留架构不完整状态；HOW: 标为失败；WHY: 后续索引不能代表完整交付。
                status=failed
            # WHAT: 完成一个必要文件检查；HOW: 闭合条件；WHY: 所有固定文件均被巡视。
            fi
            # WHAT: 完成必要文件遍历；HOW: 闭合循环；WHY: 下面汇总结构结果。
        done
    # WHAT: 结束框架专有检查；HOW: 关闭条件；WHY: 消费者无须复制这些文件。
    fi
    # WHAT: 保存结构校验状态；HOW: 写入统一检查键；WHY: 结构与依赖可分别诊断。
    dg_mark structure "$status"
    # WHAT: 完成结构校验；HOW: 闭合函数；WHY: 其他检查可在同一进程继续。
}

# jq 过滤器的 $ 变量必须字面传递给 jq。
# shellcheck disable=SC2016
# WHAT: 加载并核对注册表；HOW: 校验形状、固定核心和版本；WHY: 安全解析是后续模块和依赖检查的共同前提。
dg_read_registry() {
    # WHAT: 获取 YAML 工具；HOW: 工具不可用时标记注册表阻塞；WHY: 不允许退化为猜测依赖。
    if ! dg_require_yq; then
        # WHAT: 记录注册表未读；HOW: 使用 blocked；WHY: 区分目录问题与基础工具问题。
        dg_mark registry blocked
        # WHAT: 告知上层无法加载；HOW: 返回非零；WHY: 模块与依赖检查不能继续。
        return 1
    # WHAT: 完成工具初始化分支；HOW: 闭合条件；WHY: 后续运行可依赖 yq 版本。
    fi
    # WHAT: 核对框架入口、策略及元数据齐全；HOW: 拒绝外链索引和缺失的引导文件；WHY: 仅有版本号或部分索引不能作为已安装框架。
    if [[ -L "$DG_ROOT/registry" || -L "$DG_ROOT/VERSION" || ! -r "$DG_ROOT/registry/modules.yaml" || ! -r "$DG_ROOT/VERSION" || ! -r "$DG_ROOT/SKILL.md" || ! -r "$DG_ROOT/policies/global-policy.md" ]]; then
        # WHAT: 报告框架未安装完整；HOW: 记录缺失的入口索引或版本；WHY: 消费者无法解析框架。
        dg_violate 4 DG-001 "$DG_ROOT" '框架入口、策略、注册表或 VERSION 缺失、不可读或不在本目录。'
        # WHAT: 标记注册表不可用；HOW: 写入 failed；WHY: 上层能区分本项失败与其余阻塞项目。
        dg_mark registry failed
        # WHAT: 阻止加载或分发任意路径；HOW: 返回非零；WHY: 不使用未验证的注册中心。
        return 1
    # WHAT: 完成框架位置检查；HOW: 闭合分支；WHY: 只解析可信位置的索引数据。
    fi
    # WHAT: 构建注册表形状约束；HOW: 定义稳定版本、模块 ID 及固定强制事件；WHY: 修改元数据也不能轻易取消基础门禁。
    local filter='def v: type=="string" and test("\\A(0|[1-9][0-9]*)(\\.(0|[1-9][0-9]*)){2}\\z"); def id: type=="string" and test("\\Ageneral\\.[a-z0-9]+(-[a-z0-9]+)*\\z");'
    # WHAT: 固定本契约的强制模块；HOW: 在策略可校验的边界记录其 ID 与事件；WHY: 单靠 registry 可变字段无法发现演进中的权限降低。
    filter+='def core: {"general.reply":"always","general.output":"always","general.security":"always","general.git":"git_operation","general.shell":"script_create_or_modify","general.comment":"script_create_or_modify","general.testing":"file_change","general.document":"document_task","general.skill":"skill_development","general.engineering-workflow":"implementation"};'
    # WHAT: 限定框架版本、事件和索引结构；HOW: 检查字段类型与固定版本相容；WHY: 解析器不默许未知结构的语义。
    filter+=' . as $r | keys==["contract_version","events","framework_version","modules","schema_version"] and .schema_version=="1.0.0" and .contract_version=="1.0.0" and (.framework_version|v) and .framework_version==$v and (.events|type=="object" and all(to_entries[]; (.key|test("\\A[a-z][a-z0-9_]*\\z")) and (.value|type=="string" and test("\\S")))) and (.modules|type=="object" and length>0)'
    # WHAT: 校验每条索引；HOW: 检查路径由 ID 唯一派生、依赖不重复且事件已注册；WHY: 不从注册表接受路径穿越和无定义的选择。
    filter+=' and all(.modules|to_entries[]; .key as $id | .value | (keys==["activation","dependencies","enforcement","path","version"] and (.version|v) and ($id|id) and .path==("modules/"+($id|split(".")[1])+"/MODULE.md") and (.activation as $event | $r.events|has($event)) and (.enforcement=="required" or .enforcement=="recommended") and (.dependencies|type=="array" and length==(unique|length) and all(.[];id))))'
    # WHAT: 验证强制规则骨架仍完整；HOW: 核对核心事件、执行级别和强制传递依赖；WHY: 防止减少模块或去掉安全和注释要求。
    filter+=' and all(core|to_entries[]; . as $c | $r.modules[$c.key] | .enforcement=="required" and .activation==$c.value) and (.modules["general.shell"].dependencies|contains(["general.comment","general.security"])) and (.modules["general.skill"].dependencies|contains(["general.shell","general.comment","general.security","general.testing"]))'
    # WHAT: 应用注册表协议；HOW: 保留解析数据，仅在形状符合时进入依赖处理；WHY: 错误路径、键和权限不可进入执行。
    if ! dg_registry=$(dg_yaml_json "$DG_ROOT/registry/modules.yaml") || ! jq -e --arg v "$dg_version" "$filter" <<<"$dg_registry" >/dev/null 2>&1; then
        # WHAT: 报告注册契约不匹配；HOW: 定位索引以及可能冲突的 VERSION；WHY: 读者可以修复两者而非绕过校验。
        dg_violate 3 CONTRACT "$DG_ROOT/registry/modules.yaml" '模块注册表、版本、固定强制触发或依赖字段不符合契约。'
        # WHAT: 持久化注册表失败状态；HOW: 在独立的 registry 检查上写 failed；WHY: 不丢失实际运行到的阶段。
        dg_mark registry failed
        # WHAT: 阻止后续依赖读取；HOW: 向调度返回非零；WHY: 元数据不满足安全前提。
        return 1
    # WHAT: 完成索引协议判断；HOW: 闭合条件；WHY: 接下来才能使用索引中的路径和边。
    fi
    # WHAT: 确认注册表可使用；HOW: 标记注册校验通过；WHY: 不把此状态混同模块正文或依赖图验证。
    dg_mark registry passed
    # WHAT: 结束注册表加载；HOW: 闭合函数；WHY: 校验成功状态供主调度判断。
}

# WHAT: 检查公共模块路径不经由链接；HOW: 逐级核对两个目录和约定文件；WHY: 不读出框架边界或接受链接替代。
dg_module_exists() {
    # WHAT: 拒绝任何模块路径组件为链接；HOW: 固定 modules 根和已验证的注册路径；WHY: 防止指向重名、无关或外部定义。
    [[ ! -L "$DG_ROOT/modules" && ! -L "$DG_ROOT/${1%/*}" && ! -L "$DG_ROOT/$1" && -f "$DG_ROOT/$1" && -r "$DG_ROOT/$1" ]]
    # WHAT: 完成模块文件准入；HOW: 关闭函数；WHY: 上层可决定是契约错误还是缺依赖。
}

# WHAT: 对照所有公共模块的索引和接口；HOW: 逐模块检查元数据、正文和实际文件集合；WHY: 不允许同一性只靠文档承诺。
dg_modules() {
    # WHAT: 准备模块核对变量；HOW: 保存问题状态、条目、快照路径和实际文件数；WHY: 可以发现未注册的多余定义。
    local status=passed entries entry path front policy list="$dg_tmp/modules" file actual=0 count
    # WHAT: 把公共模块索引转为逐条待核对的记录；HOW: 用 jq 附加 ID 与契约版本；WHY: 比较时只需一份标准形状。
    entries=$(jq -c '.contract_version as $v | .modules|to_entries[] | .value+{id:.key,contract_version:$v}' <<<"$dg_registry") || bootstrap_error '无法读取模块索引'
    # WHAT: 按条目读取索引；HOW: 各行一个 JSON 记录；WHY: 对照时保留含中文的描述信息。
    while IFS= read -r entry; do
        # WHAT: 读取约定的路径与级别；HOW: 从已验证的条目取字段；WHY: 下方比较正文失败语义时需要执行级别。
        path=$(jq -er '.path' <<<"$entry") || bootstrap_error '模块索引异常'
        # WHAT: 计算正文应包含的失败标记；HOW: 根据 enforcement 选用契约常量；WHY: 必选政策不能只报告限制。
        policy=$(jq -r 'if .enforcement=="required" then "BLOCK_COMPLETION" else "REPORT_LIMITATION" end' <<<"$entry") || bootstrap_error '模块级别异常'
        # WHAT: 检验独立模块字段及正文段落；HOW: 与索引对比并要求五段按序非空；WHY: 缺协议或重复元数据漂移都必须失败。
        if ! dg_module_exists "$path" || ! front=$(dg_frontmatter "$DG_ROOT/$path") || ! jq -e --argjson index "$entry" '(.description|type=="string" and test("\\S")) and del(.description)==($index|del(.path))' <<<"$front" >/dev/null 2>&1 ||
            # WHAT: 检查段落和失败语义；HOW: awk 跳过头部、按序匹配章节并检查非空；WHY: 元数据正确不表示文档实现了接口。
            ! awk -v policy="$policy" 'BEGIN{split("Inputs|Outputs|Rules|Validation|Failure Policy", h, "|")} /^---$/&&meta<2{meta++; next} meta!=2{next} /^## /{if((seen && !body) || substr($0,4)!=h[++seen])exit 1; body=0; next} seen && /[^[:space:]]/{body=1; if(seen==5 && index($0,"`"policy"`"))ok=1} END{if(seen!=5 || !body || !ok)exit 1}' "$DG_ROOT/$path"; then
            # WHAT: 定位实际模块契约错误；HOW: 记录具体路径和应核对的协议维度；WHY: 维护者可修正缺失或不一致字段。
            dg_violate 3 CONTRACT "$path" '模块路径、元数据、段落或 Failure Policy 与注册契约不匹配。'
            # WHAT: 累积本次模块失败；HOW: 把检查状态置 failed；WHY: 剩余模块照样校验。
            status=failed
        # WHAT: 完成模块对照；HOW: 闭合条件；WHY: 正文与注册表必须同时满足。
        fi
        # WHAT: 用注册表记录作为输入；HOW: 通过 here-string 保留逐行 JSON；WHY: 遍历使用当前进程的汇总状态。
    done <<<"$entries"
    # WHAT: 测量框架实际的 MODULE.md 集合；HOW: 在预期的模块树枚举而不跟随符号目录；WHY: 不接受未注册的正文定义。
    if ! find "$DG_ROOT/modules" -name MODULE.md -print0 >"$list"; then
        # WHAT: 报告模块树扫描失败；HOW: 用文件访问错误码定位；WHY: 不能据不完整文件集合断言一致。
        dg_violate 8 CONTRACT "$DG_ROOT/modules" '无法读取实际模块集合。'
        # WHAT: 标记完整性未验证；HOW: 保存失败状态；WHY: 仍输出其他已发现的模块错误。
        status=failed
    # WHAT: 消费成功取得的文件列表；HOW: 逐项比对与唯一注册记录相符；WHY: 仅比较数量会漏掉同数替换。
    else
        # WHAT: 遍历真实模块文件路径；HOW: 逐项读取 NUL 分隔列表；WHY: 路径中的空白不会拆开。
        while IFS= read -r -d '' file; do
            # WHAT: 计入真实的模块路径；HOW: 增加计数一次；WHY: 后续确认未缺少注册项。
            ((actual += 1))
            # WHAT: 核对每个实际定义都有索引；HOW: 与规范化相对路径逐项匹配；WHY: 杜绝并行的非注册模块定义。
            if ! jq -e --arg path "${file#"$DG_ROOT"/}" 'any(.modules[]; .path==$path)' <<<"$dg_registry" >/dev/null; then
                # WHAT: 指出未经注册的模块；HOW: 记录相对文件路径；WHY: 可删除重复定义或正确注册。
                dg_violate 3 CONTRACT "$file" 'MODULE.md 未注册。'
                # WHAT: 标记重复或潜在冲突；HOW: 记录契约检查失败；WHY: 不将多余定义静默忽略。
                status=failed
            # WHAT: 完成这条模块路径判断；HOW: 关闭条件；WHY: 其余文件继续核对。
            fi
            # WHAT: 从扫描结果读取；HOW: 将列表重定向给循环；WHY: 不丢失计数和报告状态。
        done <"$list"
        # WHAT: 读取注册模块数；HOW: 直接计算索引对象长度；WHY: 数量必须与物理模块集合一致。
        count=$(jq -er '.modules|length' <<<"$dg_registry") || bootstrap_error '无法计算模块数'
        # WHAT: 核对索引和文件数；HOW: 使用数值比较；WHY: 找不到物理模块也必须显示契约失败。
        if ((actual != count)); then
            # WHAT: 报告定义数量不一致；HOW: 记录实际与应有数量；WHY: 便于排查缺失或多余文件。
            dg_violate 3 CONTRACT "$DG_ROOT/modules" "模块文件数 $actual 与注册数 $count 不同。"
            # WHAT: 记录契约失败；HOW: 保留汇总失败状态；WHY: 该结果独立于依赖图状态。
            status=failed
        # WHAT: 结束计数核对；HOW: 闭合条件；WHY: 下方只汇总契约阶段。
        fi
    # WHAT: 完成物理集合验证；HOW: 闭合扫描分支；WHY: 无论能否扫描都提供独立状态。
    fi
    # WHAT: 写入契约检查状态；HOW: 使用固定的 contract 键；WHY: 报告区分索引与实际接口。
    dg_mark contract "$status"
    # WHAT: 完成公共模块正文检查；HOW: 收束函数；WHY: 依赖逻辑不再重复索引一致性工作。
}

# SemVer 表达式中的 $ 是 jq 变量，不是 Shell 变量。
# shellcheck disable=SC2016
# WHAT: 解析消费者声明；HOW: 校验形状、授权与版本范围；WHY: 不让消费者覆盖全局模块或引用不兼容版本。
dg_consumer() {
    # WHAT: 定位消费者声明及局部变量；HOW: 从真实目标根生成固定路径；WHY: 不允许任意文件充当清单。
    local manifest="$dg_target/skill-dependencies.yaml" selection filter modules file front name
    # WHAT: 要求存在消费者清单；HOW: 校验非框架目标必须有声明；WHY: 缺少依赖声明不能默认继承成功。
    if [[ ! -f "$manifest" ]]; then
        # WHAT: 报告无法定位依赖；HOW: 标记该消费者未解析；WHY: 不自行推定版本或强制配置。
        dg_violate 4 DG-001 "$manifest" '未找到消费者依赖声明。'
        # WHAT: 停止解析该目标；HOW: 返回非零；WHY: 后续操作没有安全的加载边界。
        return 1
    # WHAT: 完成清单路径检查；HOW: 闭合条件；WHY: 下面才读取文件内容。
    fi
    # WHAT: 定义稳定版本和范围语法；HOW: 用 jq 正则组成可比较的格式；WHY: 后续版本求值不会接收任意表达式。
    filter='def v: "(0|[1-9][0-9]*)(\\.(0|[1-9][0-9]*)){2}"; def stable: type=="string" and test("\\A"+v+"\\z"); def interval: type=="string" and test("\\A(?:[=^]?"+v+"|(?:>=|<=|>|<)"+v+"(?: +(?:>=|<=|>|<)"+v+")*)\\z");'
    # WHAT: 校验消费者字段、模块 ID 和版本格式；HOW: 只接收契约字段及唯一模块声明；WHY: 未知字段不能被当作已实现的能力。
    filter+=' keys==["framework","modules","policy","schema_version","skill"] and .schema_version=="1.0.0" and (.skill| (keys==["name","version"] or (keys==["kind","name","version"] and .kind=="bundle")) and (.name|type=="string" and test("\\A[a-z0-9]+([_-][a-z0-9]+)*\\z") and length<=64) and (.version|stable)) and (.framework|keys==["name","version"] and .name=="dev_general_skill" and (.version|interval))'
    # WHAT: 约束模块声明和策略字段；HOW: 使用列表长度排重，并要求完整的继承配置；WHY: 未识别配置不能默默改变执行策略。
    filter+=' and (.modules|type=="array" and length==(map(.id)|unique|length) and all(.[]; keys==["id","version"] and (.id|type=="string" and test("\\Ageneral\\.[a-z0-9]+(-[a-z0-9]+)*\\z")) and (.version|interval))) and (.policy|keys==["allow_required_override","inherit_global","validate_before_completion"] and all(.[]; type=="boolean"))'
    # WHAT: 校验声明是否可解析；HOW: 拒绝 YAML、字段或版本语法错误；WHY: 不对不兼容格式继续计算。
    if ! dg_manifest=$(dg_yaml_json "$manifest") || ! jq -e "$filter" <<<"$dg_manifest" >/dev/null 2>&1; then
        # WHAT: 报告消费者契约错误；HOW: 定位其清单及输入维度；WHY: 声明者可区分格式和真正版本冲突。
        dg_violate 3 CONTRACT "$manifest" '消费者字段、模块 ID、重复项或版本范围语法不合法。'
        # WHAT: 阻止用不可信声明继续；HOW: 返回非零；WHY: 否则无法安全选择依赖。
        return 1
    # WHAT: 完成清单结构验证；HOW: 闭合条件；WHY: 下面只处理准确解析出的策略。
    fi
    # WHAT: 核对三项强制开关；HOW: 直接比较契约规定的布尔值；WHY: 消费者不能自行降低策略。
    if ! jq -e '.policy=={inherit_global:true,allow_required_override:false,validate_before_completion:true}' <<<"$dg_manifest" >/dev/null; then
        # WHAT: 报告策略覆盖；HOW: 记录 DG-009 和消费者清单；WHY: 不接受关闭验证或继承。
        dg_violate 1 DG-009 "$manifest" '不得覆盖强制策略、关闭全局继承或跳过交付校验。'
        # WHAT: 阻止依赖加载；HOW: 返回非零；WHY: 放行将违反框架安全边界。
        return 1
    # WHAT: 完成强制配置检查；HOW: 关闭条件；WHY: 后续可按官方模块解析。
    fi
    # WHAT: 识别最终报告的消费者名称；HOW: 使用已验证的 manifest 字段；WHY: 报告不依赖临时路径名称。
    dg_skill=$(jq -er '.skill.name' <<<"$dg_manifest") || bootstrap_error '无法读取消费者名称'
    # WHAT: 检查单入口名称与清单一致；HOW: 非 bundle 读取根前置元数据对比 name；WHY: 防止声明被放在不同 Skill 下。
    if ! jq -e '.skill.kind=="bundle"' <<<"$dg_manifest" >/dev/null; then
        # WHAT: 读取单入口名；HOW: 解析安全元数据后提取 name；WHY: 校验依赖时也不能被错误套用其他技能清单。
        if ! front=$(dg_frontmatter "$dg_target/SKILL.md") || ! name=$(jq -er '.name|strings' <<<"$front") || [[ "$name" != "$dg_skill" ]]; then
            # WHAT: 报告入口和声明身份冲突；HOW: 定位清单而非猜测实际目标；WHY: 需修正所属技能后再解析。
            dg_violate 3 CONTRACT "$manifest" '单入口清单的 skill.name 必须等于 SKILL.md 的 name。'
            # WHAT: 停止消费者解析；HOW: 返回非零；WHY: 不能对其他 Skill 声称依赖已满足。
            return 1
        # WHAT: 完成单入口身分比对；HOW: 闭合条件；WHY: 只信任已匹配的元数据。
        fi
    # WHAT: 结束消费者形态相关检查；HOW: 闭合单入口分支；WHY: 多入口包的扫描由结构校验完成。
    fi
    # WHAT: 检查消费者有没有定义公共模块；HOW: 枚举目标内实际 MODULE.md 路径；WHY: 声明未覆盖不能代表正文没有影子定义。
    modules="$dg_tmp/consumer-modules"
    # WHAT: 保存物理目录扫描结果；HOW: 使用 NUL 分隔并排除 Git 元数据；WHY: 不遗漏路径空格且不跟到外部软链接。
    if ! find "$dg_target" -name .git -prune -o -name MODULE.md -print0 >"$modules"; then
        # WHAT: 报告文件扫描失败；HOW: 用文件访问错误码和目录路径定位；WHY: 无法确证没有覆盖。
        dg_violate 8 DG-009 "$dg_target" '无法检查消费者是否覆盖框架模块。'
        # WHAT: 阻止消费者选择；HOW: 返回非零；WHY: 必检证据不完整。
        return 1
    # WHAT: 完成扫描准备；HOW: 闭合错误分支；WHY: 现在可检查每个真实入口。
    fi
    # WHAT: 核对消费者模块命名空间；HOW: 逐个读取已发现的索引文件；WHY: 同 ID 的第二份正文不能覆盖公共模块。
    while IFS= read -r -d '' file; do
        # WHAT: 拒绝不透明的模块定义；HOW: 要求前置元数据和有效非空 ID；WHY: 无效定义仍可能模糊解析边界。
        if ! front=$(dg_frontmatter "$file") || ! name=$(jq -er '.id|strings|select(test("\\S"))' <<<"$front"); then
            # WHAT: 报告消费者本地模块不可核实；HOW: 指向本地定义；WHY: 要求能判断其命名空间。
            dg_violate 3 CONTRACT "$file" '本地 MODULE.md 需要可解析的 id。'
            # WHAT: 终止该次核对；HOW: 以非零返回；WHY: 不能证明不存在覆盖。
            return 1
        # WHAT: 校验公共命名空间保留；HOW: 以 general 前缀识别试图定义的模块；WHY: 不取决于它和注册目录是否相同。
        elif [[ "$name" == general.* ]]; then
            # WHAT: 报告公共模块被遮蔽；HOW: 用 DG-009 定位本地模块声明；WHY: 消费者只能引用公共定义。
            dg_violate 1 DG-009 "$file" '消费者不得定义 general.* 模块。'
            # WHAT: 停止依赖加载；HOW: 返回非零；WHY: 用户需要先移除覆盖或改用合法名称。
            return 1
        # WHAT: 结束命名空间判断；HOW: 闭合条件；WHY: 不相关的本地私有模块可以保留。
        fi
        # WHAT: 从保存的文件列表读取；HOW: 使用重定向连接循环；WHY: 作用域外可获得明确失败状态。
    done <"$modules"
    # WHAT: 对照已注册的公共模块；HOW: 列出所有声明中不存在的模块 ID；WHY: 区分找不到依赖与不兼容版本。
    selection=$(jq -cr --argjson manifest "$dg_manifest" '.modules as $m|[$manifest.modules[].id|select($m[.]==null)]|join(", ")' <<<"$dg_registry") || bootstrap_error '无法比较模块声明'
    # WHAT: 阻止找不到的模块；HOW: 在缺失列表非空时报告；WHY: 不忽略尚未实现的能力。
    if [[ -n "$selection" ]]; then
        # WHAT: 指出未解析模块 ID；HOW: 将列表与消费者声明位置一起返回；WHY: 用户可安装/迁移正确的依赖。
        dg_violate 4 DG-010 "$manifest" "未注册模块：$selection"
        # WHAT: 结束依赖解析；HOW: 返回非零；WHY: 不计算不存在模块的版本。
        return 1
    # WHAT: 结束 ID 存在性判断；HOW: 闭合条件；WHY: 后续只进行真实版本求值。
    fi
    # WHAT: 比较 SemVer 数字段；HOW: 把每段映射成长度与字符串二元组；WHY: 不使用浮点或字符串直接比较导致十以上版本错误。
    filter='def parts: split(".")|map([length,.]); def allow($range): parts as $have | if ($range|startswith("^")) then ($range[1:]|parts) as $min | ($have >= $min) and (if $min[0][1]!="0" then $have[:1]==$min[:1] elif $min[1][1]!="0" then $have[:2]==$min[:2] else $have==$min end)'
    # WHAT: 对每条比较条件求交集；HOW: 解析操作符和期望版本后按实际语义比较；WHY: 精确、开区间与闭区间均保持可预测。
    filter+=' else all($range|splits(" +"); capture("^(?<op>>=|<=|[<>=])?(?<v>[0-9.]+)$") | (.v|parts) as $want | if .op==">=" then $have >= $want elif .op=="<=" then $have <= $want elif .op=="<" then $have < $want elif .op==">" then $have > $want else $have==$want end) end;'
    # WHAT: 列出框架和模块的版本不匹配项；HOW: 用同一比较器遍历消费者声明；WHY: 不同种类依赖不能使用不同的范围语义。
    filter+=' . as $r | [($manifest.framework | .version as $range | select($r.framework_version|allow($range)|not) | "dev_general_skill \($r.framework_version) 不满足 \($range)"), ($manifest.modules[] | . as $m | $r.modules[$m.id].version as $have | select($have|allow($m.version)|not) | "\($m.id) \($have) 不满足 \($m.version)")] | join("；")'
    # WHAT: 解析并核对全部版本；HOW: 以已验证的 JSON 作为输入；WHY: 不给不兼容消费者生成加载顺序。
    selection=$(jq -er --argjson manifest "$dg_manifest" "$filter" <<<"$dg_registry") || bootstrap_error '无法求值 SemVer'
    # WHAT: 若版本不兼容就阻断；HOW: 检查不匹配列表；WHY: 不静默回退到其他版本或忽略范围。
    if [[ -n "$selection" ]]; then
        # WHAT: 打印可定位的版本限制；HOW: 记录已安装版本和声明范围；WHY: 调用者可升级或迁移消费者。
        dg_violate 5 DG-010 "$manifest" "$selection"
        # WHAT: 拒绝不兼容依赖；HOW: 返回非零；WHY: 内部不保留无效的加载计划。
        return 1
    # WHAT: 完成消费者版本门禁；HOW: 闭合条件；WHY: 声明已能被安全选择。
    fi
    # WHAT: 结束消费者解析；HOW: 关闭函数；WHY: 之后只使用经过验证的清单。
}

# 图遍历表达式内的引用由 jq 解释，不能交给 Bash 展开。
# shellcheck disable=SC2016
# WHAT: 解析模块图和任务选择；HOW: 先检查边、计算拓扑次序，再筛选适用闭包；WHY: 保证按需加载并且依赖先于调用者。
dg_dependencies() {
    # WHAT: 为图及选择准备局部值；HOW: 将默认消费者设为空并记录中间结果；WHY: 框架可以独立使用。
    local unknown order filter paths path
    # WHAT: 独立使用时不设消费者限制；HOW: 用 JSON null 表示框架本身；WHY: 框架发布前必须校验整个图。
    dg_manifest=null
    # WHAT: 查找悬空的图边；HOW: 用注册表索引验证每个依赖 ID；WHY: 拓扑循环不应误报未知依赖。
    unknown=$(jq -er '.modules as $m | [$m[].dependencies[]|select($m[.]==null)]|unique|join(", ")' <<<"$dg_registry") || bootstrap_error '无法列出公共依赖'
    # WHAT: 对悬空依赖立即失败；HOW: 报告注册表内未解析 ID；WHY: 不能为缺少正文的能力安排加载。
    if [[ -n "$unknown" ]]; then
        # WHAT: 理由写入统一报告；HOW: 记录退出码四以及缺失模块；WHY: 区分未安装配置与循环。
        dg_violate 4 DG-010 "$DG_ROOT/registry/modules.yaml" "未解析的公共依赖：$unknown"
        # WHAT: 标记依赖检查失败；HOW: 记录 failed；WHY: 不给消费者返回半份加载列表。
        dg_mark dependencies failed
        # WHAT: 停止该检查；HOW: 返回前置调度；WHY: 图存在悬空边，不能计算合法次序。
        return
    # WHAT: 结束依赖存在性检查；HOW: 闭合条件；WHY: 下面仅处理已注册节点。
    fi
    # WHAT: 求稳定的拓扑顺序；HOW: 每轮加入所有依赖已进入结果的节点；WHY: 剩余节点意味着图中有环或依赖环。
    order=$(jq -ce '.modules as $m | ($m|keys) as $ids | reduce $ids[] as $_ ([]; . as $done | . + [($ids - $done)[] | select(($m[.].dependencies - $done)|length==0)])' <<<"$dg_registry") || bootstrap_error '无法计算模块拓扑'
    # WHAT: 检查拓扑是否覆盖全部模块；HOW: 比较已排数与索引长度；WHY: 即使未选用的模块也不得形成环。
    if ! jq -e --argjson order "$order" '(.modules | length)==($order|length)' <<<"$dg_registry" >/dev/null; then
        # WHAT: 列出不能排序的模块；HOW: 将剩余节点 ID 附到报错；WHY: 维护者可以定位循环及其依赖者。
        unknown=$(jq -er --argjson order "$order" '(.modules|keys)-$order|join(", ")' <<<"$dg_registry") || bootstrap_error '无法定位依赖环'
        # WHAT: 报告不可排序的图；HOW: 使用循环退出码六；WHY: 禁止绕过成环依赖。
        dg_violate 6 DG-010 "$DG_ROOT/registry/modules.yaml" "存在循环，未能排序：$unknown"
        # WHAT: 保存失败状态；HOW: 标记 dependencies failed；WHY: 不返回不完整的成功结果。
        dg_mark dependencies failed
        # WHAT: 终止当前依赖检查；HOW: 返回调用者；WHY: 无法继续计算闭包。
        return
    # WHAT: 完成循环判断；HOW: 闭合条件；WHY: 后续可安全使用拓扑结果。
    fi
    # WHAT: 解析非框架消费者；HOW: 在独立使用时跳过清单、其他目标必须通过清单检查；WHY: 两种模式共享可靠的公共图。
    if [[ "$dg_target" != "$DG_ROOT" ]] && ! dg_consumer; then
        # WHAT: 保存消费者依赖失败状态；HOW: 标记 dependencies failed；WHY: 具体错误已由声明校验提供。
        dg_mark dependencies failed
        # WHAT: 停止解析不兼容的消费者；HOW: 返回统一入口；WHY: 不向用户提供误导的加载顺序。
        return
    # WHAT: 完成清单使用边界判断；HOW: 闭合条件；WHY: 路径格式及兼容性之前已核验。
    fi
    # WHAT: 找出未注册的任务事件；HOW: 将传入的事件逐个和注册表键相减；WHY: 拼写错误不能降级成普通问答。
    unknown=$(jq -er --arg events "$dg_events" '($events|split("\n")|map(select(length>0))|unique)-(.events|keys)|join(", ")' <<<"$dg_registry") || bootstrap_error '无法解析事件'
    # WHAT: 拒绝未知事件；HOW: 错误非空时报告参数问题；WHY: 强制触发可能因拼写而缺失。
    if [[ -n "$unknown" ]]; then
        # WHAT: 定位误写的事件；HOW: 用退出码二以及注册表路径提示；WHY: 用户知道应选何种事件名。
        dg_violate 2 DG-011 "$DG_ROOT/registry/modules.yaml" "未知任务事件：$unknown"
        # WHAT: 记录无法选择模块；HOW: 标记依赖检查失败；WHY: 不输出降级后的基础列表。
        dg_mark dependencies failed
        # WHAT: 阻止加载计划生成；HOW: 返回调用者；WHY: 所需约束未知。
        return
    # WHAT: 结束事件参数校验；HOW: 闭合条件；WHY: 只有真实存在的事件参与选择。
    fi
    # WHAT: 选择活动根模块；HOW: 基础事件始终生效，强制模块自动继承、推荐模块须由消费者声明；WHY: 不读取无关规则或让消费者退出必选规则。
    filter='.modules as $m | ($events | split("\n") | .+["always"]) as $e | ([$manifest.modules[]?.id]) as $declared | [$order[] | . as $id | select(($e|index($m[$id].activation))!=null and ($m[$id].enforcement=="required" or $manifest==null or ($declared|index($id))!=null))] as $roots'
    # WHAT: 形成适用模块的传递闭包；HOW: 逆序沿已排序依赖累加，然后按正序筛选；WHY: 依赖自然而然先加载且每项只出现一次。
    filter+=' | (reduce ($order|reverse[]) as $id ($roots; if index($id)!=null then (. + $m[$id].dependencies|unique) else . end)) as $want | [$order[]|. as $id|select($want|index($id)!=null)]'
    # WHAT: 保存成功的候选顺序；HOW: 以注册表、拓扑和消费者参数求值；WHY: 计划使用唯一版本化数据源。
    dg_order=$(jq -ce --arg events "$dg_events" --argjson order "$order" --argjson manifest "$dg_manifest" "$filter" <<<"$dg_registry") || bootstrap_error '无法计算加载顺序'
    # WHAT: 确认适用文件和消费者声明的其他文件可解析；HOW: 只核对路径，不读取无关正文；WHY: 保持轻量且避免对缺失依赖乐观通过。
    paths=$(jq -r --argjson order "$dg_order" --argjson manifest "$dg_manifest" '.modules as $m | ($order + [$manifest.modules[]?.id] | unique)[] | $m[.].path' <<<"$dg_registry") || bootstrap_error '无法定位所需模块'
    # WHAT: 逐个验证公共路径可读；HOW: 用已验证的索引做查找；WHY: 提前发现拆包、路径损坏和不安全链接。
    while IFS= read -r path; do
        # WHAT: 只允许本框架内可读模块；HOW: 调用模块路径准入函数；WHY: 防止把缺失模块交给平台。
        if ! dg_module_exists "$path"; then
            # WHAT: 报告实际无法读取的依赖；HOW: 指定退出码四并清空顺序；WHY: 不生成可被误用的部分计划。
            dg_violate 4 DG-010 "$path" '模块文件不存在、不可读或经过符号链接。'
            # WHAT: 清除没有通过验证的计划；HOW: 将输出数组置空；WHY: 调用方不会误认这些模块已解析。
            dg_order='[]'
            # WHAT: 记录依赖失败；HOW: 写入 failed；WHY: 文件准入是成功条件。
            dg_mark dependencies failed
            # WHAT: 停止该次加载计划；HOW: 返回报告流程；WHY: 保持按需模块的完整性。
            return
        # WHAT: 完成一个模块的路径校验；HOW: 闭合条件；WHY: 剩余文件也逐一确认。
        fi
        # WHAT: 使用已验证路径列表作为输入；HOW: 通过 here-string 读取；WHY: 路径已由模块 ID 约束，不含换行。
    done <<<"$paths"
    # WHAT: 记录成功的依赖解析；HOW: 保留加载顺序并标记通过；WHY: 不等同于人工遵循模块内容。
    dg_mark dependencies passed
    # WHAT: 完成公共图与消费者解析；HOW: 结束函数；WHY: 统一入口可继续执行静态检查。
}
