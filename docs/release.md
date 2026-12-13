# 跑迹交付索引

## 2026-12-13 版本 1.5.0

Android 与 HarmonyOS 使用公开版本 1.5.0，内部构建号 41。安装包元数据分别保存版本名和构建编号。“我的”和“关于跑迹”只显示 v1.5.0。两套 Flutter 清单仍遵循工具链的版本字段格式。历史记录沿用当时的编号。

- [16 套主题的检查重点](ui-ux/02-page-inventory.md)涵盖总览、周统计、历史、运动中、总结、详情、个人页与课程。使用相同演示数据比较布局。退出再进入应保持所选主题和跑步记录。
- `theme_readouts_test.dart` 核验不同主题的读数、位置、进度及无数据状态。英文双倍字号下还要在横屏滚动课程说明、切换动作，跑中滚动配速提示后锁定并长按解锁。
- `version_sync_test.dart` 分别校验公开版本、构建号和双端资源。 `ui_regression_test.dart` 打开关于弹窗并校验可见版本。三组测试加入两端上传前检查。
- 本节描述发布输入。分发是否完成以对应提交的安装包哈希、上传回执和下载复核为准。鸿蒙沿用指定设备内测，未经授权的设备不能安装该包。

## 2026-12-12 开发基准

[069dbd0](https://github.com/yunianshu/PlayerApp/commit/069dbd05c5bedd4eb7e4adfb8f3a2d8f466afa0b) 整合了十款主题、鸿蒙底栏、跑前计算器、跑中预测、平均速度与未满一公里的末段统计。该提交的 Git 树为 `dbaf7ace4b51031c3cf5a25f84646291e8cf899c`，包含 108 个共享 Dart 文件。后续发布应使用包含检查脚本和公共鸿蒙配置修复的提交。

| 范围 | 核验结果 | 证据边界 |
| --- | --- | --- |
| Windows，标准 Flutter 3.47.5 | 静态分析无问题，应用测试与设计契约合跑 1119 项通过，契约单独复跑 17 项通过 | 17 项已计入合跑结果。都市导视单独验证了进入今日训练后返回日历 |
| 主机策略 | 基准提交的 Python 23 项和 Node 39 项通过。新增发布与配置检查后 Python 33 项通过 | 模拟上传前的失败分支，不调用外部分发服务 |
| Android | 从 069dbd0 干净检出构建 Debug APK，包名 com.runtrail.runtrail，版本 1.4.1+40 | SHA-256 为 `09dd88e4051bbf8aba6bab437be8969c6f3783f8251fb94a246e1cfd6400494a`。仅作编译验证 |
| HarmonyOS | 修复公共配置后，x86_64 Debug 无签名 HAP 已生成并通过 ZIP 校验，Flutter 命令在要求调试签名时退出 | 旧版截图回放可识别 39 号包的问题，40 号包只留存四款状态栏复测结果 |
| 历史分发 | [2026-12-02 版本 1.4.1+40](ui-ux/screenshots/theme-layouts/release.json) · [验收范围](ui-ux/10-acceptance-report.md) | 这两个安装包早于本次合并，不能用于证明本次交付。当前没有新版本上传回执 |

每次对外构建都应同步递增两套 pubspec 的构建号并提交。保留过往安装包版本和历史截图的原有编号。每次记录提交、平台、构建类型、包哈希、验证环境、失败与待测项。原生设备检查和下载结果分开记录。

## 2026-12-12 分发前演练

[9114d5b](https://github.com/yunianshu/PlayerApp/commit/9114d5b1a41ef68b260fcf43604c4eca06d9bdeb) 的干净检出与鸿蒙构建目录均匹配 108 个 Dart 文件。两端均为 1.4.1+40 调试包，未上传。[GitHub Actions](https://github.com/yunianshu/PlayerApp/actions/runs/48987928986) 的分析、测试、原生策略和 Android 构建均通过。

| 平台 | SHA-256 | 实测范围 |
| --- | --- | --- |
| Android Debug APK | `b79ae722fefa3f265522328c45f3e53f4993b29647e70ff86aa40cee6393b30f` | 构建及 94 项上传前专项检查通过，未做 Android 设备安装验收 |
| HarmonyOS x86_64 签名 Debug HAP | `6d022e456d0a10a18a73b9f7c6a5568293193fc4e29a29ccfd797f87a0cbc183` | 本机调试签名构建、94 项专项检查和模拟器安装成功。首次原生检查因输入法遮挡停止，修复等待逻辑后，单独重跑原生检查通过 |

专用 API 22 模拟器副本完成十款主题的进入与返回，留存 21 张本机截图。含都市导视进入今日训练。五款记录详情的时间和系统图标最低对比度为 14.18∶1，超过项目要求的 4.5∶1。新增两项输入法测试后，主机 Python 套件共 35 项通过。该结果不构成 ARM64 分发包的上传回执。

## 从固定提交准备发布目录

在主仓库提交需要交付的改动。使用全新短路径，避免覆盖旧发布目录或携带临时素材。下面的 PowerShell 示例从本地仓库只读复制已提交内容，发布副本停在指定提交。若目录已存在请另选路径。

```powershell
$revision = git rev-parse HEAD
$release = Join-Path (Split-Path $PWD.Path -Parent) ("rt-" + $revision.Substring(0, 10))
if (Test-Path -LiteralPath $release) { throw "请选择新的发布目录" }
git clone --no-hardlinks --no-checkout . $release
if ($LASTEXITCODE) { throw "克隆失败" }
git -C $release checkout --detach $revision
if ($LASTEXITCODE) { throw "检出失败" }
Set-Location (Join-Path $release app)
flutter pub get --enforce-lockfile
if ($LASTEXITCODE) { throw "请检查依赖锁文件" }
python -X utf8 -B tool/release_check.py prepare
if ($LASTEXITCODE) { throw "源码准备失败" }
```

- 使用 Python 3.12、标准 Flutter SDK，以及 Android build-tools 的 aapt（PATH 或 ANDROID_HOME）。鸿蒙另需 Pillow、DevEco 和[独立工具链](harmonyos.md)。仅在本机配置相应平台的签名与凭据。
- 准备步骤记录 HEAD、Git 树、双清单版本和全部 Dart 文件的 SHA-256，写入 `app/build/release-check/source.json`。脚本检查应用、设计契约输入、视觉脚本及未跟踪的 lib 和 assets 文件，包括被忽略的临时素材。失败时回到开发分支修正后重新检出。不要在发布副本里修功能。
- 构建前准备一次。执行 flutter clean 会删除基准，需重新准备和构建。若两个平台分别检出，在两处使用同一提交并各自准备。

## 上传前检查

Android 用标准 SDK 构建签名 APK。鸿蒙从同一提交准备专用模拟器的 x86_64 测试包和 ARM64 分发包，使用不同构建目录，保留 ARM64 构建目录用于源码复核。签名及安装方法见[鸿蒙流程](harmonyos.md)。使用自定义目录时，检查前将 RUNTRAIL_OHOS_STAGE 指向 ARM64 构建目录。

以下命令只检查，不上传。在发布副本的 app 目录中选择目标平台执行。鸿蒙示例需要先在专用 1320 × 2856、API 22 的 x86_64 模拟器安装对应测试包，打开中文首页，并准备有效的当周测试计划与演示记录。将 RUNTRAIL_HVD 设为该模拟器的实际连接标识，RUNTRAIL_HDC 设为 hdc 可执行文件路径。检查会切换主题，成功后返回自动模式。

```powershell
python -X utf8 -B tool/release_check.py verify apk build/app/outputs/flutter-apk/app-release.apk
python -X utf8 -B tool/release_check.py verify hap build/ohos/distribution/entry-default-signed.hap
```

| 检查 | 范围 |
| --- | --- |
| 两端共用 | 比对源码基准、构建时间、包名、版本名和构建号。运行版本显示、16 款主题读数、底栏安全区、五款记录主题状态栏、十款主题任务、配速、分段及设计契约测试。结束时复核源码与包 SHA-256 |
| 鸿蒙额外检查 | 比较隔离目录全部 Dart 文件，校验模拟器版本，实际进入十款主题并返回，检查底栏控件位置。对五款记录详情检测时间和系统图标，检查明暗方向及项目阈值 4.5∶1 |
| 验证边界 | 模拟器包与 ARM64 分发包架构不同。同版本检查无法证明两包逐字节等价。Android 的原生安装、鸿蒙真机扫码、持续定位和实际读屏仍需独立验证 |

两条 Fastlane 上传入口都会重新执行检查，任一步失败就停止。每次运行保留独立目录，只有全部成功才写入 `build/release-check/<平台及哈希前缀>-*/verified.json`。检查失败不得复用旧回执。修复后重跑，原始截图留在本机；归档前移除设备标识和个人数据。

获得明确上传授权后再使用相应 Fastlane 入口。上传后核对远端下载文件或签名清单，把验证结果和下载回执关联到同一提交及包哈希。失败时保留上一份已验证包和签名身份，不通过降低已安装应用的版本号回退。
