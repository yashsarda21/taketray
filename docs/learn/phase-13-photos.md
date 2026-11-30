# Learning guide: Phase 13, photos in reels

This guide explains Phase 13. Until now a reel held only videos. Now a reel can hold photos too: you add them by hand with **Add photos**, they sit among the videos by the time they were taken, and when you send a reel to an editor the photos go with the videos. The phase does this without asking Android for any photo permission, because **Add photos** uses Android's own photo picker. It also moves the folder where TakeTray makes its temporary copies from `Movies/TakeTray/` to `Pictures/TakeTray/`, because Android only lets a photo live in a pictures folder, and it remembers the folder per edit so that an edit started before the update is not disturbed.

Every snippet is real code from this repository. You don't need to know Flutter or Android well to follow it; basic programming knowledge is enough.

## How to read this guide

- **Order.** The task sections follow the order the phase was built. A photo becomes a clip (Task 1); it can be added (Task 2), shown and counted (Task 3) and opened (Task 4); the phone decides the copy folder (Task 5); the copy folder is built, first in Kotlin (Task 6) and then in the app (Task 7); VN gets photos (Task 8); shares carry them (Task 9); CapCut gets its own split (Task 10); one task was not needed (Task 11); and the phone tests are written (Task 12). After them come the deep dives that several tasks share, and the closing summary.
- **Names you will meet.** `D-xx` is an entry in `docs/decisions.md`; this phase's are D-198 to D-210. `R13-n` is a ruling that filled a gap in the spec (the list is in each decision). The spec is `docs/superpowers/specs/2026-11-28-phase-13-photos-design.md`.
- **Commands.** Run them from the repository root, through the wrappers in `tool/`. A test in the app runs with `cd app && ../tool/flutter test <file>`; a test of the Android side with `cd app && ../tool/test_android --tests '<class>'`.
- **Five words.**
  - A **photo clip** is a clip whose type starts with `image/`.
  - The **picker** is Android's photo picker, the screen the system shows when an app asks for photos or videos, with no permission needed.
  - A **still** is a photo shown full size in the viewer, as one decoded picture.
  - A **copy root** is `Movies` or `Pictures`, the folder under which `TakeTray/<reel>/` holds the temporary copies of an edit.
  - A **session** is the record that a reel is being edited in an editor (Phase 8).
- **Every task section has the same shape:** **what we built**, **why TakeTray needs it**, **key ideas** (with short snippets of real code), **where it lives**, **try it yourself** and **decisions**.
- **Test-driven.** Every task wrote its edge-case tests first and saw them fail ("red"), then wrote the code, then broke the code on purpose to see that a test noticed (a "mutation check"). The "try it yourself" parts name some of those mutants.
- **The phone comes before the plan.** One task (Task 5) is not code: it is a set of experiments on the owner's S24 whose answers decided what the rest of the phase builds.

## Contents

