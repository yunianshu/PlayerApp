# 性能与渲染稳定性

2026-12-01。相同月份的 180 条运动记录从首屏一次挂载 180 条降到 10 条，仍可滚动到最早一条。Android 模拟器的冷启动在两次实验中方向不同。启动、切页及内存分别按构建模式和采样批次记录。

## 历史记录与刷新

| 同一输入与操作 | 修改前 | 修改后 | 核验方式 |
|---|---|---|---|
| 390 × 844 dp，单月 180 条，打开历史页 | 挂载 180 个记录标题 | 挂载 10 个，减少 94.4% | 统计已进入元素树的实际记录项，并滚动至最早一条。包含视口缓存区域 |
| 切换月份 | 读回全部跑步记录，在视图中筛选 | SQLite 只读目标自然月；过期请求的结果无法覆盖新月份 | 检查月界与跨月数据、空月及返回后更新 |
| 已读到记录，再出现数据库错误 | 首页、统计、历史和个人页用整页错误替换内容 | 四页保留已加载数据，各自显示可重试的提示；统计继续显示上次读到的个人纪录 | 刻意让临时库查询失败，恢复后重试，核对快照与新结果 |

挂载数量反映首屏在内存中建立的记录行，不能直接换算为滑动帧率。数据库仍使用原有记录及日期规则。实现和断言见[历史列表](../../app/lib/pages/history_page.dart)、[本地查询](../../app/lib/data/database.dart)与[记录回归](../../app/test/record_pages_audit_test.dart)。

## 最终交付包与冻结基线

关闭 HarmonyOS 模拟器，等待构建、全量测试与 Flutter 截图结束后，在同一 Android 模拟器先后重装冻结基线与最终包。冷启的计时终点是系统显示 Activity。最终底栏也已在该安装包上检查，系统三键后的背景完全遮住下层文字。

| 实测指标 | 冻结基线 | 最终包 |
|---|---:|---:|
| Debug 三次进程冷启动，ms | 2746 / 2461 / 17499 | 3555 / 2669 / 3613 |
| Debug 冷启动中位数 | 2746 ms | 3555 ms |
| Debug 操作四个主标签、回首页后的总 PSS | 346.44 MiB | 339.00 MiB |
| Debug 首轮切页帧事件 | 228 | 300 |
| Debug 构建 / 光栅化 / 引擎总耗时 P90 | 4.75 / 28.97 / 45.30 ms | 5.91 / 18.06 / 26.91 ms |

最终三次冷启动的中位数增加 809 ms。基线有一次 `am start -W` 超时后读取的系统 `Displayed` 记录，为 17.499 秒。两版未计入的安装后预热分别为 3309 和 3021 ms。此前同机另一批曾观察到中位数下降，因此当前样本无法支持稳定的启动提速结论。[本轮基线的启动与内存](visual-regression/android-final-reference/android.json) · [最终包的启动与内存](screenshots/after/android/android.json) · [本轮基线帧时间](visual-regression/android-final-reference/flutter-frames.json) · [最终包帧时间](screenshots/after/android/flutter-frames.json)

| 最终 Profile 包，第一组平衡顺序 | 冻结基线 | 最终包 |
|---|---:|---:|
| 两批合并的帧事件数 | 599 | 547 |
| 构建 / 光栅化 / 引擎总耗时 P90 | 2.07 / 16.85 / 27.45 ms | 3.15 / 21.39 / 43.50 ms |
| 任一阶段超过 16.667 ms | 65 / 599（10.85%） | 157 / 547（28.70%） |
| 回首页后的 PSS 中位数 | 137.36 MiB | 139.54 MiB |

第一组最终包的两批光栅 P90 分别为 17.40 和 36.93 ms，基线的两批为 16.70 和 17.67 ms。末批对合并结果有较大影响。Debug 单轮和 Profile 预热采样均如实保留，帧事件不换算为设备实际丢帧率。[最终包第一组四批原始值及哈希](visual-regression/android-profile-final/runs.json)

再将安装顺序完全颠倒，复测同一对 Profile APK。反序组的光栅 P90 为 43.89 → 38.90 ms，与第一组方向相反。合并两组后，每版各有四次重装、四轮预热和四轮采样。两版合并光栅 P90 接近，最终包的超预算事件比率和进程内存较高，PFM1 继续跟踪。[反序组四批原始值及相同包哈希](visual-regression/android-profile-final-reverse/runs.json)

