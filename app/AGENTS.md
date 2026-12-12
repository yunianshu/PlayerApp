# 跑迹界面开发

## 开发与发布交接

- 从[当前交付索引](../docs/release.md)核对基准提交、测试范围与待验证事项。开发以主仓库为准。发布副本只用于从已确认的提交构建和取证，发现修复需求时回到开发分支处理。
- 同版本号可能对应不同源码。引用测试或安装包时同时记录提交、平台、构建类型与包哈希。历史截图保留原始构建号，新增证据写入独立目录。
- 配速工具分为跑前固定配速试算和跑中动态预测。修改任一入口时复测目标持久化、实时里程节点、完整公里和末段统计。
- 发布前按索引执行源码准备、双端验证与签名检查。上传仍需用户明确授权。禁止把私钥、设备标识、令牌或生产跑步记录加入取证材料。

## 界面与业务约定

跑迹支持 16 套手选主题。自动模式在当地时间 06:00–19:00 使用清透玻璃，其余时间使用高燃运动。新页面应通过现有主题、组件和语言控制器实现。

十套扩展主题从 `ThemeLandingPage` 进入三类原生首页。记录类用 `RecordLayouts`，当日训练类用 `TaskLayouts`，工具类用 `ToolLayouts`。首页使用本地自然周内的记录、已保存的目标和当前生效的训练计划。修改布局时，从主题选择器切换后实际打开该款的首要操作和二级页，并检查读屏节点的点击范围。[逐款任务和验收截图](../docs/ui-ux/screenshots/theme-layouts/README.md)

- 从 `lib/core/theme.dart` 的 `AppPalette`、`AppLayout` 和 `buildTheme` 选择颜色、字形、圆角、控件尺寸。主题登记在 `lib/core/theme_controller.dart`，扩展色板在 `lib/core/theme_collection.dart`。读取前景及其所在表面的配对，特别注意编辑风的荧光强调、深色仪表及浅色纸面的底部导航。保存的主题键在升级后应继续生效。
- 一级标签沿用 `HomeShell`，滚动内容使用 `tabScrollBottomPadding(context)`。详情、表单和固定操作栏参考 `PageColumn`、`PageSafeArea`。用可用宽度和系统字体缩放决定换行，按钮与图标操控区至少 48 dp。
- 业务动作保留当前的数据来源、确认范围、返回位置和权限时机。初次加载失败给出重试，已加载数据刷新失败时保留可用内容。表单失败保留输入并说明需修正的字段。
- 应用界面文案走 `lib/core/i18n.dart`。含名称、日期、数值的句子使用 `trArgs` 的位置占位符。跑者输入、课程素材和服务返回的正文保留来源语言。为图表提供有单位的文本，为独立操作提供可聚焦的本地化名称。
- 修改设计令牌时同步可编辑的 [Pencil 设计](../design/runtrail.pen)、[结构化记录](../docs/ui-ux/design/pencil.json) 和实现。用 `flutter test design_preview/design_contract_test.dart` 核验两端数值。新增页面或弹层时更新[页面与交互清单](../docs/ui-ux/02-page-inventory.md)和对应的生产页面截图场景。
- Android/iOS 和 HarmonyOS 使用项目各自的 Flutter SDK、清单和锁文件。共享 `lib` 代码兼容 HarmonyOS 使用的 Dart 3.4。页面模板、运行命令与取证边界见[实施与复测说明](../docs/ui-ux/07-implementation-plan.md)。
