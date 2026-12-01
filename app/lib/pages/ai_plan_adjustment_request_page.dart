import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../services/ai_coach_settings.dart';
import '../services/ai_plan_generator.dart';
import '../services/ai_provider_catalog.dart';
import '../services/body_weight_service.dart';
import '../services/training_run_results.dart';
import '../widgets/ai_plan_design.dart';
import '../widgets/weight_ai_consent.dart';

class AiPlanAdjustmentRequest {
  final String userRequest;
  final Set<int> trainingWeekdays;
  final bool includeWeight;
  AiPlanAdjustmentRequest({
    required this.userRequest,
    required Set<int> trainingWeekdays,
    required this.includeWeight,
  }) : trainingWeekdays = Set.unmodifiable(trainingWeekdays);
}

/// No network or persistence: only explicit submission authorizes sending.
class AiPlanAdjustmentRequestPage extends StatefulWidget {
  const AiPlanAdjustmentRequestPage({
    super.key,
    required this.plan,
    required this.runSummary,
    required this.config,
    required this.now,
    required this.completed,
    this.initialRequest,
    this.weightSummary,
    this.weightUnavailable = false,
  });
  final Map<String, dynamic> plan;
  final TrainingRunSummary runSummary;
  final AiCoachConfig config;
  final DateTime now;
  final Set<String> completed;
  final AiPlanAdjustmentRequest? initialRequest;
  final BodyWeightSummary? weightSummary;
  final bool weightUnavailable;
  @override
  State<AiPlanAdjustmentRequestPage> createState() => _RequestState();
}

class _RequestState extends State<AiPlanAdjustmentRequestPage> {
  final _form = GlobalKey<FormState>();
  final _ideasSection = GlobalKey();
  final _daysErrorAnchor = GlobalKey();
  final _ideas = TextEditingController();
  late final Set<int> _weekdays;
  bool _includeWeight = false;
  bool _submitted = false;
  String? _daysError;
  @override
  void initState() {
    super.initState();
    _ideas.text = widget.initialRequest?.userRequest ?? '';
    _weekdays = {
      ...(widget.initialRequest?.trainingWeekdays ??
          AiPlanGenerator.allowedAdjustmentWeekdays(
            widget.plan,
            now: widget.now,
            completed: widget.completed,
          )),
    };
  }

  @override
  void dispose() {
    _ideas.dispose();
    super.dispose();
  }