| 最终 Profile 包，两组共八批 | 冻结基线 | 最终包 |
|---|---:|---:|
| Flutter 帧事件数 | 1022 | 1024 |
| 构建 / 光栅化 / 引擎总耗时 P90 | 3.22 / 34.83 / 66.13 ms | 3.88 / 34.35 / 65.64 ms |
| 构建或光栅阶段超过 16.667 ms | 290 / 1022（28.38%） | 354 / 1024（34.57%） |
| 回首页后的进程总 PSS 中位数 | 135.02 MiB | 139.19 MiB |

## 定位 Android 切页波动时的初测

使用单独的 Android API 30 x86_64 模拟器、主机 GPU、780 × 1688 物理像素、320 dpi。基线为修改前冻结的本地源码，包含任务开始时已经存在的配速与语言修改。前后使用同一 Flutter 3.47.5 工具链。下表的 P90 取排序后第 `ceil(0.90 × 样本数)` 个值。每次切页依次点击课程、统计、个人、首页两遍。

| 首轮 Debug 的观测项 | 修改前 | 修改后 |
|---|---:|---:|
| 强停后启动至 Android Activity 显示，三次样本，ms | 5621 / 3599 / 4268 | 3580 / 3661 / 3987 |
| 上项中位数 | 4268 ms | 3661 ms |
| 回首页的进程总 PSS | 321.56 MiB | 341.22 MiB |
| 单次切页观测的 Flutter 帧事件 | 290 | 267 |
| 构建 / 光栅化 / 引擎总耗时 P90 | 5.55 / 16.83 / 24.36 ms | 9.36 / 19.65 / 42.16 ms |
| 构建或光栅任一阶段超过 16.667 ms | 36 / 290 | 61 / 267 |

首次实验中，进程冷启中位数缩短 607 ms（14.2%）。两版各自的首次安装预热 17192 / 4854 ms 单独记录并排除。`am start -W` 衡量 Activity 显示，品牌启动片结束、数据就绪和可交互时刻均在另一条链路上。Android 窗口统计只返回 10 个窗口帧，Flutter 帧时间采用引擎的 `Flutter.Frame` 事件。[初测基线](screenshots/before/android/android.json) · [底栏定向优化之前的读数](visual-regression/android-first-after/android.json) · [基线帧记录](screenshots/before/android/flutter-frames.json) · [底栏定向优化之前的帧记录](visual-regression/android-first-after/flutter-frames.json)

### 平衡安装顺序后的预热切页

为复核首次切页较慢的读数，在相同设备上按新版、旧版、旧版、新版分四批安装。每批重启进程，先运行八次相同切页，再记录八次切页。每版合并两批帧事件；PSS 取两批回首页后的中位数。PSS 按 1024 KiB = 1 MiB 换算。渲染阶段超预算的比例只在已上报的 Flutter 帧事件中计算，不能用作系统实际丢帧率。

| Debug，平衡顺序 | 修改前 | 修改后 |
|---|---:|---:|
| 帧事件数 | 580 | 590 |
| 构建 P90 | 5.55 ms | 5.62 ms |
| 光栅化 P90 | 16.54 ms | 16.44 ms |
| 引擎总耗时 P90 | 24.83 ms | 24.46 ms |
| 至少一个阶段超过 16.667 ms | 51 / 580（8.79%） | 57 / 590（9.66%） |
| 进程总 PSS 中位数 | 327.94 MiB | 340.48 MiB |

平衡顺序后，两版的三个阶段 P90 接近。Debug 版多用约 12.54 MiB PSS。单次切页和随后两批预热数据均保留在仓库中。[四批索引及包哈希](visual-regression/android-warm/runs.json) · [采样脚本](visual-regression/android_repeats.py) · [引擎帧采集](visual-regression/android_frames.dart)

### Android Profile 预编译构建

两版另以 `flutter build apk --profile --no-pub --target-platform android-x64` 生成 AOT 包。在同一台模拟器完成两组四批采样，第二组颠倒安装次序。每版共 4 次安装，以下各项按每组的实际帧事件或 PSS 计算。

| Profile 同机实测 | 冻结基线 | 界面重构版 |
|---|---:|---:|
| 第一组，构建 / 光栅化 / 总耗时 P90 | 3.44 / 17.86 / 30.24 ms | 4.47 / 21.12 / 44.45 ms |
| 反序第二组，构建 / 光栅化 / 总耗时 P90 | 5.48 / 25.11 / 52.17 ms | 6.43 / 32.46 / 69.75 ms |
| 合并帧事件数 | 1084 | 1042 |
| 合并构建 / 光栅化 / 总耗时 P90 | 4.17 / 20.59 / 43.56 ms | 5.11 / 25.13 / 55.21 ms |
| 至少一个阶段超过 16.667 ms | 253 / 1084（23.34%） | 261 / 1042（25.05%） |
| 回首页的进程总 PSS 中位数 | 137.14 MiB | 139.98 MiB |
| APK 大小，字节 | 58,625,754 | 59,739,986 |

