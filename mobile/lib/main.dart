import 'update.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'dart:convert';
import 'index.dart';
import 'dart:async';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:http/http.dart' as http;
import 'analysis.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:file_picker/file_picker.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import 'session.dart';
import 'books.dart';
part 'reading.dart';
part 'library.dart';
part 'ai_panel.dart';

typedef P = PhosphorIconsRegular;
const green = Color(0xff286455);
const paper = Color(0xfff8f6ef);
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final s = await Session.load();
  s.visit(s.book, s.page);
  runApp(app(s));
}

Widget app(Session s) => ProviderScope(
  overrides: [session.overrideWith((_) => s)],
  child: const ReadFlow(),
);
final router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (_, state) => const Reader(),
      routes: [
        for (final entry in ['书架', '阅读地图', '回看'])
          GoRoute(
            path: {'书架': 'shelf', '阅读地图': 'map', '回看': 'review'}[entry]!,
            builder: (_, state) => Library(entry),
          ),
      ],
    ),
  ],
);

class ReadFlow extends ConsumerWidget {
  const ReadFlow({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final shade = ref.watch(session.select((s) => s.paperIndex));
    final dark = shade == 3;
    final colors =
        ColorScheme.fromSeed(
          seedColor: green,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          surface: papers[shade],
          primary: dark ? const Color(0xff98cfb8) : green,
        );
    return MaterialApp.router(
      title: 'ReadFlow',
      debugShowCheckedModeBanner: false,
      routerConfig: router,
      locale: const Locale('zh'),
      supportedLocales: const [Locale('zh')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        fontFamilyFallback: const ['ReadFlowSample'],
        colorScheme: colors,
        scaffoldBackgroundColor: colors.surface,
      ),
    );
  }
}

class Reader extends ConsumerWidget {
  const Reader({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(session);
    if (s.pending) return AiPanel(s, key: ValueKey(s.book), embedded: true);
    final b = s.current;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Column(
              children: [
                Row(
                  children: [
                    IconButton(
                      tooltip: '书架',
                      onPressed: () => context.push('/shelf'),
                      icon: const Icon(P.books),
                    ),
                    Expanded(
                      child: TextButton(
                        onPressed: () => context.push('/map'),
                        child: Text(
                          '${b.name}   ·   ${s.page + 1} / ${b.pages.length}',
                          overflow: TextOverflow.ellipsis,
                          maxLines: 1,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '搜索本书',
                      icon: const Icon(P.magnifyingGlass),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => SearchView(s)),
                      ),
                    ),
                    IconButton(
                      tooltip: '阅读设置',
                      icon: const Icon(P.textAa),
                      onPressed: () => appearance(context),
                    ),
                    if (s.picks != null)
                      TextButton(
                        onPressed: () => s.focus(false),
                        child: const Text('全文'),
                      ),
                    IconButton(
                      tooltip: 'AI 导读',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => AiPanel(s)),
                      ),
                      icon: Icon(
                        s.guide == null ? P.sparkle : PhosphorIconsFill.sparkle,
                      ),
                    ),
                    IconButton(
                      tooltip: '切换主题',
                      onPressed: s.theme,
                      icon: Icon(s.dark ? P.sun : P.moon),
                    ),
                  ],
                ),
                Expanded(
                  child: Feed(
                    key: ValueKey((s.book, s.picks != null, s.guide, s.jumpId)),
                    s: s,
                  ),
                ),
                const Divider(height: 1, indent: 20, endIndent: 20),
                Row(
                  children: [
                    for (final item in <(IconData, String, VoidCallback)>[
                      (P.listBullets, '地图', () => context.push('/map')),
                      (P.bookOpen, '原文', () => sheet(context, s, true)),
                      (
                        s.saved
                            ? PhosphorIconsFill.bookmarkSimple
                            : P.bookmarkSimple,
                        s.saved ? '已收藏' : '收藏',
                        s.toggle,
                      ),
                      (
                        P.clockCounterClockwise,
                        '回看',
                        () => context.push('/review'),
                      ),
                    ])
                      Expanded(
                        child: TextButton(
                          onPressed: item.$3,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(item.$1, size: 23),
                              const SizedBox(height: 3),
                              Text(
                                item.$2,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class Feed extends StatefulWidget {
  final Session s;
  const Feed({super.key, required this.s});
  @override
  State<Feed> createState() => _FeedState();
}

class _FeedState extends State<Feed> {
  int get index => widget.s.picks?.indexOf(widget.s.page) ?? widget.s.page;
  late final controller = PageController(initialPage: index, keepPage: false);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(Feed old) {
    super.didUpdateWidget(old);
    if (controller.hasClients &&
        !controller.position.isScrollingNotifier.value &&
        controller.page?.round() != index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && controller.hasClients) {
          controller.jumpToPage(index);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final book = s.current;
    final picks = s.picks;
    final count = picks?.length ?? book.pages.length;
    final c = Theme.of(context).colorScheme;
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: controller,
            scrollDirection: Axis.vertical,
            onPageChanged: (p) => s.visit(s.book, picks?[p] ?? p),
            itemCount: count,
            itemBuilder: (_, idx) {
              final i = picks?[idx] ?? idx;
              final p = book.pages[i];
              final imported = s.book >= books.length;
              final why = s.guide?.rows[i]['why'] as String?;
              return LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxHeight < 595 || box.maxWidth < 355;
                  return GestureDetector(
                    onTap: () => sheet(context, s, false),
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 26),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(height: compact ? 6 : 24),
                          Row(
                            children: [
                              Text(
                                imported
                                    ? '重点卡 ${idx + 1} / $count'
                                    : '第 ${(i + 1).toString().padLeft(2, '0')} 节',
                                style: TextStyle(
                                  color: c.primary,
                                  letterSpacing: 2,
                                ),
                              ),
                              Expanded(
                                child: s.history.isEmpty
                                    ? const SizedBox.shrink()
                                    : Align(
                                        alignment: Alignment.centerRight,
                                        child: TextButton(
                                          onPressed: s.back,
                                          child: const FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text('回到原处'),
                                          ),
                                        ),
                                      ),
                              ),
                              Chip(
                                label: Text(p.level),
                                side: BorderSide.none,
                                visualDensity: VisualDensity.compact,
                                backgroundColor: c.primary.withValues(
                                  alpha: .09,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            p.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 24 : 31,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 3,
                            ),
                          ),
                          if (!compact &&
                              s.fontSize <= 24 &&
                              !imported &&
                              (p.text.length < 72 || box.maxHeight > 680))
                            SizedBox(
                              height: 84,
                              width: double.infinity,
                              child: CustomPaint(painter: Landscape(c.primary)),
                            ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: PassageView(s, p, i, key: ValueKey(i)),
                          ),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: c.primary.withValues(alpha: .065),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(P.sparkle, size: 17, color: c.primary),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        imported
                                            ? (why == null
                                                  ? 'AI · 前因'
                                                  : '为什么值得读')
                                            : s.guide == null
                                            ? '导读示例'
                                            : 'AI 导读',
                                        style: TextStyle(
                                          color: c.primary,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    const Text(
                                      '上下文',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                    const Icon(P.caretRight, size: 14),
                                  ],
                                ),
                                if (box.maxHeight > 390) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    why ?? p.note,
                                    maxLines: compact ? 2 : 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(height: 1.55),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: '上一段',
                icon: const Icon(P.caretUp, size: 18),
                onPressed: index == 0
                    ? null
                    : () => controller.previousPage(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                      ),
              ),
              if (count > 14)
                Expanded(
                  child: Slider(
                    min: 0,
                    max: (count - 1).toDouble(),
                    value: index.toDouble(),
                    label: '第 ${s.page + 1} 段',
                    onChanged: (v) => controller.jumpToPage(v.round()),
                  ),
                )
              else
                SmoothPageIndicator(
                  controller: controller,
                  count: count,
                  effect: ExpandingDotsEffect(
                    dotWidth: 5,
                    dotHeight: 5,
                    spacing: 6,
                    activeDotColor: c.primary,
                    dotColor: c.outlineVariant,
                  ),
                  onDotClicked: controller.jumpToPage,
                ),
              IconButton(
                tooltip: '下一段',
                icon: const Icon(P.caretDown, size: 18),
                onPressed: index == count - 1
                    ? null
                    : () => controller.nextPage(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class Landscape extends CustomPainter {
  final Color color;
  Landscape(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawCircle(
      Offset(.74 * w, .36 * h),
      h * .158,
      Paint()..color = const Color(0xffd48159),
    );
    for (int i = 0; i < 3; i++) {
      final path = Path()..moveTo(0, h);
      final heights = [
        [.62, .23, .45, .15, .42, .55, .28, .4],
        [.76, .51, .65, .38, .54, .72, .5, .58],
        [.88, .62, .74, .9, .72, .62, .78, .86],
      ][i];
      for (int j = 0; j < 8; j++) {
        final x = w * j / 7, y = h * heights[j];
        if (j == 0) {
          path.lineTo(x, y);
        } else {
          path.cubicTo(x - w * .08, h * heights[j - 1], x - w * .05, y, x, y);
        }
      }
      path.lineTo(w, h);
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: .22 + i * .13),
              color.withValues(alpha: 0),
            ],
          ).createShader(Offset.zero & size),
      );
    }
  }

  @override
  bool shouldRepaint(Landscape old) => old.color != color;
}
