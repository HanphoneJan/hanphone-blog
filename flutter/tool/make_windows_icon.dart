// 生成 Windows 多尺寸 ICO（16/20/24/32/40/48/64/128/256）。
//
// Windows 标题栏只用 16/20/24/32px。Flutter 模板默认的 app_icon.ico 只有
// 一张 256x256 PNG，系统把它缩到 16px 会发糊；这里为每个尺寸生成独立位图。
//
// 用法：dart run tool/make_windows_icon.dart [源 PNG] [输出 ICO]
import 'dart:io';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

void main(List<String> args) {
  final sourcePath = args.isNotEmpty ? args[0] : 'assets/icon.png';
  final outputPath = args.length > 1
      ? args[1]
      : 'windows/runner/resources/app_icon.ico';
  final source = img.decodePng(File(sourcePath).readAsBytesSync());
  if (source == null) {
    stderr.writeln('无法解码 $sourcePath');
    exit(1);
  }

  const sizes = <int>[16, 20, 24, 32, 40, 48, 64, 128, 256];
  final images = <int, List<int>>{};
  for (final size in sizes) {
    // 标题栏只用 16/20px；人物插画在这个尺寸必然糊，换成简化的「风」标记。
    final resized = size <= 20
        ? _smallMark(size)
        : img.copyResize(
            source,
            width: size,
            height: size,
            interpolation: img.Interpolation.cubic,
          );
    images[size] = size == 256 ? img.encodePng(resized) : _dib(resized, size);
  }

  final header = BytesBuilder();
  header.add(_u16(0)); // reserved
  header.add(_u16(1)); // type = icon
  header.add(_u16(sizes.length));

  var offset = 6 + sizes.length * 16;
  for (final size in sizes) {
    final data = images[size]!;
    header.addByte(size == 256 ? 0 : size);
    header.addByte(size == 256 ? 0 : size);
    header.addByte(0); // color count
    header.addByte(0); // reserved
    header.add(_u16(1)); // planes
    header.add(_u16(32)); // bpp
    header.add(_u32(data.length));
    header.add(_u32(offset));
    offset += data.length;
  }
  for (final size in sizes) {
    header.add(images[size]!);
  }

  final output = File(outputPath);
  output.parent.createSync(recursive: true);
  output.writeAsBytesSync(header.takeBytes());
  stdout.writeln(
    '$outputPath (${output.lengthSync()} bytes, ${sizes.join('/')})',
  );
}

/// 16/20px 简化标记：品牌蓝底 + 三条白色风线，避免人物插画缩成糊团。
img.Image _smallMark(int size) {
  final image = img.Image(width: size, height: size, numChannels: 4);
  img.fill(image, color: img.ColorRgba8(37, 99, 235, 255));

  // 圆角：四角改成透明。
  final radius = size * 0.22;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final dx = x < size / 2 ? size / 2 - x : x - size / 2;
      final dy = y < size / 2 ? size / 2 - y : y - size / 2;
      if (dx > size / 2 - radius && dy > size / 2 - radius) {
        final ox = dx - (size / 2 - radius);
        final oy = dy - (size / 2 - radius);
        if (ox * ox + oy * oy > radius * radius) {
          image.getPixel(x, y).a = 0;
        }
      }
    }
  }

  final white = img.ColorRgba8(255, 255, 255, 255);
  final thickness = size <= 16 ? 1.5 : 2.0;
  final left = size * 0.22;
  final right = size * 0.78;
  final rows = <double>[size * 0.34, size * 0.50, size * 0.66];
  final ends = <double>[right, right - size * 0.08, right - size * 0.16];
  for (var i = 0; i < rows.length; i++) {
    final y = rows[i].round();
    img.drawLine(
      image,
      x1: left.round(),
      y1: y,
      x2: ends[i].round(),
      y2: y,
      color: white,
      thickness: thickness,
      antialias: true,
    );
  }
  // 右侧一个小圆点，像风尾。
  img.fillCircle(
    image,
    x: (size * 0.80).round(),
    y: (size * 0.66).round(),
    radius: size <= 16 ? 1 : 2,
    color: white,
    antialias: true,
  );
  return image;
}

/// 32bpp bottom-up DIB + AND mask（小尺寸 ICO 不用 PNG，兼容老版 Windows shell）。
List<int> _dib(img.Image image, int size) {
  final maskStride = ((size + 31) ~/ 32) * 4;
  final header = BytesBuilder()
    ..add(_u32(40)) // biSize
    ..add(_i32(size))
    ..add(_i32(size * 2))
    ..add(_u16(1)) // planes
    ..add(_u16(32)) // bpp
    ..add(_u32(0)) // BI_RGB
    ..add(_u32(size * size * 4 + maskStride * size))
    ..add(_i32(0))
    ..add(_i32(0))
    ..add(_u32(0))
    ..add(_u32(0));

  final pixels = BytesBuilder();
  for (var y = size - 1; y >= 0; y--) {
    for (var x = 0; x < size; x++) {
      final pixel = image.getPixel(x, y);
      pixels
        ..addByte(pixel.b.toInt())
        ..addByte(pixel.g.toInt())
        ..addByte(pixel.r.toInt())
        ..addByte(pixel.a.toInt());
    }
  }
  for (var y = 0; y < size; y++) {
    pixels.add(Uint8List(maskStride));
  }
  return <int>[...header.takeBytes(), ...pixels.takeBytes()];
}

List<int> _u16(int value) => <int>[value & 0xff, (value >> 8) & 0xff];

List<int> _u32(int value) => <int>[
  value & 0xff,
  (value >> 8) & 0xff,
  (value >> 16) & 0xff,
  (value >> 24) & 0xff,
];

List<int> _i32(int value) => _u32(value & 0xffffffff);
