part of 'analysis.dart';

const criteria = '''
先辨文体并确定核心问题。小说关注改变人物选择、关系、结局的决定、揭示与不可逆转折；论述关注核心命题、必要前提、决定性证据、反例和适用边界；历史关注改变进程的原因与后果；散文诗歌关注改变主题理解的意象或视角反转。
删除测试：去掉这件事，哪一项结果无法解释、哪个推论不再成立，或哪一种理解会被颠覆？只损失细节就淘汰。文辞漂亮、强烈情绪、数字、转折词和章首章尾本身都不能证明重要。目录、出版信息、重复复述、可替换的例子不入选。
反例：暴雨描写很精彩，若不影响选择就跳过。若暴雨冲断唯一退路迫使守军投降，保留退路断绝的原文。普通实验过程跳过，能推翻既有结论的对照结果保留。
''';
const nominate = '''$criteria
先梳理本段材料的因果链或论证链，再提名 0 至 3 个不可替代的节点。id 必须直接使用 pages 中的整数编号，示例编号仅作格式演示。每个 id 最多一次。change 和 impact 各用至少 10 个字说明具体对象，不能互相复述。无证据返回空数组。仅返回
{"summary":"本组核心问题和因果链，120字内","candidates":[{"id":1,"quote":"对应原文中连续且唯一的关键短句，6至80字","change":"具体改变了什么认识、选择或论断","impact":"该改变对哪一结果或结论产生了什么影响"}]}。''';
const prune = '''$criteria
审查多组提名，相互比较，合并同一事件或观点的复述，只保留最具决定性的原文证据。按重要性降序返回最多三个已有候选编号，可以全弃。输出 {"summary":"本部分的核心问题及发展，200字内","ids":[1]}。''';
const judge = '''$criteria
你是终审编辑。分组提名可能有误。先依据各组提要概括贯穿材料的主线，再用原文检验提名与主线的关系，比较哪项不可替代。证据弱、只在局部重要、重复同一因果或可被其他卡覆盖的全部删除。无需照顾各组名额。只为通过的候选写卡。核对 change 和 impact 是否真有证据，source 与提名冲突时舍弃。禁止把假设当成事实。抽样间有空白，严禁把相邻样本当连续事件，资料不足直接说明。
id 必须使用 candidates 中的原始整数编号，不能从 1 重新编号。按重要性降序，最多8张，可为零。输出 {"summary":"核心问题、关键变化及结论，限300字","items":[{"id":1,"title":"点明实质变化，最多14字","note":"用一到三句说清关键事实或论证，不复述整段。","why":"明确指出遗漏这一点会使读者误解的具体结果、推论或主题，至少12字。","before":"概括原因或前提。","after":"说明后果、推论或边界。"}]}。why 不重复 note，不用推动情节、承上启下、深化主题等套话。note、why、before、after 均以完整中文句子表达，不能照抄。''';

String _norm(String s) =>
    s.toLowerCase().replaceAll(RegExp(r'[^\u3400-\u9fffa-z0-9]'), '');
bool _similar(String a, String b) {
  final x = _norm(a), y = _norm(b);
  if (x == y) return true;
  if (min(x.length, y.length) < 8) return false;
  Set<String> grams(String s) => {
    for (int i = 0; i < s.length - 1; i++) s.substring(i, i + 2),
  };
  final l = grams(x), r = grams(y);
  return 2 * l.intersection(r).length / (l.length + r.length) >= .76;
}

List<Json> nominees(Json data, List<Passage> pages, int start, int end) {
  field(data, 'summary');
  final rows = data['candidates'];
  if (rows is! List || rows.length > 3) {
    throw const FormatException('提名格式异常，请重试。');
  }
  final valid = <Json>[];
  for (final row in rows.whereType<Json>()) {
    final id = row['id'];
    if (id is! int ||
        id <= start ||
        id > end ||
        valid.any((c) => c['id'] == id)) {
      continue;
    }
    final source = pages[id - 1].text;
    final quote = row['quote'];
    if (quote is! String ||
        quote.length > 120 ||
        _norm(quote).length < 5 ||
        !source.contains(quote) ||
        source.indexOf(quote) != source.lastIndexOf(quote)) {
      continue;
    }
    if (['change', 'impact'].any(
      (k) =>
          row[k] is! String || _norm(row[k]).length < 6 || row[k].length > 200,
    )) {
      continue;
    }
    if (_similar(row['change'], row['impact'])) continue;
    valid.add({
      'id': id,
      'quote': quote,
      'change': row['change'],
      'impact': row['impact'],
    });
  }
  if (rows.isNotEmpty && valid.isEmpty) {
    throw const FormatException('提名均未通过原文和影响校验，请重试。');
  }
  return valid;
}

