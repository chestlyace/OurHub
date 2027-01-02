import 'package:dio/dio.dart';

import 'account_app.dart';

Map<String, Object?> pictureJson(int id,
        {String? ref, int? addedBy, int dim = 20}) =>
    {
      'id': id,
      'ref': ref ?? 'builtin:${const ['dusk', 'ocean', 'forest'][id % 3]}',
      'added_by': addedBy,
      'dim': dim,
      'min_dim': 40,
      'min_dim_light': 40,
      'focus_x': 0,
      'focus_y': 0,
    };

Map<String, Object?> galleryJson({
  List<Map<String, Object?>>? pictures,
  int? current,
  String every = 'never',
  List<DateTime> changes = const [],
}) =>
    {
      'current_id': current,
      'every': every,
      'changes': [for (final time in changes) time.toIso8601String()],
      'pictures': pictures ?? [for (var i = 1; i <= 3; i++) pictureJson(i)],
    };

extension WallpaperServer on AccountServer {
  /// Answers every request about wallpapers with [gallery].
  void hasGallery(Map<String, Object?> gallery) {
    for (final request in [
      'GET /wallpapers',
      'POST /wallpapers',
      'PATCH /wallpapers',
      'PUT /wallpapers/order',
      for (final picture in gallery['pictures']! as List)
        for (final method in ['PATCH', 'DELETE'])
          '$method /wallpapers/${(picture as Map)['id']}',
    ]) {
      answers[request] = (200, gallery);
    }
  }

  /// The changes that were sent, in order: the request and its body.
  List<List<Object?>> get wallpaperChanges => [
        for (final RequestOptions r in requests)
          if (r.path.startsWith('/wallpapers') && r.method != 'GET')
            ['${r.method} ${r.path}', r.data],
      ];
}
