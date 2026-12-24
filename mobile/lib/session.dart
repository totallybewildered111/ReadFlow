import 'index.dart';
import 'analysis.dart';
import 'dart:convert';
import 'package:hive/hive.dart';
import 'package:path_provider/path_provider.dart';
import 'importer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'books.dart';

final session = ChangeNotifierProvider<Session>(
  (_) => throw StateError('Missing session'),
);

class Session extends ChangeNotifier {
  final SharedPreferences prefs;
  final Box<String>? store;
  final catalog = books.asMap().map((k, v) => MapEntry(k, v));
  final hashes = <String, int>{};
  Book get current => catalog[book]!;
  final Box<String>? cache;
  final guides = <int, Guide>{};
  final originals = <int, Book>{};
  Guide? get guide => guides[book];
  List<int>? picks;
  void focus(bool only) {
    if (!only) {
      picks = null;
      notifyListeners();
      return;
    }
    picks = [
      for (final (i, p) in current.pages.indexed)
        if (p.level == '精读') i,
    ];
    visit(
      book,
      picks!.firstWhere((n) => n >= page, orElse: () => picks!.first),
    );
  }

  void applyGuide(int id, Guide g) {
    final source = originals.putIfAbsent(id, () => catalog[id]!);
    catalog[id] = g.annotate(source);
    guides[id] = g;
  }

  Future<void> saveGuide(int id, Guide g) async {
    await cache!.put('guide:$id', g.encode());
    applyGuide(id, g);
    picks = null;
    notifyListeners();
  }

  Future<void> clearGuide(int id) async {
    if (cache != null) {
      await cache!.deleteAll(
        cache!.keys
            .where(
              (k) => k == 'guide:$id' || k.toString().startsWith('part:$id:'),
            )
            .toList(),
      );
    }
    if (originals.containsKey(id)) catalog[id] = originals.remove(id)!;
    guides.remove(id);
    if (book == id) picks = null;
    notifyListeners();
  }

  Session(this.prefs, [this.store, this.cache]) {
    if (store != null) {
      for (final key in store!.keys) {
        final row = jsonDecode(store!.get(key)!);
        catalog[key] = restoreBook(row);
        hashes[row['hash']] = key;
      }
    }
    for (final id in catalog.keys.toList()) {
      final json = cache?.get('guide:$id');
      if (json != null) applyGuide(id, Guide.decode(json));
    }
  }
  static Future<Session> load() async {
    if (!kIsWeb) Hive.init((await getApplicationSupportDirectory()).path);
    return Session(
      await SharedPreferences.getInstance(),
      await Hive.openBox<String>('readflow_books'),
      await Hive.openBox<String>('readflow_guides_v1'),
    );
  }

  Future<int> addBook(Input file) async {
    final json = await compute(parseBook, file);
    final row = jsonDecode(json);
    final found = hashes[row['hash']];
    if (found != null) return found;
    final book = restoreBook(row);
    final key = (prefs.getInt('nextBook') ?? books.length);
    var id = key;
    while (catalog.containsKey(id)) {
      id++;
    }
    await prefs.setInt('nextBook', id + 1);
    await store!.put(id, json);
    catalog[id] = book;
    hashes[row['hash']] = id;
    notifyListeners();
    return id;
  }

  Future<void> removeBook(int key) async {
    if (key < books.length || !catalog.containsKey(key)) return;
    await clearGuide(key);
    await store!.delete(key);
    if (book == key) visit(0, position(0));
    history.removeWhere((e) => e.$1 == key);
    for (final k
        in prefs
            .getKeys()
            .where((v) => v.startsWith('offset:$key:'))
            .toList()) {
      await prefs.remove(k);
    }
    catalog.remove(key);
    hashes.removeWhere((_, id) => id == key);
    await prefs.remove('pos$key');
    for (final field in ['recent', 'saved']) {
      await prefs.setStringList(field, list(field));
    }
    notifyListeners();
  }

  int get book =>
      catalog.containsKey(prefs.getInt('last')) ? prefs.getInt('last')! : 0;
  int position(int b) =>
      (prefs.getInt('pos$b') ?? 0).clamp(0, catalog[b]!.pages.length - 1);
  int get page => position(book);
  int get paperIndex =>
      prefs.getInt('paper') ?? (prefs.getBool('dark') == true ? 3 : 0);
  bool get dark => paperIndex == 3;
  double get fontSize => prefs.getDouble('fontSize') ?? 22;
  double get leading => prefs.getDouble('leading') ?? 1.8;
  bool get sans => prefs.getBool('sans') ?? false;
  void setStyle({double? size, double? height, bool? sans, int? paper}) {
    if (size != null) prefs.setDouble('fontSize', size);
    if (height != null) prefs.setDouble('leading', height);
    if (sans != null) prefs.setBool('sans', sans);
    if (paper != null) {
      prefs.setInt('paper', paper);
      if (paper != 3) prefs.setInt('light', paper);
    }
    notifyListeners();
  }

  void resetStyle() => setStyle(size: 22, height: 1.8, sans: false, paper: 0);
  final history = <(int, int)>[];
  MatchLocation? match;
  int jumpId = 0;
  (int, int)? matchFor(int n) {
    final hit = match;
    if (hit == null || n < hit.page) return null;
    var remaining = hit.start + hit.length;
    for (int i = hit.page; i < n; i++) {
      remaining -= current.pages[i].text.length;
      if (remaining <= 0) return null;
    }
    return (
      n == hit.page ? hit.start : 0,
      remaining.clamp(0, current.pages[n].text.length),
    );
  }

  int startOffset(int n) =>
      matchFor(n)?.$1 ?? prefs.getInt('offset:$book:$n') ?? 0;
  void jump(int b, int p, {MatchLocation? hit}) {
    if (b != book || p != page) {
      history.add((book, page));
      if (history.length > 50) history.removeAt(0);
    }
    jumpId++;
    match = hit;
    if (hit != null) picks = null;
    visit(b, p);
  }

  void back() {
    if (history.isEmpty) return;
    final (b, n) = history.removeLast();
    match = null;
    jumpId++;
    visit(b, n);
  }

  List<String> list(String key) =>
      (prefs.getStringList(key) ?? []).where((value) {
        final parts = value.split(':');
        final b = catalog[int.tryParse(parts.first)];
        final n = int.tryParse(parts.last) ?? -1;
        return parts.length == 2 && b != null && n >= 0 && n < b.pages.length;
      }).toList();
  String get id => '$book:$page';
  bool get saved => list('saved').contains(id);
  void theme() {
    setStyle(paper: dark ? (prefs.getInt('light') ?? 0) : 3);
  }

  void toggle() {
    final ids = list('saved');
    if (!ids.remove(id)) ids.insert(0, id);
    prefs.setStringList('saved', ids);
    notifyListeners();
  }

  void visit(int b, int p) {
    if (b != book) match = null;
    if (b != book || (picks != null && !picks!.contains(p))) picks = null;
    prefs.setInt('last', b);
    prefs.setInt('pos$b', p);
    final recent = list('recent')
      ..remove(id)
      ..insert(0, id);
    prefs.setStringList('recent', recent.take(50).toList());
    notifyListeners();
  }
}
