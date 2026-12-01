import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../services/diagnostics.dart';
import '../services/share_service.dart';
import '../services/training_plan_export.dart';

class TrainingPlanSharePage extends StatefulWidget {
  final TrainingPlanExportData data;
  final AppPalette palette;
  const TrainingPlanSharePage({
    super.key,
    required this.data,
    required this.palette,
  });
  @override
  State<TrainingPlanSharePage> createState() => _TrainingPlanSharePageState();
}

class _TrainingPlanSharePageState extends State<TrainingPlanSharePage> {
  late TrainingPlanExportLayout _layout;
  bool _includeNotes = false;
  TrainingExportResult? _result;
  bool _busy = false, _cancelled = false, _sharing = false, _handedOff = false;
  int _progress = 0;
  String? _error;
  final _shareKey = GlobalKey();
  final _shareCooldown = Stopwatch();

  @override
  void initState() {
    super.initState();
    _layout = TrainingPlanExportLayout(
      widget.data,
      widget.palette,
      includeNotes: _includeNotes,
    );
  }

  void _setIncludeNotes(bool value) {
    if (_busy || _sharing) return;
    if (_result != null && !_handedOff) {
      _result!.dispose().catchError((Object _) {});
    }
    _layout.dispose();
    setState(() {
      _includeNotes = value;
      _error = null;
      _result = null;
      _handedOff = false;
      _layout = TrainingPlanExportLayout(
        widget.data,
        widget.palette,
        includeNotes: value,
      );
    });
  }

  Future<void> _generate() async {
    if (_busy || _sharing) return;
    setState(() {
      _busy = true;
      _cancelled = false;
      _progress = 0;
      _error = null;
    });
    TrainingExportResult? pendingResult;
    try {
      final temp = await getTemporaryDirectory();
      // Only our old export folders; keep recent handoffs because some platforms
      // return from their share sheet before the recipient has read the file.
      await for (final entry in temp.list()) {
        if (entry is Directory &&
            entry.path != _result?.directory.path &&
            entry.path
                .split(Platform.pathSeparator)
                .last
                .startsWith('runtrail-plan-')) {
          final stat = await entry.stat();
          if (DateTime.now().difference(stat.modified) >
              const Duration(days: 1)) {
            try {
              await entry.delete(recursive: true);
            } on FileSystemException {
              /* A receiver may still hold the file. */
            }
          }
        }
      }
      final result = await _layout.generate(
        temporaryRoot: temp,
        cancelled: () => _cancelled || !mounted,
        onProgress: (current, total) {
          if (mounted) setState(() => _progress = current);
        },
      );
      pendingResult = result;
      if (!mounted) return;
      if (_result != null && !_handedOff) await _result!.dispose();
      if (!mounted) return;
      setState(() {
        _result = result;
        _handedOff = false;
      });
      pendingResult = null;
    } on TrainingExportCancelled {
      // Cancellation is deliberate and never opens the system share sheet.
    } catch (error, stack) {
      await Diagnostics.logError('TRAINING_SHARE export failed', error, stack);
      if (mounted) setState(() => _error = '图片生成失败，请重试。'.tr);
    } finally {
      // A completed export still belongs to generation until the preview adopts
      // it. Clean it if navigation or removal of an old preview interrupted us.
      if (pendingResult != null) {
        await pendingResult.dispose().catchError((Object _) {});
      }
      if (mounted) {
        setState(() => _busy = false);
      } else {
        _layout.dispose();
      }
    }
  }

