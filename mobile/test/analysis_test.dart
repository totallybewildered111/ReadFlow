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
    for (final p in pages.take(1))
      {
        'id': p['id'],
        'level': p == pages.first ? '精读' : '略读',
        'quote': p['text'],
        'title': '重点',
        'before': '故事刚刚开始。',
        'note': '主人公经历了转折。',
        'after': '事情已经结束。',
      },
  ],
};
void main() {
  final url = endpoint('https://example.org/v1/');
  test(
    'model discovery normalizes endpoints and does not send books',
    () async {
      final client = MockClient((req) async {
        expect(req.url.toString(), 'https://example.org/v1/models');
        expect(req.method, 'GET');
        expect(req.headers['Authorization'], 'Bearer test');
        expect(req.followRedirects, false);
        expect(req.body, isEmpty);
        return http.Response(
          '{"data":[{"id":"b"},{"id":"a"},{"id":"b"}]}',
          200,
        );
      });
      expect(await models(client, url.toString(), 'test'), ['a', 'b']);
      expect(await models(client, 'https://example.org/v1/', 'test'), [
        'a',
        'b',
      ]);
    },
  );
  test('endpoint validation', () {
    expect(url.toString(), 'https://example.org/v1/chat/completions');
    expect(endpoint(url.toString()), url);
    expect(() => endpoint('http://example.org/v1'), throwsFormatException);
    expect(
      () => endpoint('https://example.org/v1?key=abc'),
      throwsFormatException,
    );
    expect(countRequests(24), 1);
    expect(countRequests(25), 5);
    expect(countRequests(577), 53);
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
  test('reject copied context and incomplete cards', () {
    for (final k in ['before', 'note', 'after']) {
      final answer = response([
        {'id': 1, 'text': '原文中的完整句子。'},
      ]);
      answer['items'][0][k] = k == 'note' ? '这里还未讲完，' : '原文中的完整句子。';
      expect(
        () => validate(answer, [const Passage('', '', '原文中的完整句子。', '', '')], 0),
        throwsFormatException,
      );
    }
  });
  test(
    'large book: six windows, cache reuse, switch books during generation',
    () async {
      final dir = await Directory.systemTemp.createTemp();
      Hive.init(dir.path);
      addTearDown(() async {
        await Hive.close();
        await dir.delete(recursive: true);
      });
      SharedPreferences.setMockInitialValues({});
      final s = Session(
        await SharedPreferences.getInstance(),
        null,
        await Hive.openBox<String>('fast'),
      );
      final id = books.length;
      final source = Book(
        '长篇',
        '',
        '',
        List.generate(
          5000,
          (i) => Passage('章节', '原文', '第$i段。${'归途。' * 60}', '', ''),
        ),
      );
      final sample = Sample.forBook(source);
      expect(sample.requests, 7);
      expect(sample.ranges.first.$1, 0);
      expect(sample.ranges.last.$2, 5000);
      expect(sample.characters, lessThanOrEqualTo(18000));
      expect(sample.estimate(source).input, lessThan(40000));
      s.catalog[id] = source;
      s.visit(id, 0);
      var calls = 0;
      Analyzer make() => Analyzer(
        MockClient((req) async {
          calls++;
          final input = jsonDecode(
            jsonDecode(utf8.decode(req.bodyBytes))['messages'][1]['content'],
          );
          final reply = input['pages'] == null
              ? {'summary': '选段提要'}
              : response(input['pages']);
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'choices': [
                  {
                    'message': {'content': jsonEncode(reply)},
                  },
                ],
              }),
            ),
            200,
          );
        }),
        url,
        'mock',
        '',
      );
      final task = s.analyzeBook(id, make(), sample: sample);
      expect(s.active, id);
      s.visit(0, 3);
      await s.removeBook(id);
      await task;
      expect(s.active, isNull);
      expect(s.messages, isEmpty);
      expect(s.page, 3);
      expect(s.book, 0);
      expect(calls, 7);
      expect(s.catalog[id]!.pages.length, 6);
      s.visit(id, 5);
      expect(s.sourceIndex, sample.ranges.last.$1);
      await s.analyzeBook(id, make(), sample: sample);
      expect(calls, 7);
    },
  );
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
      if (input['groups'] != null) {
        expect(input['wholeBook'], '全书');
        expect(input['previous'] ?? input['next'], '全书');
      }
      final answer = input['groups'] != null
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
      progress: (n, max) => expect(max, 5),
    );
    await expectLater(run(), throwsFormatException);
    expect(cache.length, 1);
    final guide = await run();
    expect(calls, 6);
    expect(guide.summary, '全书');
    expect(guide.rows.length, 25);
    expect(guide.annotate(b).pages.last.mark, '第24段');
    await run();
    expect(calls, 6);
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
      final guide = Guide('提要', 'test', [
        ...List<Json>.from(validate(data, s.current.pages, 0)['items']),
        for (final _ in s.current.pages.skip(1))
          {'level': '可跳读', 'note': '', 'quote': ''},
      ]);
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
