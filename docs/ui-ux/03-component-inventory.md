# 组件资产与调用位置

基线包含 29 个共享部件源文件、54 个公开 Flutter Widget 类，包含泛型 `Segmented<T>`。当前目录有 30 个文件和 59 个公开 Widget 类，新增 PageColumn、PageSafeArea、RunStartButton、RunMetrics 与 RefreshErrorNotice。本表展示源文件及直接调用关系。绘图器、Material 浮层入口、主题快照及业务控制器另列。

与冻结基线比对公开类和各自 `State` 的实现，27 个既有共享部件发生修改。按源文件定位如下。

| 所在位置 | 修改的既有公开部件 |
|---|---|
| 共享布局、数据与按钮 | AppCard、AppTitle、Backdrop、CircleBtn、GhostButton、HeroStats、MetricTile、PageHeading、PrimaryButton、PulsingIcon、Segmented、SegmentedOption、TodayTag、WeekBars |
| 导航、外观、记录与反馈 | AppNavBar、GoalDialog、LoadErrorPage、RunFinishOverlay、ThemePickerSheet |
| 训练与体重 | MarathonTrainingDashboard、PlanSection、TrainingCompletionToggle、TrainingDistanceChart、TrainingMonthCalendar、TrainingPlanNavBar、TrainingWeekChart、WeightAiConsent |

