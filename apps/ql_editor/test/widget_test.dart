import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ql_editor/main.dart';

void main() {
  testWidgets('打开后能看到q剪', (tester) async {
    await tester.pumpWidget(const QJianApp(enablePreview: false));
    expect(find.text('q剪'), findsOneWidget);
    expect(find.text('素材'), findsOneWidget);
    expect(find.text('主轨'), findsOneWidget);
  });

  testWidgets('窄屏能放下素材和时间线', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const QJianApp(enablePreview: false));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('素材'), findsOneWidget);
    expect(find.text('主轨'), findsOneWidget);
  });
}
