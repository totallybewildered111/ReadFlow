part of 'main.dart';

void sheet(BuildContext context, Session s, bool full) {
  final b = full ? s.source : s.current, i = full ? s.sourceIndex : s.page;
  final p = b.pages[i];
  final guide = s.guide;
  final selectedQuote = full && guide != null
      ? guide.rows[s.page]["quote"] as String
      : "";
  final c = Theme.of(context).colorScheme;
  final focus = UniqueKey();
  Widget segment(int n) {
    final a = b.pages[n];
    final quote = n == i ? selectedQuote : '';
    final at = quote.isEmpty ? -1 : a.text.indexOf(quote);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (n == i || n == 0 || b.pages[n - 1].title != a.title)
            Text(
              a.title,
              style: TextStyle(color: c.primary, fontWeight: FontWeight.bold),
            ),
          SelectableText.rich(
            at < 0
                ? TextSpan(text: a.text)
                : TextSpan(
                    children: [
                      TextSpan(text: a.text.substring(0, at)),
                      TextSpan(
                        text: quote,
                        style: TextStyle(
                          backgroundColor: Colors.amber.withValues(alpha: .26),
                        ),
                      ),
                      TextSpan(text: a.text.substring(at + quote.length)),
                    ],
                  ),
            style: bookStyle(s, c.onSurface).copyWith(
              color: n == i ? c.primary : null,
              fontWeight: n == i ? FontWeight.bold : null,
            ),
          ),
        ],
      ),
    );
  }

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: .82,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    full ? b.name : '前因与后续',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const CloseButton(),
              ],
            ),
            Expanded(
              child: full
                  ? CustomScrollView(
                      center: focus,
                      anchor: i == 0 ? 0 : .16,
                      slivers: [
                        SliverList.builder(
                          itemCount: i,
                          itemBuilder: (_, n) => segment(i - 1 - n),
                        ),
                        SliverList.builder(
                          key: focus,
                          itemCount: b.pages.length - i,
                          itemBuilder: (_, n) => segment(i + n),
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 48)),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.only(bottom: 50),
                      children: [
                        Text(b.author),
                        for (final section in [
                          if (guide != null)
                            ('AI · 前因', guide.rows[i]['before'] as String)
                          else
                            (
                              p.mark.isEmpty ? '上一段' : '前因',
                              i == 0
                                  ? b.intro
                                  : p.mark.isEmpty
                                  ? b.pages[i - 1].text
                                  : b.pages[i - 1].note,
                            ),
                          if (s.book >= books.length)
                            ('AI · 核心解读', p.text)
                          else
                            ('原文', p.text),
                          if (guide?.rows[i]['why'] case final String why) ...[
                            ('为什么值得读', why),
                            ('原文依据', guide!.rows[i]['quote'] as String),
                          ],
                          if (s.book < books.length && p.note.isNotEmpty)
                            (
                              guide == null
                                  ? '导读示例 · ${p.level}'
                                  : 'AI · ${p.level}',
                              p.note,
                            ),
                          if (guide != null)
                            ('AI · 后续', guide.rows[i]['after'] as String)
                          else
                            (
                              '后续',
                              i + 1 < b.pages.length
                                  ? b.pages[i + 1].text
                                  : '全文完',
                            ),
                        ]) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 24, bottom: 6),
                            child: Text(
                              section.$1,
                              style: TextStyle(
                                color: c.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          SelectableText(
                            section.$2,
                            style: const TextStyle(height: 1.65, fontSize: 17),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

class Library extends ConsumerWidget {
  final String title;
  const Library(this.title, {super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(session);
    final b = s.current;
    final c = Theme.of(context).colorScheme;
    if (s.pending && title != '书架') {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('请先分析本书')),
      );
    }
    void open(int book, int page) {
      s.jump(book, page);
      context.pop();
    }

    Widget items(List<String> ids) => ids.isEmpty
        ? const Center(child: Text('轻点阅读页的收藏，即可在这里回看'))
        : ListView.builder(
            itemCount: ids.length,
            itemBuilder: (_, n) {
              final pair = ids[n].split(':').map(int.parse).toList();
              final k = pair.first, i = pair.last;
              final a = s.catalog[k]!.pages[i];
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 8,
                ),
                leading: Text(
                  (i + 1).toString().padLeft(2, '0'),
                  style: TextStyle(color: c.primary),
                ),
                title: Text(
                  a.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  (title == '回看' ? '${s.catalog[k]!.name} · ' : '') +
                      (a.mark.isEmpty ? a.text : a.mark),
                  maxLines: 2,
                ),
                trailing: Text(a.level),
                selected: s.book == k && s.page == i,
                onTap: () => open(k, i),
              );
            },
          );
    final all = [for (int i = 0; i < b.pages.length; i++) '${s.book}:$i'];
    if (title == '回看') {
      return DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text(title),
            bottom: TabBar(
              tabs: [
                Tab(text: '我的收藏'),
                Tab(text: '最近阅读'),
                Tab(text: s.book >= books.length ? '重点卡' : '本篇重点'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              items(s.list('saved')),
              items(s.list('recent')),
              s.book >= books.length
                  ? items(all)
                  : items(
                      all
                          .where(
                            (id) =>
                                b.pages[int.parse(id.split(':').last)].level ==
                                '精读',
                          )
                          .toList(),
                    ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: title == '书架'
          ? ListView(
              padding: const EdgeInsets.all(20),
              children: [
                ImportButton(s, open),
                if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
                  const UpdateButton(),
                for (final (i, a) in s.catalog.entries.map(
                  (e) => (e.key, e.value),
                ))
                  Card(
                    clipBehavior: Clip.antiAlias,
                    margin: const EdgeInsets.only(bottom: 20),
                    child: InkWell(
                      onTap: () => open(i, s.position(i)),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.name,
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            Row(
                              children: [
                                Expanded(child: Text(a.author)),
                                if (i >= books.length)
                                  IconButton(
                                    tooltip: '移除书籍',
                                    icon: const Icon(P.trash),
                                    onPressed: s.active == i
                                        ? null
                                        : () async {
                                            final ok = await showDialog<bool>(
                                              context: context,
                                              builder: (ctx) => AlertDialog(
                                                title: const Text('移除本地副本？'),
                                                content: Text(
                                                  '《${a.name}》的阅读进度、收藏和历史也会清除。原文件不受影响。',
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                          ctx,
                                                          false,
                                                        ),
                                                    child: const Text('取消'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(
                                                          ctx,
                                                          true,
                                                        ),
                                                    child: const Text('移除'),
                                                  ),
                                                ],
                                              ),
                                            );
                                            if (ok == true) {
                                              await s.removeBook(i);
                                            }
                                          },
                                  ),
                              ],
                            ),
                            if (s.active == i)
                              LinearProgressIndicator(
                                value: s.completed / s.total,
                              ),
                            SizedBox(
                              height: 95,
                              width: double.infinity,
                              child: CustomPaint(
                                painter: Landscape(
                                  i == 0 ? c.primary : const Color(0xff536fa2),
                                ),
                              ),
                            ),
                            Text(
                              i >= books.length
                                  ? (s.guides[i] == null
                                        ? s.status(i)
                                        : '已分析 · ${a.pages.length} 张重点卡')
                                  : s.prefs.containsKey('pos$i')
                                  ? '继续阅读  ·  第 ${s.position(i) + 1} 节'
                                  : '开始阅读  ·  共 ${a.pages.length} 节',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                TextButton(
                  onPressed: () => showLicensePage(
                    context: context,
                    applicationName: 'ReadFlow',
                  ),
                  child: const Text('开源许可'),
                ),
              ],
            )
          : items(all),
    );
  }
}

class ImportButton extends StatefulWidget {
  final Session session;
  final void Function(int, int) open;
  const ImportButton(this.session, this.open, {super.key});
  @override
  State<ImportButton> createState() => _ImportState();
}

class _ImportState extends State<ImportButton> {
  bool busy = false;
  String error = '';
  Future<void> pick() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'epub'],
        withData: true,
      );
      if (!mounted || result == null) return;
      final file = result.files.single;
      if (file.bytes == null) {
        throw const FormatException('读不到文件，请选择已下载到本机的文件。');
      }
      final id = await widget.session.addBook((
        name: file.name,
        bytes: file.bytes!,
      ));
      if (mounted) widget.open(id, widget.session.position(id));
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = '导入失败，请检查文件格式和本地存储空间。';
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton.icon(
        onPressed: busy ? null : pick,
        icon: Icon(busy ? P.hourglass : P.plus),
        label: Text(busy ? '正在读取…' : '导入本地书籍'),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Text(
          error.isEmpty ? 'TXT / EPUB  ·  最大 16 MiB  ·  仅保存到本机' : error,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: error.isEmpty ? null : Theme.of(context).colorScheme.error,
          ),
        ),
      ),
    ],
  );
}
