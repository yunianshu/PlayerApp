import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'marathon_training_service.dart';
import 'training_run_results.dart';

/// Explicit allowlist: no feedback, GPS, provider settings or AI prompt enters
/// the export. A snapshot also prevents plan switches changing an open preview.
class TrainingPlanExportData {
  final String name, raceDate, goal;
  final DateTime createdAt;
  final List<TrainingTask> tasks;
  final Set<String> completed;
  final Map<String, TrainingRunResult> results;

  TrainingPlanExportData({
    required this.name,
    required this.raceDate,
    required this.goal,
    required this.createdAt,
    required List<TrainingTask> tasks,
    required Set<String> completed,
    Map<String, TrainingRunResult> results = const {},
  }) : tasks = List.unmodifiable(
         [...tasks]..sort((a, b) => a.date.compareTo(b.date)),
       ),
       completed = Set.unmodifiable(completed),
       results = Map.unmodifiable(results);

  TrainingRunResult resultFor(TrainingTask task) =>
      results[task.date] ??
      TrainingRunResults.forTask(
        task,
        manuallyCompleted: completed.contains(task.date),
      );

  String get range =>
      tasks.isEmpty ? '' : '${tasks.first.date} — ${tasks.last.date}';
  String get countdown {
    final race = DateTime.tryParse(raceDate);
    if (race == null) return '';
    final today = DateTime(createdAt.year, createdAt.month, createdAt.day);
    final days = DateTime.utc(
      race.year,
      race.month,
      race.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    return days > 0
        ? '距比赛 $days 天'
        : days == 0
        ? '今天比赛'
        : '比赛已结束';
  }
}

class TrainingExportCancelled implements Exception {}

class TrainingExportResult {
  final Directory directory;
  final List<File> images;
  final List<File> previews;

  TrainingExportResult(this.directory, List<File> images, List<File> previews)
    : images = List.unmodifiable(images),
      previews = List.unmodifiable(previews);
  Future<void> dispose() async {
    for (var attempt = 0; ; attempt++) {
      if (!await directory.exists()) return;
      try {
        await directory.delete(recursive: true);
        return;
      } on FileSystemException catch (error) {
        // A preview tile can still be finishing its read when it leaves the
        // tree. Windows refuses deletion during that brief sharing violation.
        if (!Platform.isWindows ||
            error.osError?.errorCode != 32 ||
            attempt >= 4) {
          rethrow;
        }
        await Future<void>.delayed(Duration(milliseconds: 50 * (attempt + 1)));
      }
    }
  }
}

class _ExportLine {
  final TextPainter painter;
  final double y;
  _ExportLine(this.painter, this.y);
}

/// Fixed-width, fully expanded print layout, independent of screen orientation,
/// viewport, current date selection and lazily built calendar/list children.
class TrainingPlanExportLayout {
  static const int width = 900;
  static const int pageHeight = 1400;
  static const int maxPngHeight = 16000;
  static const int pagesPerImage = maxPngHeight ~/ pageHeight;
  final TrainingPlanExportData data;
  final AppPalette palette;
  final List<List<_ExportLine>> _pages = [[]];
  final List<String> content = [];
  double _y = 48;

