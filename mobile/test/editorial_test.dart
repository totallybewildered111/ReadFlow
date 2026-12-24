import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:readflow/analysis.dart';
import 'package:readflow/importer.dart';

// These are editorial expectations, not claims about a live model.
// Both candidates have real excerpts. Only one explains the ending.
void main() {
  test('渡口 · only a decisive passage survives the final review', () async {
    final book = restoreBook(
      jsonDecode(
        parseBook((
          name: '渡口.txt',
          bytes: await File('../examples/渡口.txt').readAsBytes(),
        )),
      ),
    );
    expect(book.pages.length, 2);
    final client = MockClient((req) async {
      final request = jsonDecode(utf8.decode(req.bodyBytes));
      final input = jsonDecode(request['messages'][1]['content']);
      final Json output;
      if (input['pages'] != null) {
        output = {
          'summary': '摆渡人原以为有人等他，收到旧船票，才得知桥已通行。',
          'candidates': [
            {
              'id': 1,
              'quote': '摆渡人把最后一盏灯挂在船头',
              'change': '清晨的河面多了一点灯光',
              'impact': '薄雾里的渡船更容易辨认',
            },
            {
              'id': 2,
              'quote': '今天不用来接我，桥已经通了。',
              'change': '通桥让等船的人有了别的渡河方式',
              'impact': '摆渡人这次不必再出船接人',
            },
          ],
        };
      } else {
        expect(input['candidates'].length, 2);
        expect(input['candidates'][1]['source'], contains('自行车'));
        output = {
          'summary': '桥通了，一次寻常出船失去了原先的目的。',
          'items': [
            {
              'id': 1,
              'title': '清晨挂灯',
              'note': '摆渡人准备在雾中出发。',
              'before': '天还没有完全亮起来。',
              'after': '河面上传来呼喊声。',
              'why': '这里通过描写环境推动了情节发展，深化主题。',
            },
            {
              'id': 2,
              'title': '不必再来接我',
              'note': '新桥使人可以自行过河，摆渡人等来的消息是这趟船不用开了。',
              'before': '他听见雾中有人喊他，以为该划船去接人了。',
              'after': '远处的骑车人证实，信上说的新路已经可以通行。',
              'why': '漏掉通桥的消息，结尾的自行车就只是风景，读者也无法解释这趟渡船为何不必出发。',
            },
          ],
        };
      }
      return http.Response.bytes(
        utf8.encode(
          jsonEncode({
            'choices': [
              {
                'message': {'content': jsonEncode(output)},
              },
            ],
          }),
        ),
        200,
      );
    });
    final job = Analyzer(
      client,
      endpoint('https://example.org/v1'),
      'fixture',
      '',
    );
    addTearDown(job.stop);
    final guide = await job.run(
      book,
      sample: Sample.forBook(book),
      read: (_) => null,
      write: (_, _) async {},
      progress: (_, _) {},
    );
    final pick = guide.rows.where((row) => row['level'] == '精读').single;
    expect(pick['id'], 2);
    expect(pick['why'], contains('自行车'));
    expect(pick['quote'], '今天不用来接我，桥已经通了。');
    expect(Guide.decode(guide.encode()).rows[1]['why'], pick['why']);
  });
}
