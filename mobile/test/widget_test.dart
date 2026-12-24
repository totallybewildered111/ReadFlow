import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readflow/main.dart';
import 'package:readflow/session.dart';
import 'package:readflow/books.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('all marks are unique excerpts', () {
    expect(books.expand((b) => b.pages).length, 20);
    for (final b in books) {
      for (final p in b.pages) {
        expect(p.text.split(p.mark).length, 2);
      }
    }
  });
  testWidgets('read, save, jump and restore', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final s = Session(await SharedPreferences.getInstance());
    s.visit(0, 0);
    await t.pumpWidget(app(s));
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      await t.tap(find.text(text).first);
      await t.pumpAndSettle();
    }

    expect(find.text('误入桃林'), findsOneWidget);
    await t.drag(find.byType(PageView), const Offset(0, -480));
    await t.pumpAndSettle();
    expect(s.page, 1);
    await tap('收藏');
    await tap('上下文');
    expect(find.text('前因'), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    await tap('原文');
    await t.tap(find.byType(CloseButton));
    await t.pumpAndSettle();
    await tap('地图');
    await tap('豁然开朗');
    expect(s.page, 2);
    await t.tap(find.byTooltip('书架'));
    await t.pumpAndSettle();
    await tap('岳阳楼记');
    expect(s.book, 1);
    await tap('回看');
    await tap('水尽山出');
    expect(s.book, 0);
    final restored = Session(await SharedPreferences.getInstance());
    expect(restored.page, 1);
    expect(restored.saved, true);
    t.view.physicalSize = const Size(320, 568);
    await t.pumpAndSettle();
    for (int i = 2; i < 10; i++) {
      await t.tap(find.byTooltip('下一段'));
      await t.pumpAndSettle();
      expect(s.page, i);
    }
    await t.tap(find.byTooltip('切换主题'));
    await t.pumpAndSettle();
    expect(s.dark, true);
  });
}
