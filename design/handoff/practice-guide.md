# First-run practice guide: handoff

Owner request, 26 Nov 2026 (D-211). After setup, a new person gets a 2-minute practice run that shows how TakeTray is really used:

**turn on Shooting mode → film → turn it off → tag the clips into a reel → send the reel to an editing app.**

The steps matter most. Each step says **what to do** and **what it does in real life**, in short, plain words.

It runs on the real screens (the calm Home D-187, the full-screen tag player D-171 and the edit flow D-185) with 5 sample clips (one of them a bad take, to practise Skip) and a practice reel, "My first reel".
- At each beat only the control to tap is lit and glows; everything else is dimmed and blocked.
- The person's own reels and clips are never read or changed, and all practice data is gone when the guide ends.

**Where to see it:**
- **Hub:** screens 46–53 (group "Practice guide"), every state, light and dark.
- **Prototype:** the flow "Practice guide (first run)". It is also offered at the end of "First launch (onboarding)", and Settings › Replay the guide starts it in any flow.
- **Source:** `design/prototype/assets/guide.js` and `guide.css`.

## The steps

Seven steps, with 14 beats (clips 2, 4 and 5 share one). A beat is one lit control and one note. The note shows "Step n of 7", the dots and **Skip guide**, then a **title** (what to do) and a **body** (what it does in real life).

