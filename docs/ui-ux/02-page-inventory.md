# 业务页面、角色与交互映射

下表登记原有 19 个 Flutter 页面类、20 个业务屏。TrainingSchedulePage 的两个 PageView 子页有各自的导航入口。主题选择、结束覆盖层、开机动画和原生选择器单列。角色均为当前设备上的跑者，权限列只列额外条件。“保留”列指应可继续识别的既有交互和主题表现。Widget 类名即其实际路由目标，应用使用 MaterialPageRoute，没有字符串路径。

## 1.4.1 主题首页与专属二级

| 首页 | 点按后的业务屏 | 数据与返回 |
| --- | --- | --- |
| 山野测绘、工程蓝图、紫暮夜跑、铅印晨报、柑橘晨光 | 分别打开里程节点、参数比较、时段记录、周报文章和目标贡献。跑者可继续打开一条原始跑步记录。 | 自然周内实际存储的跑步，按开跑时间及记录 ID 排序。空周提供补录入口。原始记录编辑或删除后，已打开的周明细随数据刷新。 |
| 港湾航图 | 点跑前或跑后切换真实动作图，开始对应课程，也可进入双课比较页。 | 课程时长由各步时长求和。播放器使用原有暂停、上一步、下一步与结束确认。 |
| 琥珀秒表 | 从表盘下方直接开始热身，分段页显示各动作和用时。 | 读取同一课程定义，正常返回表盘。 |
| 梅色花笺 | 从当日日签打开训练手记，可查看和补录当天记录。 | 读取当前生效计划及训练调整，分别处理休息日、无安排和有训练三种情形。 |
| 红土跑道 | 点椭圆跑道编辑周目标，点动作照片进入热身。 | 复用既有目标范围、持久化和失败重试。保存后重新计算完成比例。 |
| 都市导视 | 点站牌直达训练日历、课程、周目标和统计。 | 训练日历打开当前计划，统计专页保留周、月、年、日历和个人纪录。 |

六套经典主题和自动模式仍从原统计首页进入。十套新增主题都可前往完整统计及历史；底部开跑继续执行已有定位授权、草稿恢复、热身和倒计时流程。[十款定稿](../../design-demos/theme-layouts/direction-approved.md)

## 原有业务屏

