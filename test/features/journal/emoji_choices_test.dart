import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_choices.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await EmojiChoices.forget();
  });

  Emoji find(EmojiChoices choices, String emoji) => choices.groups
      .expand((group) => group.emojis)
      .firstWhere((e) => e.emoji == emoji);

  test('has eight groups of clean emoji', () async {
    final groups = (await EmojiChoices.load()).groups;
    expect(groups, hasLength(8));
    for (final emoji in groups.expand((group) => group.emojis)) {
      expect(emoji.emoji, emoji.emoji.trim());
    }
  });

  test('finds emoji by word', () async {
    final choices = await EmojiChoices.load();
    expect([for (final e in await choices.search('heart')) e.emoji],
        contains('❤️'));
    expect([for (final e in await choices.search('diving')) e.emoji],
        contains('🤿'));
    expect(await choices.search('zzzz'), isEmpty);
  });

  test('remembers what was used, until the user signs out', () async {
    final choices = await EmojiChoices.load();
    await choices.used(find(choices, '😂'));
    await choices.used(find(choices, '🙏'));
    Future<List<String>> recents() async =>
        [for (final e in (await EmojiChoices.load()).recents) e.emoji];
    expect(await recents(), ['🙏', '😂']);
    await EmojiChoices.forget();
    expect(await recents(), isEmpty);
  });

  test('remembers the skin tone', () async {
    final choices = await EmojiChoices.load();
    final thumb = find(choices, '👍');
    expect(choices.tones(thumb), hasLength(6));
    expect(choices.tones(thumb).first, '👍');
    expect(choices.shown(thumb), '👍');
    await choices.setTone('🏽');
    expect(choices.shown(thumb), '👍🏽');
    expect(choices.shown(find(choices, '😂')), '😂');
    expect((await EmojiChoices.load()).tone, '🏽');
    await EmojiChoices.forget();
    expect((await EmojiChoices.load()).tone, isNull);
  });
}