| Step | Screen | Lit control | Title | Body | Tapping it |
|---|---|---|---|---|---|
| 1 | Home | Shooting mode switch | Going out to film? Turn on Shooting mode first. | While it's on, every new video you record waits for you in To tag. | Practice Shooting mode turns on. |
| 2 | Home, Shooting mode on | **Add 5 sample clips**, a button inside the note. The Shooting mode card is lit without a ring (look, don't tap). | Now film like you normally do. | For practice, TakeTray adds 5 sample clips, as if you'd just filmed them. | The clips land one every 0.45 s: each shows on the card, five slots in the note fill, and the line counts "Adding clips… 3 of 5". |
| 2 | Home, 5 of 5 | (none: it moves on by itself after 1.6 s) | Done: 5 clips filmed. | In real use, they land in To tag by themselves while you film. | Step 3. |
| 3 | Home | Shooting mode switch | Done filming? Turn Shooting mode off. | Then the videos you take later don't land in To tag. | Shooting mode turns off. |
| 4 | Home | To tag tab (badge 5) | Your clips went straight to To tag. | The 5 on the tab are the clips you just filmed. Tap To tag. | Opens To tag. |
| 4 | To tag | Start tagging | Your 5 clips are already here. | No digging through your gallery. Tap Start tagging. | Opens the tag player at clip 1. |
| 5 | Tag player, clip 1 | "My first reel" in the dock | Watch the clip, then tap the reel it belongs to. | For now, that's My first reel. In real use, you'll see your own reels here. | Tags the clip; the next one comes up. |
| 5 | Tag player, clip 2 | "My first reel" | One tap per clip. | The next one comes up on its own. | The same. |
| 5 | Tag player, clip 3 (the bad take: dark, shaky, blurred) | **Skip** on the right rail. The reel is blocked on this clip. | Not every take is a keeper. Tap Skip. | Skip takes it out of To tag. The video stays in your gallery, and you can bring it back from Skipped. | The clip moves to Skipped; clip 4 comes up. |
| 5 | Tag player, clips 4 and 5 | "My first reel" | Good. Back to one tap per clip. (clip 4) / One tap per clip. (clip 5) | The next one comes up on its own. | The same. |
| 5 | All done (My first reel +4 · Skipped 1) | See your reels | All 5 clips are sorted. | 4 in My first reel, 1 skipped. Next, send them to your editor: tap See your reels. | Opens Home. |
| 6 | Home | The practice reel's card | Open your reel. | Every reel you plan lives here, on Reels. | Opens the reel page. |
| 6 | Reel page | Edit video | Your reel has the 4 clips you kept, in the order you filmed them. | When you're ready to edit, tap Edit video. | The editor sheet, with all 4 clips. |
| 6 | Editor sheet | **The whole list of editors**, lit as one group. Every installed editor works; uninstalled ones stay greyed out, as in real use; "Choose clips instead" is dimmed. | Pick the app you edit in. | Tap the one you use. A practice run sends nothing. | Opens the hand-off page for that editor. Nothing is sent. |
| 6 | Hand-off page | Next | **CapCut / Instagram Edits:** In real use, {editor} opens now with your 4 clips in order. **VN:** In real use, TakeTray copies your 4 clips for VN, then VN opens. **Other app:** In real use, Android's share menu opens with your 4 clips in order. | **CapCut / Edits:** You edit there as usual. A practice run sends nothing. **VN:** VN needs its own copies. TakeTray deletes them when you tap Done editing. **Other app:** Pick any app there. A practice run sends nothing. | Step 7. |
| 7 | Done page | Finish | That's TakeTray | Shooting mode on → film → off → tag → edit. You can replay this guide from Settings. | Clears the practice data and opens the person's real Home. |

**Why every editor works (26 Nov 2026):** the first version lit only CapCut, and tapping the others did nothing, which read as broken ("Pick the app you edit in" invites a choice). Now the person picks the editor they really use, and the hand-off says what that editor does next.

**Work out the beat from the practice state, not from a step counter.** The beat follows from the route, the number of clips in, whether Shooting mode is on, what has been tagged or skipped, and whether the current clip is the bad take; see `beatOf()` in `guide.js`. Back, a resumed app and a re-entered screen then always show the right note.

## Start, replay, skip, leave

**The start card** is a modal bottom sheet on Home, shown once, the moment setup ends. It replaces the D-142 "Going out to shoot?" tip.
- A row of five step icons: On · Film · Off · Tag · Edit.
- **Title:** "Take a 2-minute practice run?"
- **Body:** "Film, tag and send to your editor, with 5 sample clips. Your own videos and reels aren't touched."
- **Start** (filled) begins step 1.
- **Skip** (text), a swipe down or a tap outside closes the card, and the D-142 tip shows as before.
- The footnote reads "You can replay it any time from Settings."
- Set `practiceGuideOffered = true` when Start or Skip is chosen. If the app is killed while the card is open, the card shows again on the next Home.

**Settings › Help › Replay the guide** (`school` icon, the line "A 2-minute practice run with sample clips") starts at step 1 at once.

**Skip guide** is on every note and on the hand-off page. It ends the guide immediately, with no confirmation (it is harmless and can be replayed):
- the practice data is dropped;
- the snackbar reads "Guide closed. Replay it any time from Settings.";
- the guide returns to where it started: from setup, Home with the D-142 tip; from Settings, Settings.

**Back** (button or gesture) during the guide opens a dialog:
- "Leave the practice run?"
- "The practice reel and clips will be cleared. You can replay the guide from Settings."
- **Keep going** / **Leave**.
- Leave works like Skip guide. Back again closes the dialog.

**Finish** (step 7) opens the real Home, with no tip and no snackbar.

**If the app is killed or the phone restarts mid-guide,** the in-memory practice data is gone and the guide doesn't resume. The person lands on their real Home; Settings can replay it.

## Practice data: never touch the real thing

- **A separate store.**
  - The guide runs inside a nested `ProviderScope`.
  - `appDatabaseProvider` is overridden with an in-memory Drift database (`NativeDatabase.memory()`), seeded with one reel, "My first reel" (Collecting, no clips), and nothing else.
  - The scope and the database are disposed when the guide ends, so nothing is left behind.
- **Sample clips:**
  - Five bundled MP4s in `app/assets/practice/`: 540 × 960, H.264, 2–6 s each, no audio, 400 KB or less each (about 1.8 MB in all). In filming order: street, food, **a bad take** (2 s, dark, shaky and out of focus, like a pocket shot), river, sunset. The bad take is flagged in the sample list, and that flag (not its position) gives it the Skip beat.
  - At start they are copied to the app's cache folder, and deleted at the end.
  - They are never written to the gallery or MediaStore.
- **No side effects.** Inside the scope, every provider that reaches outside the app is overridden with a practice stand-in:
  - the MediaStore watcher and Shooting mode's background work (`data/media`, `data/background`, `features/shooting_mode`): the practice switch only flips a flag in the memory database;
  - the camera launcher (`features/shooting_mode/views/open_camera.dart`): blocked (Open camera is dimmed); step 2's button adds the sample clips instead, so no camera, camera permission or gallery is involved;
  - editor launches and VN copies (`data/editors`, `features/editors`): the hand-off page instead;
  - notifications, backups, share and permissions: no-ops;
  - the subscription gate: always unlocked in practice, so a read-only person can still practise.
- **The person's real state carries on.** If they replay the guide while their real Shooting mode is on, it stays on in the background and real clips keep landing in the real To tag. The guide neither shows nor changes them.
- **No snackbars in practice.** Each note already says what happened, and Undo would only confuse the lesson.

## Layout (360 dp)

### The overlay: dim, hole, glow

**The overlay** sits above the route stack, in the root Navigator's overlay, so it also covers sheets and the navigation bar.

**Dim:** black at 62 % (light theme), 70 % (dark), or **38 % in the tag player** and on All done, so the clip stays watchable (watching it is part of the lesson).

**Hole:**
- The lit control's bounds plus 6 dp on every side, with the control's corner radius plus 6 (capped at half the height).
- Nothing is drawn inside it: the control shows at full colour.

**Ring:** 3 dp marigold just outside the hole: `#FFB952` in light, `#FAA800` in dark.

**Halo:** breathes from the ring out to 12 dp (75 % → 0 %), every 1.6 s, the same rhythm as the REC dot.

**Hit testing:**
- Pointers inside the hole reach the control.
- Elsewhere they are absorbed and nudge the note.
- Only the beat's own action counts. A long-press on the reel chip, for example, does not start Pick several.

**The hole follows the control** (its render box, each frame during transitions). Scrolling, the keyboard or 2× text can never misplace it.

### The note

It grows from the D-142 tooltip: the same idea (a title, a line, an arrow to the control), made wider for a guide.

**Box:**
- Full width minus 16 dp on each side; radius 20; elevation 3.
- Light theme: white (`surfaceContainerLowest`), with onSurface and onSurfaceVariant text.
- Dark theme: `inverseSurface`, with inverseOnSurface text.
- In both themes it is the brightest thing on screen after the lit control.

**Arrow:** a 14 dp square turned 45°, pointing at the centre of the control, kept 18 dp from the note's corners.

**Inside** (padding 6 / 16 / 14), from the top:
1. **The top row,** 40 dp: "Step n of 7" (labelMedium, muted), seven dots (6 dp; the current one a 16 dp marigold pill `#825500`; done dots stronger), and **Skip guide** (labelLarge, primary or inversePrimary; a 48 dp target) at the end.
2. **The title:** titleMedium, weight 700.
3. **The body:** bodyMedium, muted.

**Placement:**
- The note sits 14 dp from the hole, on the side with room, below if it fits, otherwise above.
- It stays at least 8 dp from the edges (40 dp from the top on video screens, clear of the status bar).
- It **never covers the hole.** If neither side has room (2× text), it takes the larger side, caps its height at that room, and scrolls inside.
- **At font scale 1.5 and above** the dots hide and the top row may wrap. "Step n of 7" stays.

### Step 2: the sample clips

There is no camera in a practice run. Opening the real camera would put practice clips in the person's gallery, and a fake camera was a screen to learn that real use never shows.

- **Lit:** the Shooting mode card (on), as a "look" highlight: the dim is cut around it, with no ring and no halo, and it can't be tapped (a tap nudges the note).
- **The note,** below the card, adds one control under its body: **Add 5 sample clips**. It is a filled button (40 dp, `videocam` + labelLarge), with the same marigold ring and halo as a lit control, because glow always means "tap this".
- **While the clips land:**
  - the button is replaced by five 40 × 53 dp slots (radius 8, dashed outlines);
  - each slot fills with its clip's thumbnail and pops as the clip lands;
  - the card's background shows the newest clip;
  - the To tag badge counts up behind the dim.
- **Then** the title becomes "Done: 5 clips filmed.". Step 3 follows by itself after 1.6 s.

### Step 5: the bad take

- Clip 3 plays as a dark, tilted, blurred accidental take. The bundled clip itself looks like this, so the app adds no effect.
- **Skip** (the 64 dp rail button) is lit instead of the reel; the dock is dimmed, and tapping the reel does nothing.
- After the skip, the All done summary reads "My first reel +4 · Skipped 1", and the reel holds the 4 clips that were kept.

### The hand-off page (step 6)

- **Top:** the guide's top row (Step 6 of 7 · Skip guide).
- **A dark "editor" card,** radius 24:
  - the editor's tile and name, with a "Practice preview" tag;
  - a 150 dp preview with clip 1 and a play mark;
  - a timeline of the 4 clips, numbered 1–4 in marigold badges, in filming order.
- **Text:** the headline (headlineSmall), then the body (bodyLarge).
- **Next** (filled, large) is pinned to the bottom.

The card is a neutral stand-in, never the editor's own look or logo.

### The done page (step 7)

- **Top:** "Step 7 of 7". There is no Skip guide here.
- **The loop:** five 52 dp tiles in a row with chevrons between them:
  - On: secondaryContainer;
  - Film: a red record dot;
  - Off: plain;
  - Tag: marigold;
  - Edit: primary.

  At 2× they stack as a list.
- **Text:**
  - "That's TakeTray" (headlineSmall);
  - "Shooting mode on → film → off → tag → edit." (bodyLarge, onSurface, weight 600);
  - "You can replay this guide from Settings."
- **A safety line** (`verified_user`, bodySmall): "Finish clears the practice reel and clips. Your own reels stay as they are."
- **Finish** (filled, large) is pinned to the bottom. The body scrolls at 2×.

### The start card

- A standard bottom sheet (surfaceContainerLow, radius 28 at the top).
- **The loop,** small: 40 dp tiles, labelMedium. It hides at 2×.
- **Title:** headlineSmall. **Body:** bodyLarge.
- **Start** (filled, large, full width) and **Skip** (text, full width). They stay pinned at the bottom of the sheet when the text is large.
- **The footnote** (bodySmall) hides at 2×.

## Motion

| Moment | Motion |
|---|---|
| The guide starts | The dim fades in, `medium2` (300 ms), standard. The ring appears with it. The note fades in and moves 8 dp toward the control, `short4` (200 ms), emphasizedDecelerate. |
| Next beat, same screen | The hole glides to the new control (position, size and radius together), `medium2`, emphasized. The note crossfades and moves to its new place, `short4`. |
| Next beat, another screen | The screen's own transition runs under a steady dim. When the route settles, the hole appears on the new control with a pop (the halo starts at 10 dp and settles to the ring), `medium1` (250 ms), emphasizedDecelerate. Then the note comes in. |
| The glow | Halo 0 → 12 dp, 75 % → 0 %, every 1.6 s, standard. |
| A tap outside the hole | The note scales 1 → 1.03 → 1 (240 ms) and gets a 3 dp marigold outline for 600 ms. The halo flashes once to 8 dp. No haptic. |
| Tagging in the tag player | Exactly as in real use (the reel fills, a tick, 400 ms hold, the next clip slides up). The hole stays on the reel. |
| Sample clips (step 2) | One clip lands every 450 ms: its slot pops (`short4`) and the card's picture crossfades. Step 3 follows 1.6 s after the fifth. |
| Skip (step 5) | Exactly as in real use: the clip leaves with the same exit as a tag, with haptic `REJECT`. |
| Hand-off | The 4 timeline clips slide in from the right, 110 ms apart, `medium2` each. |
| Reduced motion | **Glow:** a still 3 dp ring plus a soft 4 dp ring at 38 %, with no halo. **Hole:** jumps instead of gliding. **Notes:** fade only, 150 ms; no scale on a nudge, only the outline. **Clips:** all 5 sample clips land at once; the hand-off clips appear at once. |

## Accessibility

**TalkBack order on every beat: the note, then the lit control, then Skip guide.**
- The note is announced when each beat appears: "Practice guide, step 1 of 7. Going out to film? Turn on Shooting mode first. While it's on, every new video you record waits for you in To tag."
- Focus then moves to the control: "Shooting mode, switch, off".

**Everything dimmed is hidden from TalkBack.**
- The overlay uses `BlockSemantics`.
- Because that also hides the real control, **the overlay re-exposes the lit control** over the hole: the same label, role and state, and a double-tap runs the same action.

**Changing text is announced** (the body is a polite live region):
- "Adding clips… 3 of 5";
- the new note on clip 2 ("One tap per clip").

After clips 2–4, focus stays on the reel button, so tagging is one double-tap per clip.

**Labels:**

| Control | Label |
|---|---|
| Add 5 sample clips | "Add 5 sample clips" |
| The slots | Hidden; the live line says the count |
| Skip (step 5) | "Skip this clip" (unchanged) |
| The loop | "Shooting mode on, film, off, tag, edit" |
| Hand-off card | "CapCut with clips 1, 2, 3 and 4 in filming order" |

**Pages:** the hand-off and done pages focus their heading when they appear.

**Touch targets:** all at least 48 dp (Skip guide's is 48 dp, though its pill is drawn at 40 dp).

**Contrast (measured):**

| Theme | Title | Body | Skip guide |
|---|---|---|---|
| Light (on white) | 17.1:1 | 9.4:1 | 6.4:1 |
| Dark (on inverseSurface) | 10.2:1 | 5.6:1 | 5.0:1 |

The marigold ring against the dim is 3.8:1 (light) and 10.3:1 (dark), above the 3:1 needed for non-text.

**Colour is never the only cue.** The lit control is also the one the arrow points at and the one the note names.

**2× text:**
- notes wrap and never cover the lit control;
- the tag player dock goes to one column;
- Next and Finish stay pinned.

## Strings

| Where | Key | Text |
|---|---|---|
| Start card | `guideStartTitle` | Take a 2-minute practice run? |
| | `guideStartBody` | Film, tag and send to your editor, with 5 sample clips. Your own videos and reels aren't touched. |
| | `guideStart` / `guideSkip` | Start / Skip |
| | `guideStartFoot` | You can replay it any time from Settings. |
| Loop | `guideLoopOn` … `guideLoopEdit` | On · Film · Off · Tag · Edit |
| Note | `guideStep` | Step {n} of 7 |
| | `guideSkipGuide` | Skip guide |
| Beats | `guide1Title`, `guide1Body` … | As in the table under "The steps" |
| Step 2 | `guideFilmTitle`, `guideFilmBody`, `guideAddSamples`, `guideAdding`, `guideFilmedTitle`, `guideFilmedBody` | Now film like you normally do. · For practice, TakeTray adds 5 sample clips, as if you'd just filmed them. · Add 5 sample clips · Adding clips… {n} of 5 · Done: 5 clips filmed. · In real use, they land in To tag by themselves while you film. |
| Step 5 | `guideSkipTitle`, `guideSkipBody`, `guideBackToTagging`, `guideSortedTitle`, `guideSortedBody` | Not every take is a keeper. Tap Skip. · Skip takes it out of To tag. The video stays in your gallery, and you can bring it back from Skipped. · Good. Back to one tap per clip. · All 5 clips are sorted. · {kept} in My first reel, {skipped} skipped. Next, send them to your editor: tap See your reels. |
| Editor beat | `guideEditorBody` | Tap the one you use. A practice run sends nothing. |
| Hand-off | `guideSendTitle` / `guideSendTitleAny` | In real use, {editor} opens now with your 4 clips in order. / In real use, the app you pick opens now with your 4 clips in order. |
| | `guideSendTitleVn`, `guideSendBodyVn`, `guideSendTitleShare`, `guideSendBodyShare` | In real use, TakeTray copies your 4 clips for VN, then VN opens. · VN needs its own copies. TakeTray deletes them when you tap Done editing. · In real use, Android's share menu opens with your 4 clips in order. · Pick any app there. A practice run sends nothing. |
| | `guideSendBody`, `guideSendTag` | You edit there as usual. A practice run sends nothing. · Practice preview |
| | `guideNext` | Next |
| Done | `guideDoneTitle`, `guideDoneLine`, `guideDoneReplay`, `guideDoneSafe`, `guideFinish` | That's TakeTray · Shooting mode on → film → off → tag → edit. · You can replay this guide from Settings. · Finish clears the practice reel and clips. Your own reels stay as they are. · Finish |
| Practice reel | `guideReelName` | My first reel |
| Settings | `settingsReplayGuide`, `settingsReplayGuideSub` | Replay the guide · A 2-minute practice run with sample clips |
| Leave dialog | `guideLeaveTitle`, `guideLeaveBody`, `guideKeepGoing`, `guideLeave` | Leave the practice run? · The practice reel and clips will be cleared. You can replay the guide from Settings. · Keep going · Leave |
| Snackbar | `guideClosed` | Guide closed. Replay it any time from Settings. |

## Code to change

**New: `app/lib/features/practice_guide/`**
- `practice_scope.dart`: the nested `ProviderScope` with the in-memory database and the stand-ins above.
- `practice_guide_controller.dart`: the beat, derived from the practice state; start, skip, leave and finish.
- `practice_handoff_screen.dart`, `practice_done_screen.dart`; step 2's note control (the button, then the slots).
- `practice_start_sheet.dart`, `leave_practice_dialog.dart`.
- `practice_samples.dart`: the asset list.

**New in `packages/taketray_ui`:**
- `TtCoachOverlay`: the dim with a rounded hole, the ring and halo, hit testing that passes through the hole, and the TalkBack proxy for the lit control.
- `TtCoachNote`: the box, the arrow, the top row and the placement.
- Goldens for both.

**Finder keys on each lit control** (`Key('guide.shootingSwitch')`, `guide.shootingCard`, `guide.skip`, `guide.toTagTab`, `guide.startTagging`, `guide.reelChip`, `guide.seeReels`, `guide.reelCard`, `guide.editVideo`, `guide.editorList`), in:
- `shooting_mode_section.dart`
- `app_shell.dart`
- `reels_screen.dart`
- `tag_player_screen.dart`
- `reel_detail_screen.dart`
- `editor_sheet.dart`

**Seams,** so practice can swap them:
- editor launches (`editor_sheet.dart`, `open_share.dart`).

**Onboarding:** `reels_step_screen.dart` (and its "Not now" path) lands on Home with the start card instead of the D-142 tip. `shooting_tip.dart` is unchanged and shows after Skip.

**Settings:**
- `settings_screen.dart`: Help › Replay the guide;
- `settings_repository.dart`: `practiceGuideOffered`.

**Elsewhere:**
- `router/routes.dart`: the hand-off and done routes.
- `l10n/app_en.arb`: the strings.
- `pubspec.yaml`: the assets.
- `docs/flow.md`: update in the same commit.

## Tests

**Unit:** the beat for every practice state.

**Widget:**
- Only the lit control acts; any other tap leaves the state unchanged (and nudges).
- A long-press on the reel chip does nothing.
- Step 2: Add 5 sample clips lands 5 clips in the practice To tag; the lit card can't be tapped; step 3 follows by itself.
- Step 6: every installed editor in the sheet opens its own hand-off page; uninstalled ones and Choose clips instead do nothing.
- Step 5: on the bad take only Skip works (the reel is blocked); it ends in Skipped, and the reel holds 4 clips.
- Back opens Leave; Keep going returns; Leave and Skip guide drop the practice scope.
- Finish lands on the real Home; Skip from setup shows the D-142 tip.
- **Isolation:**
  - run the whole guide over a real test database holding reels and clips, and assert it is byte-identical before and after;
  - assert nothing is written to MediaStore, no notification is posted, and no editor intent is sent.
- The start card shows once (`practiceGuideOffered`).
- TalkBack order (semantics tree): note → lit control → Skip guide.

**Goldens:** every state on screens 46–53, light and dark, at 1× and 2×, plus reduced motion.

**Patrol (on the phone):**
- the full run from setup to Finish;
- Replay from Settings, then Skip guide;
- with CapCut uninstalled (it stays greyed out; the others work).

**By hand on the S24:**
- the glow and glide feel calm at 120 Hz;
- the note never covers the control at font size max;
- TalkBack reads each note and then lands on the control.
