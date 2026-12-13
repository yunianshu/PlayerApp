// 公开版本与内部构建编号分别校验，避免把构建后缀带到关于页。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:runtrail/services/diagnostics.dart';

/// 解析 pubspec 的 flutter.assets 列表（保持两平台资源声明一致）。
List<String> _assetEntries(String pubspec) {
  // 归一换行：仓库文件多为 CRLF，Dart 的 `.` 不匹配 \r。
  final lines = pubspec.replaceAll('\r\n', '\n').split('\n');
  final entries = <String>[];
  var inAssets = false;
  for (final line in lines) {
    if (RegExp(r'^  assets:\s*$').hasMatch(line)) {
      inAssets = true;
      continue;
    }
    if (inAssets) {
      final m = RegExp(r'^    (.+)$').firstMatch(line);
      if (m == null) break; // 缩进结束，assets 列表结束
      final entry = m[1]!.split('#').first.trim();
      if (entry.isNotEmpty) entries.add(entry);
    }
  }
  return entries;
}

void main() {
  test('两端分别同步公开版本和内部编号，展示版本不含构建后缀', () {
    expect(Diagnostics.appVersion, matches(RegExp(r'^\d+\.\d+\.\d+$')));
    final versionField = RegExp(r'^version:\s*(\S+)', multiLine: true);
    for (final manifest in ['pubspec.yaml', 'pubspec_ohos.yaml']) {
      final match = versionField.firstMatch(File(manifest).readAsStringSync());
      expect(match, isNotNull, reason: '$manifest 缺少 version 字段');
      expect(
        match!.group(1),
        '${Diagnostics.appVersion}+${Diagnostics.buildNumber}',
        reason: '$manifest 的版本和构建编号应与诊断信息一致',
      );
    }
  });

  test('pubspec_ohos 资源声明与主 pubspec 一致', () {
    final main = File('pubspec.yaml').readAsStringSync();
    final ohos = File('pubspec_ohos.yaml').readAsStringSync();
    final mainAssets = _assetEntries(main);
    final ohosAssets = _assetEntries(ohos);
    expect(mainAssets, isNotEmpty, reason: '主 pubspec 缺少 assets 声明');
    expect(
      ohosAssets.toSet().containsAll(mainAssets),
      isTrue,
      reason:
          'pubspec_ohos.yaml 缺少资源声明：'
          '${mainAssets.where((a) => !ohosAssets.contains(a)).join(', ')}'
          '——鸿蒙包会漏掉这些文件（曾导致课程页视频缺失）',
    );
  });
}
