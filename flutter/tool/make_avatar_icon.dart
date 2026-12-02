// 生成 Windows 任务栏头像 ICO。
//
// 设计约束：
// - 源图是 material 仓库的 1024 原图，禁止裁切；
// - Windows ICO 最大 256px，所以只做一次 1024 -> 256 的缩放；
// - 不在 16/20px 做简化标记，标题栏图标由自绘标题栏隐藏。
//
// 用法：dart run tool/make_avatar_icon.dart
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

void main() {
  final source = File('tool/icon/zhuxun-1024.png');
  if (!source.existsSync()) {
    stderr.writeln('缺少 ${source.path}');
    exit(1);
  }
  final decoded = img.decodePng(source.readAsBytesSync());
  if (decoded == null) {
    stderr.writeln('无法解码 ${source.path}');
    exit(1);
  }
  final resized = img.copyResize(
    decoded,
    width: 256,
    height: 256,
    interpolation: img.Interpolation.cubic,
  );
  final png = Uint8List.fromList(img.encodePng(resized));
  final ico = _singlePngIco(png, 256);
  final output = File('windows/runner/resources/app_icon.ico');
  output.parent.createSync(recursive: true);
  output.writeAsBytesSync(ico);
  stdout.writeln('${output.path} (${ico.length} bytes, 256x256)');
}

/// 单张 256px PNG 的 ICO；Windows Vista+ 支持 PNG 压缩的 256 图标。
List<int> _singlePngIco(Uint8List png, int size) {
  final header = BytesBuilder()
    ..add(_u16(0)) // reserved
    ..add(_u16(1)) // type = icon
    ..add(_u16(1)); // count
  header
    ..addByte(0) // 256 用 0 表示
    ..addByte(0)
    ..addByte(0) // color count
    ..addByte(0) // reserved
    ..add(_u16(1)) // planes
    ..add(_u16(32)) // bpp
    ..add(_u32(png.length))
    ..add(_u32(6 + 16)); // offset = header + one directory entry
  return <int>[...header.takeBytes(), ...png];
}

List<int> _u16(int value) => <int>[value & 0xff, (value >> 8) & 0xff];

List<int> _u32(int value) => <int>[
  value & 0xff,
  (value >> 8) & 0xff,
  (value >> 16) & 0xff,
  (value >> 24) & 0xff,
];
