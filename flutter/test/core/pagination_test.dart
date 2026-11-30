import 'package:flutter_test/flutter_test.dart';
import 'package:hanphone_blog/core/utils/pagination.dart';

void main() {
  test('/blogs 用 pagenum 且 1 起始', () {
    expect(
      ApiPaging.blogList(page: 1, size: 10),
      <String, Object?>{'pagenum': 1, 'pagesize': 10},
    );
  });

  test('Spring Pageable 转为 0 起始', () {
    expect(
      ApiPaging.springPage(page: 1, size: 10),
      <String, Object?>{'page': 0, 'size': 10},
    );
    expect(
      ApiPaging.springPage(page: 3, size: 20),
      <String, Object?>{'page': 2, 'size': 20},
    );
  });

  test('1 起始接口原样传出', () {
    expect(
      ApiPaging.oneBasedPage(page: 2, size: 10),
      <String, Object?>{'page': 2, 'size': 10},
    );
  });
}
