import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:xml/xml.dart';
import 'books.dart';

const maxBytes = 16 * 1024 * 1024;
typedef Input = ({String name, Uint8List bytes});
String decodeText(Uint8List data) {
  if (data.length >= 2 &&
      ((data[0] == 255 && data[1] == 254) ||
          (data[0] == 254 && data[1] == 255))) {
    if (data.length.isOdd) throw const FormatException('UTF-16 文件不完整');
    final words = ByteData.sublistView(data);
    return String.fromCharCodes([
      for (int i = 2; i < data.length; i += 2)
        words.getUint16(i, data[0] == 255 ? Endian.little : Endian.big),
    ]);
  }
  try {
    return utf8.decode(data);
  } on FormatException {
    throw const FormatException('请先将文本另存为 UTF-8 或带 BOM 的 UTF-16。');
  }
}

final chapter = RegExp(
  r'^(第[零〇一二三四五六七八九十百千万两0-9０-９]+[章节卷回篇部]|序言|前言|后记|尾声|chapter\s+\w+)',
  caseSensitive: false,
);

class _Builder {
  String _title = '正文';
  final buffer = StringBuffer();
  String last = '';
  set title(String value) {
    flush();
    _title = value;
  }

  static final endings = RegExp(
    r'''(?:[。！？!?]+|…{2,}|\.+(?=\s|$|[”’"]))[”’」』）》"'】]*''',
  );
  void flush() {
    final text = buffer.toString();
    buffer.clear();
    last = '';
    if (text.isEmpty) return;
    final first = pages.length;
    var start = 0;
    for (final match in endings.allMatches(text)) {
      if (match.end - start < 150) continue;
      if (match[0] == '.' &&
          RegExp(
            r'\b(Mr|Mrs|Dr|Ms|Prof|St|e\.g|i\.e|[A-Z])\.$',
          ).hasMatch(text.substring(match.end - 10, match.end))) {
        continue;
      }
      pages.add([_title, text.substring(start, match.end)]);
      start = match.end;
    }
    if (start < text.length) {
      final tail = text.substring(start);
      if (pages.length > first &&
          (tail.length < 65 || !endings.hasMatch(tail))) {
        pages.last[1] += tail;
      } else {
        pages.add([_title, tail]);
      }
    }
    if (pages.length > 60000) throw const FormatException('段落过多，请分卷导入。');
  }

  final pages = <List<String>>[];
  int total = 0;
  void add(String line, {bool heading = false}) {
    final text = line.trim();
    if (text.isEmpty) return;
    if (text.length <= 90 &&
        (heading ||
            (chapter.hasMatch(text) &&
                !RegExp(r'[。？！；，,.!?]').hasMatch(text)))) {
      title = text;
      return;
    }
    total += text.length;
    if (total > 2500000) throw const FormatException('正文超过 250 万字，请分卷导入。');
    if (RegExp(r'[a-zA-Z0-9.!?;,:]$').hasMatch(last) &&
        RegExp(r'^[a-zA-Z0-9]').hasMatch(text)) {
      buffer.write(' ');
    }
    buffer.write(text);
    last = text;
  }
}

