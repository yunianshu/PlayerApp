import 'dart:io';

import 'package:flutter/services.dart';

/// Android、iOS 和鸿蒙的系统文档选择器；GPX 和 JSON 导入共用此通道。
class FilePickService {
  FilePickService._();

  static const _channel = MethodChannel('runtrail/filepicker');

  /// 三端都把用户选择的文件复制到应用缓存，读取后释放本地副本。
  static Future<String?> readImportText() async {
    final path = await _channel.invokeMethod<String>('pickJson');
    if (path == null) return null;
    final copy = File(path);
    try {
      return await copy.readAsString();
    } finally {
      try {
        await copy.delete();
      } on FileSystemException {
        // 系统文件选择器仍占用副本时由系统缓存清理。
      }
    }
  }
}