同一二进制跨批也有较大波动，两组内重构版的光栅化 P90 均高于基线。Profile 内存差约 2.84 MiB，明显小于 Debug 的差值。两个 APK 的主要体积差来自预编译 Dart 文件 `lib/x86_64/libapp.so`，其归档大小增加 1,114,112 字节。PSS 只反映取样时的进程占用，长期泄漏需要持续运行的堆和系统数据才能判断。[第一组原始数据](visual-regression/android-profile/runs.json) · [反序组原始数据](visual-regression/android-profile-reverse/runs.json)

### 导航合成路径的定向实验

为排查光栅化耗时，在隔离源码中构建了两个 Profile 变体。每组都再次安装同一份冻结基线，获得该时段的参照值。表内每项为相应组的基线 → 实验包。

| 实际改动 | 光栅化 P90 | 引擎总耗时 P90 | 构建或光栅超预算占比 | 回首页的 PSS 中位数 |
|---|---:|---:|---:|---:|
| 单独合成导航背景，把页面绘制隔离到 RepaintBoundary，标签直接应用选中样式 | 38.20 → 37.03 ms | 70.83 → 71.56 ms | 27.85% → 33.74% | 136.93 → 137.63 MiB |
| 仅对玻璃主题可操作的导航区域做模糊，系统底部安全区单独铺色 | 36.13 → 33.22 ms | 64.91 → 66.17 ms | 28.57% → 32.73% | 136.26 → 138.90 MiB |

两个变体都略微缩短了组内光栅 P90，同时观察到更多至少一个阶段超出 16.667 ms 的帧事件。单项指标足以提示排查方向，尚不足以证明整体切页更流畅。[独立绘制实验](visual-regression/android-repaint-test/runs.json) · [系统安全区实验](visual-regression/android-inset-test/runs.json)

随后又用同一时段的重构版与安全区实验包直接对照。构建 P90 为 7.37 → 5.45 ms，光栅化 P90 为 37.52 → 29.55 ms，引擎总耗时 P90 为 72.90 → 59.89 ms，超预算占比为 32.18% → 22.97%。PSS 为 140.48 → 140.74 MiB。系统截图同时发现，完全移走模糊却沿用半透明底色，会在 Android 三键下露出列表文字。交付版只模糊可见玻璃按钮条，系统安全区铺同色实底；原本完全不透明的高燃运动底栏跳过模糊。独立重绘和取消标签样式动画的实验未进入交付代码。[直接对照原始数据](visual-regression/android-inset-direct/runs.json) · [系统按钮下的文字修复](visual-regression/android-inset-correction.webp)

## 动画与图形

最终 Android 安装包的系统录像覆盖首页、课程、统计、个人与切换高燃运动后的首页。解码时长 8.65 秒，共 117 帧。逐帧检查应用内容区域，未出现整片近似纯色的过渡帧（像素值标准差阈值为 8）。另抽帧检查了选项面板、选中状态、系统键背景和回到首页的位置。该检查能发现整片内容被清空，局部抖动仍需结合可见锚点观察。编码帧率与设备实际刷新率有不同口径。[原始录像](visual-regression/android-navigation.mp4) · [帧检查结果](visual-regression/android-motion.json) · [可复跑的录制与解码脚本](visual-regression/android_motion.py)

早期模拟器运行曾显示浅色渐变缺失。对同一旧版 APK 改用主机 GPU 后，渐变恢复。正式 Android 对照两侧均使用主机 GPU，软件渲染器的差异另行留样。[同一安装包的渲染器对照](visual-regression/android-gpu.webp)

## 复测入口与边界

以下命令从仓库根目录运行，使用单独的 780 × 1688、320 dpi 测试模拟器。每个构建模式分别提供其修改前、后两个 APK 和单独输出目录。详情、安装包校验和与其他平台结果可在[测试报告](09-test-report.md)及[平台验证](平台验证.md)核查。

```powershell
python docs/ui-ux/visual-regression/android_repeats.py emulator-5584 build/ui-profile-packages/before.apk build/ui-profile-packages/after.apk build/ui-frame-review --first after
python docs/ui-ux/visual-regression/android_repeats.py emulator-5584 build/ui-profile-packages/before.apk build/ui-profile-packages/after.apk build/ui-frame-review-reverse --first before
```

本次样本不足以估计用户设备的启动分位数、功耗、长时间 GPS 追踪内存或生产掉帧率。HarmonyOS 已安装运行并核对主要导航和操作，iOS 仍缺原生运行环境。两者均未引用上述 Android 数值。
