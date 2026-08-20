import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../domain/journal_entry.dart';

class JournalRepository {
  JournalRepository(this._dio);

  final Dio _dio;

  Future<JournalEntry> createEntry({
    required String text,
    String? mood,
    String? voiceUrl,
    List<String>? imageUrls,
  }) async {
    final response = await _dio.post(
      '/journal/entries',
      data: {
        'text': text,
        if (mood != null) 'mood': mood,
        if (voiceUrl != null) 'voice_url': voiceUrl,
        if (imageUrls != null) 'image_urls': imageUrls,
      },
    );
    return JournalEntry.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<JournalListResponse> listEntries({
    int page = 1,
    int perPage = 20,
    DateTime? from,
    DateTime? to,
  }) async {
    final queryParams = <String, dynamic>{
      'page': page,
      'per_page': perPage,
    };
    if (from != null) queryParams['from'] = from.toIso8601String();
    if (to != null) queryParams['to'] = to.toIso8601String();

    final response = await _dio.get(
      '/journal/entries',
      queryParameters: queryParams,
    );
    return JournalListResponse.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<JournalEntry> getEntry(int entryId) async {
    final response = await _dio.get('/journal/entries/$entryId');
    return JournalEntry.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<void> deleteEntry(int entryId) async {
    await _dio.delete('/journal/entries/$entryId');
  }

  Future<JournalStreak> getStreak() async {
    final response = await _dio.get('/journal/streak');
    return JournalStreak.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<Map<String, dynamic>> getMediaSign() async {
    final response = await _dio.post('/journal/media/sign');
    return Map<String, dynamic>.from(response.data as Map);
  }
}

final journalRepositoryProvider = Provider<JournalRepository>((ref) {
  return JournalRepository(ref.watch(apiClientProvider));
});
