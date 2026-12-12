# 跑迹排版评审的业务依据

现有四个主标签为首页、课程、统计、我的。首页实际挂载 `StatsPage`，统计标签挂载 `HomePage`。现有页面清单还包括跑中、总结、历史、记录详情、补录、体重、课程跟练、训练日程、AI 计划和计划分享等任务。[主导航](../../app/lib/main.dart) · [20 个业务屏的路由和数据来源](../../docs/ui-ux/02-page-inventory.md)

三份原型采用同一组**演示数据**，用于比较排版。演示周为 2026 年 11 月 23 日至 29 日。周一 4 km / 25 分钟，周三 5 km / 29 分钟，周六 6 km / 36 分钟。合计 15 km、90 分钟、3 次，周目标 20 km，按总用时和总里程折算的平均配速为 6:00/km。展示计划时，计划里程和已完成里程需各有标签。

热身课有 6 个动作、用时 3 分 20 秒，拉伸课有 10 个动作、用时 4 分钟。课程的真实动作与示范素材沿用应用资产。独立 HTML 中的操作只影响原型内的样例。[课程定义](../../app/lib/services/courses.dart) · [动作照片](../../app/assets/exercises)

参考研究采用 Structured 的日程时间线与 Apple Fitness 的汇总、训练记录入口。参考板来自两者的官方商店截图。这里只借任务之间的关系与查看顺序。[Structured](https://apps.apple.com/us/app/structured-daily-planner-todo/id1499198946) · [Apple Fitness](https://apps.apple.com/us/app/apple-fitness/id1208224953) · [Apple 对汇总与训练明细的说明](https://support.apple.com/en-gb/guide/iphone/iph4c34a8a95/27/ios/27)
