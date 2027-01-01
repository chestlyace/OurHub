import 'reading_plan.dart';

typedef BibleBook = ({String name, int chapters});

/// As in `server/reading/bible.py`.
const List<BibleBook> bibleBooks = [
  (name: 'Genesis', chapters: 50),
  (name: 'Exodus', chapters: 40),
  (name: 'Leviticus', chapters: 27),
  (name: 'Numbers', chapters: 36),
  (name: 'Deuteronomy', chapters: 34),
  (name: 'Joshua', chapters: 24),
  (name: 'Judges', chapters: 21),
  (name: 'Ruth', chapters: 4),
  (name: '1 Samuel', chapters: 31),
  (name: '2 Samuel', chapters: 24),
  (name: '1 Kings', chapters: 22),
  (name: '2 Kings', chapters: 25),
  (name: '1 Chronicles', chapters: 29),
  (name: '2 Chronicles', chapters: 36),
  (name: 'Ezra', chapters: 10),
  (name: 'Nehemiah', chapters: 13),
  (name: 'Esther', chapters: 10),
  (name: 'Job', chapters: 42),
  (name: 'Psalms', chapters: 150),
  (name: 'Proverbs', chapters: 31),
  (name: 'Ecclesiastes', chapters: 12),
  (name: 'Song of Solomon', chapters: 8),
  (name: 'Isaiah', chapters: 66),
  (name: 'Jeremiah', chapters: 52),
  (name: 'Lamentations', chapters: 5),
  (name: 'Ezekiel', chapters: 48),
  (name: 'Daniel', chapters: 12),
  (name: 'Hosea', chapters: 14),
  (name: 'Joel', chapters: 3),
  (name: 'Amos', chapters: 9),
  (name: 'Obadiah', chapters: 1),
  (name: 'Jonah', chapters: 4),
  (name: 'Micah', chapters: 7),
  (name: 'Nahum', chapters: 3),
  (name: 'Habakkuk', chapters: 3),
  (name: 'Zephaniah', chapters: 3),
  (name: 'Haggai', chapters: 2),
  (name: 'Zechariah', chapters: 14),
  (name: 'Malachi', chapters: 4),
  (name: 'Matthew', chapters: 28),
  (name: 'Mark', chapters: 16),
  (name: 'Luke', chapters: 24),
  (name: 'John', chapters: 21),
  (name: 'Acts', chapters: 28),
  (name: 'Romans', chapters: 16),
  (name: '1 Corinthians', chapters: 16),
  (name: '2 Corinthians', chapters: 13),
  (name: 'Galatians', chapters: 6),
  (name: 'Ephesians', chapters: 6),
  (name: 'Philippians', chapters: 4),
  (name: 'Colossians', chapters: 4),
  (name: '1 Thessalonians', chapters: 5),
  (name: '2 Thessalonians', chapters: 3),
  (name: '1 Timothy', chapters: 6),
  (name: '2 Timothy', chapters: 4),
  (name: 'Titus', chapters: 3),
  (name: 'Philemon', chapters: 1),
  (name: 'Hebrews', chapters: 13),
  (name: 'James', chapters: 5),
  (name: '1 Peter', chapters: 5),
  (name: '2 Peter', chapters: 3),
  (name: '1 John', chapters: 5),
  (name: '2 John', chapters: 1),
  (name: '3 John', chapters: 1),
  (name: 'Jude', chapters: 1),
  (name: 'Revelation', chapters: 22),
];

const bibleChapters = 1189;

/// The book that [place] is in, a chapter counted from Genesis 1, and the
/// number of the chapter in that book.
({BibleBook book, int chapter}) _find(int place) {
  var chapter = place;
  for (final book in bibleBooks) {
    if (chapter <= book.chapters) return (book: book, chapter: chapter);
    chapter -= book.chapters;
  }
  throw RangeError.range(place, 1, bibleChapters);
}

/// "John 3" for a chapter counted from Genesis 1.
String bibleChapter(int place) {
  final (:book, :chapter) = _find(place);
  return '${book.name == 'Psalms' ? 'Psalm' : book.name} $chapter';
}

BibleBook bookAt(int place) => _find(place).book;

/// Where [book] starts, counted from Genesis 1.
int firstChapterOf(BibleBook book) => bibleBooks
    .takeWhile((other) => other != book)
    .fold(1, (place, other) => place + other.chapters);

/// "John 3", or "Chapter 3" for a book we don't know.
String chapterName(ReadingPlan plan, int number) {
  final first = plan.firstChapter;
  if (first == null || first + number - 1 > bibleChapters) {
    return 'Chapter $number';
  }
  return bibleChapter(first + number - 1);
}

/// A plan to start with.
class PlanTemplate {
  const PlanTemplate(this.title, this.firstChapter, this.totalChapters, this.days);

  /// From the start of the book [from] to the end of the book [to].
  factory PlanTemplate._books(String title, String from,
      {String? to, required int days}) {
    final first = bibleBooks.indexWhere((book) => book.name == from);
    final last = bibleBooks.indexWhere((book) => book.name == (to ?? from));
    return PlanTemplate(
      title,
      firstChapterOf(bibleBooks[first]),
      bibleBooks
          .sublist(first, last + 1)
          .fold(0, (sum, book) => sum + book.chapters),
      days,
    );
  }

  final String title;
  final int firstChapter;
  final int totalChapters;
  final int days;
}

final planTemplates = [
  PlanTemplate._books('The Gospel of John', 'John', days: 21),
  PlanTemplate._books('Proverbs in a month', 'Proverbs', days: 31),
  PlanTemplate._books('Psalms in 30 days', 'Psalms', days: 30),
  PlanTemplate._books('Psalms in 75 days', 'Psalms', days: 75),
  PlanTemplate._books('The four Gospels in 40 days', 'Matthew',
      to: 'John', days: 40),
  PlanTemplate._books('Song of Solomon', 'Song of Solomon', days: 8),
  PlanTemplate._books('The story of Ruth', 'Ruth', days: 4),
  PlanTemplate._books('The story of Esther', 'Esther', days: 10),
  PlanTemplate._books('The New Testament in 90 days', 'Matthew',
      to: 'Revelation', days: 90),
  PlanTemplate._books('The whole Bible in a year', 'Genesis',
      to: 'Revelation', days: 365),
];