String parseBook(Input input) {
  final data = input.bytes;
  if (data.isEmpty || data.length > maxBytes) {
    throw const FormatException('请选择非空且不超过 16 MiB 的文件。');
  }
  final dot = input.name.lastIndexOf('.');
  final ext = input.name.substring(dot + 1).toLowerCase();
  var name = dot > 0 ? input.name.substring(0, dot) : '未命名';
  var author = 'TXT · 本地导入';
  final builder = _Builder();
  if (ext == 'txt') {
    final text = decodeText(data);
    if (text.contains('\u0000')) {
      throw const FormatException('文件含二进制内容，请转换成 UTF-8 文本。');
    }
    for (final line in const LineSplitter().convert(text)) {
      builder.add(line);
    }
  } else if (ext == 'epub') {
    try {
      final zip = ZipDecoder().decodeBytes(data);
      if (zip.length > 6000) throw const FormatException('EPUB 条目过多，请分卷导入。');
      int remaining = 24 * 1024 * 1024;
      String read(String path) {
        final file = zip.find(path);
        if (file == null || !file.isFile) {
          throw const FormatException('EPUB 内缺少必要文件。');
        }
        if (file.size > remaining || file.size > 8 * 1024 * 1024) {
          throw const FormatException('EPUB 解压后过大，请分卷导入。');
        }
        final bytes = file.content;
        remaining -= bytes.length;
        if (remaining < 0 || bytes.length != file.size) {
          throw const FormatException('EPUB 文件大小异常。');
        }
        return decodeText(bytes);
      }

      final container = XmlDocument.parse(read('META-INF/container.xml'));
      final root = container
          .findAllElements('rootfile')
          .first
          .getAttribute('full-path')!;
      final opf = XmlDocument.parse(read(root));
      String meta(String key, String fallback) {
        for (final element in opf.descendants.whereType<XmlElement>()) {
          if (element.name.local == key &&
              element.innerText.trim().isNotEmpty) {
            return element.innerText.trim();
          }
        }
        return fallback;
      }

      name = meta('title', name);
      author = meta('creator', 'EPUB · 本地导入');
      final manifest = {
        for (final e in opf.descendants.whereType<XmlElement>().where(
          (e) => e.name.local == 'item',
        ))
          e.getAttribute('id'): e,
      };
      int n = 0;
      for (final ref in opf.descendants.whereType<XmlElement>().where(
        (e) => e.name.local == 'itemref',
      )) {
        final item = manifest[ref.getAttribute('idref')];
        if (item == null) throw const FormatException('EPUB 章节索引不完整。');
        if (!(item.getAttribute('media-type') ?? '').contains('html')) continue;
        final path = Uri(
          path: '/$root',
        ).resolve(item.getAttribute('href')!).pathSegments.join('/');
        final body = html.parse(read(path)).body!;
        builder.title = '第 ${++n} 节';
        final buf = StringBuffer();
        void flush({bool heading = false}) {
          for (final line in buf.toString().split('\n')) {
            builder.add(line, heading: heading);
          }
          buf.clear();
        }

        void visit(dom.Node node) {
          if (node is dom.Text) {
            buf.write(node.data.replaceAll(RegExp(r'\s+'), ' '));
            return;
          }
          if (node is! dom.Element) return;
          final tag = node.localName;
          if (const {
                'script',
                'style',
                'nav',
                'noscript',
                'svg',
                'rt',
                'rp',
              }.contains(tag) ||
              node.attributes.containsKey('hidden')) {
            return;
          }
          final heading = const {
            'h1',
            'h2',
            'h3',
            'h4',
            'h5',
            'h6',
          }.contains(tag);
          final block =
              heading ||
              const {
                'p',
                'div',
                'li',
                'br',
                'section',
                'blockquote',
                'tr',
                'pre',
              }.contains(tag);
          if (block) flush();
          for (final child in node.nodes) {
            visit(child);
          }
          if (block) flush(heading: heading);
        }

        visit(body);
        flush();
      }
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('无法解析 EPUB，请检查文件是否完整、是否加密。');
    }
  } else {
    throw const FormatException('只支持 TXT 和 EPUB 文件。');
  }
  builder.flush();
  if (builder.pages.isEmpty) {
    throw const FormatException('没有可读的正文，请检查文件或选择文字版电子书。');
  }
  return jsonEncode({
    'format': 2,
    'hash': sha256.convert(data).toString(),
    'name': name,
    'author': author,
    'pages': builder.pages,
  });
}

Book restoreBook(Map<String, dynamic> value) {
  var rows = value['pages'] as List;
  if (value['format'] != 2) {
    final b = _Builder();
    for (final row in rows) {
      if (b._title != row[0]) b.title = row[0];
      b.buffer.write(row[1]);
    }
    b.flush();
    rows = b.pages;
  }
  return Book(value['name'], value['author'], '本书开篇', [
    for (final r in rows) Passage(r[0], '原文', r[1], '', ''),
  ]);
}
