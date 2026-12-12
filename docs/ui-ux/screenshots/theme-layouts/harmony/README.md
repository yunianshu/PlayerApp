# HarmonyOS 首页与任务验收

跑迹 1.4.1（39）在专用 RunTrailUiQA 模拟器上完成了十款主题的选择、首页操作和返回。模拟器运行 HarmonyOS 6.0.0.130（API 22），架构为 x86_64。21 张原图来自系统截屏，分辨率为 1320 × 2856。每次物理点击的坐标、目标文本以及操作前后的系统辅助功能树文案都保存在 [routes.json](routes.json)。

| 主题 | 从首页进入的实际页面 |
|---|---|
| [山野测绘](alpine-home.webp) | [里程节点与所选日的跑步明细](alpine-detail.webp) |
| [港湾航图](harbor-home.webp) | [热身和拉伸课程比较](harbor-detail.webp) |
| [红土跑道](clay-home.webp) | [周目标编辑弹窗](clay-detail.webp)，点击取消后返回 |
| [工程蓝图](blueprint-home.webp) | [三次跑步的参数比较](blueprint-detail.webp) |
| [琥珀秒表](stopwatch-home.webp) | [六个热身动作的分段用时](stopwatch-detail.webp) |
| [紫暮夜跑](dusk-home.webp) | [早跑时段记录](dusk-detail.webp) |
| [铅印晨报](press-home.webp) | [本周训练纪事](press-detail.webp) |
| [柑橘晨光](citrus-home.webp) | [按日查看周目标贡献](citrus-detail.webp) |
| [都市导视](metro-home.webp) | [每周训练日历](metro-detail.webp) → [今日训练计划](metro-today.webp) → 首页 |
| [梅色花笺](plum-home.webp) | [当天手记、计划与实际跑步记录](plum-detail.webp) |

测试镜像内的三条演示记录为 11 月 30 日 4 km / 25 分钟、12 月 1 日 5 km / 29 分钟、12 月 2 日 6 km / 36 分钟。SQLite 回读 15,000 m 和 5,400 s。系统辅助功能树确认山野首页显示 15 km、90 分钟和 3 次跑步，里程节点中可读到第一条 4 km / 25:00。都市首页显示周目标 20 km、完成 75%、3 次和累计 90 分钟。拍摄结束后已恢复自动主题。

模拟器使用 x86_64 签名 Debug HAP。108 个 Dart 文件与本轮 ARM64 发布源逐字节相同，另外在调试内核中匹配了 15 个完整源码文件。包大小为 144,368,306 字节，SHA-256 为 `26c1fd8496b1c06cd74e8d1bd64faf64ec31eeebfddf85aeac441b3342010960`。[源码与包核验](package.json) · [39 号包公开下载清单核验](public-manifest-39.json)

在相同尺寸的专用模拟器中，安装该调试包、准备本周的三条测试记录并打开中文首页，即可从仓库根目录复测。脚本依赖 Python 和 Pillow。

```powershell
python docs/ui-ux/visual-regression/harmony_layouts.py --hdc "D:/soft/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe" --serial 127.0.0.1:15001 --expected-code 39 --demo-week --output app/build/replay-39
```

## 构建 40 的系统状态栏复测

构建 39 的三款浅色二级页使用了浅色系统图标。构建 40 根据页面亮度指定图标颜色。在同一台模拟器安装 1.4.1（40）后，重新切换三款浅色主题和一款深色主题，实际进入对应任务并返回。八张原生截图与每次点击均已保存。[构建 40 包核验](status-bar-40/package.json) · [四款系统树及操作记录](status-bar-40/routes.json)

从原生截图裁取左侧时间和右侧系统图标，以状态栏中央背景为参照，将 sRGB 转为相对亮度。取图标区域第 5 和第 95 百分位的亮度，报告与背景对比较大的一项。下表分别列出时间和右侧图标的实测对比度。[逐区域测量](status-bar-40/status-contrast.json)

| 二级页 | 构建 39 时间 / 图标 | 构建 40 时间 / 图标 |
|---|---:|---:|
| [山野 · 里程节点](status-bar-40/alpine-detail.webp) | 1.14 / 1.14 | 18.07 / 18.05 |
| [晨报 · 训练纪事](status-bar-40/press-detail.webp) | 1.12 / 1.11 | 18.44 / 18.47 |
| [柑橘 · 目标分解](status-bar-40/citrus-detail.webp) | 1.09 / 1.08 | 18.87 / 18.89 |
| [蓝图 · 参数比较](status-bar-40/blueprint-detail.webp) | 14.17 / 14.21 | 14.18 / 14.21 |

```powershell
$suite = "docs/ui-ux/screenshots/theme-layouts/harmony"
python docs/ui-ux/visual-regression/harmony_layouts.py --hdc "D:/soft/DevEco Studio/sdk/default/openharmony/toolchains/hdc.exe" --serial 127.0.0.1:15001 --themes alpine press citrus blueprint --expected-code 40 --demo-week --output app/build/replay-40 --compare-status-with $suite
```
