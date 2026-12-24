part of 'main.dart';

const papers = [paper, Color(0xffe5efe5), Color(0xfffffdfb), Color(0xff18211f)];

TextStyle bookStyle(Session s, Color ink) => TextStyle(
  color: ink,
  fontFamily: s.sans ? 'ReadFlowSans' : 'ReadFlowSample',
  fontSize: s.fontSize,
  height: s.leading,
  letterSpacing: .6,
  fontFamilyFallback: const ['Songti SC', 'Noto Serif CJK SC'],
);

// Break only on grapheme boundaries. Measure each candidate with the renderer.
List<int> breaks(
  String text,
  TextStyle style,
  double width,
  double height,
  TextScaler scale,
) {
  final cuts = [0];
  for (final unit in text.characters) {
    cuts.add(cuts.last + unit.length);
  }
  final painter = TextPainter(
    textDirection: TextDirection.ltr,
    textScaler: scale,
    locale: const Locale('zh'),
  );
  final result = [0];
  int start = 0;
  try {
    while (start < cuts.length - 1) {
      int lo = start + 1, hi = cuts.length - 1;
      bool fits(int end) {
        painter.text = TextSpan(
          text: text.substring(cuts[start], cuts[end]),
          style: style,
        );
        painter.layout(maxWidth: width);
        return painter.height <= height - 1;
      }

      if (fits(hi)) {
        lo = hi;
      } else {
        while (lo < hi) {
          final mid = (lo + hi + 1) ~/ 2;
          if (fits(mid)) {
            lo = mid;
          } else {
            hi = mid - 1;
          }
        }
      }
      result.add(cuts[lo]);
      start = lo;
    }
  } finally {
    painter.dispose();
  }
  return result;
}

class PassageView extends StatefulWidget {
  final Passage passage;
  final Session s;
  final int number;
  const PassageView(this.s, this.passage, this.number, {super.key});
  @override
  State<PassageView> createState() => _PassageViewState();
}

