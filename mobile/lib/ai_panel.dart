part of 'main.dart';

class AiPanel extends StatefulWidget {
  final Session s;
  final bool embedded;
  const AiPanel(this.s, {super.key, this.embedded = false});
  @override
  State<AiPanel> createState() => _AiPanelState();
}

class _AiPanelState extends State<AiPanel> {
  Session get s => widget.s;
  late final base = TextEditingController(
    text:
        s.prefs.getString('aiBase') ?? (kIsWeb ? '${Uri.base.origin}/v1' : ''),
  );
  late final model = TextEditingController(
    text: s.prefs.getString('aiModel') ?? '',
  );
  final token = TextEditingController();
  static const vault = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const keyName = 'readflow.api';
  bool configuring = true;
  String notice = '';
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      final raw = kIsWeb ? null : await vault.read(key: keyName);
      if (raw != null && mounted) {
        final record = jsonDecode(raw);
        if (record['url'] == endpoint(base.text).toString()) {
          token.text = record['key'];
        }
      }
    } catch (_) {
      error = '无法读取已保存密钥，可重新填写或清除。';
    } finally {
      if (mounted) setState(() => configuring = false);
    }
  }

  Future<void> persist() async {
    final uri = endpoint(base.text);
    if (!kIsWeb) {
      if (token.text.trim().isEmpty) {
        await vault.delete(key: keyName);
      } else {
        await vault.write(
          key: keyName,
          value: jsonEncode({'url': uri.toString(), 'key': token.text.trim()}),
        );
      }
    }
    if (!await s.prefs.setString('aiBase', base.text.trim()) ||
        !await s.prefs.setString('aiModel', model.text.trim())) {
      throw const FormatException('保存失败，请检查本机存储。');
    }
  }

  Future<void> configure(String action) async {
    if (configuring || running != null) return;
    setState(() {
      configuring = true;
      error = '';
      notice = '';
    });
    final client = http.Client();
    try {
      if (action == 'clear') {
        if (!kIsWeb) await vault.delete(key: keyName);
        if (!mounted) return;
        token.clear();
        consent = false;
        notice = '密钥已清除';
      } else if (action == 'save') {
        await persist();
        notice = kIsWeb ? '已保存地址和模型，网页密钥仅本次有效' : '接口设置已保存';
      } else {
        final choices = await models(client, base.text, token.text);
        if (!mounted) return;
        var filter = '';
        final choice = await showModalBottomSheet<String>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (ctx) => Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: SizedBox(
              height: MediaQuery.sizeOf(ctx).height * .55,
              child: StatefulBuilder(
                builder: (ctx, update) {
                  final list = choices
                      .where((v) => v.toLowerCase().contains(filter))
                      .toList();
                  return Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: TextField(
                          decoration: InputDecoration(
                            hintText: '搜索 ${choices.length} 个模型',
                          ),
                          onChanged: (v) =>
                              update(() => filter = v.trim().toLowerCase()),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          itemCount: list.length,
                          itemBuilder: (_, i) => ListTile(
                            title: Text(list[i]),
                            onTap: () => Navigator.pop(ctx, list[i]),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
        if (choice != null && mounted) {
          model.text = choice;
          consent = false;
        }
      }
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = action == 'models'
          ? '读取失败，请检查网络、接口地址或手动填写。'
          : '无法访问本机安全存储，请检查设备设置。';
    } finally {
      client.close();
      if (mounted) setState(() => configuring = false);
    }
  }

  void changed(TextEditingController ctrl) {
    setState(() {
      consent = false;
      error = '';
      notice = '';
      if (ctrl == base) {
        token.clear();
        model.clear();
      }
    });
  }

  Analyzer? get running => s.active == s.book ? s.job : null;
  late final fullEstimate = Estimate.forBook(s.source);
  late final sample = Sample.forBook(s.source);
  bool get fast => s.quickModes[s.book] ?? (s.book >= books.length);
  String error = '';
  bool consent = false;
  bool refresh = false;
  @override
  void dispose() {
    base.dispose();
    model.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (running != null || !consent) return;
    final id = s.book;
    setState(() {
      configuring = true;
      error = '';
    });
    try {
      final url = endpoint(base.text);
      if (model.text.trim().isEmpty) throw const FormatException('请选择模型。');
      await persist();
      if (!mounted || id != s.book || s.active != null) return;
      consent = false;
      unawaited(
        s.analyzeBook(
          id,
          Analyzer(http.Client(), url, model.text.trim(), token.text.trim()),
          sample: fast ? sample : null,
        ),
      );
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = '无法保存设置，请检查安全存储。';
    } finally {
      if (mounted) setState(() => configuring = false);
    }
  }

  Future<void> reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清除本书 AI 分析？'),
        content: const Text('将移除导读和分批缓存，保留原文，导入书的卡片收藏和进度也会清除。重新分析可能产生费用。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('清除'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await s.clearGuide(s.book);
      if (mounted && !widget.embedded && s.pending) {
        Navigator.pop(context);
        return;
      }
      if (mounted) {
        setState(() {
          error = '';
          consent = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: s, builder: (context, _) => panel(context));
  Widget panel(BuildContext context) {
    final g = s.guide;
    final b = s.source;
    final count = fast ? sample.requests : countRequests(b.pages.length);
    final c = Theme.of(context).colorScheme;
    final phase = s.completed >= s.total - 1
        ? '终审与制卡'
        : s.completed >=
              (fast
                  ? sample.ranges.length
                  : ((b.pages.length + groupSize - 1) ~/ groupSize))
        ? '比较候选'
        : '查找关键证据';
    final busy = running != null || configuring;
    final hasCache =
        s.cache?.keys.any((k) => k.toString().startsWith('part:${s.book}:')) ??
        false;
    Widget fieldBox(
      TextEditingController ctrl,
      String label,
      String hint, {
      bool secret = false,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextField(
        controller: ctrl,
        enabled: !busy,
        obscureText: secret,
        autofillHints: null,
        keyboardType: ctrl == base ? TextInputType.url : TextInputType.text,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(
          suffixIcon: ctrl == model
              ? null
              : IconButton(
                  tooltip: '粘贴$label',
                  icon: const Icon(Icons.content_paste),
                  onPressed: busy
                      ? null
                      : () async {
                          final data = await Clipboard.getData(
                            Clipboard.kTextPlain,
                          );
                          if (mounted &&
                              !configuring &&
                              running == null &&
                              data?.text != null) {
                            ctrl.text = data!.text!.trim();
                            changed(ctrl);
                          }
                        },
                ),
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
        onChanged: (_) => changed(ctrl),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        leading: widget.embedded
            ? IconButton(
                tooltip: '书架',
                onPressed: () => context.push('/shelf'),
                icon: const Icon(P.books),
              )
            : null,
        title: Text(widget.embedded ? '生成重点卡' : 'AI 导读'),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 42),
            children: [
              Text(b.name, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              if (widget.embedded)
                OutlinedButton.icon(
                  onPressed: () => sheet(context, s, true),
                  icon: const Icon(P.bookOpen),
                  label: const Text('先看原文'),
                ),
              if (running != null) ...[
                Text('$phase · ${s.completed}/${s.total}，可返回书架阅读其他书。'),
                LinearProgressIndicator(value: s.completed / s.total),
                TextButton(onPressed: running!.stop, child: const Text('暂停分析')),
              ],
              if (g != null && s.book >= books.length)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: refresh,
                  title: const Text('重新筛选重点'),
                  subtitle: const Text('成功后替换旧卡，保留仍入选原文的收藏。失败时保留原结果。'),
                  onChanged: busy
                      ? null
                      : (v) => setState(() {
                          refresh = v;
                          consent = false;
                        }),
                ),
              if (s.book >= books.length && (g == null || refresh))
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: fast,
                  title: const Text('快速选读'),
                  subtitle: Text(
                    fast
                        ? '抽取 ${sample.pages} / ${b.pages.length} 段，约 ${sample.characters} 字。未覆盖的内容可能遗漏。'
                        : '全文逐组提名、分层复审，最终比较证据。长书费用较高。',
                  ),
                  onChanged: busy
                      ? null
                      : (v) => setState(() {
                          s.quickModes[s.book] = v;
                          consent = false;
                        }),
                ),
              if (g == null || s.book < books.length || refresh) ...[
                Text(
                  '最多 $count 次请求 · 预计输入约 ${fast ? sample.estimate(b).input : fullEstimate.input} tokens',
                  style: TextStyle(color: c.primary),
                ),
                CostPanel(s, fast ? sample.estimate(b) : fullEstimate),
              ],
              if (s.messages[s.book] != null)
                Text(s.messages[s.book]!, style: TextStyle(color: c.error)),
              if (g != null) ...[
                Text('导读提要  ·  ${g.model}', style: TextStyle(color: c.primary)),
                const SizedBox(height: 10),
                SelectableText(
                  g.summary,
                  style: const TextStyle(fontSize: 17, height: 1.65),
                ),
                const SizedBox(height: 18),
                if (s.book >= books.length)
                  FilledButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    child: Text("查看 ${g.rows.length} 张重点卡"),
                  )
                else
                  FilledButton.icon(
                    icon: const Icon(P.sparkle),
                    onPressed: busy
                        ? null
                        : () {
                            s.focus(true);
                            Navigator.pop(context);
                          },
                    label: Text(
                      '只读精华  ·  ${g.rows.where((r) => r['level'] == '精读').length} 段',
                    ),
                  ),
                if (s.book < books.length)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () {
                            s.focus(false);
                            Navigator.pop(context);
                          },
                    child: const Text('返回全文'),
                  ),
                const Divider(height: 36),
              ],
              fieldBox(base, '接口地址', 'https://example.org/v1'),
              fieldBox(token, 'API 密钥（可选）', '本地中转可留空', secret: true),
              Row(
                children: [
                  OutlinedButton(
                    onPressed: busy ? null : () => configure('models'),
                    child: const Text('读取模型'),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: busy ? null : () => configure('clear'),
                    child: const Text('清除密钥'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              fieldBox(model, '模型', '从列表选择或手动输入模型 ID'),
              OutlinedButton.icon(
                onPressed: busy ? null : () => configure('save'),
                icon: const Icon(Icons.save_outlined),
                label: const Text('保存接口设置'),
              ),
              if (configuring) const LinearProgressIndicator(),
              if (notice.isNotEmpty)
                Text(notice, style: TextStyle(color: c.primary)),
              if (error.isNotEmpty)
                Text(error, style: TextStyle(color: c.error)),
              const SizedBox(height: 10),
              Text(
                kIsWeb
                    ? '网页仅保存地址与模型，密钥仅本次有效。'
                    : '保存设置或开始分析时，密钥存入本机安全存储。修改地址会清空输入框中的密钥和模型。',
              ),
              const Text(
                '仅支持 Chat Completions。正文与标题将分批发送给所填服务，可能收费。导读保存在本机，模型可能误判。',
                style: TextStyle(height: 1.6, fontSize: 13),
              ),
              if (g == null || s.book < books.length || refresh)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: consent,
                  onChanged: busy
                      ? null
                      : (v) => setState(() => consent = v ?? false),
                  title: const Text(
                    '同意发送本书进行分析',
                    style: TextStyle(fontSize: 15),
                  ),
                ),

              if (s.active != null && running == null)
                const Text('另一本书正在生成，请等待完成或先暂停该书。')
              else if (running == null &&
                  (g == null || s.book < books.length || refresh))
                FilledButton(
                  onPressed: consent && !busy ? start : null,
                  child: Text(
                    refresh
                        ? '重新筛选重点卡'
                        : hasCache
                        ? '继续分析 · 复用相同批次'
                        : fast
                        ? '开始快速选读'
                        : '开始全文分析',
                  ),
                ),
              if (!busy && (g != null || hasCache))
                TextButton(onPressed: reset, child: const Text('清除本书分析缓存')),
            ],
          ),
        ),
      ),
    );
  }
}

class CostPanel extends StatefulWidget {
  final Session s;
  final Estimate estimate;
  const CostPanel(this.s, this.estimate, {super.key});
  @override
  State<CostPanel> createState() => _CostState();
}

class _CostState extends State<CostPanel> {
  Estimate get estimate => widget.estimate;
  late final prices = [
    for (final k in ['inputPrice', 'outputPrice'])
      TextEditingController(text: widget.s.prefs.getString(k) ?? ''),
  ];
  @override
  void dispose() {
    for (final p in prices) {
      p.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rates = prices
        .map((p) => double.tryParse(p.text.trim()) ?? -1)
        .toList();
    final cost = estimate.fee(rates.first, rates.last);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: const Text('预估用量与费用', style: TextStyle(fontSize: 15)),
      childrenPadding: const EdgeInsets.only(bottom: 14),
      children: [
        Text(
          '输入约 ${estimate.input} tokens，输出约 ${estimate.output} tokens。请按相同币种填写每百万 tokens 单价。',
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            for (int i = 0; i < 2; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: TextField(
                    controller: prices[i],
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (v) {
                      widget.s.prefs.setString(
                        i == 0 ? 'inputPrice' : 'outputPrice',
                        v,
                      );
                      setState(() {});
                    },
                    decoration: InputDecoration(
                      labelText: i == 0 ? '输入单价' : '输出单价',
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (rates.every((n) => n >= 0 && n.isFinite) && cost.isFinite)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              '预计费用约 ${cost.toStringAsFixed(5)}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        const SizedBox(height: 10),
        const Text(
          '按全书首次分析粗估。中文每字约 1 token，英文约每 4 字符 1 token，每组最多提名 3 个候选，终审最多 8 张卡，计入提示词与摘要。未扣除缓存，不含重试和额外推理费用。',
          style: TextStyle(fontSize: 12, height: 1.6),
        ),
      ],
    );
  }
}
