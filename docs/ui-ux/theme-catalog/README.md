# 16 款外观运行验收

[打开双栏对照](index.html)，可任选两款主题查看同一生产页面，也可切换到 Android 或 HarmonyOS 的系统截图。

最终全套 Flutter 测试通过 1,061 项，Pencil 与业务实现的设计契约通过 17 项，静态分析未发现问题。课程 B 专项 44 项包含在全套测试内。[命令、验证计数与源文件校验值](verification.json)

## 覆盖

| 环境 | 操作与证据 |
|---|---|
| Flutter，390 × 844，中文 | 16 种主题各 21 个页面，共 336 张。含首页、课程、统计、训练、安排、分享、跑步中及 AI 设置与调整流程。[页面样本](pages/plum) |
| Flutter，320 × 640，中文 200% | 16 种主题各 4 个场景，共 64 张。含选课、跟练、跑步中、体重录入。[窄屏样本](tasks-320/plum) |
| Flutter，640 × 320，中文 200% | 16 种主题各 1 张。滚动至 11 月 27 日所处的整周，再验证该日期可被点中并保存实际日卡画面。[横屏样本](landscape-calendar/plum) |
| Android API 30 模拟器，英文 | 从「我的」进入外观选择，依次滚动选择 16 个手动主题，返回首页后系统截屏。最后恢复自动。核对 16 个原图的 SHA-256，首页中与各自背景色每通道相差不超过 8 的像素占比为 20.2%–71.4%。[16 个系统首页](android-overview.webp) · [逐图校验值及安装包 SHA-256](android/results.json) |
| Android，390dp，英文 | 十款新增主题逐个打开课程、选择跑后拉伸、检查左侧动作，按系统返回后确认退出。共 20 张选课与播放器实图。[山野测绘选课](android/atlas/alpine/courses.png) · [山野测绘播放器](android/atlas/alpine/course.png) |
| Android，320dp／系统字体 200%，英文 | 在梅色花笺中进入拉伸、暂停、切换到右侧、返回左侧、继续和退出。1.4.0+38 的底栏首屏可点按，完整照片的原生实测高度从 1.4.0+37 的 59.5dp 提升至 206dp。统计页另测 Log weight，系统读出完整英文日期和测量提示。[选课](android/atlas/narrow/courses.png) · [改前原图](android/atlas/narrow-37-course.png) · [改后播放](android/atlas/narrow/course.png) · [暂停](android/atlas/narrow/paused.png) · [右侧](android/atlas/narrow/right.png) · [体重弹窗](android/weight-editor-320.png) |
| HarmonyOS API 22 模拟器，中文 | 系统级主题切换、强停后重启、课程进入与返回、统计与体重录入、训练计划。原始截图与复现环境由 HarmonyOS 报告列出。[HarmonyOS 验证](../screenshots/themes-16/harmony/README.md) |

416 张中文 Flutter 截图采集于 1.4.0+37，对应 48 次场景执行，每个目录的 `result.json` 记录尺寸、字号、场景和退出码。截图使用实际生产 Widget 树、进程隔离的 SQLite 测试库及本地样例计划。测试引擎显式加载随包字库，使各主题的中文字形和度量可重复。Android 与 HarmonyOS 截图来自各自系统显示服务。1.4.0+38 在 390dp 和 320dp／200% 重新采集的梅色花笺中文播放器，与两张归档 PNG 字节一致。Android 的 16 个系统首页、20 张 390dp 课程画面和体重弹窗来自 1.4.0+37 Debug APK，SHA-256 为 `958402b89ed2cc03a42c21e1ad4a8d63ceba7a32acba875e386e6eb8259ffc4f`。英文 320dp 的四张最终系统帧来自 1.4.0+38，APK SHA-256 为 `652b380e65acf96a4086bde51ba6b90eb808b44db47910d73e7be64c890e3dfb`。播放器原图的实拍背景覆盖纵向第 376–787 行，系统显示密度为每 dp 两个物理像素。初次在主机同时编译和绘制截图时，模拟器冷启动曾弹出系统「等待」。最终轮通过设备端 SHA-256 核对已安装包，从运行中的首页重新执行全流程，未出现「等待」弹窗。

