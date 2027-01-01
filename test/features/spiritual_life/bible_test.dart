import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/spiritual_life/domain/bible.dart';
import 'package:ourhub/features/spiritual_life/domain/reading_plan.dart';

ReadingPlan _plan(int? firstChapter) => ReadingPlan(
      id: 1,
      coupleId: 1,
      createdBy: 1,
      title: 'Plan',
      sourceType: 'bible',
      totalChapters: 10,
      startDate: DateTime(2027),
      endDate: DateTime(2027, 2),
      reminderEnabled: false,
      doneChapters: 0,
      progressPct: 0,
      firstChapter: firstChapter,
    );

void main() {
  test('has 66 books with 1189 chapters', () {
    expect(bibleBooks, hasLength(66));
    expect(bibleBooks.fold(0, (sum, book) => sum + book.chapters),
        bibleChapters);
    expect({for (final book in bibleBooks) book.name}, hasLength(66));
  });

  test('knows the name of every chapter', () {
    expect(bibleChapter(1), 'Genesis 1');
    expect(bibleChapter(50), 'Genesis 50');
    expect(bibleChapter(51), 'Exodus 1');
    expect(bibleChapter(501), 'Psalm 23');
    expect(bibleChapter(1189), 'Revelation 22');
    expect(() => bibleChapter(1190), throwsRangeError);
    for (final book in bibleBooks) {
      expect(bookAt(firstChapterOf(book)), book);
      expect(bookAt(firstChapterOf(book) + book.chapters - 1), book);
    }
  });

  test('names a chapter of a plan, or counts where the book is unknown', () {
    final john = firstChapterOf(
        bibleBooks.firstWhere((book) => book.name == 'John'));
    expect(chapterName(_plan(john), 3), 'John 3');
    expect(chapterName(_plan(john), 22), 'Acts 1');
    expect(chapterName(_plan(null), 3), 'Chapter 3');
    expect(chapterName(_plan(1189), 2), 'Chapter 2');
  });

  test('ready-made plans are whole books in a row', () {
    String range(PlanTemplate plan) => '${bibleChapter(plan.firstChapter)} to '
        '${bibleChapter(plan.firstChapter + plan.totalChapters - 1)}';
    expect({
      for (final plan in planTemplates)
        plan.title: (range(plan), plan.totalChapters, plan.days)
    }, {
      'The Gospel of John': ('John 1 to John 21', 21, 21),
      'Proverbs in a month': ('Proverbs 1 to Proverbs 31', 31, 31),
      'Psalms in 30 days': ('Psalm 1 to Psalm 150', 150, 30),
      'Psalms in 75 days': ('Psalm 1 to Psalm 150', 150, 75),
      'The four Gospels in 40 days': ('Matthew 1 to John 21', 89, 40),
      'Song of Solomon': ('Song of Solomon 1 to Song of Solomon 8', 8, 8),
      'The story of Ruth': ('Ruth 1 to Ruth 4', 4, 4),
      'The story of Esther': ('Esther 1 to Esther 10', 10, 10),
      'The New Testament in 90 days': ('Matthew 1 to Revelation 22', 260, 90),
      'The whole Bible in a year': ('Genesis 1 to Revelation 22', 1189, 365),
    });
  });
}