| 部件文件 | 公开 Widget / 支持接口 | 直接使用位置 |
|---|---|---|
| [ai_plan_design.dart](../../app/lib/widgets/ai_plan_design.dart) | `PlanDesign`、`PlanSection`、`PlanHero`、`PlanMetric`、`PlanNotice` | ai_coach_settings_page、ai_plan_adjustment_page、ai_plan_adjustment_request_page、ai_plan_creation_page、body_weight_page、marathon_training_page |
| [app_nav_bar.dart](../../app/lib/widgets/app_nav_bar.dart) | `NavItem`、`AppNavBar`、`RunStartButton` | main、training_plan_nav_bar |
| [app_toast.dart](../../app/lib/widgets/app_toast.dart) | `showAppToast` | main、ai_coach_settings_page、ai_plan_creation_page、body_weight_page、detail_page、home_page、manual_entry_page、marathon_training_page、profile_page、running_page、summary_page、settings_sheets |
| [badges_card.dart](../../app/lib/widgets/badges_card.dart) | `BadgeUnlockListener`、`BadgesCard`、`showBadgeUnlockDialog` | main、profile_page |
| [common.dart](../../app/lib/widgets/common.dart) | `PageColumn`、`PageSafeArea`、`Backdrop`、`RingMetric`、`AppCard`、`IconLabel`、`MetricTile`、`RunMetrics`、`GradientProgress`、`PrimaryButton`、`GhostButton`、`CircleBtn`、`Kicker`、`AppTitle`、`PageHeading`、`HeroCard`、`HeroLabel`、`HeroChip`、`HeroStatItem`、`HeroStats`、`HeroProgressView`、`ScaleRuler`、`WeekBars`、`SegmentedContainer`、`SegmentedOption`、`Segmented`、`ListLeading`、`TodayTag`、`HeroTrackLines`、`PulsingIcon`、`ConfettiBurst` | course_page、courses_page、detail_page、history_page、home_page、manual_entry_page、profile_page、running_page、stats_page、summary_page、ai_plan_design、app_nav_bar、badges_card、marathon_training_dashboard、pacing_goal_card、run_share_sheet、training_month_calendar |
| [exercise_video.dart](../../app/lib/widgets/exercise_video.dart) | `ExerciseVideo` | course_page、courses |
| [goal_dialog.dart](../../app/lib/widgets/goal_dialog.dart) | `GoalDialog` | profile_page |
| [load_error_page.dart](../../app/lib/widgets/load_error_page.dart) | `LoadErrorPage`、`RefreshErrorNotice` | detail_page、history_page、home_page、profile_page、stats_page |
| [marathon_training_dashboard.dart](../../app/lib/widgets/marathon_training_dashboard.dart) | `MarathonTrainingDashboard` | marathon_training_page |
| [muscle_diagram.dart](../../app/lib/widgets/muscle_diagram.dart) | `MuscleDiagram` | course_page、courses |
| [pacing_goal_card.dart](../../app/lib/widgets/pacing_goal_card.dart) | `PacingGoalCard`、`showPacingGoalSheet` | home_page |
| [rhythm_tick.dart](../../app/lib/widgets/rhythm_tick.dart) | `RhythmTick` | course_page |
| [route_painter.dart](../../app/lib/widgets/route_painter.dart) | `RoutePainter` | detail_page、running_page、summary_page、run_poster |
| [run_finish_overlay.dart](../../app/lib/widgets/run_finish_overlay.dart) | `RunFinishOverlay` | running_page |
| [run_poster.dart](../../app/lib/widgets/run_poster.dart) | `RunPoster` | run_share_sheet |
| [run_share_sheet.dart](../../app/lib/widgets/run_share_sheet.dart) | `showRunShareSheet` | detail_page、summary_page |
| [run_start_confirmation.dart](../../app/lib/widgets/run_start_confirmation.dart) | `showRunStartConfirmation` | main |
| [settings_sheets.dart](../../app/lib/widgets/settings_sheets.dart) | `showVoiceSettingsDialog`、`showPaceTargetDialog`、`showLanguageDialog`、`showDiagnosticsDialog` | profile_page |
| [splash_gate.dart](../../app/lib/widgets/splash_gate.dart) | `SplashGate` | main |
| [startup_animation.dart](../../app/lib/widgets/startup_animation.dart) | `StartupAnimationFrame` | splash_gate |
| [theme_picker.dart](../../app/lib/widgets/theme_picker.dart) | `ThemePickerSheet`、`ThemePreview`、`showThemePicker` | marathon_training_page、profile_page |
| [training_completion_toggle.dart](../../app/lib/widgets/training_completion_toggle.dart) | `TrainingCompletionToggle` | marathon_training_dashboard |
| [training_day_pager.dart](../../app/lib/widgets/training_day_pager.dart) | `TrainingDayPager` | marathon_training_dashboard |
| [training_distance_chart.dart](../../app/lib/widgets/training_distance_chart.dart) | `TrainingDistanceChart`、`TrainingDistancePainter` | marathon_training_dashboard |
| [training_month_calendar.dart](../../app/lib/widgets/training_month_calendar.dart) | `TrainingMonthCalendar` | marathon_training_dashboard |
| [training_plan_nav_bar.dart](../../app/lib/widgets/training_plan_nav_bar.dart) | `TrainingPlanNavBar` | marathon_training_page、training_schedule_page |
| [training_week_chart.dart](../../app/lib/widgets/training_week_chart.dart) | `TrainingWeekChart` | training_schedule_page、marathon_training_dashboard |
| [weekly_mileage_chart.dart](../../app/lib/widgets/weekly_mileage_chart.dart) | `WeeklyMileageChart` | stats_page |
| [weight_ai_consent.dart](../../app/lib/widgets/weight_ai_consent.dart) | `WeightAiConsent` | ai_plan_adjustment_request_page、ai_plan_creation_page |
| [training_result_text.dart](../../app/lib/widgets/training_result_text.dart) | TrainingResultText 展示扩展，按应用语言格式化实际成绩、计划和差值 | marathon_training_dashboard、training_month_calendar |

## 本次组件行为变化

