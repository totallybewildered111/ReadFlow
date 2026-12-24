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
Json editorReply(dynamic input) {
  if (input['pages'] != null) {
    final p = input['pages'][0];
    return {
      'summary': '城门被封，居民决定迁移。',
      'candidates': [
        {
          'id': p['id'],
          'quote': (p['text'] as String).split('。').first,
          'change': '居民被迫离开家园',
          'impact': '东部不再有任何人居住',
        },
      ],
    };
  }
  if (input['reports'] != null) {
    return {
      'summary': '局部主线',
      'ids': [input['reports'][0]['candidates'][0]['id']],
    };
  }
  final c = input['candidates'].last;
  return {
    'summary': '选段提要',
    'items': [
      {
        'id': c['id'],
        'title': '封城的后果',
        'before': '居民原先可以自由进出。',
        'note': '封城使居民失去了生活来源。',
        'after': '居民被迫迁往西部。',
        'why': '忽略居民失去谋生途径这一点，就会把被迫迁移理解成自愿离开。',
      },
    ],
  };
}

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
  test('screen front matter, keep sparse turns over adjacent filler', () {
    final b = Book(
      '渡口',
      '',
      '',
      List.generate(
        24,
        (i) => Passage(
          i == 0 ? '版权信息' : '章节',
          '',
          (i == 1
                  ? '渡口因此停航，他不得不决定返程。'
                  : i == 0
                  ? '目录 ISBN 出版发行。'
                  : '满山的枫叶在月光中摇动。') *
              160,
          '',
          '',
        ),
      ),
    );
    final ranges = Sample.forBook(b).ranges;
    expect(ranges.first.$1, 1);
    expect(ranges.length, 6);
  });
  test('reject decorative cliches, fabricated IDs and duplicate ideas', () {
    const pages = [
      Passage('', '', '风把晚霞吹成金色。', '', ''),
      Passage('', '', '洪水冲毁了唯一的桥。', '', ''),
      Passage('', '', '渡口已无法通行。', '', ''),
    ];
    final pool = <Json>[
      for (final (i, p) in pages.indexed) {'id': i + 1, 'quote': p.text},
    ];
    Json row(int n, String why) => {
      'id': n,
      'title': '断桥',
      'before': '守军原有一条撤退路线。',
      'note': '退路消失，守军只能投降。',
      'after': '敌军得以接管渡口。',
      'why': why,
    };
    const why = '若忽略断桥，就会误以为守军有撤退机会却主动投降。';
    final result = finalists(
      {
        'summary': '退路被毁',
        'items': [
          row(1, '这段描写深化主题，推动情节，让读者感受到故事的精彩。'),
          row(2, why),
          row(3, why),
          row(90, why),
        ],
      },
      pool,
      pages,
    );
    expect(result.single['id'], 2);
    expect(result.single['quote'], pages[1].text);
    expect(
      () => finalists({'summary': '无可取之处', 'items': []}, pool, pages),
      throwsFormatException,
    );
    expect(
      () => nominees(
        {
          'summary': '出发',
          'candidates': [
            {
              'id': 1,
              'quote': '伪造的原文引用',
              'change': '村民不得不离开故乡',
              'impact': '村落从此失去人口',
            },
          ],
        },
        pages,
        0,
        3,
      ),
      throwsFormatException,
    );
  });
  test(
    'full review reduces across groups without leaking rejected ids',
    () async {
      final b = Book(
        '长书',
        '',
        '',
        List.generate(169, (i) => Passage('章', '', '旧城第$i号城门关闭。', '', '')),
      );
      var calls = 0;
      final client = MockClient((req) async {
        calls++;
        final input = jsonDecode(
          jsonDecode(utf8.decode(req.bodyBytes))['messages'][1]['content'],
        );
        if (input['candidates'] != null) {
          expect(input['candidates'].map((e) => e['id']).toList(), [1, 145]);
        }
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'choices': [
                {
                  'message': {'content': jsonEncode(editorReply(input))},
                },
              ],
            }),
          ),
          200,
        );
      });
      final guide = await Analyzer(client, url, 'mock', '').run(
        b,
        read: (_) => null,
        write: (_, v) async {},
        progress: (_, m) => expect(m, 11),
      );
      expect(calls, 11);
      expect(guide.rows[144]['level'], '精读');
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
    expect(countRequests(24), 2);
    expect(countRequests(25), 3);
    expect(countRequests(577), 31);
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
          (i) => Passage('章节', '原文', '旧城第$i号城门关闭。${'归途。' * 60}', '', ''),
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
          final reply = editorReply(input);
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
      expect(s.catalog[id]!.pages.length, 1);
      s.visit(id, 0);
      s.toggle();
      expect(s.sourceIndex, sample.ranges.last.$1);
      await s.analyzeBook(id, make(), sample: sample);
      expect(calls, 7);
      expect(s.saved, true);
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
      final answer = editorReply(input);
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
      List.generate(25, (i) => Passage('章', '原文', '旧城第$i号城门关闭。', '', '')),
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
    expect(guide.summary, contains('选段提要'));
    expect(guide.rows.length, 25);
    expect(guide.annotate(b).pages.last.mark, '旧城第24号城门关闭');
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
