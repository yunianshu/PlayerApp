# 跑迹的选课与跟练

跑者在课程页选择跑前热身或跑后拉伸。两门课都可以从底部导航进入。原型重用应用内的课程顺序、动作说明和演示素材。[课程定义](../app/lib/services/courses.dart) · [实际选课入口](../app/lib/pages/courses_page.dart)

| 课程 | 动作数 | 总时长 | 第一个动作 |
| --- | ---: | ---: | --- |
| 跑前热身 | 6 | 03:20 | 原地慢跑，30 秒 |
| 跑后拉伸 | 10 | 04:00 | 俯身左腿后侧拉伸，20 秒 |

总时长是各动作的秒数之和。三个 HTML 的跟练只作用于当前页面。截图中的课程来自这些确定的产品数据。

设计评审开始时，Android 和 HarmonyOS 两个蒲公英短链的线上构建均为 1.3.18（36）。三个 HTML 展示供选择的新方向。[Android 内测页](https://www.pgyer.com/paojiruntrail) · [HarmonyOS 内测页](https://www.pgyer.com/paojiruntrail-harmonyos)
