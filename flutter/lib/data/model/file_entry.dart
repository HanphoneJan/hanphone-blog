import '../../core/utils/json.dart';

/// admin-file 的一个文件/目录条目。
///
/// 根目录下目录的 `type` 为 `namespace`；嵌套目录的 `type` 可能为空，统一看
/// `isDirectory`。
class FileEntry {
  const FileEntry({
    this.name = '',
    this.isDirectory = false,
    this.size = 0,
    this.mtime,
    this.birthtime,
    this.category,
    this.namespace,
    this.type,
  });

  final String name;
  final bool isDirectory;
  final int size;
  final DateTime? mtime;
  final DateTime? birthtime;
  final String? category;
  final String? namespace;
  final String? type;

  factory FileEntry.fromJson(Map<String, dynamic> json) {
    return FileEntry(
      name: asString(json['name']) ?? '',
      isDirectory: asBool(json['isDirectory']),
      size: asInt(json['size']),
      mtime: parseApiDate(json['mtime']),
      birthtime: parseApiDate(json['birthtime']),
      category: asString(json['category']),
      namespace: asString(json['namespace']),
      type: asString(json['type']),
    );
  }
}

class FilesResult {
  const FilesResult({
    this.code = 0,
    this.message = '',
    this.items = const <FileEntry>[],
    this.error,
  });

  final int code;
  final String message;
  final List<FileEntry> items;
  final String? error;

  bool get ok => code >= 200 && code < 300 && error == null;

  factory FilesResult.fromJson(Map<String, dynamic> json) {
    return FilesResult(
      code: asInt(json['code']),
      message: asString(json['message']) ?? '',
      items: asList(json['items'], FileEntry.fromJson),
      error: asString(json['error']),
    );
  }
}

class UploadFileResult {
  const UploadFileResult({
    this.code = 0,
    this.message = '',
    this.url,
    this.filename,
    this.width,
    this.height,
    this.thumbPath,
    this.mimetype,
    this.originalName,
    this.error,
  });

  final int code;
  final String message;
  final String? url;
  final String? filename;
  final int? width;
  final int? height;
  final String? thumbPath;
  final String? mimetype;
  final String? originalName;
  final String? error;

  bool get ok => code >= 200 && code < 300 && (url ?? '').isNotEmpty;

  factory UploadFileResult.fromJson(Map<String, dynamic> json) {
    return UploadFileResult(
      code: asInt(json['code']),
      message: asString(json['message']) ?? '',
      url: asString(json['url']),
      filename: asString(json['filename']),
      width: json['width'] == null ? null : asInt(json['width']),
      height: json['height'] == null ? null : asInt(json['height']),
      thumbPath: asString(json['thumbPath']),
      mimetype: asString(json['mimetype']),
      originalName: asString(json['originalName']),
      error: asString(json['error']),
    );
  }
}

class UploadBatchItem {
  const UploadBatchItem({
    this.success = false,
    this.url,
    this.width,
    this.height,
    this.thumbPath,
    this.mimetype,
    this.originalName,
    this.error,
  });

  final bool success;
  final String? url;
  final int? width;
  final int? height;
  final String? thumbPath;
  final String? mimetype;
  final String? originalName;
  final String? error;

  factory UploadBatchItem.fromJson(Map<String, dynamic> json) {
    return UploadBatchItem(
      success: asBool(json['success']),
      url: asString(json['url']),
      width: json['width'] == null ? null : asInt(json['width']),
      height: json['height'] == null ? null : asInt(json['height']),
      thumbPath: asString(json['thumbPath']),
      mimetype: asString(json['mimetype']),
      originalName: asString(json['originalName']),
      error: asString(json['error']),
    );
  }
}

class SimpleFileResult {
  const SimpleFileResult({this.code = 0, this.message = '', this.error});

  final int code;
  final String message;
  final String? error;

  bool get ok => code >= 200 && code < 300 && error == null;

  factory SimpleFileResult.fromJson(Map<String, dynamic> json) {
    return SimpleFileResult(
      code: asInt(json['code']),
      message: asString(json['message']) ?? '',
      error: asString(json['error']),
    );
  }
}
