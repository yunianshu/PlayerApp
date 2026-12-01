import 'package:flutter/material.dart';

import '../core/i18n.dart';

class LoadErrorPage extends StatelessWidget {
  const LoadErrorPage({
    super.key,
    required this.onRetry,
    this.showBack = false,
    this.title,
  });
  final VoidCallback onRetry;
  final bool showBack;
  final String? title;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: showBack ? AppBar(title: Text(title ?? '跑步详情'.tr)) : null,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 32),
              const SizedBox(height: 12),
              Text('数据加载失败，请重试'.tr),
              const SizedBox(height: 12),
              FilledButton(onPressed: onRetry, child: Text('重试'.tr)),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Keep the last successful view usable when a later refresh fails.
class RefreshErrorNotice extends StatelessWidget {
  const RefreshErrorNotice({super.key, required this.onRetry});
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        const Icon(Icons.sync_problem_outlined, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text('数据加载失败，请重试'.tr)),
        TextButton(onPressed: onRetry, child: Text('重试'.tr)),
      ],
    ),
  );
}
