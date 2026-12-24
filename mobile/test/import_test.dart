import 'package:readflow/analysis.dart';
import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:readflow/importer.dart';
import 'package:readflow/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

Input txt(String text) => (name: '行记.TXT', bytes: utf8.encode(text));
void main() {
  test('soft wraps, dialogue, decimals and long sentences', () {
    final long = '长句' * 130;
    final book = restoreBook(
      jsonDecode(parseBook(txt('“$long\n还没有说完，3.14 米！”${'他终于回家了。' * 30}'))),
    );
    expect(book.pages.first.text, '“$long还没有说完，3.14 米！”');
    expect(book.pages.last.text.endsWith('。'), true);
  });

  test('UTF-8 BOM, CRLF, chapter, no lost characters', () {
    final line = '春日行舟😀。' * 60;
    final b = restoreBook(
      jsonDecode(parseBook(txt('\ufeff第一章 渡口\r\n$line\r\n第二章 归航\n回家'))),
    );
    expect(b.pages.first.title, '第一章 渡口');
    expect(b.pages.last.title, '第二章 归航');
    expect(b.pages.map((p) => p.text).join(), '$line回家');
  });
  test('UTF16 LE and BE', () {
    for (final bytes in [
      [255, 254, 45, 78],
      [254, 255, 78, 45],
    ]) {
      expect(decodeText(Uint8List.fromList(bytes)), '中');
    }
  });
  test('empty, binary, unsupported and invalid epub', () {
    for (final input in [
      txt(''),
      txt('  '),
      txt('A\x00B'),
      (name: 'e.pdf', bytes: utf8.encode('pdf')),
      (name: 'e.epub', bytes: utf8.encode('bad')),
    ]) {
      expect(() => parseBook(input), throwsFormatException);
    }
  });
  test('EPUB spine, nested relative path, entities, markup and metadata', () {
    final z = Archive();
    void put(String path, String text) =>
        z.addFile(ArchiveFile.string(path, text));
    put(
      'META-INF/container.xml',
      '<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OPS/a.opf"/></rootfiles></container>',
    );
    put(
      'OPS/a.opf',
      '<package xmlns="http://www.idpf.org/2007/opf"><metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>行记</dc:title><dc:creator>旅人</dc:creator></metadata><manifest><item id="b" href="b.xhtml" media-type="application/xhtml+xml"/><item id="a" href="../Text/a%201.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="a"/><itemref idref="b"/></spine></package>',
    );
    put('OPS/b.xhtml', '<h2>归航</h2><p>再见。</p>');
    put(
      'Text/a 1.xhtml',
      '<h1>相逢</h1><div><p>一<em>二</em>&amp;三</p><script>ignore</script></div>',
    );
    final b = restoreBook(
      jsonDecode(
        parseBook((
          name: 'demo.epub',
          bytes: Uint8List.fromList(ZipEncoder().encode(z)),
        )),
      ),
    );
    expect(b.author, '旅人');
    expect(b.name, '行记');
    expect(b.pages.map((p) => p.title), ['相逢', '归航']);
    expect(b.pages.map((p) => p.text), ['一二&三', '再见。']);
  });
  test('persist, deduplicate, delete, reopen, stable references', () async {
    final dir = await Directory.systemTemp.createTemp('readflow');
    Hive.init(dir.path);
    addTearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    Future<Session> load() async => Session(
      prefs,
      await Hive.openBox<String>('test'),
      await Hive.openBox<String>('guides'),
    );
    var s = await load();
    final id = await s.addBook(txt('渡口\n桥边'));
    final next = await s.addBook(txt('独行'));
    for (final k in [next, id]) {
      s.visit(k, 0);
      expect(s.pending, true);
      expect(s.list('recent'), isNot(contains('$k:0')));
      await s.saveGuide(
        k,
        Guide('概要', 'mock', [
          {
            'id': 1,
            'level': '精读',
            'quote': '',
            'title': '小卡',
            'note': '这是一段解读。',
            'before': '起因在这里。',
            'after': '故事结束了。',
          },
        ]),
      );
      s.toggle();
    }
    await Hive.close();
    s = await load();
    expect(s.current.pages[s.page].text, '这是一段解读。');
    expect(s.source.pages[s.sourceIndex].text, '渡口桥边');
    expect(s.saved, true);
    expect(await s.addBook(txt('渡口\n桥边')), id);
    await s.removeBook(id);
    expect(s.book, 0);
    await Hive.close();
    s = await load();
    expect(s.list('saved'), ['$next:0']);
    expect(s.catalog.containsKey(id), false);
    expect(s.originals[next]!.pages.single.text, '独行');
  });
}
