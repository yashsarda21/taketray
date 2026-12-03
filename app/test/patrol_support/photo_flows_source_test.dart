import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The photo Patrol flows (D-209) cannot run here (no device: they run on the
/// S24 in Task 14), so their rules are guarded in the source: the copy root
/// they name, the share types they expect, the safety of their tear-down and
/// the Phase 12 and 12B waiting rules.
void main() {
  final photos = File('patrol_test/photos_test.dart').readAsStringSync();
  final editors = File('patrol_test/editors_test.dart').readAsStringSync();
  final media = File('patrol_test/support/test_media.dart').readAsStringSync();

  /// The text of the function of [source] that starts with [signature], to
  /// its end.
  String bodyOf(String source, String signature) {
    final start = source.indexOf(signature);
    expect(start, greaterThanOrEqualTo(0), reason: '$signature exists');
    return source.substring(start, source.indexOf('\n}\n', start));
  }

  /// [text] is in the source, whatever the formatter did with its spaces,
  /// line breaks and trailing commas.
  Matcher hasCode(String text) => predicate<String>(
    (source) => _squash(source).contains(_squash(text)),
    'has the code $text',
  );

  /// The flow titles are strings written over several lines: joined.
  String joined(String source) => source.replaceAll(RegExp(r"'\s*\n\s*'"), '');

  group('editors_test.dart reads the new root (F2, D-204)', () {
    test('its copy folders are read under Pictures, and no new session is '
        'read under Movies', () {
      expect(
        editors,
        hasCode('copyBridge.ownRowsIn(CopyRoot.pictures, folder)'),
      );
      expect(editors, isNot(hasCode('CopyRoot.movies')));
    });

    test('the banner lines name the Pictures root literally', () {
      expect(editors, isNot(hasCode('newCopyRoot.dir')));
      expect(
        RegExp(r'reelEditingCopies\(\s*\d,\s*CopyRoot\.pictures\.dir')
            .allMatches(editors)
            .length,
        2,
        reason: 'the VN copy and Add later banners',
      );
    });

    test('the header says the copies are in Pictures/TakeTray, not Movies', () {
      expect(editors, hasCode('Pictures/TakeTray/<test reel>/'));
      expect(editors, isNot(hasCode('`Movies/TakeTray/<test reel>/`')));
    });

    test('the VN copy flow asserts the session root is Pictures', () {
      final flow = bodyOf(editors, 'Future<void> _vnCopy(');
      expect(flow, hasCode('state.session.root,'));
      expect(flow, hasCode('CopyRoot.pictures,'));
      expect(flow, hasCode('env.rowsIn(folder)'));
    });
  });

  group('photos_test.dart', () {
    test('has the six flows, each once, in the scenario shell', () {
      final titles = joined(photos);
      for (final flow in [
        '_photoAmongVideos',
        '_vnCopyWithPhoto',
        '_capcutSplit',
        '_editsMixedShare',
        '_otherAppMixedShare',
        '_removeUndoMove',
      ]) {
        expect(
          RegExp('_scenario\\(\\\$, \\(env\\) => $flow\\(')
              .allMatches(photos)
              .length,
          1,
          reason: flow,
        );
        expect(bodyOf(photos, 'Future<void> $flow('), isNotEmpty);
      }
      expect(RegExp(r'patrolTest\(').allMatches(photos).length, 6);
      // The brief's titles, verbatim where it gave them.
      expect(
        titles,
        hasCode(
          "'A photo among videos: the photo symbol, "
          'read "Clip, {time}, Photo"; the header "2 videos · 1 photo · 0:0X"; '
          'the viewer shows the still with no play, mute or scrubber; a '
          'swipe to the video plays it, a '
          "swipe back pauses it'",
        ),
      );
      expect(
        titles,
        hasCode(
          "'VN copy with a photo: 3 own rows in <root> › TakeTray › <reel>, "
          'the photo named .jpg, in shooting order; Done editing deletes '
          "all 3'",
        ),
      );
      expect(
        titles,
        hasCode(
          "'Remove a photo with Undo, then Move it to a second reel: the "
          "counts follow'",
        ),
      );
    });

    test('the copy folder of every flow is read under Pictures', () {
      final start = photos.indexOf('Future<List<FolderRow>> rowsIn(');
      expect(start, greaterThanOrEqualTo(0));
      final rows = photos.substring(start, photos.indexOf(';', start));
      expect(rows, hasCode('ownRowsIn(CopyRoot.pictures, folder)'));
      expect(rows, isNot(hasCode('CopyRoot.movies')));
    });

    test('the VN copy is read under Pictures, in shooting order, with the '
        'session root recorded', () {
      final flow = bodyOf(photos, 'Future<void> _vnCopyWithPhoto(');
      expect(flow, hasCode('env.rowsIn(folder)'));
      expect(
        flow,
        hasCode('env.rowsInMovies(folder)'),
        reason: 'an empty old root',
      );
      expect(flow, hasCode('state.session.root, CopyRoot.pictures'));
      expect(flow, hasCode('.jpg'));
      expect(flow, hasCode('reelEditingCopies(3, CopyRoot.pictures.dir'));
      expect(flow, hasCode('doneEditingDeleteCopies'));
    });

    test('CapCut: the videos are shared (video/*), the photo is a copy '
        'under Pictures, and the sent ids are the videos only', () {
      final flow = bodyOf(photos, 'Future<void> _capcutSplit(');
      expect(flow, hasCode("intent.type, 'video/*'"));
      expect(flow, hasCode('RecordedIntent.actionSend'));
      expect(flow, hasCode('EditorApp.capcut.packageName'));
      expect(flow, hasCode('editorSentPhotosAsCopies('));
      expect(flow, hasCode('CopyRoot.pictures.dir'));
      expect(flow, hasCode('env.rowsIn(folder)'));
      expect(flow, hasCode('sentIds.length, 1'));
      expect(flow, hasCode('copies.length, 1'));
      expect(
        flow,
        isNot(hasCode("'*/*'")),
        reason: 'CapCut is not given a mixed share',
      );
      // No picker address among the shared ones: the photo is not shared.
      expect(flow, hasCode("isNot(contains('picker'))"));
    });

    test('Edits gets one mixed share (*/*) with the photo in its place', () {
      final flow = bodyOf(photos, 'Future<void> _editsMixedShare(');
      expect(flow, hasCode("intent.type, '*/*'"));
      expect(flow, hasCode('RecordedIntent.actionSendMultiple'));
      expect(flow, hasCode('EditorApp.edits.packageName'));
      expect(
        flow,
        hasCode("[reel.videoLabels[0], 'picker', reel.videoLabels[1]]"),
      );
      expect(flow, hasCode('editorSentSnackWith('));
      expect(flow, hasCode('intent.clipDataCount, 3'));
    });

    test(
      'Other app… is a chooser around one mixed share (*/*), no session',
      () {
        final flow = bodyOf(photos, 'Future<void> _otherAppMixedShare(');
        expect(flow, hasCode("intent.type, '*/*'"));
        expect(flow, hasCode('RecordedIntent.actionChooser'));
        expect(flow, hasCode('RecordedIntent.actionSendMultiple'));
        expect(flow, hasCode('intent.targetAction'));
        expect(flow, hasCode('_editorRow(null)'));
        expect(flow, hasCode('editState(reel.id) == null'));
      },
    );

    test('the viewer flow checks the still, no play mark, mute or scrubber, '
        'a swipe to the video that plays and a swipe back that pauses', () {
      final flow = bodyOf(photos, 'Future<void> _photoAmongVideos(');
      for (final finder in [
        'viewerStill()',
        'viewerPlayMark()',
        'viewerMute()',
        'viewerScrubber()',
        'reelPhotoTiles()',
        'reelFacts(',
        'isPhotoTileLabel(',
        'isVideoTileLabel(',
        'setLooping(true)',
        'playerOf(',
      ]) {
        expect(flow, hasCode(finder), reason: finder);
      }
      expect(flow, hasCode('reelHeaderVideos'));
      expect(flow, hasCode('reelMetaWithPhotos'));
      // Two swipes: a fling forward and a fling back.
      expect(RegExp(r'flingFrom\(').allMatches(flow).length, 1);
      expect(
        RegExp(r'await fling\(').allMatches(flow).length,
        2,
        reason: 'one swipe forward and one back',
      );
    });

    test('Remove, Undo and Move are the dock and the picker, and the counts '
        'are read after each', () {
      final flow = bodyOf(photos, 'Future<void> _removeUndoMove(');
      expect(
        flow,
        hasCode(r'tapWhenStill($, dockAction(_l10n.selectionDockRemove))'),
      );
      expect(
        flow,
        hasCode(r'tapWhenStill($, dockAction(_l10n.selectionDockMove))'),
      );
      expect(flow, hasCode('viewerPhotoRemovedSnack'));
      expect(flow, hasCode('movedToSnack'));
      expect(flow, hasCode(r'tapWhenStill($, find.text(_l10n.undo))'));
      expect(flow, hasCode('selectionDockEditWith('));
      expect(flow, hasCode('reelCardMeta('));
      expect(flow, hasCode('photoCount(1)'));
    });

    test('every tap that can be lost waits for a still target, the sheet row '
        'and button included', () {
      expect(photos, isNot(hasCode(r'$(_editorRow(')));
      expect(photos, isNot(hasCode(r'$(find.byType(TtFab))')));
      expect(photos, hasCode(r'tapWhenStill($, find.byType(TtFab))'));
      expect(photos, hasCode(r'tapWhenStill($, _editorRow('));
      // The picker sheet: the row, then the button once it is on.
      final move = bodyOf(photos, 'Future<void> _moveToReel(');
      // The picker row is found inside the sheet (I-1): a key finder also
      // finds a clip tile of the same number under the sheet.
      expect(move, hasCode(r'tapWhenStill($, reelPickRow(to.id))'));
      expect(move, isNot(hasCode('find.byKey(ValueKey<int>(')));
      expect(photos, isNot(hasCode('find.byKey(ValueKey<int>(')));
      expect(move, hasCode('pickerMove'));
      expect(move, hasCode('enabled: true'));
    });

    test('the semantics node is read only after the tree is built, and the '
        'handle is let go (I-2)', () {
      final flow = bodyOf(photos, 'Future<void> _photoAmongVideos(');
      final on = flow.indexOf('ensureSemantics()');
      final built = flow.indexOf('rootSemanticsNode', on);
      final read = flow.indexOf('getSemantics(', on);
      expect(on, greaterThanOrEqualTo(0));
      expect(built, greaterThan(on), reason: 'a wait for the tree');
      expect(read, greaterThan(built), reason: 'read after the wait');
      expect(flow, hasCode('semantics.dispose()'));
      // The view's own tree: the root pipeline owner has no render object, so
      // its semantics owner never has a root node (S24, 2026-12-02: the wait
      // ran out its 45 s).
      expect(flow, hasCode('renderViews'));
      expect(flow, isNot(hasCode('rootPipelineOwner')));
    });

    test('a swipe waits for the pager to stand still first (M-1)', () {
      final flow = bodyOf(photos, 'Future<void> _photoAmongVideos(');
      final wait = flow.indexOf('waitForStill(');
      final fling = flow.indexOf('flingFrom(');
      expect(wait, greaterThanOrEqualTo(0));
      expect(fling, greaterThan(wait));
      expect(flow, hasCode('viewerPager()'));
      expect(flow, hasCode('position.pixels'));
    });

    test('CapCut: the photo copy is held back, the simulated return opens '
        'its screen, the question waits for it, then the flow ends in a '
        'known state through Done editing (R14-7, I-3)', () {
      final flow = bodyOf(photos, 'Future<void> _capcutSplit(');
      final throttle = flow.indexOf('env.copy.setThrottleMs(_slowCopyMs)');
      final send = flow.indexOf(
        r'tapWhenStill($, _editorRow(EditorApp.capcut))',
      );
      final snack = flow.indexOf('find.text(snack)');
      final round = flow.indexOf(r'simulateEditorRoundTrip($)');
      final hold = flow.indexOf('_expectCopyScreensHoldTheQuestion(');
      final intents = flow.indexOf('RecordedIntent.actionSend');
      final done = flow.indexOf('_doneEditing(');
      for (final step in [throttle, send, snack, round, hold, intents, done]) {
        expect(step, greaterThanOrEqualTo(0));
      }
      expect(throttle, lessThan(send), reason: 'held back before the send');
      expect(send, lessThan(snack));
      expect(snack, lessThan(round), reason: 'the send is armed first');
      expect(round, lessThan(hold));
      expect(hold, lessThan(intents));
      expect(done, greaterThan(intents));
      expect(flow, hasCode('withCopies: true'));
      expect(flow, hasCode('setThrottleMs(0)'), reason: 'put back');
      // No copy screen is waited for before the return: with the copy held
      // back, only the simulated return opens it.
      expect(
        flow.substring(snack, round),
        isNot(hasCode('CopyProgressScreen')),
      );
      final helper = bodyOf(
        photos,
        'Future<void> _expectCopyScreensHoldTheQuestion(',
      );
      expect(helper, hasCode('find.byType(CopyProgressScreen)'));
      expect(helper, hasCode('find.byType(CopyReadyScreen)'));
      expect(helper, hasCode('readyQuestionOf(reel.name)'));
      expect(helper, hasCode('expectNoReadyQuestion('));
      expect(helper, hasCode('copyDone'));
      expect(helper, hasCode('_answerMarkDialog('));
      expect(helper, hasCode('statusReady'));
      final answer = helper.indexOf('_answerMarkDialog(');
      expect(
        answer,
        greaterThan(helper.indexOf('copyDone')),
        reason: 'the question comes after the ready screen closes',
      );
      // No tap waits for a target: the question and the ready screen cover
      // each other, and the one underneath cannot be hit (S24, 2026-12-02:
      // Done waited 45 s under the question). Done is tried only when it can be
      // hit and stood still on the frame before.
      expect(helper, isNot(hasCode('tapWhenStill(')));
      expect(helper, hasCode('readyToTap('));
      expect(helper, hasCode('tapTarget('));
    });

    test('Edits: no Ready question without a return, then Done editing, a '
        'second send and the simulated return ask it (D-212, I-3)', () {
      final flow = bodyOf(photos, 'Future<void> _editsMixedShare(');
      final intents = flow.indexOf('RecordedIntent.actionSendMultiple');
      final banner = flow.indexOf('reelEditingIn(_l10n.editorShortEdits)');
      final absent = flow.indexOf('expectNoReadyQuestion(');
      final firstDone = flow.indexOf('_doneEditing(');
      final round = flow.indexOf(r'simulateEditorRoundTrip($)');
      final answer = flow.indexOf('_answerMarkDialog(');
      expect(banner, greaterThan(intents), reason: 'a positive sign first');
      expect(absent, greaterThan(banner));
      expect(firstDone, greaterThan(absent));
      expect(round, greaterThan(firstDone));
      expect(answer, greaterThan(round));
      expect(flow, hasCode('statusReady'));
      expect(flow, hasCode('withCopies: false'));
      // The banner names the editor in the short form, "Editing in Edits"
      // (S24, 2026-12-02: "Instagram Edits" was never there).
      expect(flow, hasCode('reelEditingIn(_l10n.editorShortEdits)'));
      expect(flow, isNot(hasCode('reelEditingIn(_l10n.editorNameEdits)')));
      final end = bodyOf(photos, 'Future<void> _doneEditing(');
      expect(end, hasCode('statusPublished'));
      expect(end, hasCode('doneEditingDeleteCopies'));
      expect(end, hasCode('editState(reel.id) == null'));
    });

    test('no fixed pump, no settle, no sleep: every wait is a condition', () {
      expect(photos, isNot(hasCode('pumpAndSettle')));
      expect(photos, isNot(hasCode('Future.delayed')));
      expect(photos, isNot(hasCode('sleep(')));
      expect(photos, isNot(hasCode('pumpFor(')));
      expect(photos, isNot(hasCode('.pump(const Duration')));
      expect(photos, hasCode('waitFor('));
    });

    test('an absent check follows a positive wait: no flow only asserts '
        'that something is not there', () {
      // The last tile count after Remove is read after the Undo snack shows.
      final flow = bodyOf(photos, 'Future<void> _removeUndoMove(');
      final snack = flow.indexOf('viewerPhotoRemovedSnack');
      final gone = flow.indexOf('reelPhotoTiles()', snack);
      expect(snack, greaterThanOrEqualTo(0));
      expect(gone, greaterThan(snack));
    });

    test('the tear-down runs on failure: every step is tried, the photos and '
        'videos are deleted, both test folders only', () {
      final cleanUp = bodyOf(photos, 'Future<void> _cleanUp(');
      for (final step in [
        'copy speed',
        'done editing',
        'copy folders empty',
        'reminder',
        'test reels',
        'test media',
        'editors hook',
        'watched folders',
      ]) {
        expect(cleanUp, hasCode("'$step'"), reason: step);
      }
      expect(cleanUp, hasCode('env.media.cleanUp'));
      // Both roots are read for a copy left behind (M-2).
      expect(cleanUp, hasCode('env.rowsIn(folder)'));
      expect(cleanUp, hasCode('env.rowsInMovies(folder)'));
      expect(cleanUp, hasCode('first ??= (error, stack)'));
      final scenario = bodyOf(photos, 'Future<void> _scenario(');
      expect(scenario, hasCode('failure = (error, stack)'));
      expect(
        scenario,
        hasCode('_cleanUp(env, restoreFolders, failure: failure)'),
      );
    });

    test('the tests touch only the test folders and the own copy folder of '
        'TakeTray Dev (no other root, no file read)', () {
      expect(photos, isNot(hasCode('DCIM')));
      expect(photos, isNot(hasCode('dart:io')));
      expect(photos, isNot(hasCode('Download')));
      expect(photos, hasCode('TakeTray Test'));
      // Every copy folder read names its root.
      expect(
        RegExp(r'ownRowsIn\(').allMatches(_squash(photos)).length,
        RegExp(r'ownRowsIn\(CopyRoot\.(pictures|movies),')
            .allMatches(_squash(photos))
            .length,
      );
    });

    test('reelWithPhoto does not require a date taken: the S24 gives a test '
        'video none, so each video is timed by the shotAt rule of the app, '
        'made over a second apart (DATE_ADDED has whole seconds)', () {
      final helper = bodyOf(photos, '  Future<_TestReel> reelWithPhoto(');
      expect(helper, isNot(hasCode('dateTakenMs')));
      expect(helper, hasCode('media.insertSpaced(videos)'));
      expect(helper, isNot(hasCode('media.insertMany')));
      final time = bodyOf(photos, 'DateTime _photoTime(');
      expect(time, isNot(hasCode('dateTakenMs')));
      expect(time, hasCode('shotAt(r, now: now)'));
      expect(time, hasCode('gap < 1000'));
      expect(
        photos,
        hasCode('takenAt: _photoTime(rows, photoAfter, now: now)'),
      );
    });

    test('only counts are logged (D-10): no reel name, address or file name '
        'is printed or put in a failure message', () {
      for (final line in photos.split('\n')) {
        if (line.contains('debugPrint(') || line.contains('print(')) {
          expect(line, isNot(hasCode('reel.name')));
          expect(line, isNot(hasCode('contentUri')));
          expect(line, isNot(hasCode('fileName')));
        }
      }
    });
  });

  group('test_media.dart', () {
    test('insertSpaced waits between the videos, not before the first', () {
      final spaced = bodyOf(
        media,
        '  Future<List<InsertedVideo>> insertSpaced(',
      );
      expect(spaced, hasCode('if (i > 0) {'));
      expect(spaced, hasCode('Future<void>.delayed(gap)'));
      expect(spaced, hasCode('Duration(milliseconds: 1100)'));
    });

    test('the photo folder is the Pictures test folder, never the own copy '
        'folder of TakeTray', () {
      expect(media, hasCode("testPhotoFolder = 'Pictures/TakeTray Test'"));
      expect(media, isNot(hasCode("'Pictures/TakeTray'")));
    });
  });
}

/// [code] with every space and line break gone, and the commas the formatter
/// puts before a closing bracket.
String _squash(String code) => code
    .replaceAll(RegExp(r'\s+'), '')
    .replaceAll(',)', ')')
    .replaceAll(',]', ']');
