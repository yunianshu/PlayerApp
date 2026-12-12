# HarmonyOS 十六主题原生验证

在同一台专用 RunTrailUiQA 模拟器上，从「我的」打开外观主题。通过系统 UI 自动化找到可见的中文选项，滚动并点选，再返回首页读取「本月汇总」。每张原图来自系统截屏接口，尺寸为 1320 × 2856，使用 WebP 保存。全部主题使用同一份空跑步记录，便于比较卡片、读数和日历。

![十六个真实首页](themes-overview.webp)

## 构建与设备

| 项目 | 实测 |
|---|---|
| 测试包 | 跑迹 1.4.0，versionCode 37，Debug，原生库 x86_64 |
| 运行环境 | HarmonyOS 模拟器 6.0.0.130(SP7DEVC00E130R4P11)，系统 API 22 |
| 工具 | DevEco SDK 6.1.1.125，HarmonyOS Flutter 3.22，HDC 与系统 UITest |
| 构建隔离 | 在 app 下设置 RUNTRAIL_OHOS_TARGET=ohos-x64 和 RUNTRAIL_OHOS_STAGE=build/atlas16-ohos，执行 python tool/ohos_build.py debug --offline |

复测时启动 1320 × 2856 竖屏测试模拟器，解锁后安装对应 x86_64 HAP 并进入中文首页。执行下列命令可自动完成全部选择与回归，依赖 Python 与 Pillow。[HDC 复测脚本](../../../visual-regression/harmony_catalog.py)

```powershell
python -X utf8 docs/ui-ux/visual-regression/harmony_catalog.py --hdc "D:/soft/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe" --serial 127.0.0.1:5555
```

## 首页取证

截图通过原生路由文本与画面颜色双重检查。最后一列是缩小至 66 × 143 后，RGB 三个通道与该主题背景色各相差不超过 12 的像素比例。截图至少达到 2.5% 才纳入表格。原生首轮捕获周节奏时，显示服务返回前一主题的旧帧，此项检查拦下了那张图，待显示稳定后重新取证。

| 手动主题 | 稳定标识 | 真实首页 | 背景像素 |
|---|---|---|---:|
| 清透玻璃 | `light` | [查看原图](01-light-home.webp) | 30.2% |
| 高燃运动 | `dark` | [查看原图](02-dark-home.webp) | 28.8% |
| 编辑风 | `editorial` | [查看原图](03-editorial-home.webp) | 60.2% |
| 起跑读数 | `readout` | [查看原图](04-readout-home.webp) | 77.8% |
| 周节奏 | `rhythm` | [查看原图](05-rhythm-home.webp) | 31.9% |
| 训练手账 | `journal` | [查看原图](06-journal-home.webp) | 86.8% |
| 山野测绘 | `alpine` | [查看原图](07-alpine-home.webp) | 33.8% |
| 港湾航图 | `harbor` | [查看原图](08-harbor-home.webp) | 29.2% |
| 红土跑道 | `clay` | [查看原图](09-clay-home.webp) | 32.3% |
| 工程蓝图 | `blueprint` | [查看原图](10-blueprint-home.webp) | 51.4% |
| 琥珀秒表 | `stopwatch` | [查看原图](11-stopwatch-home.webp) | 56.7% |
| 紫暮夜跑 | `dusk` | [查看原图](12-dusk-home.webp) | 25.2% |
| 铅印晨报 | `press` | [查看原图](13-press-home.webp) | 54.0% |
| 柑橘晨光 | `citrus` | [查看原图](14-citrus-home.webp) | 30.9% |
| 都市导视 | `metro` | [查看原图](15-metro-home.webp) | 30.5% |
| 梅色花笺 | `plum` | [查看原图](16-plum-home.webp) | 37.0% |

## 操作路径

- 梅色花笺模式下强制停止应用，再由 EntryAbility 冷启动。首页颜色和交互节点与停止前一致。[冷启动首页](17-plum-cold-launch.webp)
- 从主导航进入课程，选择跑前热身，读取下一动作操作，返回时确认结束。[课程列表](18-plum-courses.webp) · [跟练](19-plum-course-player.webp)
- 进入统计，点选独立的记录体重操作，打开输入界面后取消。[数据统计](20-plum-stats.webp) · [体重输入](21-plum-weight.webp)
- 打开马拉松训练，复核周计划入口。最后返回「我的」并恢复「跟随时间自动」。[训练页](22-plum-training.webp)