| 部件 | 改前 | 本次实现 |
|---|---|---|
| CircleBtn / SegmentedOption | CircleBtn 默认视觉圆为 38dp，点击框已经至少 48×48dp；紧凑分段按钮的最小高度为 32dp | 小圆按钮延续原有命中面积，紧凑分段选项扩大至至少 48dp 命中高度 |
| PageColumn / PageSafeArea | 多数普通标签将内容铺至宽屏边缘，少数训练页自行限宽 | PageColumn 上限 760dp 并居中；PageSafeArea 在外层处理上下安全区，Backdrop 保留通栏背景 |
| RunStartButton | GestureDetector 处理中央开跑，键盘无法像普通按钮一样进入 | 以 IconButton 统一键盘、触控、焦点、忙态及本地化含义 |
| RefreshErrorNotice | 后台查询失败替换整个已有页面 | 对已成功加载的数据保留旧内容，内联提示失败并提供重试。初次错误继续由 LoadErrorPage 处理 |
| 训练、体重、AI 和分享 | 8 个页面类在 English 偏好中有中文静态标签，框架日期/时间选择器另取语言 | BodyWeightPage、MarathonTrainingPage、TrainingSchedulePage（含两种视图）、TrainingPlanSharePage 及 AI 设置、创建、调整请求和调整预览共享本地化入口。Material 选择器跟随应用语言。赛事名称、笔记、模型回复及训练计划原文按数据原值显示。具体语言样本见测试报告。 |

## 页面私有视图与绘图器

与页面耦合的状态类、临时值对象和方法不纳入公共组件数量。下表索引以类形式定义的私有部件；页面内局部 Widget 构建方法由所在页面负责。

| 源码 | Widget 或绘图器 |
|---|---|
| [main.dart](../../app/lib/main.dart) | _LazyIndexedStack |
| [pages/body_weight_page.dart](../../app/lib/pages/body_weight_page.dart) | _WeightRecordDialog |
| [pages/course_page.dart](../../app/lib/pages/course_page.dart) | _CountdownRing、_CountdownRingPainter |
| [pages/detail_page.dart](../../app/lib/pages/detail_page.dart) | _ElevationPainter |
| [pages/training_plan_share_page.dart](../../app/lib/pages/training_plan_share_page.dart) | _PreviewImage |
| [widgets/app_nav_bar.dart](../../app/lib/widgets/app_nav_bar.dart) | _NavTab |
| [widgets/app_toast.dart](../../app/lib/widgets/app_toast.dart) | _AppToast |
| [widgets/badges_card.dart](../../app/lib/widgets/badges_card.dart) | _BadgeUnlockDialog、_MedalRingPainter |
| [widgets/common.dart](../../app/lib/widgets/common.dart) | _ScalePainter、_WeekBar、_HeroTrackPainter、_ConfettiPainter |
| [widgets/marathon_training_dashboard.dart](../../app/lib/widgets/marathon_training_dashboard.dart) | _TrackPainter、_DistanceRuler、_RulerPainter、_PaceScale、_PaceScalePainter |
| [widgets/muscle_diagram.dart](../../app/lib/widgets/muscle_diagram.dart) | _BodyPainter |
| [widgets/pacing_goal_card.dart](../../app/lib/widgets/pacing_goal_card.dart) | _PacingGoalSheet |
| [widgets/run_finish_overlay.dart](../../app/lib/widgets/run_finish_overlay.dart) | _FinishBadgePainter |
| [widgets/run_share_sheet.dart](../../app/lib/widgets/run_share_sheet.dart) | _RunShareSheet |
| [widgets/startup_animation.dart](../../app/lib/widgets/startup_animation.dart) | _StartupPainter |
| [widgets/theme_picker.dart](../../app/lib/widgets/theme_picker.dart) | _OptionCard |
| [widgets/training_day_pager.dart](../../app/lib/widgets/training_day_pager.dart) | _MeasureSize |

## 使用约定

- 颜色、前景、数字字形、表面、边框、强调与导航风格从 AppPalette 和 buildTheme 获取。图表单位读自真实业务模型，图形保留文本等价信息。
- 页面主操作继承共享按钮主题，次要动作使用已有 Material 控件。图标动作提供本地化名称，必要时增加 tooltip。输入保持已有值，错误贴近字段。
- 浮层使用调用者的主题，点按背景、返回、确认和取消遵循功能现有含义。在保存或生成期间按原流程避免重复提交。
- 连续滚动内容使用分段或按需构建。底部留出系统和固定按钮空间；屏幕放大用换行与可滚动内容保持入口可达。
- 新页面复用同类页面布局，路由和弹层更新时同步维护页面清单，并用真实页面渲染审查空态、失败和多主题。
