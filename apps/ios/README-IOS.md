# 遂问 iOS

应用使用 SwiftUI、UIKit 和 Metal。实时活动扩展在 `ReadingWidget/`，点击锁屏卡片或灵动岛可打开对应卦例。智谱直连可启用后台解卦，回到应用后查询已受理的任务。流式连接中途结束时，未完成文字留在卦例详情里，可手动重试。

## 编译

装有 Xcode 26 与 XcodeGen 的 Mac 可在仓库根目录运行这两条：

```bash
bash apps/ios/Tests/check.sh
bash apps/ios/ci-device.sh "$(git rev-parse HEAD)"
```

IPA 在 `apps/ios/iosApp-unsigned.ipa`，在 iPhone 安装前需要签名。

也可以触发 GitHub Actions：

```bash
gh workflow run ios-sim.yml -f sim=0
gh run watch
```

在当前运行的 Artifacts 下载实机包。参数 `sim=1` 另外构建模拟器包，`sim=2` 跑界面测试。

## 开源判据

Swift 的资料表由 `apps/ios/generate-data.mjs` 从本仓开源手机版的 `JudgeData.kt` 生成。
模型提示词来自 `apps/shared-judgment/src/`。常规构建只编 Swift 与 Metal。

- 数据或提示词变动后，运行 `node apps/ios/generate-data.mjs`。
- 对照测试运行 `bash apps/ios/Tests/check.sh --parity`。此项检查需要 JDK 17、Kotlin 2.1.21 及 `KOTLINX_DATETIME_JAR` 指向 `kotlinx-datetime-jvm` 0.6.2。
- 对照覆盖时间取数、报数、农历、事类、体用、断辞、依据、模型上下文和三宫具象。产物由同一套 Swift 源码构建。