| 屏幕 / 路由类 | 入口 → 目的地 | 用户首先要看和操作 | 来源及权限 | 公共组件 / 保留 | 修改前关注点 |
|---|---|---|---|---|---|
| 首页・数据总览 StatsPage | 启动或首页标签 → 周/月/年、纪录局部重试 | 区间内的实际里程与次数，其次看趋势、个人纪录和月度比较 | SQLite 区间聚合、按日里程、RunPrService；本地 | PageHeading、HeroCard、SegmentedOption、WeeklyMileageChart；保留区间选择 | H2、A1、C1 |
| 课程 CoursesPage | 课程标签 → CoursePage | 根据目的选择热身或拉伸，查看预计时长 | 内置课程、动作图片；本地 | AppCard、Backdrop；保留整卡打开 | A1，失败图片和长标题回归 |
| 统计・跑步记录 HomePage | 统计标签或草稿拦截 → 详情、全部记录、补录、今日体重、训练、配速面板 | 先处理未完成记录或看周里程，随后执行快捷动作、回看最近跑步 | SQLite 周汇总/最近 3 条、目标、草稿、配速存储；本地 | HeroCard、PacingGoalCard、WeekBars；保留草稿保存与确认放弃 | H2、A1 |
| 我的 ProfilePage | 我的标签 → 体重、AI 设置、设置与资料弹层 | 总里程及目标 → 设置/资料操作 → 应用设置 | SQLite、Prefs、系统图标与文件/分享桥；文件与分享由用户选择 | AppCard、BadgesCard、GoalDialog、ThemePickerSheet；保留数据操作分组 | H2、A1、I1 |
| 历史 HistoryPage | 统计的全部记录 → DetailPage → 返回原月 | 月度总量、月切换、按周或月份查看记录 | RunDatabase；本地 | PageHeading、HeroCard、ListLeading、SegmentedContainer；保留空库/空月区别与记录排序 | H1、H2、A1 |
| 跑步详情 DetailPage | 统计最近或历史列表 → 编辑、确认删除、分享、GPX → 返回 | 轨迹与指标 → 分段和海拔 → 维护该条记录 | 当前 RunRecord、SQLite 原始轨迹；分享由系统接管，GPX 要有轨迹 | AppCard、CircleBtn、RoutePainter；保留无轨迹、记录已删除及按条件导出 | A1、C1；键盘与极长文本 |
| 手动补录 ManualEntryPage | 统计快捷入口 → 保存或返回 | 选日期，填写时间、时长、距离及备注，字段失败可修改 | SQLite、现有距离时间校验；本地 | Backdrop、AppCard、PrimaryButton；保留未来时间限制 | A1、I1；软键盘和忙态 |
| 课程播放 CoursePage | 课程、开跑前热身、总结拉伸 → 上一步/下一步或回到调用方 | 示例画面、当前动作、剩余秒数 → 暂停/继续/完成 | 本地视频/静态图片、口令；播放失败使用已有降级 | ExerciseVideo、MuscleDiagram、PrimaryButton；保留后台暂停、退出询问、完成帧 | 横屏、低高度、减少动画 |
| 开跑倒计时 CountdownPage | 开跑确认或热身完成 → 返回 true → RunningPage | 三秒倒数、取消 | TTS 偏好与生命周期；已完成开跑授权 | Material 图标；保留语音同步和前后台行为 | 减少动画、取消、恢复 |
| 跑步中 RunningPage | 倒计时且追踪启动成功 → 结束 → SummaryPage | 距离/时间/配速、GPS 与活动状态；暂停、锁定、长按结束 | RunTracker、定位、设备桥、草稿、配速教练；定位必需，通知等独立授权 | RoutePainter、RunFinishOverlay；保留防误触与里程弹层 | 长数字、语义、锁屏、权限撤回 |
| 跑后总结 SummaryPage | 完成跑步 → 保存、海报、拉伸、完成或放弃确认 | 明确保存状态，查看本次指标与分段，按需分享 | RunRecord/points、RunStorage；分享须用户发起 | HeroCard、RunPoster、PrimaryButton、GhostButton；保留已存与未存分支 | A1、I1，未保存退出及重复保存 |
| 体重 BodyWeightPage | 统计今日入口或我的 → 新增/改当日/删除 → 返回 | 先记录，再看趋势与历史 | BodyWeightService，本地；向 AI 提供近 28 天摘要另行同意 | PlanDesign、趋势画布、Material 表单；保留按日覆盖与隐私说明 | L1，长表、键盘和本地失败 |
| 训练今日 MarathonTrainingPage | 统计的训练入口 → 日程、分享、AI、管理计划、提醒等 | 当前任务/目标、签到和反馈，再看次日和本周情况 | 内置 JSON、训练计划与完成状态、跑步汇总；提醒受系统能力影响 | MarathonTrainingDashboard、TrainingDayPager、TrainingMonthCalendar、TrainingPlanNavBar；保留六套训练版式 | L1，窄屏更多菜单和切计划时禁用 |
| 全部安排 TrainingSchedulePage（page=0） | 训练导航“全部”或周计划横滑 → 周计划/今日 | 定位月份，展开当日说明，查看未来逐日安排 | 调用方传入计划任务、日期和成绩；本地 | TrainingPlanNavBar、PageView、带 PageStorageKey 的列表；保留当月定位与展开态 | V1、L1；长计划和计划结束空态 |
| 周计划 TrainingSchedulePage（page=1） | 训练导航“周计划”、全部安排横滑 → 全部/今日 | 当前周跑量、每日柱图与逐日课表，切周比较 | 同上；本地 | TrainingWeekChart、TrainingPlanNavBar；保留周选择与滚动 | V1、L1；大字和周边界 |
| AI 服务 AiCoachSettingsPage | 我的、训练设置或创建时发现未配置 → 保存并回到原页 | 选服务商/模式/模型、输入密钥、测试、保存/清除 | AiCoachSettingsStore、平台目录、安全存储；获取模型和测试分别确认联网 | PlanDesign、Material 表单与确认框；保留密钥遮蔽、确认和不同传输目的 | L1，失败、重试、重复请求 |
| 创建 AI 计划 AiPlanCreationPage | 训练计划管理“添加赛事” → 配置服务或审阅草案 → 保存返回 | 填赛事/能力/节奏、验证、确认发送、生成草案、审阅与保存 | AiPlanGenerator、赛事资料、选填体重摘要；发送前确认服务与数据 | PlanHero/Section/Metric/Notice、WeightAiConsent；保留三步、预览与保留字段 | L1，长错误、日期和窄屏键盘 |
| AI 调整请求 AiPlanAdjustmentRequestPage | 训练今日请求调整 → 返回请求或取消 | 准备变更目标和想法、检查数据范围、确认发送 | 当前计划、完成日期、跑步摘要、配置；用户勾选摘要/确认发送 | PlanDesign、WeightAiConsent、表单；保留未发送时可返回 | L1，大字、焦点与无效字段 |
| AI 调整预览 AiPlanAdjustmentPage | 已返回 AI 提案 → 应用或取消 → 回训练 | 比较改动的日期、训练类型、跑量与配速，明确确认 | 返回的草案和原计划；用户确认后由调用方保存 | PlanDesign、差异与展开行；保留已完成训练保护 | L1，空差异、长文本、配速端点 |
| 训练分享 TrainingPlanSharePage | 训练更多/分享 → 预览、生成、系统分享 → 返回 | 选是否含说明，生成后核对各张图再分享 | TrainingPlanExport、计划内容和已有主题；临时文件、系统分享 | SafeArea、导出预览和底部操作；保留单图/多图、变更后失效 | L1，预览读取错误、系统取消 |

