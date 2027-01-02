enum WallpaperEvery {
  never('Never'),
  daily('Every day'),
  weekly('Every week');

  const WallpaperEvery(this.label);

  final String label;
}

/// One picture of the gallery: a photo, or a background the app draws itself.
class Wallpaper {
  const Wallpaper({
    required this.id,
    required this.ref,
    this.addedBy,
    this.dim = 20,
    this.minDim = 40,
    this.minDimLight = 40,
    this.focusX = 0,
    this.focusY = 0,
  });

  factory Wallpaper.fromJson(Map<String, dynamic> json) => Wallpaper(
        id: json['id'] as int,
        ref: json['ref'] as String,
        addedBy: json['added_by'] as int?,
        dim: json['dim'] as int,
        minDim: json['min_dim'] as int,
        minDimLight: json['min_dim_light'] as int,
        focusX: (json['focus_x'] as num).toDouble(),
        focusY: (json['focus_y'] as num).toDouble(),
      );

  final int id;
  final String ref;
  final int? addedBy;

  /// How much of the background color covers it, in percent.
  final int dim;

  /// What text directly on it needs, in the dark and in the light theme.
  final int minDim;
  final int minDimLight;

  /// Which part stays in view, like an [Alignment].
  final double focusX;
  final double focusY;

  bool get isBuiltIn => ref.startsWith('builtin:');

  /// The Journal has everything on bubbles. Elsewhere text is right on it.
  int dimFor({required bool journal, required bool light}) {
    if (journal) return dim;
    final needed = light ? minDimLight : minDim;
    return dim > needed ? dim : needed;
  }

  Wallpaper copyWith({int? dim, double? focusX, double? focusY}) => Wallpaper(
        id: id,
        ref: ref,
        addedBy: addedBy,
        dim: dim ?? this.dim,
        minDim: minDim,
        minDimLight: minDimLight,
        focusX: focusX ?? this.focusX,
        focusY: focusY ?? this.focusY,
      );
}

/// The gallery the two share.
class Wallpapers {
  const Wallpapers({
    required this.currentId,
    required this.every,
    required this.changes,
    required this.pictures,
  });

  factory Wallpapers.fromJson(Map<String, dynamic> json) => Wallpapers(
        currentId: json['current_id'] as int?,
        every: WallpaperEvery.values.byName(json['every'] as String),
        changes: [
          for (final time in json['changes'] as List)
            DateTime.parse(time as String)
        ],
        pictures: [
          for (final picture in json['pictures'] as List)
            Wallpaper.fromJson(picture as Map<String, dynamic>)
        ],
      );

  /// The server accepts this many.
  static const maxPictures = 30;

  /// The picture before the first of [changes]. Null is a plain background.
  final int? currentId;
  final WallpaperEvery every;

  /// When the pictures after it begin.
  final List<DateTime> changes;
  final List<Wallpaper> pictures;

  Wallpaper? byId(int? id) =>
      pictures.where((picture) => picture.id == id).firstOrNull;

  Wallpaper? _after(int steps) {
    final start = pictures.indexWhere((picture) => picture.id == currentId);
    return start < 0 ? null : pictures[(start + steps) % pictures.length];
  }

  int _passed(DateTime now) =>
      changes.where((time) => !time.isAfter(now)).length;

  Wallpaper? at(DateTime now) => _after(_passed(now));

  DateTime? nextChange(DateTime now) =>
      changes.where((time) => time.isAfter(now)).firstOrNull;

  /// What comes at [nextChange].
  Wallpaper? next(DateTime now) =>
      nextChange(now) == null || pictures.length < 2
          ? null
          : _after(_passed(now) + 1);

  /// The same, counted from [now] on, so that the gallery can change without
  /// changing the picture of today.
  Wallpapers from(DateTime now) => Wallpapers(
        currentId: at(now)?.id,
        every: every,
        changes: [
          for (final time in changes)
            if (time.isAfter(now)) time
        ],
        pictures: pictures,
      );

  Wallpapers using(int? id) => Wallpapers(
      currentId: id,
      every: every,
      changes: id == null ? const [] : changes,
      pictures: pictures);

  Wallpapers changing(WallpaperEvery every) => Wallpapers(
        currentId: every == WallpaperEvery.never
            ? currentId
            : currentId ?? pictures.firstOrNull?.id,
        every: every,
        // Only the server knows the couple's midnight.
        changes: every == this.every ? changes : const [],
        pictures: pictures,
      );

  Wallpapers withPictures(List<Wallpaper> pictures) => Wallpapers(
      currentId: currentId, every: every, changes: changes, pictures: pictures);

  Wallpapers ordered(List<int> ids) => withPictures([
        for (final id in ids) ?byId(id),
        for (final picture in pictures)
          if (!ids.contains(picture.id)) picture,
      ]);

  Wallpapers without(int id) {
    final following = id == currentId && pictures.length > 1
        ? _after(1)!.id
        : id == currentId
            ? null
            : currentId;
    return using(following).withPictures([
      for (final picture in pictures)
        if (picture.id != id) picture
    ]);
  }
}
