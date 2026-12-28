# iOS 构建

iOS 由本仓的 Swift 界面和 Kuikly 工程构成，使用随仓分发的判据。在 GitHub Actions 的 macOS 运行器上编译。

## 一、这套东西怎么分工

| 在哪 | 干什么 |
|---|---|
| `shared/src/commonMain/` + `shared/src/iosMain/`（本机，Windows 也能改） | 界面与逻辑，和安卓共用 `commonMain` |
| `iosApp/iosApp/*.swift` / `*.m` | iOS 壳：渲染容器、图片适配器、路由适配器、日志适配器 |
| `iosApp/project.yml` | Xcode 工程描述。`.xcodeproj` 不手搓、不入库，现场用 XcodeGen 生成 |
| `iosApp/Podfile` | 只装 Kuikly 的 iOS 渲染器（`OpenKuiklyIOSRender`） |
| `.github/workflows/ios-sim.yml` | 云上编译：模拟器包 + 未签名 ipa |

**共享代码怎么进 App**：gradle 编出 `shared.framework` → 拷到 `iosApp/Frameworks/` →
XcodeGen 生成的工程把它静态链进主二进制。不走 CocoaPods 管业务代码，所以 Windows 上的安卓构建不受影响。

---

## 二、本地能验证什么

```powershell
cd apps\android\kuikly
.\gradlew.bat :shared:tasks --all | Select-String linkDebugFramework
```

能列出 `linkDebugFrameworkIosArm64` / `linkDebugFrameworkIosSimulatorArm64` 就说明 iOS target 配好了。
⚠ 真正编译必须在 macOS 上（Kotlin/Native 的 Apple 目标不支持交叉编译），Windows 只能做配置检查。

---

## 三、云端编译怎么跑

仅在主仓手动触发兼容工程验证。模拟器包使用 `-f sim=1`，仅验证实机包可省略此参数。

```powershell
gh workflow run ios-sim.yml
gh run list --workflow=ios-sim.yml --limit 3
gh run watch
```

跑完在 Actions 页面的 **Artifacts** 下载：

| 产物 | 是什么 |
|---|---|
| `iosApp-simulator.zip` | 能装进 iOS 模拟器的 `.app`（未签名） |
| `iosApp-unsigned-ipa` | 实机用未签名 `.ipa`（约 20 MB，要自签才能装，见第五节） |

如需纯 Swift 实机包，请使用仓库根目录下的 `python tools/ios出包-主仓.py`。

---

## 四、共享层能力对接状况

共享层通过 `Platform` 这个注入点跟宿主通信。iOS 侧由
`shared/src/iosMain/kotlin/com/xlr/k/PlatformIos*.kt` 全部写好，入口是 Swift 里的
`PlatformIos.shared.install()`。

| 能力 | iOS 实现 | 说明 |
|---|---|---|
| 读/写配置 `get`/`put` | `NSUserDefaults` | 记录、皮肤、LLM Key 都走这里 |
| 请求 `chat`/`list` | ktor + `NSURLSession` | 与安卓 OkHttp 同步调用等价 |
| 流式解卦 | Ktor 按行读 SSE | 仅在正常结束且正文非空后替换速断 |
| 主解卦后台任务 | `ReadingJobs` 与 `ReadingBackground` | 按卦例编号保存进度，独立于页面 |
| 实时活动 | `ReadingShared/` 与 `ReadingWidget/` | iOS 16.2 起支持锁屏，机型支持时也显示在灵动岛 |
| 触感 `haptic` | `UIImpactFeedbackGenerator` | 三档 = light/medium/heavy |
| 剪贴板 `copy` | `UIPasteboard` | |
| 导出 `saveFile`/`saveFileAs` | 写临时目录 + `UIActivityViewController` | iOS 沙盒没有「静默存到下载目录」，都会弹分享面板 |
| 默认导出目录 | 置空 | 共享层自动退化成每次弹面板 |
| 导入 `pickText` | 未实现 | 要 `UIDocumentPickerViewController` + delegate |
| 打开链接 `openUrl` | `UIApplication.openURL` | |
| 收键盘 `hideIme` | `endEditing(true)` | |
| 版本/包名/屏幕 | `NSBundle` / `UIScreen` | 屏幕给物理像素，和安卓同口径 |
| 日志 | `KRLogModule` 适配器 | 没有它，Kotlin 侧异常在 iOS 上完全看不见 |
| 自更新 | 置空 | App Store 不允许 App 内自更新 |
| 返回 `onBack`/`exitApp` | 置空 | iPhone 没有系统返回键，走手势 + 页内按钮 |
| 实时雾 `realtimeFogAvailable` | `false` | 走静态雾降级（`FogShader.metal` 是另一条路） |

**已知未做**：文件导入 `pickText`、iPhone 安全区的实测微调。
隐私清单已加（`PrivacyInfo.xcprivacy`，声明 NSUserDefaults 用途）。

