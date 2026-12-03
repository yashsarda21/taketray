import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/editor_app.dart';
import 'package:taketray/features/practice_guide/view_models/practice_beats.dart';
import 'package:taketray/l10n/gen/app_localizations_en.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

const _reel = 7;
final _l10n = AppLocalizationsEn();

/// Facts for one moment of the guide, like the prototype's `prep()`: Home,
/// Shooting mode off, nothing filmed.
PracticeFacts facts({
  String path = Routes.reels,
  int reelId = _reel,
  bool sheetOpen = false,
  int recorded = 0,
  int pending = 0,
  bool shootingOn = false,
  bool filming = false,
  PracticeTagView? tag,
  int kept = 0,
  int skipped = 0,
}) => PracticeFacts(
  path: path,
  reelId: reelId,
  sheetOpen: sheetOpen,
  recorded: recorded,
  pending: pending,
  shootingOn: shootingOn,
  filming: filming,
  tag: tag,
  kept: kept,
  skipped: skipped,
);

PracticeFacts player({
  required int kept,
  int skipped = 0,
  bool done = false,
  bool bad = false,
  int pending = 0,
}) => facts(
  path: Routes.tagPlayer,
  recorded: 5,
  pending: pending,
  kept: kept,
  skipped: skipped,
  tag: PracticeTagView(done: done, currentIsBad: bad),
);

