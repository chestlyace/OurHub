# Voice Notes — Shared Journal

**Date:** 2026-08-21
**Status:** Approved

## Overview

Add voice note recording and playback to the Shared Journal. Users can record audio (hold-to-mic) in the new entry screen and play back partner voice notes inline in the feed, WhatsApp-style with waveform progress.

## Existing Plumbing

The `voice_url` field already flows end-to-end:
- DB column: `journal_entries.voice_url TEXT` (nullable)
- Server model: `CreateJournalEntryRequest.voice_url: Optional[str]`
- Dart model: `JournalEntry.voiceUrl: String?`
- Repository: `createEntry(voiceUrl:)` parameter

No server or DB changes needed.

## Recording UX

- **Hold-to-record mic button** in the bottom bar of `new_entry_screen.dart`
- Press and hold → recording starts
- Bottom bar transforms to show: waveform visualization + elapsed timer + "Release to send" hint
- Release → recording stops, audio file saved locally as `.m4a` (AAC)
- One voice note per entry — recording a new one replaces the previous
- Tap the mic icon (without holding) to cancel a recording in progress

## Upload Flow

1. Recording completes → local file path
2. Client calls `POST /journal/media/sign` → gets `cloud_name` + `upload_preset`
3. Client uploads audio to Cloudinary as `CloudinaryResourceType.Video` (their resource type for audio)
4. Receives `secureUrl`
5. `voice_url` passed in `createEntry()` body

## Playback UX (Journal Feed)

- **Inline WhatsApp-style player** inside the chat bubble
- Layout: play/pause button | waveform progress bar | duration text
- Waveform data extracted from audio file using `just_audio`'s `AudioPlayer`
- Tap play/pause button → toggles playback
- Drag on waveform → seeks to position
- Partner's voice note: accent color tint on waveform
- Self's voice note: primary color on waveform
- Only one voice note plays at a time (auto-pause others)

## Packages

| Package | Purpose |
|---------|---------|
| `record ^5.1.0` | Cross-platform audio recording (Android/iOS/macOS) |
| `just_audio ^0.9.42` | Audio playback + waveform data |

## Files to Create/Modify

### New files
- `lib/features/journal/presentation/widgets/voice_note_player.dart` — Inline player widget

### Modified files
- `pubspec.yaml` — Add `record` and `just_audio`
- `lib/features/journal/data/journal_repository.dart` — Add `uploadAudio()` method
- `lib/features/journal/presentation/new_entry_screen.dart` — Add mic button + recording state
- `lib/features/journal/presentation/widgets/journal_entry_card.dart` — Show voice note player when `voiceUrl` present

### Unchanged
- `server/journal/router.py` — No changes
- `server/models.py` — No changes
- `server/db/migrate.py` — No changes
- `lib/features/journal/domain/journal_entry.dart` — No changes (voiceUrl already exists)

## Testing

- `flutter analyze` — zero new errors
- `python -m pytest tests/test_journal.py -v` — 19 existing tests pass
- Manual test: record → upload → appear in feed → play with waveform