  void _submit() {
    if (_submitted) return;
    final valid = _form.currentState!.validate();
    setState(
      () => _daysError = _weekdays.length < 2 || _weekdays.length > 6
          ? '请选择每周 2–6 个可训练日，保留休息日'.tr
          : null,
    );
    if (!valid || _daysError != null) {
      final section = valid ? _daysErrorAnchor : _ideasSection;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = section.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(
            target,
            alignment: valid ? .5 : 0,
            duration: MediaQuery.disableAnimationsOf(target)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
      return;
    }
    _submitted = true;
    Navigator.pop(
      context,
      AiPlanAdjustmentRequest(
        userRequest: _ideas.text.trim(),
        trainingWeekdays: _weekdays,
        includeWeight: _includeWeight && widget.weightSummary != null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: PlanDesign.theme(context),
    child: Builder(builder: _build),
  );
  Widget _build(BuildContext context) {
    final p = PlanDesign.of(context).palette;
    final summary = widget.runSummary.toJson();
    final today = BodyWeightRecord.dateKey(widget.now);
    final tasks = (widget.plan['tasks'] as List).cast<Map<String, dynamic>>();
    final future = tasks.where(
      (t) =>
          (t['date'] as String).compareTo(today) > 0 &&
          !widget.completed.contains(t['date']),
    );
    final seconds = (summary['weightedAveragePaceSecondsPerKm'] as num?)
        ?.round();
    final pace = seconds == null
        ? '暂无有效配速'.tr
        : '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')} /km';
    final provider = widget.config.providerId == null
        ? null
        : AiProviderCatalog.byId(widget.config.providerId!);
    Widget section(String title, List<Widget> children, {Key? key}) =>
        Container(
          key: key,
          margin: const EdgeInsets.only(bottom: 18),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: p.stroke),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: appTextStyle(
                  p,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text('按我的想法调整'.tr)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppLayout.contentWidth),
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                key: const Key('adjustment-request-scroll'),
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '你说想法，计划跟着调整。'.tr,
                      style: appTextStyle(
                        p,
                        fontSize: 27,
                        fontWeight: FontWeight.w800,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '结合当前计划和真实训练记录生成建议，预览确认后才保存。'.tr,
                      style: appTextStyle(
                        p,
                        color: p.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    section('01 · 这次想怎么调整？'.tr, [
                      TextFormField(
                        key: const Key('adjustment-user-request'),
                        controller: _ideas,
                        minLines: 4,
                        maxLines: 8,
                        maxLength: 1500,
                        maxLengthEnforcement: MaxLengthEnforcement.none,
                        decoration: InputDecoration(
                          labelText: '我的调整想法（必填）'.tr,
                          hintText: '例如：目前跑量感觉偏少，希望结合实际训练增加跑量；周三没空，想改到周四。'.tr,
                          alignLabelWithHint: true,
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final text = (value ?? '').trim();
                          if (text.isEmpty) return '请先写下你希望怎样调整计划'.tr;
                          if (text.length > 1500) return '调整想法请控制在 1500 个字符以内'.tr;
                          return null;
                        },
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '可以要求增加或减少跑量、调整强度或训练日期。AI 会结合实际训练和当前计划提出方案；预览中可查看跑量变化与风险提示，再决定是否采用。'.tr,
                      ),
                    ], key: _ideasSection),
                    section('02 · 每周可训练日'.tr, [
                      Text('已选 {0} 天。请选择每周 2–6 个可训练日，保留休息日。'.trArgs([_weekdays.length])),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var d = 1; d <= 7; d++)
                            FilterChip(
                              key: Key('adjustment-weekday-$d'),
                              label: Text(
                                const ['周一', '周二', '周三', '周四', '周五', '周六', '周日'][d -
                                    1].tr,
                              ),
                              selected: _weekdays.contains(d),
                              onSelected: (selected) => setState(() {
                                selected
                                    ? _weekdays.add(d)
                                    : _weekdays.remove(d);
                                _daysError = null;
                              }),
                            ),
                        ],
                      ),
                      if (_daysError != null)
                        Text(
                          _daysError!,
                          key: _daysErrorAnchor,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                    ]),
                    section('03 · 将结合这些真实数据'.tr, [
                      Text(
                        '${widget.plan['name'] ?? '当前训练计划'.tr}',
                        style: appTextStyle(p, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '比赛日期：{0}\n未来未手动完成安排：{1} 天'.trArgs([widget.plan['raceDate'] ?? '未记录'.tr, future.length]),
                      ),
                      const Divider(height: 28),
                      Text(
                        widget.runSummary.count == 0
                            ? '最近 28 天暂无跑步记录，不会把缺失记录当成漏训。'.tr
                            : '最近 28 天 · {0} 次活动 · {1} km\n最长单次 {2} km · {3}'.trArgs([widget.runSummary.count, (summary['totalKm'] as num).toStringAsFixed(1), widget.runSummary.longestSingleRunKm.toStringAsFixed(1), pace]),
                      ),
                      const SizedBox(height: 8),
                      Text('按实际记录汇总，不用计划跑量代替实跑。心率未接入、睡眠未记录，不推算。'.tr),
                    ]),
                    section('04 · 确认发送范围'.tr, [
                      SelectableText(
                        '服务商：{0}\n模型：{1}\n接收地址：{2}'.trArgs([provider?.label ?? '自定义服务'.tr, widget.config.model, widget.config.endpoint]),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '点击下方按钮，将向此服务发送你的想法、所选训练日、当前赛事、当前计划的未来安排及相关历史训练摘要、手动完成状态、按记录核对的距离成果、近 28 天每日跑量、疼痛和疲劳反馈及建计划时填写的训练状况。\n\n另发送近 28 天活动次数、距离、有效活动时长、加权平均配速、最长单次距离和记录来源计数。不发送 GPS 轨迹。以上信息和 API Key 将传至该服务，可能产生费用。'.tr,
                      ),
                      Material(
                        color: Colors.transparent,
                        child: WeightAiConsent(
                          summary: widget.weightSummary,
                          unavailable: widget.weightUnavailable,
                          selected: _includeWeight,
                          onChanged: (value) =>
                              setState(() => _includeWeight = value),
                        ),
                      ),
                    ]),
                    PlanNotice(
                      messages: [
                        '仅调整未来未完成安排，过去、今天和比赛日期不变。AI 建议不保证达成目标，也不代替医疗评估。'.tr,
                      ],
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      key: const Key('adjustment-request-submit'),
                      onPressed: _submitted ? null : _submit,
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _ideas,
                        builder: (context, value, child) {
                          final text = value.text.trim();
                          if (text.isEmpty) return Text('先填写调整想法'.tr);
                          if (text.length > 1500) {
                            return Text('缩短调整想法后再发送'.tr);
                          }
                          if (_weekdays.length < 2 || _weekdays.length > 6) {
                            return Text('选择 2–6 个训练日后再发送'.tr);
                          }
                          return Text('同意发送并生成调整预览'.tr);
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      key: const Key('adjustment-request-cancel'),
                      onPressed: () => Navigator.pop(context),
                      child: Text('取消，保留当前计划'.tr),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