List<Json> finalists(Json result, List<Json> pool, List<Passage> pages) {
  field(result, 'summary');
  final items = result['items'];
  if (items is! List || items.length > 8) {
    throw const FormatException('终审卡片格式异常。');
  }
  final kept = <Json>[];
  for (final item in items.whereType<Json>()) {
    final id = item['id'];
    if (id is! int || kept.any((e) => e['id'] == id)) continue;
    final candidate = pool.where((e) => e['id'] == id).firstOrNull;
    if (candidate == null) continue;
    final reason = item['why'];
    if (reason is! String ||
        _norm(reason).length < 12 ||
        reason.length > 240 ||
        !RegExp(r'[。！？.!?]$').hasMatch(reason.trim()) ||
        RegExp(
          '推动(了)?(故事|情节|剧情)|承上启下|深化(了)?主题|为下文埋下伏笔|起到了关键作用|具有重要意义',
        ).hasMatch(reason) ||
        pages[id - 1].text.contains(reason.trim())) {
      continue;
    }
    final card = <String, dynamic>{
      'id': id,
      'quote': candidate['quote'],
      for (final k in ['title', 'before', 'note', 'after', 'why']) k: item[k],
    };
    try {
      validate(
        {
          'summary': result['summary'],
          'items': [card],
        },
        [pages[id - 1]],
        id - 1,
      );
    } on FormatException {
      continue;
    }
    if (_similar(reason, card['note']) ||
        kept.any(
          (p) =>
              _similar(p['note'], card['note']) ||
              _similar(p['why'], reason) ||
              _similar(p['quote'], card['quote']),
        )) {
      continue;
    }
    kept.add(card);
  }
  if (kept.isEmpty) {
    throw const FormatException('没有通过终审的重点。可切换全文分析或更换模型，已有卡片保留。');
  }
  return kept;
}

// Select one contiguous region per band. Cues affect sampling only, never admission.
List<(int, int)> chooseWindows(List<(int, int)> all, List<Passage> pages) {
  if (all.length <= 6) return all;
  final boiler = RegExp(
    r'版权所有|版权信息|出版发行|ISBN|目录|印刷厂|责任编辑|本书定价|电子书制作|参考文献|致谢|插图索引',
    caseSensitive: false,
  );
  final signals = RegExp(
    r'决定|终于明白|从此|不得不|导致|迫使|因此|由此可见|根本原因|事实证明|推翻|反例|假设|只有|结论|意味着|之所以|代价|证据|however\b|consequently\b|therefore\b',
    caseSensitive: false,
  );
  final chosen = <(int, int)>[];
  for (var band = 0; band < 6; band++) {
    final lo = band * all.length ~/ 6, hi = (band + 1) * all.length ~/ 6;
    final target = band * (all.length - 1) / 5;
    double best = -double.infinity;
    var winner = lo;
    for (int j = lo; j < hi; j++) {
      final (start, end) = all[j];
      final block = pages.sublist(start, end);
      final text = block.map((p) => p.text).join();
      final cues = signals.allMatches(text).map((m) => m[0]).toSet();
      final score =
          min(5, cues.length) -
          8 * boiler.allMatches(text).take(3).length -
          (boiler.hasMatch(block.first.title) ? 6 : 0) -
          (j - target).abs() / (hi - lo);
      if (score > best) {
        winner = j;
        best = score;
      }
    }
    chosen.add(all[winner]);
  }
  return chosen;
}

// Keep review costs bounded even when the source contains a very long sentence.
String evidence(String source, String quote) {
  if (source.length <= 320) return source;
  final at = source.indexOf(quote);
  final start = max(0, at - 90),
      end = min(source.length, at + quote.length + 90);
  return String.fromCharCodes(
    source.substring(start, end).runes.where((r) => r < 0xd800 || r > 0xdfff),
  );
}