class _PassageViewState extends State<PassageView> {
  double dx = 0;
  late int offset = widget.s.startOffset(widget.number);
  @override
  Widget build(BuildContext context) {
    final s = widget.s, p = widget.passage;
    final c = Theme.of(context).colorScheme;
    final style = bookStyle(s, c.onSurface);
    final scale = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final text = p.text;
        final h = box.maxHeight;
        var bounds = breaks(text, style, box.maxWidth, h, scale);
        if (bounds.length > 2) {
          bounds = breaks(text, style, box.maxWidth, h - 38, scale);
        }
        final page = bounds
            .lastIndexWhere((o) => o <= offset)
            .clamp(0, bounds.length - 2);
        final first = bounds[page], last = bounds[page + 1];
        final search = s.matchFor(widget.number);
        final mark = search?.$1 ?? text.indexOf(p.mark);
        final left = mark.clamp(first, last);
        final right = (search?.$2 ?? (mark + p.mark.length)).clamp(first, last);
        final body = Text.rich(
          TextSpan(
            children: [
              TextSpan(text: text.substring(first, left)),
              TextSpan(
                text: text.substring(left, right),
                style: TextStyle(
                  backgroundColor:
                      (search != null ? Colors.orange : const Color(0xffd9ad49))
                          .withValues(alpha: .34),
                ),
              ),
              TextSpan(text: text.substring(right, last)),
            ],
          ),
          style: style,
        );
        void turn(int delta) {
          final n = page + delta;
          if (n < 0 || n >= bounds.length - 1) return;
          setState(() => offset = bounds[n]);
          s.prefs.setInt('offset:${s.book}:${widget.number}', offset);
        }

        if (bounds.length <= 2) {
          return Align(alignment: Alignment.centerLeft, child: body);
        }
        if (h < scale.scale(s.fontSize) * s.leading + 42) {
          return SingleChildScrollView(child: Text(text, style: style));
        }
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => dx = 0,
          onHorizontalDragUpdate: (e) => dx += e.delta.dx,
          onHorizontalDragEnd: (e) {
            if (dx.abs() > 8) turn(dx < 0 ? 1 : -1);
          },
          child: Column(
            children: [
              Expanded(
                child: Align(alignment: Alignment.centerLeft, child: body),
              ),
              SizedBox(
                height: 38,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: '段内上一页',
                      onPressed: page > 0 ? () => turn(-1) : null,
                      icon: const Icon(P.caretLeft, size: 17),
                    ),
                    Text(
                      '段内 ${page + 1} / ${bounds.length - 1}',
                      style: TextStyle(fontSize: 12, color: c.primary),
                    ),
                    IconButton(
                      tooltip: '段内下一页',
                      onPressed: page < bounds.length - 2
                          ? () => turn(1)
                          : null,
                      icon: const Icon(P.caretRight, size: 17),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

void appearance(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        final s = ref.watch(session);
        final c = Theme.of(context).colorScheme;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text('阅读设置', style: Theme.of(context).textTheme.titleLarge),
                  const Spacer(),
                  TextButton(
                    onPressed: s.resetStyle,
                    child: const Text('恢复默认'),
                  ),
                  const CloseButton(),
                ],
              ),
              Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                padding: const EdgeInsets.all(16),
                color: papers[s.paperIndex],
                child: Text('山色入窗，风翻书页。', style: bookStyle(s, c.onSurface)),
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('宋体')),
                  ButtonSegment(value: true, label: Text('黑体')),
                ],
                selected: {s.sans},
                onSelectionChanged: (v) => s.setStyle(sans: v.first),
              ),
              const SizedBox(height: 15),
              Text('字号  ${s.fontSize.round()}'),
              Slider(
                min: 16,
                max: 32,
                divisions: 8,
                value: s.fontSize,
                onChanged: (v) => s.setStyle(size: v),
              ),
              Text('行距  ${s.leading.toStringAsFixed(2)}'),
              Slider(
                min: 1.3,
                max: 2.1,
                divisions: 8,
                value: s.leading,
                onChanged: (v) => s.setStyle(height: v),
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final (i, name) in ['米白', '浅绿', '亮白', '夜间'].indexed)
                    ChoiceChip(
                      label: Text(name),
                      selected: i == s.paperIndex,
                      onSelected: (_) => s.setStyle(paper: i),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    ),
  );
}

class SearchView extends StatefulWidget {
  final Session s;
  const SearchView(this.s, {super.key});
  @override
  State<SearchView> createState() => _SearchState();
}

class _SearchState extends State<SearchView> {
  String query = '';
  Timer? debounce;
  late final index = BookIndex(widget.s.current);
  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final hits = index.find(query);
    return Scaffold(
      appBar: AppBar(title: const Text('搜索本书')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(15),
            child: TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '输入原文关键词',
                prefixIcon: Icon(P.magnifyingGlass),
                border: OutlineInputBorder(),
              ),
              onChanged: (v) {
                debounce?.cancel();
                debounce = Timer(const Duration(milliseconds: 180), () {
                  if (mounted) setState(() => query = v.trim());
                });
              },
            ),
          ),
          if (query.isEmpty)
            const Text('可搜索跨阅读卡片的连续文字')
          else if (hits.isEmpty)
            const Text('没有匹配的原文')
          else
            Text('找到 ${hits.length} 处'),
          Expanded(
            child: ListView.builder(
              itemCount: hits.length,
              itemBuilder: (context, i) {
                final hit = hits[i], p = s.current.pages[hit.page];
                final start = (hit.start - 10).clamp(0, p.text.length);
                return ListTile(
                  title: Text(
                    '第 ${hit.page + 1} 段 · ${p.title}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: p.text.substring(start, hit.start)),
                        TextSpan(
                          text: p.text.substring(hit.start, hit.end),
                          style: const TextStyle(
                            backgroundColor: Color(0x77d8ac55),
                          ),
                        ),
                        TextSpan(text: p.text.substring(hit.end)),
                      ],
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    s.jump(s.book, hit.page, hit: hit);
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
