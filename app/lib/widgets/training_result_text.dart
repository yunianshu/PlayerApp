import '../core/i18n.dart';
import '../services/training_run_results.dart';

/// Format a recorded result for the view. Plan exports and stored values keep
/// their original language and representation.
extension TrainingResultText on TrainingRunResult {
  String get displaySummary {
    if (!LocaleController.instance.isEnglish) return summary;
    final actual = actualKm;
    final recorded = actual == null
        ? '暂无跑步记录'.tr
        : '实际：{0} km'.trArgs([TrainingRunResult.km(actual)]);
    if (!isRunningTask) {
      return '$recorded · Running distance does not complete this workout';
    }
    final planned = '计划：{0} km'.trArgs([TrainingRunResult.km(task.km)]);
    final delta = deltaKm;
    if (delta == null) return '$planned · $recorded';
    final difference = delta.abs() < .005
        ? '<0.01'
        : TrainingRunResult.km(delta.abs());
    final comparison = delta == 0
        ? 'On plan'
        : '$difference km ${delta > 0 ? 'above' : 'below'} plan';
    return '$planned · $recorded · $comparison';
  }
}
