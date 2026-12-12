# Android 原生主题布局验收

2026 年 12 月 2 日，在专用 RunTrailVisualQA 模拟器的 Android API 30、x86_64、390dp、系统字号 100%、应用 English 环境验收。通过系统无障碍树选择外观、定位控件，并通过系统触摸进入各目的地和返回。截图使用 Android screencap，保存为 780×1688 的无损 WebP。

| 安装包 | 实际路径 | 证据 |
| --- | --- | --- |
| 1.4.1+39，SHA-256 `e2ff9c4880b1777f4373637f0688746a7dff84d824e77246b4e456411645a7c2` | 从外观设置依次选中十款，分别打开其二级页并返回 | [十款首页与二级页的截图名称、原生文本及文件校验值](results.json) |
| 1.4.1+39，SHA-256 `b5b4ab6a11dad7fe8f8305a80242901667284e9a4def0c91493e6599b1f8f459` | 覆盖安装最终签名包，验证山野按钮边界、英文历史入口与都市日历的今日跳转 | [最终包设备复核](checks-b5b4ab6a.json) |

两次均校验安装后 base.apk 与对应本地文件的 SHA-256，签名证书 SHA-256 为 `0f5b7248a10cd3e052753dc66893ae824bf95d5314c81f03c3d051d621d5db61`。[39 号包公开下载核验](public-download-39.json)

| 主题 | 首页 | 实际打开的二级页 |
| --- | --- | --- |
| 山野测绘 | [首页](alpine-home.webp) | [里程节点](alpine-detail.webp) |
| 港湾航图 | [首页](harbor-home.webp) | [课程比较](harbor-detail.webp) |
| 红土跑道 | [首页](clay-home.webp) | [跑步统计](clay-detail.webp) |
| 工程蓝图 | [首页](blueprint-home.webp) | [参数比较](blueprint-detail.webp) |
| 琥珀秒表 | [首页](stopwatch-home.webp) | [分段用时](stopwatch-detail.webp) |
| 紫暮夜跑 | [首页](dusk-home.webp) | [分时段记录](dusk-detail.webp) |
| 铅印晨报 | [首页](press-home.webp) | [训练纪事](press-detail.webp) |
| 柑橘晨光 | [首页](citrus-home.webp) | [目标分解](citrus-detail.webp) |
| 都市导视 | [首页](metro-home.webp) | [跑步统计](metro-detail.webp) |
| 梅色花笺 | [首页](plum-home.webp) | [今日手记](plum-detail.webp) |

在最终包上，山野首页的原生辅助节点单独读出 Mileage milestones，可见边界为 `[32,868][748,964]`，高 48dp。点击中心 `(390,916)` 进入对应页面，返回首页可读到 Run history。[山野最终首页](alpine-accessible-home.webp) · [中心点击后](alpine-accessible-detail.webp)

都市导视通过 Training calendar 进入日历，底部 Today’s training 进入实际训练计划详情。系统读回 More training settings、Workout instructions 和 Mark workout complete。系统返回恢复都市首页 Training guide。[日历](metro-calendar.webp) · [今日训练详情](metro-today-plan.webp)

模拟器使用临时写层和空跑步数据库；带记录状态、同日多跑和目标变更另在 Flutter 中验证。结束时恢复自动外观并关闭测试模拟器。