## 入口与返回关系

```mermaid
flowchart TD
  Launch[启动 / 主题和语言] --> Shell[首页 / 课程 / 统计 / 我的]
  Shell --> Stats[首页数据总览]
  Shell --> Courses[课程]
  Shell --> Hub[统计和记录]
  Shell --> Me[我的]
  Shell --> Start[中央开跑]
  Start -->|有草稿| Hub
  Start -->|定位并确认| Countdown[倒计时]
  Start -->|选择热身| Player[课程播放]
  Courses --> Player
  Player -->|开跑前热身完成| Countdown
  Countdown --> Running[跑步中]
  Running --> Summary[总结]
  Summary -->|拉伸| Player
  Summary -->|完成| Shell
  Hub --> History[历史] --> Detail[记录详情]
  Hub --> Detail
  Hub --> Manual[手动补录]
  Hub --> Weight[体重]
  Me --> Weight
  Hub --> Today[训练今日]
  Today <--> All[全部安排]
  All <--> Week[周计划]
  Today <--> Week
  Today --> Share[训练计划分享]
  Today --> Create[创建与审阅草案]
  Create --> Setup[AI 服务]
  Today --> Setup
  Me --> Setup
  Today --> Request[调整请求]
  Request -->|用户同意且服务返回| Review[调整预览]
  Review -->|确认或取消| Today
```

## 二级操作、覆盖层与系统接管

| 场景 | 实际入口与状态 | 确认、关闭与返回 |
|---|---|---|
| 冷启动、跨日、旧主题迁移 | 原生启动画面 → SplashGate → HomeShell；前后台、减少动态效果、一次性主题迁移提示 | 启动画面结束后继续使用已预热首页，后台恢复更新本地数据。|
| 配速目标与开跑 | 统计 PacingGoalCard 的来源/自定义策略及计划预览、我的配速提醒设置；中央开跑首次/再次确认，永久拒绝定位、定位服务关闭 | 取消留在原页。永久拒绝可转系统设置。热身返回明确完成后进入倒数。|
| 运动过程 | GPS 丢失/恢复、自动暂停、个人纪录和里程提示、通知不可用提示、配速预测表、锁定和解锁、长按结束、结束覆盖层 | 遮罩、系统返回、长按与按钮遵守各自原逻辑；结束页按已有保存状态显示动作。|
| 记录维护 | 未完成草稿保存/放弃；编辑标题与备注、确认删除记录；总结放弃、拉伸确认与分享主题/海报 | 草稿和破坏性操作须确认，更新回到同一列表或标签。系统分享取消后返回发起页。|
| 目标、徽章与应用设置 | 周/年目标、徽章详情与解锁、播报试听、配速提醒、外观、语言、诊断和关于；图标跟随偏好使用原生桥 | 主设置保持选项；异步保存防重复或可重试；徽章在可见路由显示。|
| 资料与体重 | 备份可选体重、CSV 导出、备份恢复、GPX 导入、系统文件选择器；体重新增/编辑、日期选择与删除确认 | 取消选择返回个人页，重复 GPX 有反馈；编辑同日记录沿用覆盖提示。|
| 训练管理 | 日期选择、完成勾选、反馈（疼痛/疲劳）、本地调整确认、计划管理/内置更新、设置提醒时间、窄屏更多、月份定位 | 切计划时保留原有记录，建议仅在确认后应用；返回日程保持所看日期/周。|
| AI 与分享 | 获取模型列表、测试连接、清除设置、缺少设置、发送同意、草案生成/保存中、调整出错和重新确认、报告展开项、生成长图和每张分享 | 迟到结果和取消由原服务流程处理；传输同意、保存与分享分别由用户发起。|

每个适用界面检查初次加载、已加载后刷新、空集、正常/大量数据、超长文本、失败重试、禁用或忙态、成功及取消返回。同时记录窄屏、放大字体和深浅主题。课程无可编辑业务数据，静态课程不设网络请求状态。使用系统后端的权限、分享和选择器应单独记录端到端覆盖。