- 打开体重日期选择器，复核中文日历后取消，再返回体重输入。[测量日期](23-plum-weight-date.webp)

## 最终包校验

中文截图使用 1.4.0+37 的 x86_64 Debug HAP，文件大小 144,102,069 字节，SHA-256 为 `76cb4f9226665d4a1907f8e5455308bb0260bb87e01168d3e225a4794feb33a4`。冻结时的 93 个 Dart 文件与隔离工作区逐字节相同。本轮七个关键文件的完整文字均在 HAP 的 Debug kernel 中匹配，六张新增热身 WebP 与包内资源逐字节相同。

在 10 个真实选课页上，六张图按各自卡片与列位置和源图进行灰度、多尺度模板匹配。共 60 项，最低归一化相关系数为 0.972。证据目录包含 43 张系统原图及 2 张拼图。选课图中的六个人物均从头到脚可见，播放器保留原视频取景，踝关节环绕和高抬腿原片为下肢特写。

### 1.4.0+38 原生辅助功能专测

+37 的两个换步图标以可见工具栏实际点击，通过动作名称验证转换。+38 将两项动作单独写入辅助功能节点。在同一台 x86_64 模拟器安装 +38 后，系统包管理器回读 versionCode 38。测试从山野测绘的跑后拉伸开始，暂停第一步，再按系统树中的中文名称点选：

| 原生节点 | 系统回读边界，物理像素 | 点击结果 |
|---|---|---|
| 下一个动作 | [1096,2555][1264,2723] | 俯身左腿后侧拉伸 → 俯身右腿后侧拉伸 |
| 上一个动作 | [605,2555][773,2723] | 俯身右腿后侧拉伸 → 俯身左腿后侧拉伸 |

这轮专测使用 `--step-semantics`，要求两个目标都能以无障碍名称找到。随后结束跟练，恢复自动主题。+38 Debug HAP 大小为 144,102,069 字节，SHA-256 为 `1009646c6f642e00f2f524ab8869f67cf05e01824181875b7e775eecca3bb0f5`，内嵌播放器源码 SHA-256 为 `c1ccd1a49dc6f5ad5afc063b0f59db8b51c09c1b2c464d0cad5b0d8c0b6eeba2`。两份 HAP 均为模拟器专用 x86_64 调试包。

## 选定的 B 动作图鉴

十套新增外观均从课程卡直接开始跑后拉伸，暂停第一步、进入右腿动作并确认退出。梅色花笺还验证返回前一步与继续播放。图中课程列表和跟练页来自同一台设备、同一安装包。

![十套主题的选课与跟练](course-atlas/overview.webp)

| 主题 | 课程选择 | 跑后拉伸第一步 |
|---|---|---|
| 山野测绘 | [选课](course-atlas/alpine-catalog.webp) | [跟练](course-atlas/alpine-player.webp) |
| 港湾航图 | [选课](course-atlas/harbor-catalog.webp) | [跟练](course-atlas/harbor-player.webp) |
| 红土跑道 | [选课](course-atlas/clay-catalog.webp) | [跟练](course-atlas/clay-player.webp) |
| 工程蓝图 | [选课](course-atlas/blueprint-catalog.webp) | [跟练](course-atlas/blueprint-player.webp) |
| 琥珀秒表 | [选课](course-atlas/stopwatch-catalog.webp) | [跟练](course-atlas/stopwatch-player.webp) |
| 紫暮夜跑 | [选课](course-atlas/dusk-catalog.webp) | [跟练](course-atlas/dusk-player.webp) |
| 铅印晨报 | [选课](course-atlas/press-catalog.webp) | [跟练](course-atlas/press-player.webp) |
| 柑橘晨光 | [选课](course-atlas/citrus-catalog.webp) | [跟练](course-atlas/citrus-player.webp) |
| 都市导视 | [选课](course-atlas/metro-catalog.webp) | [跟练](course-atlas/metro-player.webp) |
| 梅色花笺 | [选课](course-atlas/plum-catalog.webp) | [跟练](course-atlas/plum-player.webp) |