---

## 五、生成 ipa（不要 688 年费）

workflow 里的 `ipa` job 直接产出**免签名**的 `iosApp-unsigned.ipa`。
但免签名 ipa 装不进 iPhone —— iPhone 只接受有签名描述文件的 App。不花年费的装法是自签：

1. 在 Windows 上装 [Sideloadly](https://sideloadly.io/)（或 AltStore）
2. iPhone 用数据线连上，Sideloadly 里选这个 ipa
3. Apple ID 填自己的（**免费账号就行**，不用开发者计划）
4. 装完在 iPhone「设置 → 通用 → VPN与设备管理」里信任你的证书
5. 有效期 **7 天**，到期重签一次

其他路：¥688/年开发者计划（可 TestFlight 分发、可长期）、Mac 上用 Xcode 免费账号跑一次（同样 7 天）。

---

## 六、踩坑记录

- **`iosMain` 源集要手动建**：加了 `androidTarget()` 之后默认层级模板不生效，
  `val iosMain by getting` 会报 `KotlinSourceSet with name 'iosMain' not found`，
  必须 `by creating` 再 `dependsOn(commonMain)`。
- **framework 名必须叫 `shared`**：`XLRRenderViewController.m` 的 `fetchContextCodeWithPageName`
  回调就是按这个名字找入口，改名会导致运行时白屏。
- **`-ObjC` 链接参数不能省**：Kuikly 渲染器用类别扩展 UIKit 类，静态链接不带这个参数那些类别不会被加载。
- **`core-render-ios` 的版本号没有 Kotlin 后缀**：`core` / `compose` / `core-render-android` 是
  `2.30.0-2.1.21` 这种「Kuikly 版本-Kotlin 版本」，iOS 渲染器只写 `2.30.0`。
- **Kotlin/Native 没有 `Dispatchers.IO`**：网络层走 ktor，或者自己抽 `expect/actual`。
- **Kotlin/Native 绑定的 `NSURLSession` 只有单参数重载**：带 `completionHandler` 的那个没生成。
- **`~/.konan` 要缓存**：不缓存每轮白等几分钟重下几百 MB，workflow 里已经配了。
- **Xcode 27 起 iOS SDK 最低部署目标是 15.0**：Pods 里的老配置要在 `post_install` 里一起抬上来。
- **模拟器包要限定架构**：`generic/platform=iOS Simulator` 默认连 x86_64 一起要，
  而 framework 只有 arm64 ⇒ 加 `ARCHS=arm64 EXCLUDED_ARCHS=x86_64`。
- **资源要在 `Assets/` 子目录里找**：Kuikly 默认从 bundle 根找，适配器要指到子目录，
  否则界面画出来但没有图片。
- **iOS 的画面只能在 iPhone 上看**（Windows 跑不了模拟器）：界面适配类的事（安全区、键盘、手势）
  以实机为准。

## 七、后台解卦与实时活动

“让模型解卦”会申请一段由 iOS 决定的后台运行时间。切到其他应用后，流式解卦仍可继续。系统收回运行时间或连接意外中断时，应用会把已收到的文字作为未完断辞留在原卦例。重新解卦需要确认，可能再次计费。已保存的本机速断会保留，只有完整的模型断辞才会替换它。

智谱官方直连在“大模型”设置里默认选中“后台优先”。收到任务编号后，即使应用被挂起，服务商也可以继续处理。回到前台或重新打开应用时，遂问用原任务编号查询全文。选择“逐字显示”可改用流式请求。其他直连接口和中转使用流式请求。服务商明确拒绝异步接口时，应用才会改发一次流式请求。提交超时、结果暂时查不到时均不会自动重新发起解卦。

实时活动只显示阶段和用时。点击后打开原卦例。进程挂起期间无法实时获知远端完成时间，活动过期后会提示回到应用查看。关闭实时活动不影响请求。侧载重签时需保留 `PlugIns/ReadingWidget.appex` 并为扩展签名，扩展包名应为主应用包名加 `.ReadingWidget`。

### 验证

在 Apple 芯片 Mac 的 `apps/android/kuikly` 目录运行 `./gradlew :shared:iosSimulatorArm64Test`。测试使用 Ktor 模拟服务，无需真实密钥。

实机检查时断开调试器，避免它影响系统挂起时机。

1. 发起解卦后切换应用或锁屏。短请求完成后，点实时活动应打开同一条卦例。锁屏不显示所问、断辞和模型设置。
2. 流式请求出字后断开网络。重启后从卦例详情查看未完断辞，检查速断仍在，取消重新解卦不会发请求。
3. 智谱显示“已提交”后长时间离开或重新打开应用。核对只查询原任务，没有第二次提交。另起一卦时，旧结果只能写回原记录。
4. 在不支持灵动岛的设备或关闭实时活动后再试，确认解卦和草稿恢复仍可使用。
