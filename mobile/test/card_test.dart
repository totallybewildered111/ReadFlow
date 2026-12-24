import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readflow/analysis.dart';
import 'package:readflow/books.dart';
import 'package:readflow/main.dart';
import 'package:readflow/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('import gate, credential reuse, AI context and exact source', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final s = Session(await SharedPreferences.getInstance());
    final id = books.length;
    s.catalog[id] = const Book('测试书', '作者', '', [
      Passage('开头', '原文', '他从码头上了船。', '', ''),
      Passage('归途', '原文', '他终于回到了故乡。', '', ''),
    ]);
    s.visit(id, 0);
    await t.pumpWidget(app(s));
    await t.pumpAndSettle();
    expect(find.text('生成重点卡'), findsOneWidget);
    expect(find.text('原文'), findsNothing);
    await t.tap(find.text('先看原文'));
    await t.pumpAndSettle();
    expect(find.text('他从码头上了船。', findRichText: true), findsWidgets);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    final fields = find.byType(TextField);
    expect(t.widget<TextField>(fields.at(0)).obscureText, false);
    expect(t.widget<TextField>(fields.at(1)).obscureText, true);
    await t.enterText(fields.at(0), 'https://example.org/v1');
    await t.enterText(fields.at(1), 'mock-key');
    await t.enterText(fields.at(2), 'test');
    await t.ensureVisible(find.text('保存接口设置'));
    await t.pumpAndSettle();
    await t.tap(find.text('保存接口设置'));
    await t.pumpAndSettle();
    expect(find.text('接口设置已保存'), findsOneWidget);
    expect(s.prefs.getKeys().any((k) => s.prefs.get(k) == 'mock-key'), false);
    s.visit(0, 0);
    await t.pumpAndSettle();
    s.visit(id, 0);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(fields.at(1)).controller!.text, 'mock-key');
    await t.enterText(fields.at(0), 'https://example.net/v1');
    expect(t.widget<TextField>(fields.at(1)).controller!.text, '');
    s.applyGuide(
      id,
      Guide('归乡', 'test', [
        {'level': '可跳读', 'id': 1},
        {
          'level': '精读',
          'id': 2,
          'title': '重回故土',
          'note': '漂泊结束，他实现了归乡的愿望。',
          'before': '为与家人团聚，他乘船返乡。',
          'after': '归乡的愿望得以实现。',
          'quote': '回到了故乡',
        },
      ]),
    );
    s.visit(id, 0);
    await t.pumpAndSettle();
    expect(find.text('重回故土'), findsOneWidget);
    expect(s.current.pages.length, 1);
    await t.tap(find.text('上下文'));
    await t.pumpAndSettle();
    expect(find.text('为与家人团聚，他乘船返乡。'), findsWidgets);
    expect(find.text('他从码头上了船。'), findsNothing);
    expect(find.text('归乡的愿望得以实现。'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    await t.tap(find.text('原文'));
    await t.pumpAndSettle();
    expect(find.text('他终于回到了故乡。', findRichText: true), findsWidgets);
  });
}
