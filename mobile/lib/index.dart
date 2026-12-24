import 'books.dart';

class MatchLocation {
  final int page, start, end, length;
  const MatchLocation(this.page, this.start, this.end, this.length);
}

class BookIndex {
  final List<int> starts = [];
  late final String text;
  final Book book;
  BookIndex(this.book) {
    final buffer = StringBuffer();
    for (final p in book.pages) {
      starts.add(buffer.length);
      buffer.write(p.text);
    }
    text = buffer.toString();
  }
  List<MatchLocation> find(String query) {
    if (query.isEmpty) return [];
    final hits = <MatchLocation>[];
    int page = 0;
    for (final match in RegExp(
      RegExp.escape(query),
      caseSensitive: false,
      unicode: true,
    ).allMatches(text)) {
      while (page + 1 < starts.length && starts[page + 1] <= match.start) {
        page++;
      }
      final a = match.start - starts[page];
      hits.add(
        MatchLocation(
          page,
          a,
          (match.end - starts[page]).clamp(a, book.pages[page].text.length),
          match.end - match.start,
        ),
      );
    }
    return hits;
  }
}
