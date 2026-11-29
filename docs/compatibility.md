# TrollStore 兼容性记录

目标是覆盖 TrollStore 用户的设备组合，代码不按 iPhone 14 Pro Max 硬编码。宿主安装范围与窗口后端能力分开记录，不能仅凭可编译或可安装就宣称全部兼容。

| 系统范围 | HaruGalaxy 0.3.12 宿主构建目标 | 外部窗口/后台状态 |
| --- | --- | --- |
| iOS/iPadOS 14.x（TrollStore 支持版本） | 包含，iOS 14 样式回退 | 接口检测；上游 FrontBoard 已知限制，未实测 |
| 15.x | 包含，动态接口检查 | iPhone12/15.4.1(19E258)的0.3.10日志：870游戏盒及Telegram画面异常，进程/presenter创建无报错；无图层/像素证据。保留按App兼容画布与显示诊断，未确认修复 |
| 16.0–16.6.1 | 包含 | iPhone14 Pro Max/16.2的0.3.9日志确认原应用交接route2完成并获打开请求接受；guest键盘报告可见但未证实可输入，PID托管接口缺失；用户报告部分底部按钮不响应。0.3.10修正安全区及不完整键盘准备，未有本版设备结果 |
| 16.7 RC（20H18） | 包含 | 未实测 |
| 17.0 | 包含 | 未实测 |

以上依据 [TrollStore 官方支持范围](https://github.com/opa334/TrollStore#trollstore)：14.0 beta 2–16.6.1、16.7 RC（20H18）、17.0。不包括一般的 16.7.x 或 17.0.1 及以后版本。

当前仅构建 arm64，适用于该范围内的 64 位 iPhone/iPad 应用目标；未声明所有硬件组合均已验证。iPad、不同显示缩放、横竖屏和外接输入需要单独记录。

0.3.5 的透明玻璃控件使用旧版 UIKit 材质适配当前支持范围。`UIGlassEffect` 为 iOS 26+ API，不能因此扩大 TrollStore 安装范围；旧系统上的效果是 Liquid Glass 风格实现。

日志环境段提供机器型号、精确系统 build、关键 selector 可用性及相关 entitlements 观察值；事件段记录接口实际调用和系统拒绝/失效情况。接口存在也不等于系统允许调用，须结合实际结果。

## build19 方向与运行方式

同一 arm64 包保留 UIDeviceFamily1/2，iPad 支持四方向，工作区独立跟随 UIDevice 方向。便携几何回归包含768×1024、834×1194、1024×1366及对应横屏、375×1024分屏尺寸。没有iPad真机验证。

FCCEA日志中build18有两次启动，目标应用零图层在原始画布重开后仍为零；另一应用出现键盘图层，宿主可见状态有来自searchScreen的记录。不能用跨会话的旧采集证明当前触摸路由。build19禁用缺失完整API时的主动guest键盘选择并自动采集图层变化；未确认guest键盘或底部点击修复。

最小化保活依赖BKS授权；系统挂起不强制冻结。用户明确关闭使用RunningBoard原始process handle精确结束请求，需要相应运行权限并检查实际退出；无法保证所有系统都会批准。

## 0.3.14 / build20

3BEF最新会话475条记录来自iPad7,5、iPadOS16.3(20D47)、0.3.13(19)。场景方向3但原生帧与内容尺寸没有换算，presenter含90度旋转，wrapper又直接重写其bounds。build20把场景帧统一转换为原生坐标，并保留UIKit视图几何、在自有父容器抵消其呈现旋转。5Hz重力方向补充后台通知，不承诺系统在任何状态下都持续投递。

用户报告原应用和小窗同时播放；新会话入口先结束旧handle对应进程，确认退出后重新启动再建场景。日志没有音频采集，不能把两个登记图层解释为两个播放器。新版本横屏画面/触摸、运动投递和单路声音仍待真机验证。

## 0.3.21 / build31 floating capture privacy

Extends the existing secure-text-derived layer mechanism to the exact app-owned floating window and binder root, with a default-on switch. Existing assistant-only protection is separate. Local fallback during UIScreen capture hides only floating surfaces when either required layer cannot be protected. Screenshot notifications occur after capture, so unsupported screenshot hiding is not claimed.

Runtime mask readback and simulator state/lifecycle checks cannot certify remote meetings or screenshots on all supported iOS/iPadOS versions. Verify the user's actual meeting app, OS and capture path using a second participant and local screenshots. The ordinary app view and native underlying meeting remain outside the new policy.
