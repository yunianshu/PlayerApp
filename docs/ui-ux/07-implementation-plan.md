# 实施、页面模板与复测

## 从原型到生产页

19 个页面类承载 20 个可达业务屏。训练安排的「周计划」和「全部安排」单独验收。四个主标签保持各自的导航与数据状态，中间开跑键从所有主标签直接进入现有开跑流程。跑者的定位授权、开始追踪、结束确认、记录保存、训练计划应用和 AI 同意仍由原业务逻辑负责。

| 任务 | 第一屏优先呈现 | 常用操作和返回路径 | 实现依据 |
|---|---|---|---|
| 统计、记录、个人资料 | 当前里程、记录摘要、最近进度 | 查看历史、筛选月份、查看或编辑单条记录，返回所选月份。刷新失败保留已读数据并允许重试 | `home_page.dart`、`stats_page.dart`、`history_page.dart`、`profile_page.dart` |
| 运动、结束与课程 | 倒数或实时运动指标、当前动作、完成状态 | 锁定与解锁、暂停、结束、保存、分享、拉伸。倒数尊重系统减少动态效果，计时、语音和定位走原服务 | `main.dart`、`countdown_page.dart`、`running_page.dart`、`summary_page.dart`、两个课程页面及共享部件 |
| 记录和体重表单 | 字段名称、现有值、单位、保存操作 | 失败时保留输入，手动补录定位到无效字段。编辑备注保留字段名；删除记录前说明轨迹也会删除 | `detail_page.dart`、`manual_entry_page.dart`、`body_weight_page.dart` |
| 训练、计划和分享 | 今日训练及完成状态、所选周和日期、分享预览 | 打开全部日程、周计划、历史反馈和长图；保留计划、原始命名及用户选择 | `marathon_training_page.dart`、`training_schedule_page.dart`、`training_plan_share_page.dart` |
| AI 配置、创建及调整 | 服务状态、要提交的信息、当前步骤或待审核差异 | 测试连接、授权发送、生成草案、选择并应用；取消保留原计划，失败可重试 | `ai_coach_settings_page.dart`、`ai_plan_creation_page.dart`、两个调整页面 |

每个入口、数据源、返回条件及二级操作对应[页面资产与交互图](02-page-inventory.md)。控件对应[组件资产清单](03-component-inventory.md)，颜色、材质与布局对应[Pencil 设计系统](05-design-system.md)。

## 实施顺序与兼容性

1. 冻结修改前的实际工作树、Flutter 页面渲染参数和场景。保留原有六主题字体、底栏、图标和素材，在同一份测试记录上比较前后结果。
2. 从真实页面、路由、系统接管入口和数据服务盘点可达流程。用 Pencil 中的结构与主题变量定义可读列、触控目标、文字、表面及交互映射。
3. 在 `theme.dart`、共享布局和导航控件上落实契约，再修正具体页面的字段、焦点、语言、异步状态和窄屏布局。两个移动 SDK 均使用随 Flutter 提供的 Material 本地化。
4. 历史页用本地月起止时间查询现有 SQLite 记录，按需构建分组行。月份切换和异步返回均核对请求版本。初次失败显示重试页；同月已有数据时继续显示已有内容。独立测试覆盖最早一条记录的可达性。
5. 分别执行现有业务回归、六主题契约、生产页面滚动与弹层截图、Android 和 HarmonyOS 原生模拟器检查。只有实际观察或断言成功的场景才列入通过数。

## 新页面模板

下例用于有返回按钮的普通阅读页。标签页沿用现有 `HomeShell` 和底栏留白，运动地图与媒体可占满视口。需要常驻的操作可以与滚动内容并列，操作区单独处理系统底部安全区。

```dart
return Scaffold(
  appBar: AppBar(title: Text('跑步记录'.tr)),
  body: PageSafeArea(
    top: false,
    child: ListView(
      padding: const EdgeInsets.all(AppLayout.gutter),
      children: [
        if (refreshFailed) RefreshErrorNotice(onRetry: reload),
        ...recordSections,
      ],
    ),
  ),
);
```

渲染图表时，数值单位、日期范围与图例应来自同一份数据。折叠、加载、错误和当前选项同时提供文字或语义值。编辑已填写的数据需保留字段名称。打开日历、分享、网络和权限界面时沿用该功能原有确认及取消逻辑。

## 可复现入口

在 `app` 下用主项目 Flutter SDK 运行以下检查。Pencil 契约读取相对路径的导出文件，应在仓库目录结构中运行。

```powershell
flutter analyze --no-pub
flutter test --no-pub
flutter test --no-pub design_preview/design_contract_test.dart
```

在仓库根目录渲染所有生产页和二级状态。每次使用新输出目录。截图驱动相对执行时间建立一条 5.1 公里、32 分钟的离线记录，训练任务读取随包课表。日期、时钟和动态进度以采样当时为准。应用正常运行时仍读取真实服务与数据库。

```powershell
python docs/ui-ux/visual-regression/capture_pages.py app build/ui-review/pages --flutter flutter.bat
python docs/ui-ux/visual-regression/capture_pages.py app build/ui-review/states --flutter flutter.bat --states --configs light dark editorial readout rhythm journal
```

[截图比较工具](visual-regression/compare.html) · [HarmonyOS 平台步骤](平台验证.md) · [界面开发约定](../../app/AGENTS.md)
