# 跑迹六套主题

跑迹原来有两套互不相干的皮肤：应用级三套（白天清透玻璃、夜间高燃运动、编辑风）和训练计划页专用的三套外观（起跑读数、周节奏、训练手账）。训练页的三套只覆盖今日训练、全部安排和周计划三个页面，应用级三套进到训练页后又变成另一种样子。

本轮把两套体系合并为六套全局主题。任何一套主题下，首页、课程、统计、我的、记录、跑步、总结、体重、训练计划和 AI 计划页都使用同一套视觉语言。布局与信息结构在六套主题间保持一致，变化的是材质、字体、色彩、形状与各自的标志性元素。

- [产品事实与页面清单](product-facts.md)
- [六套设计哲学](philosophy.md)
- [设计令牌](tokens.md)
- [样稿任务说明](demo-brief.md)
- [评审记录](review.md)
- [设计样稿](demos/index.html)：六套主题各四个展板、十二屏的 HTML
- [实际渲染](app-review/index.html)：落地后用页面审计工具渲染的真实页面

设计方法沿用 `huashu-design`：先确定每套主题的设计哲学与流派，再约束视觉特征，用真实课表和真实页面内容生成样稿，截图评审后落地到 Flutter。

## 实现

- `app/lib/core/theme.dart`：`AppThemeStyle` 六套主题与 `AppPalette` 令牌（颜色、材质、字体、形状、主卡构图、导航形态、训练页版式），以及 `buildTheme` 生成的完整 Material 主题。
- `app/lib/core/theme_controller.dart`：自动模式加六套固定主题；旧训练外观偏好的退役与一次性提示。
- `app/lib/widgets/common.dart`、`app_nav_bar.dart`、`theme_picker.dart`：按令牌绘制的共享组件与主题选择器。
- 页面只读取令牌，不判断当前是哪套主题。

## 验证

在 `app/` 执行：

```sh
flutter analyze --no-pub
flutter test --no-pub test/contrast_audit_test.dart test/training_theme_test.dart
flutter test --no-pub design_preview/page_audit_test.dart
```

`page_audit_test.dart` 通过环境变量 `RUNTRAIL_AUDIT_THEME` 选择主题，在 `RUNTRAIL_CAPTURE_DIR` 输出 20 个页面的截图，六套主题各跑一次即可得到 `app-review/` 的素材。