1. [Task 1: A photo is a clip](#task-1-a-photo-is-a-clip)
2. [Task 2: Add photos](#task-2-add-photos)
3. [Task 3: How a photo shows and counts](#task-3-how-a-photo-shows-and-counts)
4. [Task 4: The viewer's photo page](#task-4-the-viewers-photo-page)
5. [Task 5: The S24 spikes](#task-5-the-s24-spikes)
6. [Task 6: The copy root, in Kotlin](#task-6-the-copy-root-in-kotlin)
7. [Task 7: The copy root, in the app](#task-7-the-copy-root-in-the-app)
8. [Task 8: VN with photos](#task-8-vn-with-photos)
9. [Task 9: Shares that carry photos](#task-9-shares-that-carry-photos)
10. [Task 10: CapCut, videos by the share and photos as copies](#task-10-capcut-videos-by-the-share-and-photos-as-copies)
11. [Task 11: HEIC conversion, not built](#task-11-heic-conversion-not-built)
12. [Task 12: The Patrol photo flows](#task-12-the-patrol-photo-flows)
13. [A photo is a clip](#a-photo-is-a-clip)
14. [A picker that needs no permission](#a-picker-that-needs-no-permission)
15. [Decoding a still natively, at screen size](#decoding-a-still-natively-at-screen-size)
16. [Recording where copies go, per session](#recording-where-copies-go-per-session)
17. [Proving it on the phone first](#proving-it-on-the-phone-first)
18. [What the phase leaves you with](#what-the-phase-leaves-you-with)

## Task 1: A photo is a clip

### What we built

The rule for "is this clip a photo?", and the building of a clip from a picked photo. A photo is not a new kind of thing in the database: it is a row of the `clips` table whose `mimeType` starts with `image/`, whose length is 0, and whose address is the picker's address. `Clip.isPhoto` and `ClipRef.isPhoto` answer the question, and `newClipFromPickedPhoto` builds the row.

### Why TakeTray needs it

Everything a clip needs already works for a clip row: its place in a reel, its order by shooting time, Undo, the check that it still exists, backup and export, and copying it for an editor. If a photo had its own table, every one of those paths would have to be written twice, and every screen would have to merge two lists.

### Key ideas

**1. One test for "is a photo", for the whole phase.** Every later task asks `isPhoto` and never looks at the text of the type:

```dart
bool isPhotoMimeType(String mimeType) =>
    mimeType.toLowerCase().startsWith('image/');
```

`IMAGE/PNG` counts; `video/mp4`, `video/*`, an empty type and a near miss like `imagex/y` do not.

**2. A pick is always a photo.** The picker was asked for images only. So when the phone reports no type, or a type that is not an image, TakeTray stores `image/*` instead of trusting it:

```dart
String photoMimeTypeOf(String? reported) =>
    reported != null && isPhotoMimeType(reported)
    ? reported
    : defaultPhotoMimeType;
```

**3. When was it taken?** A photo from the gallery has a date taken, usually. If it is missing or impossible (before 1970, or more than a day in the future), TakeTray tries the last-modified date, and if that fails too it uses the time of the add. Both dates are in milliseconds:

```dart
for (final ms in [p.dateTakenMs, p.dateModifiedMs]) {
  if (ms != null && ms >= 0 && ms <= latestMs) {
    return DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  }
}
return nowUtc;
```

**4. Characterization tests.** Many "photos work already" claims are proved by tests that passed *before* any code was written: adding by hand gives no To tag row, removing a photo from its only reel deletes it and never lists it in To tag, Move and Undo carry it, a photo that no longer opens is flagged missing, its grant is held, and a backup with a photo round-trips. The backup format stays version 1, because nothing about a clip row changed.

### Where it lives

- `app/lib/domain/rules/photo_clip.dart` (`isPhotoMimeType`, `photoMimeTypeOf`, `pickedPhotoShotAt`), `app/lib/domain/rules/media_clip.dart` (`newClipFromPickedPhoto`).
- `app/lib/domain/models/{clip,clip_ref,media}.dart`.
- `app/test/domain/rules/photo_clip_test.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/domain/rules/photo_clip_test.dart
```

Then break it: remove `toLowerCase()` from `isPhotoMimeType`. A test about `IMAGE/PNG` fails. Or make `pickedPhotoShotAt` try the modified date first: the "taken date wins" test fails.

### Decisions

- D-198 (extends D-57 and D-113; ruling R13-3).

## Task 2: Add photos

### What we built

A button in the reel page's top bar, right after **Add videos**, that opens Android's photo picker for images. The photos you pick join the reel; a message says "3 photos added to {reel}" with **Undo**, and picking the same photos again says "Already added". On the Android side, `pickPhotos()` opens the same picker slot as `pickVideos()` with the type `image/*`, and reads two more facts for a photo: its last-modified date and its orientation.

### Why TakeTray needs it

The owner asked to add photos by hand rather than to let TakeTray find them. That is the one way to have photos with **no permission**: the system picker lists the photos, the person chooses, and the app is handed only those. The spec lists a photo permission as an anti-goal.

### Key ideas

**1. The type of an add can't be To tag.** `AddVideosService.addPhotos` takes a reel id, not an "add target" that could also be To tag. A caller therefore *cannot* send a photo to To tag; it is a fact of the signature, not a rule that each caller must remember.

**2. One picker slot.** Videos and photos share one waiting slot and one request code in Kotlin. A second pick of either kind while one is open fails with `busy`, so a fast double tap, or one tap on each button, opens one picker.

**3. A portrait photo is stored as portrait.** Phones store many photos sideways with a note ("orientation 90"). TakeTray swaps width and height for an orientation of 90 or 270, so the tile can tell portrait from landscape. 0 and 180 do not swap. Only photo picks do this, so videos are unchanged.

**4. Undo takes back exactly what the add did.** A photo that was already in the reel before the add stays when you tap Undo.

**5. A test that fails if the app ever asks for photos.** Two Robolectric tests read the merged manifest: the media permissions must be exactly the video flow's three, and `READ_MEDIA_IMAGES` must never be declared. Each was proved by a mutant that adds the permission.


**6. TakeTray's own copies are skipped (added after the final review).** While an edit is open, its photo copies sit in `Pictures/TakeTray/<folder>/`, and Android's photo picker lists them right beside the originals. The picker does not say which folder a photo is in, so `addPhotos` asks the database instead: a photo with exactly the name and size of a copy TakeTray recorded for any edit is a copy, and it is skipped with its own line ("1 photo was skipped: it's a TakeTray copy."). Without this, a copy picked by mistake would become a clip, and Done editing would delete the file under it. Videos are not filtered (D-210 point 9).
### Where it lives

- `app/pigeons/media_api.dart`, `app/android/.../media/{PickedVideos,MediaHostApiImpl}.kt`.
- `app/lib/data/media/add_videos_service.dart` (`addPhotos`), `app/lib/features/add_videos/views/add_photos.dart`, `app/lib/features/reels/views/reel_detail_screen.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/data/media/add_videos_service_test.dart test/features/add_videos/views/add_photos_test.dart
cd app && ../tool/test_android --tests 'app.taketray.ManifestTest'
```

Then break it: make Undo remove every photo of the reel. The test "Undo removes exactly the photos this add brought in" fails.

### Decisions

- D-199 (extends D-111, D-112, D-113; rulings R13-3 and R13-11).

## Task 3: How a photo shows and counts

### What we built

Everywhere a clip is drawn, a photo looks like a photo: its tile shows a small photo symbol where a video shows its length, TalkBack says "Clip, {time}, Photo", and the counts say photos apart from videos. The reel's header reads "8 videos · 2 photos · 2:10", the Home card "8 clips · 2 photos · 2:10", and a reel of photos only says "2 photos" with no length. The editor sheet title ("Edit all 8 clips and 2 photos in…") and the dock's Edit button follow. A reel with no photos reads word for word as before.

### Why TakeTray needs it

A photo has no length, so a tile with "0:00" or an empty corner would look broken. And "clips" has always meant videos; saying "10 clips" for 8 videos and 2 photos would make the length ("2:10") look wrong.

### Key ideas

**1. "Clips" counts the videos.** One helper builds every mixed count, so the rule lives in one place:

```dart
String clipsAndPhotosText(
  AppLocalizations l10n, {
  required int videos,
  required int photos,
}) {
  if (photos == 0) return l10n.reelCardClips(videos);
  if (videos == 0) return l10n.photoCount(photos);
  return l10n.clipsAndPhotos(
    l10n.reelCardClips(videos),
    l10n.photoCount(photos),
  );
}
```

With no photos it is exactly the old string, so a video-only reel cannot change.

**2. A tile that cannot be given both.** `TtClipTile` has a `photo` flag, and a constructor `assert` says a photo has no length text: `assert(!photo || durationText == null, 'a photo has no length')`. The symbol sits where the length does, over the same dark fade, so it is as readable as the length; it hides when the tile is chosen, as the length does.

**3. New strings, not changed ones.** Every video string stays as it was. The photo words are new strings (`clipKindPhoto`, `photoCount`, `reelMetaWithPhotos`, and the rest), and the code picks one only when a photo is present. That keeps the anti-goal "videos unchanged" checkable.

**4. The database counts photos.** The summary query adds `SUM(CASE WHEN c.mime_type LIKE 'image/%' THEN 1 ELSE 0 END)`; SQLite's `LIKE` ignores ASCII case, as `isPhoto` does.

**5. A photo is never the Shooting mode backdrop.** The card behind Shooting mode picks a clip's picture; it now never picks a photo. A photo can still be a reel's cover on Home.

### Where it lives

- `packages/taketray_ui/lib/src/components/clip_tile.dart`, `.../theme/tt_metrics.dart`.
- `app/lib/features/clips/widgets/media_counts.dart`, `app/lib/domain/models/reel_summary.dart`, `app/lib/data/repositories/reels_repository.dart`.
- `app/lib/features/reels/views/{reel_detail_screen,reels_screen,reel_choosing_dock}.dart`, `app/lib/features/editors/views/editor_sheet.dart`, `app/lib/l10n/app_en.arb`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/clips/widgets/media_counts_test.dart test/features/reels/views/reel_detail_screen_test.dart
cd packages/taketray_ui && ../../tool/flutter test test/components/clip_tile_test.dart
```

Then break it: pass `durationText: length` for a photo. The tile's assert fires.

### Decisions

- D-200 (amends D-76, D-87, D-189, D-191, D-194; rulings R13-1, R13-2 and R13-5).

## Task 4: The viewer's photo page

### What we built

When the viewer's page holds a photo, it shows the picture whole on black, with no play mark, no mute switch and no scrubber. While the picture is decoded, the clip's thumbnail shows in its place. A photo that cannot be shown says "This photo can't be shown" and offers **Remove from reel**. Swiping from a photo to a video plays the video, and back pauses it.

### Why TakeTray needs it

A photo is not played, so the viewer's video player must never be created for it. And the viewer should show the photo at a sharp size without holding a 50-megapixel picture in memory.

### Key ideas

**1. The decode is Android's.** `photoStill(uri, maxSidePx)` returns JPEG bytes of the photo, at the screen's size. The next deep dive, "Decoding a still natively, at screen size", explains it.

**2. The page picks its stage.** A page whose clip `isPhoto` is a `_PhotoStage`; any other is the video stage. The player provider is never read for a photo, and the page change pauses and resumes only through the address of a video, which a photo does not have. A test pins that only one player is ever alive when you swipe video, photo, video.

**3. A provider that does not retry.** `photoStillProvider` auto-disposes with its page and is declared with `retry: noRetry`. Riverpod retries failed providers by default; for a photo that cannot be decoded that would try again and again.

**4. Letting go.** When a photo page goes, it evicts its picture from Flutter's image cache, so paging through a reel of photos keeps only the page you are on decoded.

**5. A mutant that survived, and why that is fine.** The brief's mutation, "resume the video player on a photo's page change", changes nothing a test can see, because the player helpers only look at players that already exist and a photo's address never has one. The same rule is held by stronger mutants that are killed (a photo page reading its own player).

### Where it lives

- `app/pigeons/media_api.dart`, `app/android/.../media/PhotoStills.kt`, `app/lib/platform/media_bridge.dart`.
- `app/lib/features/reels/view_models/clip_viewer_controller.dart`, `app/lib/features/reels/views/clip_viewer_screen.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/features/reels/views/clip_viewer_screen_test.dart
cd app && ../tool/test_android --tests 'app.taketray.media.PhotoStillsTest'
```

Then break it: fit the still with `BoxFit.cover` instead of `contain`. "The still fitted whole" fails.

### Decisions

- D-201 (amends D-89; ruling R13-4).

## Task 5: The S24 spikes

### What we built

Nothing that ships. Task 5 is four experiments on the owner's S24, run with a throwaway build on a branch that was never pushed. Their answers are in D-202, and they decided Tasks 6 to 11.

### Why TakeTray needs it

The spec's biggest unknowns could only be answered by the phone. Does the picker's address last? Can TakeTray write photos and videos into `Pictures/TakeTray/`, and does VN list them? Which editors take photos in a share? Do the editors' own pickers show a `Pictures` album? A wrong guess would have meant rebuilding half the phase.

### Key ideas

**1. Four questions, four answers.**
- *Spike 1, the picker grants:* pass. The same photo picked twice gives the same address, and photos, thumbnails and stills survive a force-stop and a reboot.
- *Spike 2, `Pictures` and VN:* pass. Every insert under `Pictures/TakeTray/<folder>/` worked, and VN showed one album with the items in name order and imported all three, the HEIC photo too.
- *Spike 3, shares:* CapCut fails a mixed share (it drops the photos) but takes photos alone; Instagram Edits takes the mixed share.
- *Spike 4, the album pickers:* CapCut's add-media picker lists the `Pictures` album.

**2. The answers set the plan.** The copy root is `pictures` for every new edit, with no need for the `DCIM` fallback. CapCut gets its own task (Task 10). Edits and Other app… get one mixed share. And HEIC conversion (Task 11) is not built.

**3. A stop rule written before the run.** If Spike 1 had failed there was no fallback in the spec, so the ruling was: stop and ask the owner. Deciding that in advance keeps a spike from quietly turning into a design.

### Where it lives

- The answers: `docs/decisions.md`, D-202. The throwaway code was deleted with its branch.

### Try it yourself

Read D-202, then find, in Tasks 6 to 11 below, the line each answer changed.

### Decisions

- D-202 (ruling R13-7).

## Task 6: The copy root, in Kotlin

### What we built

The native side of the copy folder learned about two roots. A copy folder is now `Movies/TakeTray/<name>/` or `Pictures/TakeTray/<name>/`; a photo copy is inserted into the Images collection and a video copy into the Video collection; and every native message that names a folder now also names its root.

### Why TakeTray needs it

Android only lets an image live in a pictures-type folder, and the spikes chose `Pictures`. But TakeTray deletes copies on its own, so the safety rule of D-121 (it only ever deletes files it made, in its own folder) has to hold for both roots, and a copy under one root must never be mistaken for one under the other.

### Key ideas

**1. The root is a value that crosses the bridge.** `CopyRoot { movies, pictures }` exists in Dart and in Kotlin. The messages carry it with the folder name, and Kotlin never probes both roots for one file. A ref, a delete or an "existing copy" is resolved under one root only.

**2. The guard matches the whole path, per root.** A file is "in a folder" only when its whole RELATIVE_PATH equals `<root>/TakeTray/<folder>/`, ignoring ASCII case only. A Kelvin sign or a dotless i is a different folder, and `Pictures/TakeTray Test/`, `DCIM/TakeTray/`, a deeper folder or the other root's folder of the same name never match.

**3. Two collections, never `Files`.** A Pictures folder is read through the Video and Images collections, each row remembering which it came from. Android's delete-consent dialog needs the item URI of each type; `MediaStore.Files` would give an address the dialog does not take for photos. A Movies folder keeps reading only the Video collection, so every Movies call makes exactly the queries it made before.

**4. Defaults keep old tests honest.** On the Dart side `CopyRequest.root` defaults to Movies. Every test that builds one without a root is a Movies test, as all copies were before this phase, and about 24 test files kept compiling.

### Where it lives

- `app/lib/domain/models/copy_root.dart`, `app/pigeons/{copy_api,editors_api}.dart`, `app/lib/platform/{copy_bridge,editors_bridge}.dart`.
- `app/android/.../editors/{CopyFolderPath,CopyFolder,CopyStore,CopyEngine,CopyJob}.kt`.

### Try it yourself

```sh
cd app && ../tool/test_android --tests 'app.taketray.editors.CopyFolderTest'
```

Then break it: make `isInFolder` ignore the root. "A Movies ref never deletes a Pictures row" fails (expected nothing, got two rows).

### Decisions

- D-203 (amends D-121 and D-122; ruling R13-6).

## Task 7: The copy root, in the app

### What we built

Schema version 3 adds one column to the editing session: which root its copies are in. A new edit starts in Pictures; an edit from before the update reads Movies and keeps using it. Every step that touches copies (the check before a plan, the plan, Done editing, the clean-up, deleting a reel) reads the session's root. Every string that named `Movies/TakeTray` now takes the root, and the storage screen lists the folders of both roots.

### Why TakeTray needs it

The spec says one edit never spans two albums, and that a user who has an edit open when the app updates must not have it changed under them. So the root is a fact of the session, not a setting of the app.

### Key ideas

**1. The migration is one line.** `copy_root` is added with the default `'movies'`, so every older session reads Movies, which is where its copies are:

```dart
static Future<void> _from2To3(Migrator m, Schema3 schema) async {
  await m.addColumn(schema.vnSessions, schema.vnSessions.copyRoot);
}
```

It runs in the same transaction as the other migration steps (D-120).

**2. A photo cannot go to Movies.** Android refuses an image in the Images collection under Movies. The rule lives in one place, and every path asks it:

```dart
bool get acceptsPhotos => this != CopyRoot.movies;
```

An old edit therefore copies its videos only, and it says so (Task 8).

**3. The plan keeps its own root.** A saved copy plan stores the root, and a plan from before the update (no key) is read as Movies. A job whose session is gone, for example after the reel was deleted during a copy, is still found under the right root.

**4. Strings say the folder they mean.** `vnStep2Body` and the others take `{root}`, filled with `root.dir`; `copyFolderPath(root, folder)` writes `Pictures/TakeTray/Goa`. A test reads every message and fails if one still names `Movies`, so a stale string cannot hide.

**5. The storage screen groups by root and name.** Folders that no session records are listed with "In {root} › TakeTray", and a delete asks Android's consent dialog for that root's files only.

### Where it lives

- `app/lib/data/database/{tables,app_database}.dart` and `app/drift_schemas/taketray/drift_schema_v3.json`.
- `app/lib/domain/models/{copy_root,edit_session,copy_job_plan}.dart`, `app/lib/data/editors/edit_session_service.dart`.
- `app/lib/features/editors/views/{copy_space_screen,copy_progress_screen,copy_ready_screen,copies_storage_screen}.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/drift/taketray/migration_test.dart test/data/editors/edit_session_service_test.dart test/l10n/copy_root_strings_test.dart
```

Then break it: start new sessions with `CopyRoot.movies`. The test "a new VN copy starts a Pictures session" fails. Or read a plan with no root as Pictures: "a saved plan with no root resumes into Movies" fails.

### Decisions

- D-204 (amends D-120, D-123, D-127, D-128, D-129, D-130; ruling R13-15).

## Task 8: VN with photos

### What we built

VN's edit now copies photos with the videos, all in shooting order, into one folder. Photo copies get a sensible extension (`.heic` stays `.heic`, a type with no extension falls back to `.jpg`). The copy counts say "Copy 3 clips and 2 photos". An old edit that cannot take photos says "Photos can't join this edit" and how to include them. And TakeTray's own copy folders are kept out of the scans.

### Why TakeTray needs it

VN lists a folder by file name, so the names must sort in the order the clips were shot. A photo and a video shot in the same second would share a name stem, so the later one now takes `_2`, whatever its extension. And because copies now also live under `Pictures`, TakeTray's own scans would find them and turn temporary copies into new clips (the exact problem Phase 8 fixed for Movies).

### Key ideas

**1. Names that sort in shooting order.** When a photo and another clip share a second, the later one takes `_2`, then `_3`. A stem used by any clip with any extension is taken for a photo, and the rule also holds against the names already in the folder, so a photo added later next to a video that is already copied gets `_2`. Two videos keep the old rule, so a reel with no photos gets the same names.

**2. Copy folders stay out of the clips.** One rule says a folder is TakeTray's own copy folder:

```dart
bool isOwnCopyFolder(String relativePath) {
  final segments = _segments(relativePath);
  return segments.length >= 2 &&
      _copyRootDirs.contains(_lower(segments[0])) &&
      _lower(segments[1]) == 'taketray';
}
```

Whole segments, A to Z case ignored. `Movies/TakeTray Test` and `Pictures/TakeTray Test` stay (the Patrol tests watch them), and `DCIM/TakeTray` is not a copy root.

**3. A stored watched folder is skipped, not deleted.** One saved before this phase, or brought in by an import, stays in Settings, where the user can switch it off. The scans, the earlier-videos count and the native counter go through `scannableFolders`, which drops it.

**4. Old edits say why.** `planCopy` counts the photos it had to leave out (`leftOutPhotos`), and the screens use the count to show the warning or the "Nothing to copy" words.

### Where it lives

- `app/lib/domain/rules/{copy_file_names,chat_folders,browse_folders}.dart`.
- `app/lib/data/editors/edit_session_service.dart`, `app/lib/data/media/media_scanner.dart`, `app/lib/data/background/background_sync.dart`.
- `app/lib/features/editors/views/{copy_space_screen,copy_progress_screen}.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/domain/rules/copy_file_names_test.dart test/domain/rules/chat_folders_test.dart test/data/media/media_scanner_test.dart
```

Then break it: make `isOwnCopyFolder` check `movies` only. The `Pictures/TakeTray` tests fail. Or apply the same-second rule to two videos: the test "two videos in the same second keep D-119's rule" fails.

### Decisions

- D-205 (amends D-119, D-130, D-149; rulings R13-1, R13-8, R13-10 and R13-15).

## Task 9: Shares that carry photos

### What we built

When you send clips to CapCut, Instagram Edits or Other app…, the share's type now follows what goes: `video/*` for videos only (exactly as before), `image/*` for photos only, `*/*` for both. A photo is read only from its picker address. The Sent snack counts photos: "Sent 2 clips and 1 photo to Instagram Edits".

### Why TakeTray needs it

Android chooses which apps can receive a share by its type. A share that says `video/*` over a photo would hide an editor's photo handling or break it. And a photo with no picker address would be read as a video address, which is the wrong collection, so that one thing is never guessed.

### Key ideas

**1. The type is worked out last.** In Kotlin, after the clips with no address are left out:

```kotlin
fun typeOf(clips: List<ShareClipMsg>): String {
    val photos = clips.count(::isPhoto)
    return when (photos) {
        0 -> TYPE
        clips.size -> PHOTO_TYPE
        else -> MIXED_TYPE
    }
}
```

So a video share with one address-less photo stays `video/*`.

**2. A photo with no address is left out, never a video.** `uriOf` returns null for a photo that has only a volume and an id. The log line says how many of the left-out clips were photos, counts only (D-10).

**3. The outcome knows the photos.** `SendOutcome.sentPhotos` is how many of the items sent are photos, and it is part of equality. A test shows a sibling mutant survives (leaving it out of `hashCode` is legal, because equal outcomes still hash alike), and the report says so rather than inventing a test.

**4. A seam for Task 10.** For CapCut with both kinds, the service calls one protected method, `sendMixedToCapCut`. Task 9 made it send the same mixed share; Task 10 replaced its body. A test pins that the seam is taken for CapCut with both kinds and for nothing else.

### Where it lives

- `app/pigeons/editors_api.dart`, `app/android/.../editors/ShareIntents.kt`, `app/lib/platform/editors_bridge.dart`.
- `app/lib/data/editors/edit_session_service.dart`, `app/lib/features/editors/views/editor_sheet.dart`.

### Try it yourself

```sh
cd app && ../tool/test_android --tests 'app.taketray.editors.ShareIntentsTest'
cd app && ../tool/flutter test test/data/editors/edit_session_service_test.dart
```

Then break it: make `typeOf` ignore photos. The tests for `*/*` and `image/*` fail.

### Decisions

- D-206 (amends D-121 and D-126; rulings R13-1 and R13-9).

## Task 10: CapCut, videos by the share and photos as copies

### What we built

The spikes showed CapCut drops photos from a mixed share, but its own picker lists the `Pictures/TakeTray/<reel>/` album. So when you send videos and photos to CapCut, the videos go by the share, as always, and in the same tap the photos are copied into the session's folder. The Sent snack says where to add them from: "Sent 8 clips to CapCut. Add the 2 photos from Pictures › TakeTray". A reel of photos only goes as one `image/*` share, since CapCut takes that.

### Why TakeTray needs it

It keeps the hand-off to one tap with no second share sheet (a second share would open a second CapCut project), and the photos still reach the project through the album that Phase 8's add-later path already built.

### Key ideas

**1. It is the add-later path.** The photo copy is an ordinary CapCut add-later job (D-129): the same plan, the same progress screen, "Ready to add in CapCut", and Done editing deletes the copies. Nothing new was built for showing it.

**2. No deadlock.** The send runs on the service's serial queue, and so do `planCopy` and `startCopy`. Calling them from inside the send would wait forever for the send's own step. So the send calls their unqueued bodies, which also makes the share and the copy one step that nothing can slip into. A test with a 5-second timeout fails, instead of hanging, if a queued call is put back.

**3. When the copy fails, the videos stay sent.** CapCut already has the videos, so a copy that cannot happen (no room, another copy in the way, an error) is logged by type and the snack says "Couldn't copy the photos. Add them from the reel later." The session stays, and the photos are "New since you started editing" with **Add to your CapCut project**.

**4. Only the videos count as sent.** `sentCount` is the videos and `sentPhotos` is 0, because CapCut did not get the photos by the share. The photos are "In your edit" through their copy rows. Recording them as sent would make a photo whose copy failed look as if it were in the edit.

**5. The old edit.** A CapCut edit started under Movies cannot take photo copies, so the videos are shared and the snack says why.

### Where it lives

- `app/lib/domain/models/editor_app.dart` (`takesMixedShares`), `app/lib/data/editors/edit_session_service.dart`, `app/lib/features/editors/views/editor_sheet.dart`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/data/editors/edit_session_service_test.dart test/features/editors/editor_sheet_test.dart
```

Then break it: share the photos too. "A refusing editor: the videos shared, the photos copied" fails. Or put a queued `planCopy` back inside the send: the "no deadlock" test fails with a `TimeoutException`.

### Decisions

- D-207 (amends D-129 and D-206; rulings R13-1, R13-14 and R13-15).

## Task 11: HEIC conversion, not built

Task 11 was a conditional task: if an editor refused HEIC photos, convert them to JPEG for sharing and copying. The spikes (D-202) showed VN, CapCut (with photos alone) and Instagram Edits all take HEIC photos as they are, so every photo copy and share stays byte for byte. The task keeps its decision number as a one-line entry, "Not built", so the numbers stay in order (D-208). If an editor ever stops taking HEIC, the way back is written in `docs/later.md`.

## Task 12: The Patrol photo flows

### What we built

Six on-device flows for the S24, written without a phone: a photo among videos (tile, header, viewer, swipes); a VN copy with a photo; CapCut with a video and a photo (the split); Instagram Edits and Other app… with a photo (the mixed share); and Remove with Undo, then Move to a second reel. Test photos live in `Pictures/TakeTray Test/`, made by the test itself, with a guard that refuses to delete anything else.

### Why TakeTray needs it

The phone is used rarely, with the owner, so everything that can be checked without it is checked first. Then a failing run on the S24 points at real device behaviour (the provider, the editors' pickers, ExoPlayer), not at a typo or a wrong folder.

### Key ideas

**1. The test makes its own photos.** Android's photo picker lists the owner's own photos, so no flow opens it. Each flow adds a photo to its reel as a picker clip with the test photo's own address, through the same builder the app uses. What **Add photos** itself does is proved by widget tests and the hand check.

**2. The guard.** The debug channel accepts the three test folders (`Movies/TakeTray Test/`, `Pictures/TakeTray Test/` and TakeTray Dev's own copy folders under `<root>/TakeTray/`) for rows this app owns, and refuses `Pictures/TakeTray/` itself and any sub-folder of the test folder.

**3. Pausing is checked against a looping player.** The test video is 2 seconds long and would end by itself, so the flow sets it to loop. A video that is not playing after the swipe back was then paused by the app, not ended.

**4. Tests that read the test's source.** `photo_flows_source_test.dart` pins what a phone run could only get wrong later: Pictures for every folder read, the share types, the CapCut split, no fixed pumps, and a tear-down that runs on failure. One mutant first survived (a flow reading Movies), so the test was added.

### Where it lives

- `app/patrol_test/photos_test.dart`, `app/patrol_test/support/{test_media,photo_finders}.dart`, `app/patrol_test/editors_test.dart`.
- `app/android/app/src/debug/kotlin/app/taketray/{TestMedia,TestMediaHandler}.kt`.

### Try it yourself

```sh
cd app && ../tool/flutter test test/patrol_support
cd app && ../tool/test_android --tests 'app.taketray.TestMediaGuardTest'
```

Then break it: let the guard accept `Pictures/TakeTray/`. "Pictures slash TakeTray is refused" fails. The flows themselves need the phone: `docs/dev-setup.md` ("Running `photos_test.dart`").

### Decisions

- D-209 (amends D-197, D-77, D-203).

## A photo is a clip

The most important choice of the phase is the one that cost the least: Task 1 decided a photo is a row of the same table as a video. This is what made everything else small.

```dart
bool get isPhoto => isPhotoMimeType(mimeType);
```

That getter is on `Clip` and `ClipRef`. Once it exists, the question for each place a clip is used is not "how do I store a photo" but "does this place have to treat a photo differently?". For most places the answer was no, and a test proved it:

- **Ordering, reels, Undo, Move, Remove:** unchanged. A photo is added to a reel by hand, so it has no To tag row, and removing it from its only reel deletes it.
- **The missing check and grants:** a photo whose address no longer opens is flagged missing, as a video is.
- **Backup:** a photo is a clip row, so it exports and imports with no format change.

The places that *did* have to treat a photo differently are the ones the other tasks changed, and each asks `isPhoto` and nothing else: the tile and the counts (Task 3), the viewer (Task 4), the Shooting mode backdrop (Task 3), the copy name and the copy folder (Tasks 6 and 8), and the share (Task 9). A search for `isPhoto` lists exactly the places where photos are special, which is a map of the phase.

The cost of this choice is that a photo has a few fields it does not need (a length of 0), and that a rule such as "never in To tag" has to be kept by every path that could put a clip there. Task 2 solved it with a signature (`addPhotos` takes a reel, not a target), and the characterization tests of Task 1 hold the rest.

## A picker that needs no permission

Android has two ways for an app to get a person's photos. One is a permission (`READ_MEDIA_IMAGES`): the app can then list every photo on the phone. The other is the **photo picker**: the app asks the system to show a chooser, the person picks, and the app is handed the chosen photos and nothing else.

TakeTray's Shooting mode needs the first way for videos, because it has to *notice* new videos on its own. Photos have no such need: the owner chose to add them by hand. So photos use the second way, and the app never declares `READ_MEDIA_IMAGES` (nor any other photo permission). The spec makes this an anti-goal, and two things keep it true:

- A Robolectric test reads the merged manifest and fails if any media permission other than the video flow's three is present.
- `tool/check_release_permissions` builds the release APK and checks its permission list. It must end `RELEASE PERMISSIONS OK` with the list unchanged from before the phase, and the controller runs it after the last task.

There is a price. Because TakeTray holds no photo permission, Android shows it only the photos it is *given*, and only the image rows TakeTray itself made. TakeTray can see, list and delete its own photo copies, but not photo copies left by an earlier install or by the other build (Dev against release). `docs/later.md` records this ("Photo copies TakeTray did not make"): the user can delete those in Gallery.

A picked photo's address is a content address that the system lets TakeTray keep reading (a persistable grant). Spike 1 proved on the S24 that the address is the same each time the same photo is picked ("Already added") and survives a force-stop and a reboot. The check "does it still open?" then works for a photo exactly as for a picked video: a deleted photo becomes a grey "Missing from phone" tile.

## Decoding a still natively, at screen size

A phone camera's photo can be 50 or 200 megapixels. Flutter can draw an image from bytes, but handing it the whole file would send several megabytes across the channel for each page, and the work of reading every image type (JPEG, HEIC, PNG, WebP) and applying the camera's orientation would be Flutter's codec's to get right. With no new package allowed, TakeTray asks Android.

Android's `ImageDecoder` reads every type the phone knows, applies the orientation, and can be told the size to decode at *before* it decodes a pixel. So a 50 MP photo is never held at full size:

```kotlin
fun targetSize(width: Int, height: Int, maxSide: Int): Size {
    val longer = max(width, height)
    if (longer <= maxSide) return Size(width, height)
    val factor = maxSide.toDouble() / longer
    return Size(
        (width * factor).roundToInt().coerceIn(1, maxSide),
        (height * factor).roundToInt().coerceIn(1, maxSide),
    )
}
```

Three small rules in that function each have a test. A picture that is already small is **never scaled up**. The shape is **kept** (8160 × 6120 at 2340 is 2340 × 1755). And each side is **at least 1**, so a panorama of 10000 × 1 at 100 is 100 × 1, not 100 × 0.

Dart asks for the screen's *longest* side in pixels, so a still is as sharp as the screen in either orientation and no bigger. A test with an 800 × 400 screen at 3× pins this: using the height would have made a landscape phone's still soft.

The bytes come back as a JPEG at quality 90 (higher than a thumbnail's 85, because it is shown full screen). The answer is null, not an error, for the expected failures: an address that is not a content address, a photo that is gone, bytes that are not a picture, a lost grant. Dart then shows "This photo can't be shown". An unexpected exception reaches Dart as `native-error` with only the class name, never the address (D-10).

While the still decodes, the viewer shows the clip's thumbnail at the same fit, and a test checks the thumbnail stays until Flutter has drawn the still's first frame, so there is no black gap in between.

## Recording where copies go, per session

Phase 8 copies clips into `Movies/TakeTray/<reel>/` for VN (and, for add-later, CapCut and Edits). The spikes chose `Pictures/TakeTray/<reel>/` for every new copy, because photos cannot live under Movies. That is a one-line change for a new app and a trap for an updated one: a user may have an edit open, with copies in Movies, when the app updates.

The design answer is to record the root **per session** instead of choosing one for the whole app:

- **A new session** starts with the new root, Pictures.
- **Every later step of that session** reads the session's own root. It never looks in both places.
- **A session from before the update** reads Movies, because the migration's default is `'movies'` and that is where its copies are. It keeps adding to Movies and ends there.

The migration is the whole of the database change:

```dart
static Future<void> _from2To3(Migrator m, Schema3 schema) async {
  await m.addColumn(schema.vnSessions, schema.vnSessions.copyRoot);
}
```

The rest is making sure nobody forgets. The root crosses the bridge with every folder name, so Kotlin cannot resolve a ref under the wrong root. A saved copy plan carries its own root and reads a missing one as Movies, so a plan saved before the update still resumes in the right place. A test reads every message in `app_en.arb` and fails if one still says `Movies`, so a screen cannot tell a Pictures user a Movies path.

An old session cannot take photos, because Android refuses an image under Movies. That is one rule, `CopyRoot.acceptsPhotos`, and one set of words: an old VN edit says "Photos can't join this edit" and an old CapCut edit says the same in its snack, both with the advice to tap **Done editing** and start the edit again. Moving an old edit's copies to Pictures was rejected as risky for a rare case, since the copies are already in the user's project.

The storage screen follows the same idea. Its folders are grouped by root and name, a folder is "busy" under its own root only, and "In Movies › TakeTray" or "In Pictures › TakeTray" tells which one a row is.

## Proving it on the phone first

Four of the phase's decisions rest on facts about other people's apps (VN, CapCut, Instagram Edits) and about the S24's media library, and no unit test can know them. So before building anything that depended on them, Task 5 ran experiments on the phone. Spike code was thrown away; only the answers were kept (D-202).

What the spikes chose:

| Question | Answer | What it decided |
|---|---|---|
| Does the picker's address last? | Yes, across a force-stop and a reboot, and the same photo gives the same address. | Photos can be stored as picker clips with no permission (Tasks 1 and 2). |
| Can TakeTray write into `Pictures/TakeTray/`, and does VN list it? | Yes, and VN shows one album in name order and imports the HEIC photo. | The copy root is Pictures (Tasks 6 and 7). No `DCIM` fallback. |
| Which editors take photos in a share? | CapCut drops photos from a mixed share but takes photos alone; Edits takes both. | Edits and Other app… get one mixed share (Task 9); CapCut gets a split (Task 10). |
| Do the editors' pickers list the Pictures album? | CapCut's does. | The photos reach CapCut as copies (Task 10). |
| Do the editors take HEIC? | Yes, all of them. | HEIC conversion is not built (Task 11). |

Two habits made this cheap. The questions and their stop rules were written first, so a failed spike could not turn into an open-ended redesign: if Spike 1 failed, the plan said to stop and ask the owner. And after each decision came out of a spike, the later tasks said so in their own words ("D-202 decision 2"), so a reader can follow a design choice back to the phone result that caused it.

The same idea runs through the rest of the phase. Task 12 wrote the Patrol flows with no phone, and checked them against the real reel page, picker and viewer on the laptop first. The "Phase 13 check" in `docs/dev-setup.md` is the list of what only a person on the S24 can judge: how a bright photo's symbol reads, how HEIC and rotated photos look, how the Ready to edit question and the copy screens meet after CapCut, and an edit started on the old build.

## What the phase leaves you with

- **Photos in a reel with no permission.** **Add photos** opens Android's picker; a test fails if a photo permission is ever declared.
- **One `isPhoto`.** A photo is a clip with an image type, so ordering, Undo, the missing check and backup work for it, and the places that treat it differently are the places that read `isPhoto`.
- **Words that keep videos and photos apart.** "8 clips and 2 photos", "Clip, {time}, Photo", and every video string unchanged.
- **A viewer that shows a photo sharp and fast.** Android decodes the still at the screen's size, applies its orientation and reads HEIC; the video player never wakes for a photo.
- **A copy folder in Pictures, remembered per edit.** New edits copy to `Pictures/TakeTray/`; an edit begun before the update keeps Movies and says why it cannot take photos.
- **VN, Edits and Other app… with photos in shooting order,** and CapCut with the videos by the share and the photos as copies, all in one tap.
- **Copies that never become clips.** Both copy roots are kept out of the scans, the earlier-videos count and the native counter.
- **Facts from the phone, written down.** D-202 holds the spike answers, and D-208 records the task that was not needed.
- **What is left for a person to judge** is a numbered list, "Phase 13 check" in `docs/dev-setup.md`, to be answered on the S24 together with the Patrol runs (Task 14). What the app does not do on purpose (photo copies it did not make, sharing a photo in from Gallery, zoom in the viewer) is in `docs/later.md` under Phase 13.
