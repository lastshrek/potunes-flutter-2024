import 'package:flutter_test/flutter_test.dart';

// 引入 main.dart，使 `flutter test` 同时承担应用代码的编译检查。
// 当前项目没有暴露可单独泵出的根 Widget（main() 直接调用 runApp），
// 因此这里只验证测试框架连通性与入口函数存在，不承载真实交互用例。
import 'package:potunes_flutter_2025/main.dart' as app;

void main() {
  test('应用入口可编译且测试框架连通', () {
    expect(app.main, isA<Function>());
  });
}
