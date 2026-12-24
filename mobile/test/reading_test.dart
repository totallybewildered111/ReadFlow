import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:readflow/main.dart';
import 'package:readflow/index.dart';
import 'package:readflow/analysis.dart';
import 'package:readflow/books.dart';
import 'package:readflow/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('index spans two passages and escapes regex', () {
    const b = Book('测试', '', '', [
      Passage('', '', 'A.船', '', ''),
      Passage('', '', '头回来A.船', '', ''),
    ]);
    final i = BookIndex(b);
    final match = i.find('船头').single;
    expect(match.page, 0);
    expect(match.start, 2);
    expect(match.end, 3);
    expect(i.find('a.').length, 2);
    expect(i.find('.*'), isEmpty);
  });
  test('estimate uses per-million rates', () {
    expect(const Estimate(500000, 250000).fee(2, 4), 2);
    expect(Estimate.forBook(books.first).input, greaterThan(100));
  });
  test('history, cross-page match, settings persist', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final s = Session(prefs);
    s.visit(0, 3);
    s.setStyle(size: 32, height: 2.1, paper: 2, sans: true);
    final hit = BookIndex(s.current).find('缤纷。渔人').single;
    s.jump(0, 0, hit: hit);
    expect(s.matchFor(1), (0, 2));
    s.back();
    expect(s.page, 3);
    final restored = Session(prefs);
    expect(restored.fontSize, 32);
    expect(restored.paperIndex, 2);
    expect(restored.sans, true);
    restored.theme();
    restored.theme();
    expect(restored.paperIndex, 2);
  });
  testWidgets('page boundaries preserve grapheme clusters and all content', (
    t,
  ) async {
    final text = '青山👩‍🚀巴黎e\u0301。' * 20;
    final points = breaks(
      text,
      const TextStyle(fontSize: 28, height: 1.8),
      190,
      164,
      TextScaler.noScaling,
    );
    expect(points.length, greaterThan(2));
    final slices = [
      for (int i = 1; i < points.length; i++)
        text.substring(points[i - 1], points[i]),
    ];
    expect(slices.join(), text);
    expect(
      slices.expand((s) => s.characters).toList(),
      text.characters.toList(),
    );
  });
  testWidgets('compact reader, search and quick return', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final s = Session(await SharedPreferences.getInstance());
    s.visit(0, 0);
    s.setStyle(size: 32, height: 2.1);
    await t.pumpWidget(app(s));
    await t.pumpAndSettle();
    expect(find.byTooltip('段内下一页'), findsOneWidget);
    await t.tap(find.byTooltip('段内下一页'));
    await t.pumpAndSettle();
    expect(s.page, 0);
    expect(s.startOffset(0), greaterThan(0));
    await t.tap(find.byTooltip('搜索本书'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '豁然开朗');
    await t.pumpAndSettle(const Duration(milliseconds: 300));
    await t.tap(find.byType(ListTile).first);
    await t.pumpAndSettle();
    expect(s.page, 2);
    await t.tap(find.text('回到原处'));
    await t.pumpAndSettle();
    expect(s.page, 0);
    await t.tap(find.byTooltip('阅读设置'));
    await t.pumpAndSettle();
    await t.tap(find.text('黑体'));
    await t.pumpAndSettle();
    expect(s.sans, true);
  });
}
