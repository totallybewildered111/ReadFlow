import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:readflow/analysis.dart';
import 'package:readflow/books.dart';
import 'package:readflow/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

Json response(List pages) => {
  'summary': '一组原文',
  'items': [
    for (final p in pages)
      {
        'id': p['id'],
        'level': p == pages.first ? '精读' : '略读',
        'quote': p['text'],
        'before': '开篇',
        'note': '示例分析',
        'after': '后续',
      },
  ],
};
void main() {
  final url = endpoint('https://example.org/v1/');
  test('endpoint validation', () {
    expect(url.toString(), 'https://example.org/v1/chat/completions');
    expect(endpoint(url.toString()), url);
    expect(() => endpoint('http://example.org/v1'), throwsFormatException);
    expect(
      () => endpoint('https://example.org/v1?key=abc'),
      throwsFormatException,
    );
    expect(countRequests(24), 1);
    expect(countRequests(25), 3);
    expect(countRequests(577), 28);
  });
  test('reject changed quotes, duplicate matches and wrong order', () {
    for (final q in ['虚构', '人']) {
      final data = response([
        {'id': 1, 'text': q},
      ]);
      expect(
        () => validate(data, [const Passage('', '', '人人', '', '')], 0),
        throwsFormatException,
      );
    }
    expect(
      () => validate(
        response([
          {'id': 3, 'text': '原文'},
        ]),
        [const Passage('', '', '原文', '', '')],
        0,
      ),
      throwsFormatException,
    );
  });
  test('multi-stage, interrupted, resume and cache', () async {
    int calls = 0;
    final fake = MockClient((req) async {
      calls++;
      expect(req.headers['Authorization'], 'Bearer sample');
      expect(req.followRedirects, false);
      final body = jsonDecode(utf8.decode(req.bodyBytes));
      expect(body['model'], 'test');
      final input = jsonDecode(body['messages'][1]['content']);
      if (calls == 2) return http.Response('limited', 429);
      final answer = input['pages'] != null
          ? response(input['pages'])
          : {'summary': '全书'};
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {'content': jsonEncode(answer)},
              },
            ],
          }),
        ),
        200,
      );
    });
    final a = Analyzer(fake, url, 'test', 'sample');
    final b = Book(
      '长书',
      '',
      '',
      List.generate(25, (i) => Passage('章', '原文', '第$i段', '', '')),
    );
    final cache = <String, String>{};
    Future<Guide> run() => a.run(
      b,
      read: (k) => cache[k],
      write: (k, v) async {
        cache[k] = v;
      },
      progress: (n, max) => expect(max, 3),
    );
    await expectLater(run(), throwsFormatException);
    expect(cache.length, 1);
    final guide = await run();
    expect(calls, 4);
    expect(guide.summary, '全书');
    expect(guide.rows.length, 25);
    expect(guide.annotate(b).pages.last.mark, '第24段');
    await run();
    expect(calls, 4);
    a.stop();
    await expectLater(run(), throwsFormatException);
  });
  test('empty model blocks traffic and malformed JSON is rejected', () async {
    var calls = 0;
    final fake = MockClient((req) async {
      calls++;
      return http.Response('oops', 200);
    });
    await expectLater(
      Analyzer(fake, url, ' ', '').request('test', {}),
      throwsFormatException,
    );
    expect(calls, 0);
    await expectLater(
      Analyzer(fake, url, 'ok', '').request('test', {}),
      throwsFormatException,
    );
    expect(calls, 1);
  });
  test(
    'saved guide survives reopen and preserves original bookmarks',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      Hive.init(dir.path);
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      Future<Session> load() async =>
          Session(prefs, null, await Hive.openBox<String>('ai'));
      var s = await load();
      s.visit(0, 2);
      s.toggle();
      final data = response([
        for (final (i, p) in s.current.pages.indexed)
          {'text': p.text, 'id': i + 1},
      ]);
      final guide = Guide(
        '提要',
        'test',
        List<Json>.from(validate(data, s.current.pages, 0)['items']),
      );
      await s.saveGuide(0, guide);
      await Hive.close();
      s = await load();
      expect(s.guide!.summary, '提要');
      expect(s.saved, true);
      s.focus(true);
      expect(s.page, 0);
      expect(s.picks, [0]);
      s.visit(0, 2);
      expect(s.picks, isNull);
      expect(s.saved, true);
      await s.clearGuide(0);
      expect(s.guide, isNull);
      expect(s.current, books.first);
    },
  );
}
