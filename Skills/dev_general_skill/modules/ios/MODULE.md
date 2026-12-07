---
id: general.ios
version: "1.0.0"
contract_version: "1.0.0"
description: iOS 工具链、Swift/Objective-C、UI、并发及生命周期。
activation: ios_task
enforcement: recommended
dependencies: [general.security]
---

# iOS

## Inputs
部署目标、Xcode 与 Swift 语言版本、现有架构、机型和交互要求。

## Outputs
兼容目标环境的实现或建议，以及设备与测量证据。

## Rules

### 工具链和语言
- 区分 Swift language mode、Xcode 版本和编译器版本；沿用既有 UIKit/SwiftUI、SnapKit/Frame layout、日志、网络及依赖设施，不默认迁移。
- Swift API 操作用动词、属性用名词、枚举类型大驼峰、case 小驼峰；优先不可变值和 `guard`，避免强制解包。修改公开 API 先查调用方、生成接口、协议实现和错误契约。
- Objective-C 保持前缀，核对 nullability、集合映射、`NSError` 和回调。KVO、delegate、运行时或 bridging header 核对动态派发、观察者清理和跨语言可见性。

### UI、并发与生命周期
- UI 回主线程或主 Actor，重计算及阻塞 I/O 不在主线程。标明调用和回调队列，沿用 GCD、Operation、Actor 或锁；避免同步派发到当前串行队列。
- 用 Swift Concurrency 前查 deployment target、API availability、隔离与 `Sendable`；不以不安全标注掩盖数据竞争。处理取消、过期结果及错误，适时清理请求、任务、计时器与观察者。
- 只有生命周期确实安全时用 `[unowned self]`，否则按需 `[weak self]`，并定义对象释放后的行为。无副作用的简单派生状态用计算属性，昂贵或需显式执行的逻辑用方法。
- 列表限制预取并发和解码尺寸，复用时取消旧任务并核对业务 ID；弱网或回前台通过协议游标补读与去重。配色使用[通用主题](../theme/MODULE.md)与项目主题设施。

## Validation
核对 workspace、scheme、Testables/TestPlans 与签名；在代表性设备覆盖 Swift/Objective-C 映射、回调线程、异常与取消。性能使用 Instruments 核对冷启动、滚动和峰值内存，记录机型、系统和网络。编译不等于真机或 XCTest；区分既有、工具链和新 warning。

## Failure Policy
`REPORT_LIMITATION`：未真机运行或未实测性能时，不推定已验收。
