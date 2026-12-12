# 跑迹 1.4.1 十款主题排版

下列图片由正式 Flutter 页面渲染。从启动首页操作进入二级页，课程页从底部的「课程」标签打开。首页和二级页使用隔离测试数据库的三次跑步，共 15 公里、90 分钟，周目标 20 公里。所有生产页面读取跑者本机数据。

[十款首页对照](flutter/home-all.webp) · [十个二级界面对照](flutter/theme-task-all.webp) · [十款课程页对照](flutter/courses-all.webp)

| 主题 | 首页 | 实际操作后打开 | 课程 |
| --- | --- | --- | --- |
| 山野测绘 | [累计里程阶梯](flutter/alpine/home.webp) | [里程节点和当天记录](flutter/alpine/theme-task.webp) | [动作索引](flutter/alpine/courses.webp) |
| 港湾航图 | [跑前与跑后](flutter/harbor/home.webp) | [比较两门课程](flutter/harbor/theme-task.webp) | [跑前与恢复分区](flutter/harbor/courses.webp) |
| 红土跑道 | [跑道周目标](flutter/clay/home.webp) | [编辑周目标](flutter/clay/theme-task.webp) | [赛道分段](flutter/clay/courses.webp) |
| 工程蓝图 | [训练参数表](flutter/blueprint/home.webp) | [距离和用时比较](flutter/blueprint/theme-task.webp) | [课程参数](flutter/blueprint/courses.webp) |
| 琥珀秒表 | [热身表盘](flutter/stopwatch/home.webp) | [动作分段用时](flutter/stopwatch/theme-task.webp) | [课程时长和分段](flutter/stopwatch/courses.webp) |
| 紫暮夜跑 | [晨跑和晚跑](flutter/dusk/home.webp) | [按出发时段查看跑步](flutter/dusk/theme-task.webp) | [动作照片选课](flutter/dusk/courses.webp) |
| 铅印晨报 | [本周头版](flutter/press/home.webp) | [逐次训练纪事](flutter/press/theme-task.webp) | [分栏课程图文](flutter/press/courses.webp) |
| 柑橘晨光 | [周目标刻度](flutter/citrus/home.webp) | [按天分解里程贡献](flutter/citrus/theme-task.webp) | [动作数与照片](flutter/citrus/courses.webp) |
| 都市导视 | [训练目的地](flutter/metro/home.webp) | [当前训练计划的每周日历](flutter/metro/theme-task.webp) | [课程站点](flutter/metro/courses.webp) |
| 梅色花笺 | [日期与课表](flutter/plum/home.webp) | [当日训练手记](flutter/plum/theme-task.webp) | [课程笔记](flutter/plum/courses.webp) |

[主题与原有业务入口](../../02-page-inventory.md) · [花叔定稿](../../../../design-demos/theme-layouts/direction-approved.md)

## 安装包与原生验证

Android 的十款首页与二级页在 API 30 专用模拟器上通过系统控件逐项打开。39 号发布 APK 覆盖安装后，复测了山野的独立读屏按钮、英文历史入口和都市训练导航。[Android 设备报告](android/README.md) · [39 号包公开下载核验](android/public-download-39.json)

鸿蒙分发 HAP 采用 ARM64 发布签名，交互取证在 API 22 的 x86_64 专用模拟器上运行同一批 Dart 源码。39 号包上逐一打开十款首页、进入对应二级并返回。用模拟器内三条跑步记录核对了 15 公里、90 分钟及单次明细，另实测从都市训练日历前往当日训练并返回。[模拟器测试包与源码校验](harmony/package.json) · [系统界面与导航记录](harmony/routes.json)

40 号包在同一台鸿蒙模拟器复测四款记录详情。山野、晨报和柑橘的时间与电量图标改为深色，工程蓝图保留浅色图标。四款页面都能返回对应首页。[山野修正前](harmony/alpine-detail.webp) · [山野修正后](harmony/status-bar-40/alpine-detail.webp) · [四款复测与对比度](harmony/status-bar-40/status-contrast.json)

40 号包的 Android 公开下载文件与本地 APK 逐字节哈希相同。鸿蒙公开安装清单与本地 ARM64 HAP 的签署证书和模块哈希匹配。[两端蒲公英构建](release.json) · [Android 下载核验](android/public-download-40.json) · [鸿蒙验签](harmony/public-manifest-40.json)
