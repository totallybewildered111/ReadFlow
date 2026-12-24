part of 'main.dart';

class AiPanel extends StatefulWidget {
  final Session s;
  const AiPanel(this.s, {super.key});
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
  Analyzer? running;
  int done = 0;
  String error = '';
  bool consent = false;
  @override
  void dispose() {
    running?.stop();
    base.dispose();
    model.dispose();
    token.dispose();
    super.dispose();
  }

  Future<void> start() async {
    if (running != null || !consent) return;
    final id = s.book;
    final source = s.originals[id] ?? s.current;
    try {
      final url = endpoint(base.text);
      if (model.text.trim().isEmpty) throw const FormatException('模型名不能为空。');
      final job = Analyzer(
        http.Client(),
        url,
        model.text.trim(),
        token.text.trim(),
      );
      setState(() {
        running = job;
        done = 0;
        error = '';
      });
      await s.prefs.setString('aiBase', base.text.trim());
      await s.prefs.setString('aiModel', model.text.trim());
      final guide = await job.run(
        source,
        read: (k) => s.cache!.get('part:$id:$k'),
        write: (k, v) => s.cache!.put('part:$id:$k', v),
        progress: (n, _) {
          if (mounted) setState(() => done = n);
        },
      );
      if (!mounted || job.stopped) return;
      await s.saveGuide(id, guide);
      consent = false;
    } on FormatException catch (e) {
      error = e.message;
    } on TimeoutException {
      error = '接口超时，请检查服务后继续。';
    } on http.ClientException {
      error = '连接失败。请检查地址、网络或浏览器跨域限制。';
    } catch (_) {
      error = '无法完成分析，请检查接口返回格式与本机存储。';
    } finally {
      if (running?.stopped == true) error = '已暂停，已完成的批次会自动复用。';
      running?.stop();
      if (mounted) setState(() => running = null);
    }
  }

  Future<void> reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清除本书 AI 分析？'),
        content: const Text('将移除导读和分批缓存，保留原文、收藏与阅读位置。重新分析可能产生费用。'),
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
      if (mounted) {
        setState(() {
          error = '';
          consent = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = s.guide;
    final b = s.current;
    final count = countRequests(b.pages.length);
    final c = Theme.of(context).colorScheme;
    final busy = running != null;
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
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          border: const OutlineInputBorder(),
        ),
        onChanged: (_) {
          setState(() {
            consent = false;
            error = '';
            if (ctrl == base) token.clear();
          });
        },
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('AI 导读')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 42),
            children: [
              Text(b.name, style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                '共 ${b.pages.length} 段  ·  完整分析最多 $count 次请求',
                style: TextStyle(color: c.primary),
              ),
              CostPanel(s),
              if (g != null) ...[
                Text('全书提要  ·  ${g.model}', style: TextStyle(color: c.primary)),
                const SizedBox(height: 10),
                SelectableText(
                  g.summary,
                  style: const TextStyle(fontSize: 17, height: 1.65),
                ),
                const SizedBox(height: 18),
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
              fieldBox(base, '兼容接口地址', 'https://example.org/v1'),
              fieldBox(model, '模型名称', '填写服务支持的模型 ID'),
              fieldBox(token, '访问令牌（可选，仅本次）', '使用本地中转时留空', secret: true),
              const Text(
                '仅支持 Chat Completions。正文与标题将分批发送给所填服务，可能收费。导读保存在本机，模型可能误判。修改地址会清空令牌。',
                style: TextStyle(height: 1.6, fontSize: 13),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: consent,
                onChanged: busy
                    ? null
                    : (v) => setState(() => consent = v ?? false),
                title: const Text('同意发送本书进行分析', style: TextStyle(fontSize: 15)),
              ),
              if (error.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(error, style: TextStyle(color: c.error)),
                ),
              if (busy) ...[
                LinearProgressIndicator(value: done / count),
                const SizedBox(height: 10),
                Text('已完成 $done / $count  ·  请保持此页打开'),
                TextButton(onPressed: running!.stop, child: const Text('暂停分析')),
              ] else
                FilledButton(
                  onPressed: consent ? start : null,
                  child: Text(hasCache ? '继续分析 · 复用已有结果' : '开始全书分析'),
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
  const CostPanel(this.s, {super.key});
  @override
  State<CostPanel> createState() => _CostState();
}

class _CostState extends State<CostPanel> {
  late final estimate = Estimate.forBook(widget.s.current);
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
          '按全书首次分析粗估。中文每字约 1 token，英文约每 4 字符 1 token，每段输出按 135 tokens 估算，另计提示词与摘要。未扣除缓存，不含重试和额外推理费用。',
          style: TextStyle(fontSize: 12, height: 1.6),
        ),
      ],
    );
  }
}