  Future<void> _share({int? imageIndex}) async {
    if (_busy || _sharing || _result == null) return;
    // Some native share adapters return as soon as the sheet opens. Keep a
    // short monotonic debounce so the second tap cannot open another sheet.
    if (_shareCooldown.isRunning &&
        _shareCooldown.elapsed < const Duration(milliseconds: 700)) {
      return;
    }
    final box = _shareKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    _shareCooldown
      ..reset()
      ..start();
    setState(() {
      _sharing = true;
      _error = null;
    });
    try {
      // Native sheets can return before another app opens the file. Retain for
      // at most the next cleanup window even if the native result is uncertain.
      _handedOff = true;
      final images = imageIndex == null
          ? _result!.images
          : [_result!.images[imageIndex]];
      await ShareService.files(
        images.map((image) => image.path).toList(),
        subject: '{0} · 完整训练计划'.trArgs([widget.data.name]),
        mimeType: 'image/png',
        sharePositionOrigin: origin,
      );
    } catch (error, stack) {
      await Diagnostics.logError(
        'TRAINING_SHARE native share failed',
        error,
        stack,
      );
      if (mounted) {
        setState(
          () => _error = _result!.images.length > 1
              ? '系统分享未完成，可在各张长图上方逐张分享。预览仍保留。'.tr
              : '系统分享未完成，请重试。预览仍保留。'.tr,
        );
      }
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    // Generation owns its own resources until its pending frame completes.
    if (!_busy) _layout.dispose();
    if (_result != null && !_handedOff) {
      _result!.dispose().catchError((Object _) {});
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final buttonStyle = FilledButton.styleFrom(
      backgroundColor: p.inverseSurface,
      foregroundColor: p.onInverse,
      disabledBackgroundColor: p.surface2,
      disabledForegroundColor: p.textSecondary,
    );
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(title: Text('分享完整训练计划'.tr)),
      body: PageSafeArea(
        child: CustomScrollView(
          key: const Key('training-export-scroll'),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '{0} · 共 {1} 天'.trArgs([widget.data.range, widget.data.tasks.length]),
                      style: TextStyle(
                        color: p.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '包含全部日期、标题、距离、配速、完成状态及实际跑量。不附带体重和身体反馈原始记录、GPS、API Key 或 AI 对话。'.tr,
                      style: TextStyle(color: p.textSecondary, fontSize: 12),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text('附带完整训练说明'.tr),
                      subtitle: Text(
                        '包括间歇组数等文字细节。AI 说明也可能涉及身体情况，开启后请检查预览。'.tr,
                      ),
                      value: _includeNotes,
                      onChanged: _busy || _sharing ? null : _setIncludeNotes,
                    ),
                    if (!_includeNotes)
                      Text(
                        '当前不附带训练说明，部分细节可能只在说明中；需要完整文字时请开启。'.tr,
                        style: TextStyle(color: p.textSecondary, fontSize: 12),
                      ),
                    if (_layout.imageCount > 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '计划较长，将按顺序生成 {0} 张清晰长图，包含全部日期，不截断内容。可一起分享，或在预览中逐张分享、保存。'.trArgs([_layout.imageCount]),
                          style: TextStyle(color: p.textPrimary),
                        ),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(_error!, style: TextStyle(color: p.danger)),
                      ),
                  ],
                ),
              ),
            ),
            if (_busy)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      CircularProgressIndicator(
                        value: _progress / _layout.pageCount,
                      ),
                      const SizedBox(height: 12),
                      Text('正在生成内容 {0} / {1} 段'.trArgs([_progress, _layout.pageCount])),
                      TextButton(
                        onPressed: _cancelled
                            ? null
                            : () => setState(() => _cancelled = true),
                        child: Text(_cancelled ? '正在取消…'.tr : '取消生成'.tr),
                      ),
                    ],
                  ),
                ),
              )
            else if (_result == null)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    '生成后可向下预览全部图片\n包含屏幕外的训练安排'.tr,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.textSecondary),
                  ),
                ),
              )
            else
              SliverList(
                key: const Key('training-export-preview'),
                delegate: SliverChildBuilderDelegate((context, index) {
                  final part = index ~/ TrainingPlanExportLayout.pagesPerImage;
                  final isFirstPage =
                      index % TrainingPlanExportLayout.pagesPerImage == 0;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (isFirstPage && _result!.images.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '第 {0} / {1} 张长图'.trArgs([part + 1, _result!.images.length]),
                                ),
                                TextButton.icon(
                                  onPressed: _busy || _sharing
                                      ? null
                                      : () => _share(imageIndex: part),
                                  icon: const Icon(Icons.ios_share, size: 18),
                                  label: Text('分享第 {0} 张'.trArgs([part + 1])),
                                ),
                              ],
                            ),
                          ),
                        Semantics(
                          label:
                              '第 {0} 张长图，内容 {1} / {2}。\n{3}'.trArgs([part + 1, index + 1, _result!.previews.length, _layout.pageText(index)]),
                          child: _PreviewImage(
                            key: ValueKey(_result!.previews[index].path),
                            file: _result!.previews[index],
                          ),
                        ),
                      ],
                    ),
                  );
                }, childCount: _result!.previews.length),
              ),
          ],
        ),
      ),
      bottomNavigationBar: PageSafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              key: _shareKey,
              style: buttonStyle,
              onPressed: _busy || _sharing
                  ? null
                  : _result == null
                  ? _generate
                  : _share,
              icon: Icon(
                _result == null ? Icons.image_outlined : Icons.ios_share,
              ),
              label: AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                child: Text(
                  _busy
                      ? '正在生成长图…'.tr
                      : _result == null
                      ? (_layout.imageCount == 1
                            ? '生成完整长图'.tr
                            : '生成完整长图（{0} 张）'.trArgs([_layout.imageCount]))
                      : _sharing
                      ? '正在打开系统分享…'.tr
                      : _layout.imageCount > 1
                      ? '确认预览并分享全部 {0} 张长图'.trArgs([_layout.imageCount])
                      : '确认预览并分享长图'.tr,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Read visible tiles into memory so the decoder does not retain a mapping
/// of an export file after the user changes the included notes.
class _PreviewImage extends StatefulWidget {
  const _PreviewImage({super.key, required this.file});
  final File file;

  @override
  State<_PreviewImage> createState() => _PreviewImageState();
}

class _PreviewImageState extends State<_PreviewImage> {
  late Future<Uint8List> _bytes = widget.file.readAsBytes();

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio:
        TrainingPlanExportLayout.width / TrainingPlanExportLayout.pageHeight,
    child: FutureBuilder<Uint8List>(
      future: _bytes,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () =>
                  setState(() => _bytes = widget.file.readAsBytes()),
              child: Text('预览读取失败，重新加载'.tr),
            ),
          );
        }
        final bytes = snapshot.data;
        return bytes == null
            ? const SizedBox.shrink()
            : Image.memory(
                bytes,
                fit: BoxFit.contain,
                excludeFromSemantics: true,
              );
      },
    ),
  );
}