  TrainingPlanExportLayout(
    this.data,
    this.palette, {
    bool includeNotes = true,
  }) {
    if (data.tasks.isEmpty) throw StateError('没有可分享的训练安排');
    _text('跑迹 RUNTRAIL  /  完整训练计划', size: 20, secondary: true);
    _text(data.name, size: 40, bold: true);
    _text('${data.raceDate}  ·  ${data.countdown}', size: 26);
    _text(data.goal, size: 24);
    _text(
      '${data.range}\n共 ${data.tasks.length} 天 · 完成 ${data.tasks.where((t) => data.resultFor(t).isComplete).length} 天',
      size: 22,
      secondary: true,
    );
    _text(
      '包含全部日期、训练安排、跑步成果及完成状态。生成于 ${data.createdAt.toIso8601String().substring(0, 10)}',
      size: 18,
      secondary: true,
    );
    String month = '';
    for (final task in data.tasks) {
      final nextMonth = task.date.length >= 7
          ? task.date.substring(0, 7)
          : task.date;
      if (nextMonth != month) {
        month = nextMonth;
        _space(20);
        _text('${month.replaceFirst('-', ' 年 ')} 月', size: 30, bold: true);
      }
      _space(12);
      final result = data.resultFor(task);
      _text(
        '${task.date}  ·  ${result.statusLabel}${result.manuallyCompleted ? ' · 手动标记完成' : ''}',
        size: 22,
        secondary: true,
      );
      _text(
        '${task.title}  ·  ${task.km > 0 ? '${task.km.toStringAsFixed(1)} km' : '休息 / 恢复'}',
        size: 28,
        bold: true,
      );
      _text(result.summary, size: 20, secondary: true);
      if (task.easyPace != null || task.slowPace != null) {
        String pace(int? seconds) => seconds == null
            ? '—'
            : '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
        _text(
          '参考配速 ${pace(task.easyPace)}–${pace(task.slowPace)} /km',
          size: 20,
          secondary: true,
        );
      }
      if (task.notes.isNotEmpty) {
        _text(
          includeNotes ? task.notes : '训练说明未附带（可在分享设置中开启）',
          size: 22,
          secondary: !includeNotes,
        );
      }
    }
    _space(20);
    _text(
      '完整计划 · ${data.tasks.length} 天 · 结束于 ${data.tasks.last.date}',
      size: 20,
      bold: true,
    );
    _text('计划供训练参考，请结合实际恢复情况调整。', size: 18, secondary: true);
  }

  int get pageCount => _pages.length;
  int get imageCount => (pageCount + pagesPerImage - 1) ~/ pagesPerImage;

  int imagePageCount(int imageIndex) {
    RangeError.checkValueInInterval(
      imageIndex,
      0,
      imageCount - 1,
      'imageIndex',
    );
    return (pageCount - imageIndex * pagesPerImage).clamp(1, pagesPerImage);
  }

  int imageHeight(int imageIndex) => imagePageCount(imageIndex) * pageHeight;

  /// Preview images expose the same complete text to screen readers.
  String pageText(int index) =>
      _pages[index].map((line) => line.painter.text!.toPlainText()).join('\n');

  void _space(double height) => _y += height;

