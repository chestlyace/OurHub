import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'package:emoji_picker_flutter/emoji_picker_flutter.dart' show Emoji;

typedef EmojiGroup = ({String name, IconData icon, List<Emoji> emojis});

/// Everything the emoji panel offers, and what this user chose before.
class EmojiChoices {
  EmojiChoices._(this._all, this.recents, this._tone);

  // Its own recents would add the emoji names of 12 languages to the web app.
  static final _utils = EmojiPickerUtils();
  static const _recentsKey = 'recent_emojis';
  static const _maxRecents = 32;
  static const _groups = {
    Category.SMILEYS: ('Smileys & People', Icons.tag_faces),
    Category.ANIMALS: ('Animals & Nature', Icons.pets),
    Category.FOODS: ('Food & Drink', Icons.fastfood),
    Category.ACTIVITIES: ('Activities', Icons.sports_soccer),
    Category.TRAVEL: ('Travel & Places', Icons.directions_car),
    Category.OBJECTS: ('Objects', Icons.lightbulb_outline),
    Category.SYMBOLS: ('Symbols', Icons.emoji_symbols),
    Category.FLAGS: ('Flags', Icons.flag),
  };

  final List<CategoryEmoji> _all;

  /// Newest first, as they were when this was loaded.
  final List<Emoji> recents;

  String? _tone;
  String? get tone => _tone;

  late final List<EmojiGroup> groups = [
    for (final category in _all)
      if (_groups[category.category] case (final name, final icon))
        (name: name, icon: icon, emojis: category.emoji),
  ];

  static Future<EmojiChoices> load() async {
    // Without the ones that an older Android can't show.
    final all = await _utils.filterUnsupported([
      for (final category in emojiSetEnglish)
        category.copyWith(emoji: [
          // One of them has a space after it.
          for (final e in category.emoji) e.copyWith(emoji: e.emoji.trim()),
        ]),
    ]);
    final byText = {
      for (final category in all)
        for (final e in category.emoji) e.emoji: e,
    };
    final prefs = await SharedPreferences.getInstance();
    return EmojiChoices._(
      all,
      [
        for (final text in prefs.getStringList(_recentsKey) ?? const <String>[])
          ?byText[text],
      ],
      await _utils.getRememberedSkinTone(),
    );
  }

  Future<List<Emoji>> search(String words) => _utils.searchEmoji(words, _all);

  /// [emoji] in the skin tone that was chosen last.
  String shown(Emoji emoji) {
    final tone = _tone;
    return tone == null || !emoji.hasSkinTone
        ? emoji.emoji
        : _utils.applySkinTone(emoji, tone).emoji;
  }

  /// Without a tone first. Only for emoji that have them.
  List<String> tones(Emoji emoji) => [
        emoji.emoji,
        for (final tone in SkinTone.values)
          _utils.applySkinTone(emoji, tone).emoji,
      ];

  Future<void> used(Emoji emoji) async {
    final prefs = await SharedPreferences.getInstance();
    final before = prefs.getStringList(_recentsKey) ?? const <String>[];
    await prefs.setStringList(
        _recentsKey,
        [emoji.emoji, ...before.where((e) => e != emoji.emoji)]
            .take(_maxRecents)
            .toList());
  }

  /// Remembers the tone at [index] of [tones].
  Future<void> chooseTone(int index) =>
      setTone(index == 0 ? null : SkinTone.values[index - 1]);

  Future<void> setTone(String? tone) {
    _tone = tone;
    return _utils.setRememberedSkinTone(tone);
  }

  /// For when someone else may use the device next.
  static Future<void> forget() async {
    await (await SharedPreferences.getInstance()).remove(_recentsKey);
    await _utils.setRememberedSkinTone(null);
  }
}