## 交互与设计契约

- 逐个点选 16 款并读取实际持久化配置，验证原六款稳定标识、十款新标识、启动图标映射与自动模式。大字选择列表按语义找到名称并实际命中每个可滚动选项，触控高度至少为 48dp。
- 每款主题运行四条 320dp／200% 流程。选课后可暂停、继续识别并切换动作；跑步中可锁屏和长按解锁；月历可跨月择日；体重弹窗可展示输入错误，在键盘占用 240dp 时仍能保存并读回正确体重。日期逐字检查落在同一行，辅助技术读出本地化长日期。[专项测试](../../../app/test/theme_catalog_workflows_test.dart)
- 对应 Pencil 导出的 16 组颜色与形状、字体和排版令牌逐一匹配，另有一组共用尺寸与主题顺序检查。透明颜色按 sRGB 的 8 位通道逐个比较。[17 项设计契约](../../../app/design_preview/design_contract_test.dart) · [Pencil 导出](../design/pencil.json)
- 按钮对比度测试从实际渲染的文字样式取前景色，在主、次按钮及不同底板上断言 4.5∶1。Tab 底部、训练页、中文字体后备及对话框在系统大字号下另有回归覆盖。[按钮测试](../../../app/test/button_contrast_regression_test.dart) · [导航避让](../../../app/test/tab_content_clearance_test.dart) · [训练主题](../../../app/test/training_theme_test.dart)

## 动作图鉴

新增十款外观采用选定的 B 方向。每个课程入口把课名、动作数、实际时长、三张动作实拍和简介放在同一张可点按的卡片中。整卡的无障碍提示为「开始课程」，点选后开始计时。播放器保留侧别、当前动作和剩余时间。暂停、继续、前后动作以及系统返回触发的退出确认都从真实课程入口验证。[选课](pages/plum/courses.png) · [播放器](pages/plum/course.png) · [320dp 大字播放器](tasks-320/plum/course.png)

专项测试在 390dp 和 320dp／200% 下分别验证 16 款外观。1.4.0+38 的英文大字场景预留 24dp 状态栏及 48dp 导航栏，按原片比例换算绘制矩形，再与真实滚动视口取交集。十款新增主题载入全部随包字库后，整幅画面实际可见高度均为 206dp；回退字库下为 148–206dp。两种字体环境均超过 144dp 验收线，暂停首屏可用，读屏保留 Left side 和 Right side。原六款保留单封面课程列表和原播放控件，新增十款检查三图和标题的归属、包内图片解码、横向顺序、开始提示、暂停后时间冻结、继续后倒计时恢复以及左右侧素材。六步热身均验证对应原片的回退实帧保持原始取景，其中踝关节环绕和高抬腿的原片为下肢取景。[课程专项测试](../../../app/test/course_atlas_workflows_test.dart)

## 复现

本次 Flutter 引擎为 3.47.5，Dart 3.13.4。仓库根目录运行以下命令。截图输出请使用空目录，Android 自动化目标为专用测试模拟器。

```powershell
Push-Location app
flutter analyze --no-pub
flutter test --no-pub --concurrency=3 -r expanded
flutter test --no-pub -r expanded design_preview/design_contract_test.dart
flutter build apk --debug --target-platform android-x64 --no-pub
Pop-Location
python docs/ui-ux/visual-regression/capture_catalog.py (Get-Command flutter).Source app build/theme-review
python docs/ui-ux/visual-regression/android_catalog.py (Get-Command adb).Source emulator-5584 app/build/app/outputs/flutter-apk/app-debug.apk build/android-theme-review --atlas
python docs/ui-ux/visual-regression/android_catalog.py (Get-Command adb).Source emulator-5584 app/build/app/outputs/flutter-apk/app-debug.apk build/android-english-320 --narrow-atlas-only
```