  void _text(
    String text, {
    required double size,
    bool bold = false,
    bool secondary = false,
  }) {
    // Bound paragraph size before layout: even a long user-entered note cannot
    // exceed a page or be ellipsized. Preserve every Unicode scalar and newline.
    for (final paragraph in text.split('\n')) {
      final runes = paragraph.runes.toList();
      if (runes.isEmpty) {
        _space(size * 1.45);
        continue;
      }
      for (var start = 0; start < runes.length; start += 220) {
        final part = String.fromCharCodes(
          runes.sublist(start, (start + 220).clamp(0, runes.length).toInt()),
        );
        final painter = TextPainter(
          text: TextSpan(
            text: part,
            style: TextStyle(
              fontFamily: 'Noto Sans SC',
              fontSize: size,
              height: 1.45,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              color: secondary ? palette.textSecondary : palette.textPrimary,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: width - 96);
        if (_y + painter.height > pageHeight - 65) {
          _pages.add([]);
          _y = 48;
        }
        _pages.last.add(_ExportLine(painter, _y));
        content.add(part);
        _y += painter.height + 10;
      }
    }
  }

  Future<ui.Image> renderPage(int index) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(palette.bg, BlendMode.src);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 12, 1400),
      Paint()..color = palette.accent,
    );
    for (final line in _pages[index]) {
      line.painter.paint(canvas, Offset(48, line.y));
    }
    final footer = TextPainter(
      text: TextSpan(
        text:
            '跑迹 · 完整计划   长图 ${index ~/ pagesPerImage + 1} / $imageCount · ${index + 1} / $pageCount',
        style: TextStyle(
          fontFamily: 'Noto Sans SC',
          fontSize: 16,
          color: palette.textSecondary,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    footer.paint(canvas, const Offset(48, pageHeight - 40));
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(width, pageHeight);
    } finally {
      picture.dispose();
      footer.dispose();
    }
  }

  void dispose() {
    for (final page in _pages) {
      for (final line in page) {
        line.painter.dispose();
      }
    }
  }

  /// GPU work is bounded to 900×1400. Scanlines are compressed incrementally.
  /// A short plan is one long PNG; longer plans continue in numbered PNGs,
  /// keeping readable text and safe decoder dimensions without dropping a day.
  Future<TrainingExportResult> generate({
    required Directory temporaryRoot,
    bool Function()? cancelled,
    void Function(int, int)? onProgress,
  }) async {
    void check() {
      if (cancelled?.call() ?? false) throw TrainingExportCancelled();
    }

    check();
    final directory = await temporaryRoot.createTemp('runtrail-plan-');
    final previews = <File>[];
    final images = <File>[];
    try {
      for (var part = 0; part < imageCount; part++) {
        final compressed = BytesBuilder(copy: false);
        final compressor = ZLibEncoder().startChunkedConversion(
          ByteConversionSink.withCallback(compressed.add),
        );
        var compressorClosed = false;
        try {
          final firstPage = part * pagesPerImage;
          final lastPage = firstPage + imagePageCount(part);
          for (var index = firstPage; index < lastPage; index++) {
            check();
            final image = await renderPage(index);
            try {
              check();
              final png = await image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (png == null) throw StateError('预览图生成失败');
              final preview = File('${directory.path}/page-${index + 1}.png');
              await preview.writeAsBytes(
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
              );
              previews.add(preview);
              final raw = await image.toByteData(
                format: ui.ImageByteFormat.rawRgba,
              );
              if (raw == null) throw StateError('图片生成失败');
              final rgba = raw.buffer.asUint8List(
                raw.offsetInBytes,
                raw.lengthInBytes,
              );
              final row = Uint8List(width * 4 + 1); // PNG filter 0.
              for (var y = 0; y < pageHeight; y++) {
                row.setRange(1, row.length, rgba, y * width * 4);
                compressor.add(row);
              }
            } finally {
              image.dispose();
            }
            onProgress?.call(index + 1, pageCount);
            await Future<void>.delayed(Duration.zero);
          }
          check();
          compressor.close();
          compressorClosed = true;
          final bytes = _png(width, imageHeight(part), compressed.takeBytes());
          final number = (part + 1).toString().padLeft(2, '0');
          final count = imageCount.toString().padLeft(2, '0');
          final name = imageCount == 1
              ? 'training-plan.png'
              : 'training-plan-$number-of-$count.png';
          final file = File('${directory.path}/$name');
          await file.writeAsBytes(bytes, flush: true);
          images.add(file);
        } finally {
          if (!compressorClosed) compressor.close();
        }
      }
      check();
      return TrainingExportResult(directory, images, previews);
    } catch (_) {
      if (await directory.exists()) await directory.delete(recursive: true);
      rethrow;
    }
  }
}

Uint8List _png(int width, int height, Uint8List compressed) {
  final result = BytesBuilder(copy: false)
    ..add([137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = Uint8List.fromList([...ascii.encode(type), ...data]);
    var crc = 0xffffffff;
    for (final byte in body) {
      crc ^= byte;
      for (var bit = 0; bit < 8; bit++) {
        crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xedb88320 : crc >> 1;
      }
    }
    final length = ByteData(4)..setUint32(0, data.length);
    final checksum = ByteData(4)..setUint32(0, (crc ^ 0xffffffff) & 0xffffffff);
    result.add(length.buffer.asUint8List());
    result.add(body);
    result.add(checksum.buffer.asUint8List());
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8)
    ..setUint8(9, 6);
  chunk('IHDR', header.buffer.asUint8List());
  chunk('IDAT', compressed);
  chunk('IEND', []);
  return result.takeBytes();
}