void main() {
  group("beatOf: the prototype's gallery states", () {
    test('fresh: on', () {
      expect(beatOf(facts()), PracticeBeat.on);
    });

    test('shooting on, 0 clips: film; 3 landing: film', () {
      expect(beatOf(facts(shootingOn: true)), PracticeBeat.film);
      final landing = facts(
        shootingOn: true,
        filming: true,
        recorded: 3,
        pending: 3,
      );
      expect(beatOf(landing), PracticeBeat.film);
      final note = noteOf(PracticeBeat.film, landing, _l10n);
      expect(note.title, 'Now film like you normally do.');
      expect(note.body, 'Adding clips… 3 of 5');
    });

    test(
      'shooting on, 5 clips, still filming: film "Done: 5 clips filmed."',
      () {
        final f = facts(
          shootingOn: true,
          filming: true,
          recorded: 5,
          pending: 5,
        );
        expect(beatOf(f), PracticeBeat.film);
        final note = noteOf(PracticeBeat.film, f, _l10n);
        expect(note.title, 'Done: 5 clips filmed.');
        expect(
          note.body,
          'In real use, they land in To tag by themselves while you film.',
        );
      },
    );

    test('shooting on, 5 clips, not filming: off', () {
      expect(
        beatOf(facts(shootingOn: true, recorded: 5, pending: 5)),
        PracticeBeat.off,
      );
    });

    test('off, 5 pending on Home: tab', () {
      expect(beatOf(facts(recorded: 5, pending: 5)), PracticeBeat.tab);
    });

    test('on /to-tag whatever the clips: startTagging', () {
      for (final f in [
        facts(path: Routes.toTag),
        facts(path: Routes.toTag, recorded: 5, pending: 5),
        // Everything tagged: rule 4 comes before rule 5.
        facts(path: Routes.toTag, recorded: 5),
        facts(path: Routes.toTag, shootingOn: true, recorded: 2, pending: 2),
        facts(path: Routes.toTag, shootingOn: true, filming: true),
      ]) {
        expect(beatOf(f), PracticeBeat.startTagging);
      }
    });

    test('player loading: tag; clip 1 (kept 0): tag "Watch the clip…"', () {
      final loading = facts(path: Routes.tagPlayer, recorded: 5, pending: 5);
      expect(loading.tag, isNull);
      expect(beatOf(loading), PracticeBeat.tag);
      final first = player(kept: 0, pending: 5);
      expect(beatOf(first), PracticeBeat.tag);
      final note = noteOf(PracticeBeat.tag, first, _l10n);
      expect(note.title, 'Watch the clip, then tap the reel it belongs to.');
      expect(
        note.body,
        "For now, that's My first reel. In real use, you'll see your own "
        'reels here.',
      );
    });

    test('clip 2 (kept 1): "One tap per clip."', () {
      final f = player(kept: 1, pending: 4);
      expect(beatOf(f), PracticeBeat.tag);
      final note = noteOf(PracticeBeat.tag, f, _l10n);
      expect(note.title, 'One tap per clip.');
      expect(note.body, 'The next one comes up on its own.');
    });

    test('clip 3, the bad take: skip', () {
      final f = player(kept: 2, bad: true, pending: 3);
      expect(beatOf(f), PracticeBeat.skip);
      final note = noteOf(PracticeBeat.skip, f, _l10n);
      expect(note.title, 'Not every take is a keeper. Tap Skip.');
      expect(
        note.body,
        'Skip takes it out of To tag. The video stays in your gallery, and '
        'you can bring it back from Skipped.',
      );
    });

    test('clip 4 (kept 2, skipped 1): "Good. Back to one tap per clip."; '
        'clip 5 (kept 3): "One tap per clip."', () {
      final four = player(kept: 2, skipped: 1, pending: 2);
      expect(beatOf(four), PracticeBeat.tag);
      final back = noteOf(PracticeBeat.tag, four, _l10n);
      expect(back.title, 'Good. Back to one tap per clip.');
      expect(back.body, 'The next one comes up on its own.');
      final five = player(kept: 3, skipped: 1, pending: 1);
      expect(beatOf(five), PracticeBeat.tag);
      expect(noteOf(PracticeBeat.tag, five, _l10n).title, 'One tap per clip.');
    });

    test('kept 2 with nothing skipped is not "Back to one tap per clip"', () {
      // Back, or a resumed app: the same count with no Skip behind it.
      final f = player(kept: 2, pending: 3);
      expect(noteOf(PracticeBeat.tag, f, _l10n).title, 'One tap per clip.');
      // And a skip with another count is just the next clip.
      final g = player(kept: 1, skipped: 1, pending: 3);
      expect(noteOf(PracticeBeat.tag, g, _l10n).title, 'One tap per clip.');
    });

    test('player done: sorted, "4 in My first reel, 1 skipped. …"', () {
      final f = player(kept: 4, skipped: 1, done: true);
      expect(beatOf(f), PracticeBeat.sorted);
      final note = noteOf(PracticeBeat.sorted, f, _l10n);
      expect(note.title, 'All 5 clips are sorted.');
      expect(
        note.body,
        '4 in My first reel, 1 skipped. Next, send them to your editor: '
        'tap See your reels.',
      );
    });

    test('Home, 5 recorded, 0 pending: reel', () {
      final f = facts(recorded: 5);
      expect(beatOf(f), PracticeBeat.reel);
      final note = noteOf(PracticeBeat.reel, f, _l10n);
      expect(note.title, 'Open your reel.');
      expect(note.body, 'Every reel you plan lives here, on Reels.');
    });

    test('reel page: edit; with a popup: editor', () {
      final page = facts(path: Routes.reel(_reel), recorded: 5, kept: 4);
      expect(beatOf(page), PracticeBeat.edit);
      final note = noteOf(PracticeBeat.edit, page, _l10n);
      expect(
        note.title,
        'Your reel has the 4 clips you kept, in the order you filmed them.',
      );
      expect(note.body, "When you're ready to edit, tap Edit video.");
      final sheet = facts(
        path: Routes.reel(_reel),
        recorded: 5,
        kept: 4,
        sheetOpen: true,
      );
      expect(beatOf(sheet), PracticeBeat.editor);
      final editor = noteOf(PracticeBeat.editor, sheet, _l10n);
      expect(editor.title, 'Pick the app you edit in.');
      expect(editor.body, 'Tap the one you use. A practice run sends nothing.');
    });

    test('/practice/send: send; /practice/done: done', () {
      expect(beatOf(facts(path: Routes.practiceSend)), PracticeBeat.send);
      expect(beatOf(facts(path: Routes.practiceDone)), PracticeBeat.done);
      // The query the hand-off carries does not change the page.
      expect(
        beatOf(facts(path: Routes.practiceSendOf(EditorPick.vn))),
        PracticeBeat.send,
      );
    });
  });

  group('beatOf: rules, order, Back and a resumed app', () {
    test('rule 1 wins over everything else', () {
      expect(
        beatOf(
          facts(
            path: Routes.practiceDone,
            recorded: 5,
            shootingOn: true,
            sheetOpen: true,
            tag: const PracticeTagView(done: true, currentIsBad: true),
          ),
        ),
        PracticeBeat.done,
      );
      expect(
        beatOf(facts(path: Routes.practiceSend, sheetOpen: true)),
        PracticeBeat.send,
      );
    });

    test('rule 2: the player decides alone, a popup or 0 pending do not', () {
      // The tag player with nothing left pending (the last clip was just
      // tagged, before the done page shows): still the player's beats.
      expect(beatOf(player(kept: 4, skipped: 1)), PracticeBeat.tag);
      expect(
        beatOf(player(kept: 4, skipped: 1, done: true)),
        PracticeBeat.sorted,
      );
      // `done` wins over a bad current clip.
      expect(
        beatOf(player(kept: 4, skipped: 1, done: true, bad: true)),
        PracticeBeat.sorted,
      );
      // A popup over the player is not the editor.
      final withSheet = facts(
        path: Routes.tagPlayer,
        sheetOpen: true,
        recorded: 5,
        pending: 3,
        tag: const PracticeTagView(done: false, currentIsBad: false),
      );
      expect(beatOf(withSheet), PracticeBeat.tag);
      // The loading row is `tag` even with the bad flag nowhere.
      expect(
        beatOf(facts(path: Routes.tagPlayer, recorded: 5)),
        PracticeBeat.tag,
      );
    });

    test("rule 3: only this reel's page is the edit beat", () {
      expect(
        beatOf(facts(path: Routes.reel(_reel + 1), recorded: 5)),
        PracticeBeat.reel,
      );
      // The reel page wins over rule 5 (all tagged) and rule 6.
      expect(
        beatOf(facts(path: Routes.reel(_reel), recorded: 5, shootingOn: true)),
        PracticeBeat.edit,
      );
      // The page's own query (`?refs=1`, `?done=1`) is not another page.
      expect(
        beatOf(facts(path: Routes.reelDoneEditing(_reel), recorded: 5)),
        PracticeBeat.edit,
      );
      expect(
        beatOf(
          facts(
            path: Routes.reelDoneEditing(_reel),
            recorded: 5,
            sheetOpen: true,
          ),
        ),
        PracticeBeat.editor,
      );
      // A popup on another screen is not the editor.
      expect(
        beatOf(facts(recorded: 5, pending: 5, sheetOpen: true)),
        PracticeBeat.tab,
      );
    });

    test("a query on the player's or To tag's location changes nothing", () {
      expect(
        beatOf(facts(path: Routes.tagFrom(3), recorded: 5, pending: 5)),
        PracticeBeat.tag,
      );
      expect(
        beatOf(facts(path: '${Routes.toTag}?x=1', recorded: 5, pending: 5)),
        PracticeBeat.startTagging,
      );
    });

    test('a #fragment on a location changes nothing either (T5-M4)', () {
      expect(
        beatOf(facts(path: '${Routes.tagFrom(3)}#top', recorded: 5)),
        PracticeBeat.tag,
      );
      expect(
        beatOf(facts(path: '${Routes.toTag}#x', recorded: 5, pending: 5)),
        PracticeBeat.startTagging,
      );
      expect(
        beatOf(facts(path: '${Routes.toTag}?x=1#x', recorded: 5, pending: 5)),
        PracticeBeat.startTagging,
      );
      expect(
        beatOf(facts(path: '${Routes.reel(1)}#x', reelId: 1)),
        PracticeBeat.edit,
      );
      expect(
        beatOf(facts(path: '${Routes.practiceDone}#x')),
        PracticeBeat.done,
      );
    });

    test('rule 5: the reel beat needs clips filmed and none waiting', () {
      expect(beatOf(facts(recorded: 1)), PracticeBeat.reel);
      expect(beatOf(facts(recorded: 5)), PracticeBeat.reel);
      // Nothing filmed yet: not the reel.
      expect(beatOf(facts()), PracticeBeat.on);
      expect(beatOf(facts(shootingOn: true)), PracticeBeat.film);
      // Some still waiting: not the reel.
      expect(beatOf(facts(recorded: 5, pending: 1)), PracticeBeat.tab);
      // Shooting mode left on with everything tagged: the reel comes first.
      expect(beatOf(facts(recorded: 5, shootingOn: true)), PracticeBeat.reel);
      // Any other page behaves like Home.
      expect(
        beatOf(facts(path: Routes.settings, recorded: 5)),
        PracticeBeat.reel,
      );
      expect(
        beatOf(facts(path: Routes.skipped, recorded: 5, pending: 5)),
        PracticeBeat.tab,
      );
    });

    test('F9: recorded 1, pending 0, filming: film, not reel', () {
      // The samples land one by one and the stream can lag the map: the
      // reel beat must not flash while step 2 is on screen.
      for (var recorded = 1; recorded <= 5; recorded++) {
        final f = facts(shootingOn: true, filming: true, recorded: recorded);
        expect(beatOf(f), PracticeBeat.film, reason: '$recorded recorded');
      }
      // Once the 1.6 s are over the stream has caught up, so pending is real.
      expect(
        beatOf(facts(shootingOn: true, recorded: 5, pending: 5)),
        PracticeBeat.off,
      );
    });

    test('rule 6: shooting on stays on step 2 while filming', () {
      expect(
        beatOf(facts(shootingOn: true, filming: true, recorded: 5, pending: 5)),
        PracticeBeat.film,
      );
      expect(
        beatOf(facts(shootingOn: true, recorded: 4, pending: 4)),
        PracticeBeat.film,
      );
      expect(
        beatOf(facts(shootingOn: true, recorded: 5, pending: 5)),
        PracticeBeat.off,
      );
      expect(
        beatOf(facts(shootingOn: true, recorded: 6, pending: 6)),
        PracticeBeat.off,
      );
    });

    test('rule 7: recorded 5 and shooting off waits at the tab', () {
      expect(beatOf(facts(recorded: 4, pending: 4)), PracticeBeat.on);
      expect(beatOf(facts(recorded: 5, pending: 5)), PracticeBeat.tab);
    });

    test('Back: every screen the guide visits gives the beat it had', () {
      // From the player to To tag, then to Home: the clips are still pending.
      expect(
        beatOf(facts(path: Routes.toTag, recorded: 5, pending: 3)),
        PracticeBeat.startTagging,
      );
      expect(beatOf(facts(recorded: 5, pending: 3)), PracticeBeat.tab);
      // From the hand-off to the reel page, and its popup closed.
      expect(
        beatOf(facts(path: Routes.reel(_reel), recorded: 5, kept: 4)),
        PracticeBeat.edit,
      );
      // From the reel page to Home with nothing waiting.
      expect(beatOf(facts(recorded: 5)), PracticeBeat.reel);
      // Switching Shooting mode back on after step 3 returns to step 3 once
      // the samples have landed, and to step 1 never.
      expect(
        beatOf(facts(shootingOn: true, recorded: 5, pending: 5)),
        PracticeBeat.off,
      );
    });

    test('a resumed app and a re-entered screen read only the facts', () {
      // The same facts, asked twice or in another order, give the same beat.
      final f = facts(recorded: 5, pending: 2);
      expect(beatOf(f), beatOf(f));
      expect(beatOf(f), PracticeBeat.tab);
      // Re-entering the player at clip 3 after Back: the facts say so.
      expect(beatOf(player(kept: 2, bad: true, pending: 3)), PracticeBeat.skip);
      // A reel id that is another number is read from the facts, not fixed.
      expect(
        beatOf(facts(reelId: 42, path: Routes.reel(42), recorded: 5)),
        PracticeBeat.edit,
      );
      expect(
        beatOf(facts(reelId: 42, path: Routes.reel(7), recorded: 5)),
        PracticeBeat.reel,
      );
    });
  });

  group('the film note', () {
    test('before anything lands: the body offers the samples', () {
      final note = noteOf(PracticeBeat.film, facts(shootingOn: true), _l10n);
      expect(note.title, 'Now film like you normally do.');
      expect(
        note.body,
        "For practice, TakeTray adds 5 sample clips, as if you'd just filmed "
        'them.',
      );
    });

    test('5 recorded wins over filming', () {
      final note = noteOf(
        PracticeBeat.film,
        facts(shootingOn: true, filming: true, recorded: 5),
        _l10n,
      );
      expect(note.title, 'Done: 5 clips filmed.');
    });

    test('filming with 1 clip: "Adding clips… 1 of 5"', () {
      final note = noteOf(
        PracticeBeat.film,
        facts(shootingOn: true, filming: true, recorded: 1),
        _l10n,
      );
      expect(note.body, 'Adding clips… 1 of 5');
    });
  });

  group('the other notes', () {
    final f = facts();
    final table = <PracticeBeat, (String, String)>{
      PracticeBeat.on: (
        'Going out to film? Turn on Shooting mode first.',
        "While it's on, every new video you record waits for you in To tag.",
      ),
      PracticeBeat.off: (
        'Done filming? Turn Shooting mode off.',
        "Then the videos you take later don't land in To tag.",
      ),
      PracticeBeat.tab: (
        'Your clips went straight to To tag.',
        'The 5 on the tab are the clips you just filmed. Tap To tag.',
      ),
      PracticeBeat.startTagging: (
        'Your 5 clips are already here.',
        'No digging through your gallery. Tap Start tagging.',
      ),
    };
    for (final entry in table.entries) {
      test("${entry.key.name}: the prototype's words", () {
        final note = noteOf(entry.key, f, _l10n);
        expect(note.title, entry.value.$1);
        expect(note.body, entry.value.$2);
      });
    }

    test('the pages have no note of their own', () {
      for (final beat in [PracticeBeat.send, PracticeBeat.done]) {
        final note = noteOf(beat, f, _l10n);
        expect(note.title, isEmpty);
        expect(note.body, isEmpty);
      }
    });

    test('the shared strings', () {
      expect(_l10n.guideStep(3), 'Step 3 of 7');
      expect(_l10n.guideNoteSemantics(3), 'Practice guide, step 3 of 7');
      expect(_l10n.guideSkipGuide, 'Skip guide');
      expect(_l10n.guideAddSamples, 'Add 5 sample clips');
    });
  });

  group('the steps', () {
    test('1,2,3,4,4,5,5,5,6,6,6,6,7 for the beats in enum order', () {
      expect(PracticeBeat.values.map(stepOf).toList(), [
        1, 2, 3, 4, 4, 5, 5, 5, 6, 6, 6, 6, 7, //
      ]);
      expect(PracticeBeat.values, [
        PracticeBeat.on,
        PracticeBeat.film,
        PracticeBeat.off,
        PracticeBeat.tab,
        PracticeBeat.startTagging,
        PracticeBeat.tag,
        PracticeBeat.skip,
        PracticeBeat.sorted,
        PracticeBeat.reel,
        PracticeBeat.edit,
        PracticeBeat.editor,
        PracticeBeat.send,
        PracticeBeat.done,
      ]);
    });

    test('seven steps and five samples', () {
      expect(practiceStepCount, 7);
      expect(practiceSampleCount, 5);
      expect(
        PracticeBeat.values.map(stepOf).reduce((a, b) => a > b ? a : b),
        practiceStepCount,
      );
    });
  });

  group('the lit control', () {
    test("every beat's target", () {
      final expected = <PracticeBeat, String?>{
        PracticeBeat.on: PracticeTargets.shootingSwitch,
        PracticeBeat.film: PracticeTargets.shootingCard,
        PracticeBeat.off: PracticeTargets.shootingSwitch,
        PracticeBeat.tab: PracticeTargets.toTagTab,
        PracticeBeat.startTagging: PracticeTargets.startTagging,
        PracticeBeat.tag: PracticeTargets.reelChip(_reel),
        PracticeBeat.skip: PracticeTargets.skip,
        PracticeBeat.sorted: PracticeTargets.seeReels,
        PracticeBeat.reel: PracticeTargets.reelCard(_reel),
        PracticeBeat.edit: PracticeTargets.editVideo,
        PracticeBeat.editor: PracticeTargets.editorList,
        PracticeBeat.send: null,
        PracticeBeat.done: null,
      };
      expect(expected.keys, PracticeBeat.values);
      for (final beat in PracticeBeat.values) {
        expect(
          litTargetOf(beat, reelId: _reel),
          expected[beat],
          reason: beat.name,
        );
      }
    });

    test("the reel's controls carry its id", () {
      expect(litTargetOf(PracticeBeat.tag, reelId: 42), 'guide.reelChip.42');
      expect(litTargetOf(PracticeBeat.reel, reelId: 42), 'guide.reelCard.42');
      expect(PracticeTargets.reelChip(1), isNot(PracticeTargets.reelChip(2)));
      expect(PracticeTargets.reelCard(1), isNot(PracticeTargets.reelCard(2)));
    });

    test('the keys (R14-13)', () {
      expect(PracticeTargets.shootingSwitch, 'guide.shootingSwitch');
      expect(PracticeTargets.shootingCard, 'guide.shootingCard');
      expect(PracticeTargets.addSamples, 'guide.addSamples');
      expect(PracticeTargets.toTagTab, 'guide.toTagTab');
      expect(PracticeTargets.startTagging, 'guide.startTagging');
      expect(PracticeTargets.skip, 'guide.skip');
      expect(PracticeTargets.seeReels, 'guide.seeReels');
      expect(PracticeTargets.editVideo, 'guide.editVideo');
      expect(PracticeTargets.editorList, 'guide.editorList');
    });

    test('film is look, editor is group, every other beat is tap', () {
      for (final beat in PracticeBeat.values) {
        expect(lightOf(beat), switch (beat) {
          PracticeBeat.film => TtCoachLight.look,
          PracticeBeat.editor => TtCoachLight.group,
          _ => TtCoachLight.tap,
        }, reason: beat.name);
      }
    });

    test('video beats: tag, skip, sorted only', () {
      expect(PracticeBeat.values.where(isVideoBeat).toList(), [
        PracticeBeat.tag,
        PracticeBeat.skip,
        PracticeBeat.sorted,
      ]);
    });
  });

  group('PracticeFacts is a value (T5-M3)', () {
    PracticeFacts same() => facts(
      path: Routes.tagPlayer,
      reelId: 4,
      sheetOpen: true,
      recorded: 5,
      pending: 3,
      shootingOn: true,
      filming: true,
      tag: const PracticeTagView(done: false, currentIsBad: true),
      kept: 2,
      skipped: 1,
    );

    test('equal facts are equal and hash alike, tag included', () {
      expect(same(), same());
      expect(same().hashCode, same().hashCode);
      expect(
        const PracticeTagView(done: true, currentIsBad: false),
        const PracticeTagView(done: true, currentIsBad: false),
      );
      expect(
        const PracticeTagView(done: true, currentIsBad: false).hashCode,
        const PracticeTagView(done: true, currentIsBad: false).hashCode,
      );
    });

    test('each fact that differs makes the facts differ', () {
      final base = same();
      final others = <String, PracticeFacts>{
        'path': facts(
          path: Routes.toTag,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          filming: true,
          tag: base.tag,
          kept: 2,
          skipped: 1,
        ),
        'reelId': facts(
          path: Routes.tagPlayer,
          reelId: 5,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          filming: true,
          tag: base.tag,
          kept: 2,
          skipped: 1,
        ),
        'sheetOpen': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          filming: true,
          tag: base.tag,
          kept: 2,
          skipped: 1,
        ),
        'recorded': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 4,
          pending: 3,
          shootingOn: true,
          filming: true,
          tag: base.tag,
          kept: 2,
          skipped: 1,
        ),
        'pending': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 2,
          shootingOn: true,
          filming: true,
          tag: base.tag,
          kept: 2,
          skipped: 1,
        ),
        'shootingOn': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          filming: true,
          tag: base.tag,
          kept: 2,
          skipped: 1,
        ),
        'filming': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          tag: base.tag,
          kept: 2,
          skipped: 1,
        ),
        'tag': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          filming: true,
          kept: 2,
          skipped: 1,
        ),
        'tag.done': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          filming: true,
          tag: const PracticeTagView(done: true, currentIsBad: true),
          kept: 2,
          skipped: 1,
        ),
        'tag.currentIsBad': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          filming: true,
          tag: const PracticeTagView(done: false, currentIsBad: false),
          kept: 2,
          skipped: 1,
        ),
        'kept': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          filming: true,
          tag: base.tag,
          kept: 3,
          skipped: 1,
        ),
        'skipped': facts(
          path: Routes.tagPlayer,
          reelId: 4,
          sheetOpen: true,
          recorded: 5,
          pending: 3,
          shootingOn: true,
          filming: true,
          tag: base.tag,
          kept: 2,
        ),
      };
      for (final MapEntry(:key, :value) in others.entries) {
        expect(value, isNot(base), reason: key);
      }
    });
  });
}
