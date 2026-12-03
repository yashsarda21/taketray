<p align="center">
  <img src="docs/assets/taketray-logo.svg" width="128" height="128" alt="TakeTray logo: clip cards dropping into a marigold tray">
</p>

<h1 align="center">TakeTray</h1>

<p align="center"><b>Shoot now. Sort later.</b><br>
Every clip you shoot, sorted into the right reel.</p>

---

## What it is

TakeTray is an Android app for Instagram reel creators who film a lot and lose the good clips among thousands of videos.

1. **Turn on Shooting mode** and film with your phone's normal camera.
2. **New videos land in To tag.** In spare moments, watch each one and tap the reel it's for (*London Food*, *Day 1 Vlog*…), or skip it.
3. **At edit time**, send a reel's clips straight to **CapCut** or **Instagram Edits**, or to **VN** through a temporary folder that is cleaned up afterwards.
4. **Save reference reels** by sharing an Instagram link into TakeTray.

Your original videos are never changed, moved or deleted. TakeTray only remembers which clip belongs to which reel.

**Fully offline and private:** no account, no analytics, no ads, and the release app has no internet permission. Everything stays on your phone. Payments are handled by Google Play; TakeTray never sees your payment details.

Built with Flutter, for Android 11 and newer. Free for a week, then a monthly or yearly subscription through Google Play; without one, everything you made stays readable.

## Progress

The app is built in phases. Each phase is planned, built in small tested steps, reviewed, checked on a real phone (Samsung Galaxy S24 Ultra), and only then merged.

| Phase | What it covers | Status |
|---|---|---|
| 0 | Foundation | ✅ Done |
| 1 | Design system | ✅ Done |
| 2 | Data layer | ✅ Done |
| 3 | Finding your videos (Android media bridge) | ✅ Done |
| 4 | Reels screens | ✅ Done |
| 5 | Tagging (To tag and the tag player) | ✅ Done |
| 6 | Background detection and notifications | ✅ Done |
| 7 | Adding friends' videos (Add videos and Manual mode) | ✅ Done |
| 8 | Sending clips to editors (CapCut, Edits, VN) | ✅ Done |
| 10 | Onboarding and Settings: 10A first launch, 10B Settings (moved ahead of Phase 9, D-134) | ✅ Done |
| 9 | Reference reels: 9A references in the app, 9B Sharing in | 9A merged (#9; S24 tests 4/4, hand checks passed; release install with 9B); 9B done on the S24 (hand checks passed; release share proven after the entry-point fix) |
| 12 | UI refresh: glass everywhere and the full-screen tag player (ahead of Phase 11, as 10 came before 9); 12B: edit flow and calm Home | 12 done on the S24 (Patrol 13/13 files; hand checks 24/24); 12B built, phone check pending |
| 13 | Photos in reels: add photos in a reel, and send them to editors with the videos | Built, phone check pending |
| 14 | First-run practice guide, and Ready to edit asked on the return | Built, phone check pending |
| 15 | The free week and the subscription | Built, Play hand-off and phone check pending. **Next: Phase 11** |
| 11 | Release prep for the Play Store | Planned |

### Phase 0: Foundation
- Project set-up as a workspace, with a pinned Flutter version (3.47.7).
- One command, `tool/check`, runs formatting, strict analysis, style rules and every test.
- The app starts on a simple shell with three tabs (Reels, To tag, Settings), with app-wide strings, navigation and state handling in place.
- A local, private error log (no video names or paths in it).
- On-device tests with Patrol on the S24.

### Phase 1: Design system
- `packages/taketray_ui`: the TakeTray look as reusable building blocks, including colours and fonts from the design tokens, light and dark themes, and about 30 components (buttons, reel cards, clip tiles, the tag panel, player controls, sheets, dialogs and more).
- Every component has screenshot tests in light and dark, at normal and extra-large text, plus accessibility checks (tap-target size, labels, contrast).
- **TakeTray UI**: a catalogue app (Widgetbook) that shows every component and state.
- The app shell uses the new look: a floating tab pill, and status-bar icons that stay readable.

### Phase 2: Data layer
- **The database**: a SQLite file on the phone (via Drift) holding reels, clips, the To tag list, reference links, VN folders, settings and a time-zone record. It has upgrade (migration) safety checks for future versions.
- **Rules**:
  - Reel names are up to 40 characters, and each emoji counts as one.
  - Every form of the same Instagram link is saved once.
  - A second VN folder with the same name becomes "Goa (2)".
- **Repositories**: safe ways to create reels, tag clips (with Undo), skip and restore, add references and change settings. Lists update themselves. A clip that's in no reel and not in To tag is cleaned up automatically.
- **Backup**: export everything to one JSON file and import it back. A broken file is refused before anything is touched, so data is never lost.
- **Quality gates**:
  - at least 80 % test coverage for the data and rules code (currently about 97 % and 90 %)
  - a check that generated code is up to date
  - automatic checks on GitHub for every push
- **TakeTray Dev**: debug builds and on-device tests install as a separate app, so tests never touch your real data.
- **Learning guide**: [docs/learn/phase-2-data-layer.md](docs/learn/phase-2-data-layer.md) explains the whole phase in plain English, with the real code.
- **GitHub checks**: every push runs the full `tool/check` on GitHub's Linux machines. Screenshot tests keep a separate, exact set of pictures for Linux, and text readability (contrast) is measured from the real colours, so it gives the same result on every computer. How it all works: [docs/learn/github-automatic-checks.md](docs/learn/github-automatic-checks.md).

### Phase 3: Finding your videos
- **Shooting mode**: a switch on the Reels tab. Turn it on and film with your phone's normal camera; TakeTray looks for the videos you shoot from that moment on. The card shows since when it has been on and has an **Open camera** button.
- **To tag**: the new videos land here, oldest first, as a grid with each video's picture, the time it was shot and its length. Open the tab and TakeTray checks for new videos first. When Shooting mode is off but videos are waiting, the Reels tab said how many and how much video that is in a banner (since Phase 12B the off Shooting mode card says it in its own line, "Off · 23 clips still to tag"). (Tagging itself comes in Phase 5.)
- **Thumbnails**: a small picture for every video, made once and kept on the phone (up to 64 MB, tidied up each time the app starts). If Android ever gives a number to a different video, the old picture is never shown for it.
- **Manual mode and the access banner**: TakeTray asks Android for permission to see your videos, and only videos. If you share only some of them ("Select photos and videos") or say no, a banner says **Manual mode** and offers **Allow full access**. If Android takes the permission away later, the banner says **TakeTray can't see your videos**. Either way, nothing is removed just because TakeTray cannot see it.
- **Add earlier videos**: from the Shooting mode card (since Phase 12B an **Earlier videos** chip, shown while Shooting mode is on and TakeTray has full video access, and gone after an add until Shooting mode is turned off and on again) or the ⋮ menu of To tag, on or off. **Today** adds at once; **Choose dates…** opens a calendar for any from-to range, counts the videos first and asks "N videos found. Add them to To tag?" before adding anything. A snack with **Undo** follows.
- **Noticing deleted videos**: a video you delete in the Gallery leaves To tag when you come back to TakeTray. A clip that is already in a reel stays there, marked as missing. If Android rebuilds its media library, TakeTray finds your clips again by their size, length and date. When it is not sure, it calls the clip missing instead of showing the wrong video.
- **Time zones**: a clip is dated in the zone you were in when you shot it, even if you changed zone while TakeTray was closed.
- **No Google backup**: Android no longer copies TakeTray's data to Google or to a new phone, because its video numbers only mean something on the phone that made them. Export / Import (Phase 10) is the same-phone backup.
- **Phone tests**: on-device tests on the S24 give TakeTray access through the real Android dialog, put a test video into a folder of its own (`Movies/TakeTray Test`), check that it appears in To tag with its picture and leaves when deleted, and try Add earlier videos and Undo. They never read or delete your own videos, and the release check fails if any of this test code ends up in the app that ships.
- **Quality gates**:
  - more than 100 tests of the Android side run on a laptop in every `tool/check` and on GitHub, the video ones as four Android versions
  - the coverage check now counts files that no test loads
  - the release check also confirms the app asks only for video access and has no internet permission
  - the date logic is tested again with the clock set to London, where the clocks change
- **Learning guide**: [docs/learn/phase-3-media-bridge.md](docs/learn/phase-3-media-bridge.md) explains the whole phase in plain English, with the real code.

### Phase 4: Reels
- **Home (the Reels tab)**:
  - the Shooting mode card at the top;
  - tabs (All, Collecting, Ready, Published), each with its count (filter chips until Phase 12B);
  - your reels as cards: the oldest clip as the cover, the status, how many clips, how much video, and how many are missing (calm cards since Phase 12B: the cover alone, the words under it);
  - a **+ New** pill in the header (a floating **New reel** button until Phase 12B; the first-time Home keeps its **New reel** button);
  - "On since" updates at midnight;
  - if the camera can't be opened, TakeTray says so.
- **Creating and editing a reel**:
  - a name of up to 40 characters; two reels can't share a name;
  - optional shot ideas, up to 1,000 characters;
  - the status (Collecting, Ready to edit, Published).
  - If saving fails, the message shows inside the sheet, with what you typed kept.
- **Deleting a reel**: it asks first and says your videos stay in your gallery. **Undo** brings the reel back with all its clips.
- **Reel page**:
  - the full name, the status (tap it to change it), the clip count and length, and the shot ideas;
  - clips grouped by the day they were shot ("Day 1 · Sat 12 Oct");
  - an "in 2 reels" badge on a clip that is in more than one reel;
  - a grey tile with **Remove** for a clip whose video is gone.
  - Opening a reel checks that its videos are still on the phone.
- **Several clips at once**: long-press a clip to select it. Then:
  - **Add to another reel** (to one or more reels);
  - **Move to another reel**;
  - **Remove from this reel**;
  - **+ New reel** right in the picker.
  - Every change shows a message with **Undo**, which still works after you leave the page.
- **Clip viewer**:
  - full screen on black, playing the original video straight from your gallery (never a copy);
  - swipe or tap the arrows between clips; sound on or off; a scrubber;
  - the reels the clip is in;
  - Add to reel, Move and Remove.
  - If a video can't be played, it says so and offers to remove it from the reel.
- **Times where you shot**: a clip filmed in London and tagged later in India shows London time and sits under its London day. The viewer adds "London time". The phone's own time-zone rules are used, so nothing needs updating.
- **Undo you can trust**: Undo puts back exactly what changed, with the same clips. If Android gave a clip's number to a different video in the meantime, the clip comes back as missing, never as the wrong video.
- **Phone tests**: on the S24, the app creates a reel, renames it, marks it Ready to edit, adds a test video, plays it in the viewer, removes it and undoes that, then deletes the reel and undoes that. The whole on-phone suite passes (8 tests, 1 skipped on purpose).
- **Quality gates**:
  - the release check now also rejects the network-state and keep-awake permissions that the video player library tries to add; TakeTray never goes online;
  - more date tests run with the clock set to London.
- **Learning guide**: [docs/learn/phase-4-reels.md](docs/learn/phase-4-reels.md) explains the whole phase in plain English, with the real code.

### Phase 5: Tagging
- **To tag, grouped into scenes**:
  - clips shot less than 10 minutes apart on the same day form a scene, with its time range ("1:05–1:20 PM"), clip count and length;
  - a day header when the clips span several days, and a summary line ("23 clips · 4 scenes · 12 min");
  - **Tag scene** puts a whole scene into one or more reels at once;
  - **Start tagging**, or tap any clip to start tagging from it;
  - long-press to select clips, then **Tag** or **Skip** them;
  - **Skip all** asks first, then moves everything to Skipped, with **Undo**;
  - if the list can't load, it says so and offers **Try again**.
- **The tag player** (full screen, on black):
  - the clip plays muted (tap to unmute) and loops while you decide;
  - **one tap on a reel** tags the clip and moves to the next; a short tick on the chip first, so a double tap tags only once;
  - **Pick several** (or long-press a reel) puts one clip into several reels, and stays on from clip to clip until you turn it off;
  - **Same as previous** repeats the last clip's reels; **Skip** moves it to Skipped;
  - **+ New reel** right in the player, and the clip goes into it;
  - Collecting reels are open; Ready to edit and Published reels are folded under "Other reels";
  - "4 of 23" with the scene, a progress bar, arrows and swipe to move without tagging;
  - **Undo** takes the clip back out of the reel and returns you to it, even after you've closed the player;
  - closing the player during the tick cancels the tap;
  - **All done!** shows how many clips went into each reel.
- **Skipped**: skipped clips by day; tap one to put it back in To tag, or select several and **Restore**, each with **Undo**. Your videos stay in your gallery.
- **Phone tests** on the S24: tag a day of 40 test clips (one tap, Pick several, Same as previous, Skip), Undo going back, Skip all and Restore, Tag scene, and Undo after switching tabs. The whole on-phone suite passes (13 tests, 1 skipped on purpose). On the tiny test clips the next clip starts within about half a second of a tap; real camera clips are checked by hand.
- **Learning guide**: [docs/learn/phase-5-tagging.md](docs/learn/phase-5-tagging.md) explains the whole phase in plain English, with the real code.

### Phase 6: Background detection and notifications
- **New clips while TakeTray is closed**: with Shooting mode on, a notification ("2 new clips to tag") appears 5 minutes after your last clip (each new clip restarts the wait, so never in the middle of a shoot), with the normal notification sound once, and not while a take is still being recorded (a camera app that adds its video only when you stop cannot be seen mid-take); later count changes are silent, and tapping it opens To tag. The evening reminder waits for the same quiet, and is skipped when the quiet only comes after midnight. Android runs this check when it chooses, so a hot phone can delay it; the next app open always finds every clip.
- **Evening reminder**: once a day at the evening time, "You shot 3 clips today. Tag them?" if clips shot today are waiting. It leaves the shade once you tag them, the next day, or when the reminder is off.
- **Still shooting?**: a reminder in the shade when Shooting mode has been on for a long time, with **Turn off** and **Keep on**. Turn off from the shade adds only the clips shot before the tap, from every storage, even an SD card put in mid-shoot. In the app, a dialog asks once.
- **Notification permission**: asked once, the first time you turn Shooting mode on. The Settings screen shows whether notifications are allowed, and a help screen explains, phone by phone (with a Samsung button), how to stop the system from silencing them.
- **Survives restarts**: reminders and the new-clips check are set up again after a phone restart, an app update or a time change.
- **Safer scans**: clips that lose their link when Android rebuilds its media library are matched back (within 24 h), and a new SD card starts at the shoot's start, so old videos don't flood To tag.
- **Still offline and light**: only two permissions added (notifications, and starting after a restart). No exact alarms, no always-running service, no internet.
- **Phone tests** on the S24: the new-clips notification opening To tag, turning off removing it, the evening reminder's count, the real evening alarm, Still shooting? Turn off adding only pre-tap clips, the dialog, and one waiting check after bursts of new videos. Every on-phone test file passes. The physical buttons in the shade and opening from a notification are checked by hand ([docs/dev-setup.md](docs/dev-setup.md)).
- **Learning guide**: [docs/learn/phase-6-background.md](docs/learn/phase-6-background.md) explains the whole phase in plain English, with the real code.

### Phase 7: Add videos and Manual mode
- **Add videos**: a button on To tag and on a reel's page for clips TakeTray did not see you shoot (a friend's WhatsApp or Quick Share video, a clip from an action camera or an SD card):
  - a list of your phone's video folders, with how many videos each holds;
  - open a folder to see its videos as a grid (newest first; it loads a page at a time, so a folder with thousands of videos stays smooth), tick the ones you want and tap **Add**;
  - clips already in To tag or in a reel are marked ("In To tag", "In this reel"), and tapping one says "Already added";
  - WhatsApp's **Sent** folder is never shown, because it holds copies of your own videos;
  - **Undo** takes back only what that add made, and still works after you leave the screen;
  - a one-time tip, "Keep friends' clips sharp", suggests asking friends to send videos as HD or by Quick Share to keep full quality.
- **Manual mode**: when you share only some of your videos with TakeTray, or none, **Add videos** opens a sheet that opens Android's own photo picker. You choose videos there and TakeTray adds them, with the same message and **Undo**. **Allow full access instead** asks Android for full access, so next time you get the folder list. What you pick is kept even if you close the sheet while the picker is open.
- **Picked videos stay yours to keep**: they keep working after you close the app or restart the phone, they get a picture like any other clip, and TakeTray gives back Android's saved permission for a picked video only when no clip uses it any more.
- **If a picked video can't be read** (deleted in the gallery, or an SD card or USB drive taken out), its tile is shown as missing, never deleted for you. In To tag, in Skipped and in a reel, a missing tile has **Remove**, with **Undo**, and it comes back by itself if the video can be read again.
- **Clear messages**: "3 videos added to To tag", "Already added", or "Couldn't add 2 videos." when some could not be kept. A reel's page now shows the same banner as To tag when TakeTray can't see your videos, so a screen closing because access was lost always says why.
- **Phone tests** on the S24: adding from a folder to To tag, with the marks, "Already added" and Undo; adding to a reel; and the Sent folder staying hidden. All three passed the first time, and a deliberately wrong expectation failed as it should. Every other on-phone test file passes, and the background tests, where one flow timed out while the phone was warm (the heat hold from Phase 6), passed 7 of 7 when re-run on a cool phone (thermal status 0, 2026-11-13). The photo picker itself can't be used by a test, so the owner checked it by hand ([docs/dev-setup.md](docs/dev-setup.md), Phase 7 check, 14 steps): all behaved as written.
- **Quality gates**: the whole `tool/check` suite is now about 3,040 tests, and the release check still confirms no internet permission and no test-only code.
- **Still to come**: friends' and other devices' folders are added by hand only; watching them automatically belongs to the Watched folders screen in Phase 10.
- **Learning guide**: [docs/learn/phase-7-add-videos.md](docs/learn/phase-7-add-videos.md) explains the whole phase in plain English, with the real code.

### Phase 8: Editor handoff
- **Edit video**: a button on a reel's page. It opens a sheet of editors for the whole reel; **Choose clips instead** lets you pick some first (Phase 12B; before it you ticked clips on a picking screen and tapped **Continue**). Clips always go in shooting order, and your originals are never changed.
  - **CapCut and Instagram Edits** get the original clips in one share, so they open in one new project. A grey row says "Not installed" when the editor is missing.
  - **VN** cannot take several shared clips, so TakeTray makes temporary copies in `Movies/TakeTray/<reel name>/`. VN's picker shows that folder.
  - **Share** (in the clip viewer, and for clips ticked on a reel's page) sends clips to any other app through Android's own chooser.
- **Copying for VN, with TakeTray open**: first a screen checks there is enough space and keeps a reserve free. While it copies, a screen shows the progress, keeps the phone awake and says "Keep TakeTray open until copying finishes". There is no background service and no notification. A full phone, a stopped copy and clips that failed each have their own screen with **Try again** (it copies only the rest). If Android closes TakeTray mid-copy, the finished copies are kept and the half-written file is removed. **Cancel**, then **Stop**, deletes what the job copied.
- **The reel page while you edit**: a banner says "Editing in CapCut" (or Instagram Edits, or VN). Clips tagged since you started show under "New since you started editing", and the rest under "In your edit". Removing a clip from the reel deletes its copy too.
- **Done editing**: asks "Have you exported your video?", deletes the copies (the originals stay in your gallery), shows how much space came back, and offers to mark the reel Published.
- **Adding clips later**: for VN, **Copy to VN folder** adds only the new clips to the same folder. For CapCut and Edits, the new clips are copied into the reel's folder, and the editor's **+** shows that folder as an album named after the reel (a second batch works the same way).
- **A reminder after 3 days**: "Wedding copies are using 1.2 GB" over "Done editing? Tap to clean up." One notification per reel; tapping it opens the Done editing question.
- **Storage screen** (Settings, "Storage used by VN copies"): what the copies cost, one row per reel with **Delete** (it asks the same question as Done editing), and copies left from an earlier install under "Not linked to a reel". Those are deleted only after Android's own consent dialog. Add videos never offers TakeTray's own copy folders.
- **Under the hood**: the database is now schema 2 (which editor a reel is in, when each copy was made, which clips were sent). The release check still confirms no internet permission, no foreground service and no wake lock.
- **Phone tests** on the S24: sending 3 clips to CapCut in one share, an editor that is not installed, a real VN copy of 3 clips with the screen kept on, cancelling a copy, adding a clip later, removing a clip during a session, sharing from the viewer, and the reminder's tap. All 8 passed after one fix to the test (a greyed row cannot be tapped like a button), and a deliberately wrong expectation failed as it should. Every other on-phone test file passes (23 tests) and the release check says `RELEASE PERMISSIONS OK`. The real editors, Android's consent dialog and large copies can't be driven by a test, so the owner checked them by hand ([docs/dev-setup.md](docs/dev-setup.md), Phase 8 check, 12 steps, 2026-11-15): all behaved as written. The hand checks also found a red error screen, caused by TakeTray changing a screen's state while the screen was still being built; it is fixed and did not come back.
- **Still to come**: copying in the background with a foreground service, and moving clips into a reel album instead of copying, are parked in [docs/later.md](docs/later.md) until users ask. The on/off switch for the reminder belongs to Settings in Phase 10.
- **Learning guide**: [docs/learn/phase-8-editor-handoff.md](docs/learn/phase-8-editor-handoff.md) explains the whole phase in plain English, with the real code.

### Phase 10A: First launch
Phase 10 was moved ahead of Phase 9 (decision D-134): nothing in it needs reference reels, and Phase 9 will later plug "save a reference on the first launch" into this onboarding. It is built as two branches, 10A (first launch) and 10B (Settings).

- **Animated launch splash**: on every launch the tray icon rises in, two clips drop into it and the tray squashes slightly as it catches them, in under a second (920 ms), once, never looping. When the first screen is ready the splash fades out in 200 ms and never makes you wait for the animation to finish. Android 11 shows the still icon, and "Remove animations" shows the finished icon.
- **The B · Tray welcome**: on the first launch, a welcome screen plays a 3.6 s intro (three clips drop into a tray, each reel tab pops on, the count ticks up to "23 takes · 3 reels", then the headline "One tray for every take" rises into place). **Get started** works from the first frame and a tap on the picture skips to the end. The intro plays once: if you close the app and come back before finishing, you see the welcome's final frame, never a blank app. With "Remove animations" on, it shows the final frame at once.
- **Onboarding steps in TakeTray's own words**: **video access** (why TakeTray needs it, then Android's own question with a hint to choose "Allow all", and a clear look for "not allowed" with a way to carry on in Manual mode), **notifications** (asked on Android 13 and newer, with "Not now" allowed) and **planning your first reels** (type names or tap ideas such as Food, then **Create 2 reels** or **Skip for now**; the reels are saved all together or not at all). Back goes to the previous step; "onboarding done" is saved only when the last step finishes.
- **The Shooting mode tip**: once, on Reels, a small tip with a ring around the Shooting mode card points at the switch. **Got it**, or turning Shooting mode on, removes it for good.
- **Under the hood**: a router redirect keeps every other screen away until onboarding is done; the three first-launch flags are phone state, so an export and import never carries them.
- **Phone tests** on the S24 (Android 17): four on-device flows (a fresh phone, Manual mode, closing midway, and the Home tip with the Shooting mode switch). The first two runs found faults in the test harness, not the app (Patrol's typing closed the keyboard connection, and an empty lifecycle state made Android 16 and newer close the app on Back); both were fixed and the third run passed 4 of 4. All nine older on-device test files passed once more. The splash, the intro's smoothness, TalkBack, a real kill and Android's own settings page cannot be driven by a test, so the owner checked them by hand ([docs/dev-setup.md](docs/dev-setup.md), Phase 10A check): checks 1 to 19 all passed, and the release build installed over the real app showed onboarding once and kept its data. (The blur behind Android's own permission dialog is the system's, not TakeTray's.)
- **Still to come**: the full Settings screen, Watched folders, Export and import and the error log are Phase 10B; reference reels are Phase 9.
- **Learning guide**: [docs/learn/phase-10a-first-launch.md](docs/learn/phase-10a-first-launch.md) explains the whole phase in plain English, with the real code.

### Phase 10B: Settings
- **Every reminder switch reaches the background**: besides the evening reminder, "Remind me to turn it off" (Still shooting?) and "VN copies reminder" now have their own switches, and each one changes what the background job and Android's alarms do, not only what is saved. Switching the evening reminder off also removes one that is already showing, without opening the app.
- **The full Settings screen**, in seven groups: Shooting mode, Reminders (with the reminder time, shown in the phone's 12 or 24-hour style), Clips (Watched folders, Storage used by VN copies), Help (Notifications not arriving?, Send error log), Your data (Export and import), Permissions (Video access, Notifications) and About (the privacy line and the version). Every change is saved safely even when two switches are tapped at once.
- **Watched folders**: choose which folders TakeTray looks in for new videos, with an on/off switch for each. Chat-app folders such as WhatsApp Video can be watched, with a warning on the row. Only videos that arrive after a folder is turned on are picked up, and TakeTray's own folders are refused.
- **Export and import**: a backup is one file you save with Android's own document picker, with the date of the last backup shown on the row. An import brings back your reels, clips and settings, says "X of Y clips found" (clips are matched to the videos on this phone), keeps this phone's own state (onboarding, the last backup date) and **refuses while VN copies are being made**. Nothing leaves the phone and no storage permission is needed.
- **Send error log**: shares the log through Android's share sheet (mail, chat or save), with no reel names and no video names in it.
- **Allowed permission rows open Android's settings** (an owner request from the S24): Android does not let an app take back its own permission, so when Video access says "All videos" or Notifications says "Allowed", tapping that row opens TakeTray's page in Android's settings, where it can be turned off.
- **Phone tests** on the S24 (Android 17): five on-device flows (the switches, the switches reaching the background, a watched folder, export then import, and Send error log). The first run passed 4 of 5; the Send error log flow failed because the test's safety fake refused to open the share sheet, a fault in the test and not the app. It now uses the real share sheet, and the second run passed 5 of 5. The real folder and document pickers, the look against the prototype, TalkBack and a real reminder arriving cannot be driven by a test, so the owner checked them by hand ([docs/dev-setup.md](docs/dev-setup.md), Phase 10B check): checks 1 to 18 all passed, including the new permission rows.
- **Learning guide**: [docs/learn/phase-10b-settings.md](docs/learn/phase-10b-settings.md) explains the whole phase in plain English, with the real code.

### Phase 9A: References in the app (done; release install with 9B)
- **References on a reel**: a reel's page has a References section. With none it shows one dashed **Add reference** row ("Save a reel you want to recreate"); with some it shows "References · 3", a small **Add** button and a card per link, newest first. Tapping a card opens the link in the Instagram, YouTube or TikTok app, or the browser, whichever the phone picks; if nothing can, it says so. Each card's ⋮ menu has **Edit label**, **Copy link** and **Remove** (instant, with **Undo**). A reel with links and no shot ideas gets a note, "Write the shots you need", that opens its details on the shot ideas.
- **Add reference sheet**: type or paste a link and give it an optional label of up to 60 characters. **Paste** is the only thing that ever reads the clipboard, so Android's own paste message shows only after you tap it; it takes the first link out of a whole caption. A link that is not a link, or is already saved on the reel, is told under the field. **Edit label** is the same sheet for a link already saved.
- **The reel form's Reference link**: the New reel and Reel details sheets have an optional link box. A new reel is made with its link in one step (all or nothing), and an existing reel keeps the link in its references; the help line says how many it has.
- **The Home badge**: a reel card with references showed a small badge with their number; tapping it opened the reel at its References section, scrolled into view and flashed once (not with "Remove animations"). Since Phase 12B the card shows the number as a note under its cover and a tap opens the reel's page; the Shooting mode sheet's reel header still opens a reel at its References.
- **Shooting mode's References**: while Shooting mode is on and a Collecting or Ready to edit reel has a reference, its card gets a **References · N** chip (a row until Phase 12B). It opens a sheet that groups the references by reel with each reel's shot ideas, so they can be read while filming; a group can be folded away, a card opens its link and a header opens that reel at its References.
- **The phone's own icons**: a card shows the real icon of the Instagram, YouTube or TikTok app when it is installed, and a plain link symbol otherwise. TakeTray never draws a logo of its own.
- **Under the hood**: a new Links bridge (one Pigeon file, no permission; the app declares the few `<queries>` it needs to read icons) opens links, and the link rules (finding the first link in a caption, cleaning one so the same page is not saved twice, short forms for display) are plain tested functions. The database is unchanged (still schema 2) and a backup already held references.
- **Phone tests**: four on-device flows are written (a typed link, Paste with the Home badge, the reel form's link, and the Shooting mode sheet) with a fake that stands in for the links bridge, so no real link is ever opened; they run on the S24 last, together with the hand checks in [docs/dev-setup.md](docs/dev-setup.md) (Phase 9A check): real Instagram and YouTube, Android's paste message, TalkBack, 200 % text, dark mode, the Shooting mode sheet's colours, the keyboard on opening the New reel sheet, and an install over the release build with references kept.
- **Sharing in** came next, in Phase 9B (below).
- **Learning guide**: [docs/learn/phase-9a-references.md](docs/learn/phase-9a-references.md) explains the whole phase in plain English, with the real code.

### Phase 9B: Sharing in (done)
- **Share to TakeTray**: in Instagram (or YouTube, TikTok, or any app that shares text) tap **Share** › **TakeTray**. A see-through **Save reference** sheet opens over the app you shared from, so the reel stays visible behind it. It shows what the link is ("Instagram reel", the short link), takes an optional label, and saves into an **Existing reel** you pick or a **New reel** you name. **Saved to {reel}** has **Open reel** and **Done**; Done goes back to where you were. A caption with no link says **This isn't a link** and quotes it. TakeTray's own screen is never touched, and nothing is left in Recents.
- **Before the app has been opened**: a share on a fresh install saves the reference, and the saved screen says "Welcome to TakeTray". **Open reel** brings TakeTray up on the welcome and keeps the reel until onboarding is done, then opens it at its References. Onboarding's last step now **lists the reels that already exist** (with how many references each holds, "Already created") and always shows the tip "share any Instagram reel to TakeTray to save it as a reference".
- **Under the hood**: the share screen is its own small Flutter engine in the same process (one manifest entry, `text/plain` only, no new permission), and both engines write the one database through their own connection (WAL with a busy wait, and a re-read when the share comes back to the app). Neither logs a link, a caption or a reel name.
- **Phone tests**: four on-device flows are written (an existing reel, a new reel, not a link, and a share before onboarding) with a debug-only hook that starts the share screen with a text, and a driver that reads the share screen through Android's accessibility tree. **They are skipped**, because a Patrol build cannot start the share screen: Flutter looks its entry point up in the build's root library, which in a Patrol build is the generated test bundle (D-169 item 8). The owner decided not to change the app for this, so sharing is proven by the hand checks in [docs/dev-setup.md](docs/dev-setup.md) (Phase 9B check), answered on the S24: a real Instagram, YouTube and TikTok share, where Done returns to, Recents, a share while TakeTray is open, a fresh install, dark mode, large text, TalkBack, the keyboard, and the release build over the real app.
- **Learning guide**: [docs/learn/phase-9b-sharing.md](docs/learn/phase-9b-sharing.md) explains the whole phase in plain English, with the real code.

### Phase 12: UI refresh (done), and 12B: edit flow and calm Home (built, phone check pending)
Phase 12 was put ahead of Phase 11 (as Phase 10 came before 9). The owner compared the app on the S24 with the design and found the frosted-glass look missing, and redesigned the tag player (D-171). It is UI only: tagging, Undo, Pick several and "All done!" work as before. What each task added:
- **Task 1, the blur behind dialogs and sheets** (D-172): it was too faint to see (the page only went darker). A throwaway test build on the S24 showed why: a blur that grew as the dialog opened was lost on that phone, and the same blur held steady was soft. It is now a steady 3 dp from the first frame, and only the dim fades. CI now has a way to prove a blur by its pixels (sharp stripes behind the glass, the contrast left after the blur is measured).
- **Task 2, the reel cover's status pill** (D-173): it was sharp on the S24 because its blur filter held a `Material` with its own colour. Every piece of glass is now built the same way (a plain fill first, the press ripple on a see-through layer on top), through one shared widget.
- **Task 3, the snack** (D-174): the message bar is glass, with the design's 12 dp blur under its 94 % fill, inside its rounded corners.
- **Task 4, the nav pill** (D-175): it saturates what it blurs (the design's `saturate(1.4)`), and its drop shadow is painted only outside the pill, so it no longer darkens the glass.
- **Task 5, menus** (D-176): an open menu blurs the whole page behind it by 3 dp, with no dimming, as in the design. A menu is now a TakeTray route (with the same place, keyboard and Back as before, scrolling when it is taller than the screen, and announced by TalkBack).
- **Task 6, the share screen** (D-177): on Android 12 and later the share sheet asks Android to blur the app behind it (Instagram) by 3 dp, and it takes the blur back at once when battery saver is on.
- **Task 6A, the To tag count** (D-184, added at the owner's request): the To tag tab on the nav pill shows how many clips wait, as the design draws it. It was a placeholder that always said 0. The count is the same list the Shooting mode card reads, so the two agree, and it appears on every tab.
- **Task 7, glass buttons for the player** (D-178): the Skip and Same rail buttons and the dark glass reel chips that sit over the playing clip.
- **Task 8, the dock** (D-179): the panel at the bottom of the player (scrub line, "Add to reel", reel chips, New reel), the Previous and Next chevrons at the top, and the two dark fades that keep white text readable over any clip. At large text the dock is one column and its header wraps.
- **Task 9, the stage** (D-180): the clip fills the screen like Reels, or is shown whole on black when filling would cut off more than a fifth of it (a horizontal clip). The clip is never blurred, and the old blurred background is gone.
- **Task 10, the full-screen player** (D-181): the clip under the status bar, the top and the dock over it, Skip and Same on the right, up to three Collecting reels in the dock, and **All reels**, a sheet with every reel (it is always there while you pick several). The snack stays clear of the buttons, also at large text and with the phone held sideways.
- **Task 11, swiping** (D-182): swipe up for the next clip and down for the previous one, like Reels. The clip follows your finger; a drag over 64 dp or a quick flick goes, less springs back. ‹ › and a tag slide the clip the same way, and "Remove animations" gives a short crossfade. Sideways swipes do nothing, so they never fight Android's back gesture.
- **Task 12, phone tests** (D-183): the tagging flows are updated to the new player, with one new flow for the swipes and All reels.
- **Phone tests**: done on the Samsung S24 on 2026-11-25. All 13 Patrol files are green after two rounds: round 1 found one test fault (the new "swipe and All reels" flow tapped a chip while the All reels sheet was still sliding in, fixed in 51ce3f0 so the flows wait until their target is still) and could not reach the last files because `patrol_cli` could not reach pub.dev (a proxy error, not the app); round 2 ran everything else, and the sharing flows stay skipped (D-169). All 24 hand checks in [docs/dev-setup.md](docs/dev-setup.md) (Phase 12 check) passed, including the owner's side-by-side check of each glass element with the design and the share blur with battery saver. The owner kept the designed 3 dp blur (D-172), kept a reverse fling going to the next clip (D-182) and is happy with the large-text and sideways layouts (`docs/later.md`).
- **Learning guide**: [docs/learn/phase-12-ui-refresh.md](docs/learn/phase-12-ui-refresh.md) explains the whole phase in plain English, with the real code.

**12B: edit flow and calm Home.** After Phase 12 the owner chose two more designs (D-185 to D-187): sending clips to an editor in fewer taps, and a calmer Home. What each task added:
- **Task 1, choosing from the editor sheet** (D-188): choosing that starts from the sheet stays on when nothing is chosen, and **Clear** empties the choice without leaving it.
- **Task 2, the editor sheet for every clip** (D-189): the sheet says "Edit all {n} clips in…" for a whole reel, has **Choose clips instead**, puts the editor you used last first with a **Last used** pill, and returns an answer instead of closing the page under it.
- **Task 3, the selection dock** (D-190): a new bar for chosen clips, with four labelled actions and an **Edit {n} clips** button that shows how long they are, off when nothing is chosen.
- **Task 4, the reel page** (D-191): **Edit video** opens the sheet at once; choosing shows the dock in the place of the nav pill; **Select all** and **Clear** are in the top bar and the ⋮ in choosing is gone; a hint explains choosing from the sheet; during an edit the dock shows a note instead of Edit.
- **Task 5, the picking screen** (D-192): it is only for adding clips to a reel that is being edited ("Add clips to a VN edit"); an old link to the normal mode opens the reel instead.
- **Task 6, the Shooting mode card** (D-193): one compact row, or, when on, the row plus **Open camera** and glass chips; it grows and shrinks smoothly when you flick the switch and the switch keeps its screen-reader focus.
- **Task 7, the reel card** (D-194): the cover alone, with the name, status, clip count and notes under it; the glass pills and the references badge are gone; a press scales the card.
- **Task 8, the tabs and the header** (D-195): quiet tabs with counts, a **+ New** pill, and a large "Reels" title that shrinks into the bar as you scroll.
- **Task 9, Home** (D-196): the calm grid in one scroll, the off card says how many clips wait, the chips (**References · N**, **Earlier videos**) replace the old rows, a tab with no reels says so with **Show all reels**, and the floating **New reel** button, the filter chips and the strip under the card are gone.
- **Task 10, phone tests written** (D-197): the Patrol flows for reels, editors and references use the new controls, with a new flow for choosing two clips and the **Last used** pill. Written without a phone.
- **Phone tests**: pending (Task 12): the Patrol flows run on the S24, then the hand checks in [docs/dev-setup.md](docs/dev-setup.md) (Phase 12B check).
- **Learning guide**: [docs/learn/phase-12b-edit-flow-calm-home.md](docs/learn/phase-12b-edit-flow-calm-home.md) explains the 12B tasks in plain English, with the real code.

### Phase 13: Photos in reels (built, phone check pending)
Phase 13 lets a reel hold photos next to its videos, and sends them to the editors with the videos. TakeTray still asks for no photo permission: **Add photos** uses Android's own photo picker. What each task added:
- **Task 1, a photo is a clip** (D-198): a photo is a row in the same table as a video, told apart by its image type, so ordering, reels, the missing check, backup and Undo work for it without new code. A photo picked with no date takes its last-modified date, then the time it was added.
- **Task 2, Add photos** (D-199): a button in a reel's top bar, after **Add videos**, opens the photo picker. "3 photos added to {reel}" has **Undo**, and the same photos again say "Already added". Photos never go to To tag. A test fails if the app ever declares a photo permission.
- **Task 3, how a photo shows and counts** (D-200): a small photo symbol where a video has its length, "Photo" for TalkBack, and counts that keep photos apart ("8 clips and 2 photos", "8 videos · 2 photos · 2:10"). A reel with no photos reads exactly as before.
- **Task 4, the viewer's photo page** (D-201): a photo shows whole on black, with no play, mute or scrubber, as a still that Android decodes at the screen's size, so a 50 MP photo shows quickly. A photo that cannot be shown says so and offers **Remove from reel**.
- **Task 5, proved on the S24 first** (D-202): throwaway spikes on the phone chose the copy folder, `Pictures/TakeTray/`, and showed that CapCut drops photos from a mixed share (and takes them alone, or from an album), that Instagram Edits takes the mixed share, and that HEIC photos need no conversion.
- **Task 6, the copy folder, native** (D-203): copy folders and their delete guard work per root (Movies or Pictures), photo copies go into the phone's Images collection, and the root travels with every copy message.
- **Task 7, the copy folder in the app** (D-204): each edit remembers its root (database version 3), so new edits copy to Pictures and an edit from before the update keeps adding to Movies; every screen that names the folder shows the right one, and the storage screen lists both.
- **Task 8, VN with photos** (D-205): the photos are copied with the videos in shooting order, named so VN's name order is the shooting order; the copy folders never become clips or watched folders; and an old edit that cannot take photos says "Photos can't join this edit" and how to include them.
- **Task 9, shares carry photos** (D-206): a share's type follows what goes (`video/*`, `image/*` or both), a photo is only ever sent from its picker address, and the Sent snack counts photos.
- **Task 10, CapCut gets both** (D-207): CapCut gets the videos by the share and the photos as copies in the session's folder, in the same tap, and the snack says where to add them from.
- **Task 11, HEIC conversion** (D-208): not built, because every editor took HEIC photos in the spikes.
- **Task 12, phone tests written** (D-209): six Patrol flows for photos (a photo among videos, a VN copy, the CapCut split, Edits, Other app…, Remove with Undo and Move), a test photo folder with a guard, and the editors flow reading Pictures. Written without a phone.
- **Task 13, the documents:** the learning guide, the later list and the phone check.
- **Minors batch and final review fixes** (D-210): the share title and the day headers count clips and photos apart, the CapCut notes say what happened and stay longer, a burst of photos in one second keeps its order by name, and Add photos skips a photo that is one of TakeTray's own copies (Android's picker shows them) and says so.
- **Phone tests**: pending (Task 14): the Patrol flows run on the S24, then the hand checks in [docs/dev-setup.md](docs/dev-setup.md) (Phase 13 check). 12B's own phone check is still pending too.
- **Learning guide**: [docs/learn/phase-13-photos.md](docs/learn/phase-13-photos.md) explains the whole phase in plain English, with the real code.

### Phase 14: Practice guide (built, phone check pending)
Phase 14 adds a two-minute practice run for a first-time user, on the app's own screens and with sample clips, and builds D-212: the "Mark as Ready to edit?" question now waits for the person's return from the editor. The guide asks Android for nothing, reads and changes none of the person's own reels, clips or Shooting mode, and drops its practice data when it ends. What each task added:
- **Task 1, status questions that wait** (D-213): "Mark as Ready to edit?" is asked when the person is back from CapCut or Instagram Edits and on that reel's page, not after a timer. It is held on the send's own copy screens, and dropped if the editor never came to the front or the person moved on. "Mark as Published?" is asked only if the person is still where Done editing left them.
- **Task 2, the sample clips** (D-214): five short clips and their pictures made by `tool/make_practice_clips` from the design's own pictures, one of them a dark, shaky bad take; about 0.29 MB in all.
- **Task 3, the note and the glow** (D-215): the design system's coach note, the rule for where it goes (it stays clear of the system bars), and the glowing ring round the lit control.
- **Task 4, the overlay** (D-216): the dim with a hole that follows the lit control after every frame, takes only the control's own taps, and gives a screen reader the control through a proxy.
- **Task 5, the beats** (D-217): the 13 beats are worked out from the practice state, never stored, so Back and a resumed app land on the right one.
- **Task 6, the pages** (D-218): the hand-off page that stands in for the editor (CapCut, Edits, VN or Other app…) and the done page with the loop and **Finish**.
- **Task 7, the practice run** (D-219): its own container with no parent, its own router and seven stand-ins, swapped into the app while it lasts; every Back asks "Leave the practice run?"; a kill leaves nothing behind.
- **Task 8, the lit controls** (D-220): the person's real screens carry the targets the guide lights; the tag player chip's long-press and every editor send are switched off in practice.
- **Task 9, the coach layer** (D-221): the layer that shows each beat, step 2's five clips landing one by one, and Skip lit on the bad take.
- **Task 10, the start card and Replay** (D-222): "Take a 2-minute practice run?" once at the end of setup, **Settings › Help › Replay the guide**, and a snack when a run cannot start.
- **Task 11, proving isolation** (D-223): the whole guide over a real database file with a person's own data leaves every table and the file's bytes as they were, and reaches nothing on the phone; the hub's guide screens are goldens.
- **Task 12, phone tests written** (D-224): the Patrol flows for the guide and for D-212, with the editor's round trip simulated. Written without a phone.
- **Task 13, the documents:** the learning guide, the later list and the phone check.
- **Phone tests**: pending (Task 14): the Patrol flows run on the S24, then the hand checks in [docs/dev-setup.md](docs/dev-setup.md) (Phase 14 check). The phone checks of 12B and 13 are still pending too.
- **Learning guide**: [docs/learn/phase-14-practice-guide.md](docs/learn/phase-14-practice-guide.md) explains the whole phase in plain English, with the real code.

### Phase 15: Free week and subscription (built, Play hand-off and phone check pending)
Phase 15 builds the owner's design D-170: a new person gets a free week with no card, then a monthly or yearly subscription through Google Play. Without a plan the app is read-only: reels and clips stay visible, Shooting mode keeps collecting, and a backup can still be exported. TakeTray still has no server and no internet permission, and every price comes from Google Play. What each task added:
- **Task 1, Google's billing library** (D-226): the build gains Play Billing Library 8 and one permission, `com.android.vending.BILLING`; the release check still forbids `INTERNET` and everything else.
- **Task 2, the rule** (D-227): one pure function says what the person has (free week, plan, plan that won't renew, payment pending, week ended, plan ended), with the clock's rules in local calendar days.
- **Task 3, what is stored** (D-228): the free week's dates, the last known plan and the once-only flags are phone state, so a backup never holds them and an import keeps them.
- **Task 4, the Kotlin bridge** (D-229): buying, restoring and asking Google Play, with every purchase's signature checked and acknowledged; tokens, order IDs and signatures never leave Kotlin.
- **Task 5, the Dart bridge and one provider** (D-230): every screen reads one answer that is right before Google Play replies and offline, and the lock arrives at the end of the week without a restart.
- **Task 6, a fake Google Play for TakeTray Dev** (D-231): switches in Settings and a debug channel, with a release check that proves none of it is in the real app.
- **Task 7, the design-system pieces** (D-232): the plan card, the day bar, the tag pill and a busy button, with goldens.
- **Task 8, Terms and Privacy** (D-233): two pages in the app, each claim pinned by a test, and the Privacy page names every way something leaves the phone because the person started it.
- **Task 9, Plans** (D-234): the two plans with the launch offer, buying and Restore purchase, with prices only from Google Play.
- **Task 10, read-only** (D-235): one gate and one locked sheet in front of every action that makes new work; nothing is hidden or deleted and exports always work.
- **Task 11, Settings › Subscription** (D-236): the group and the page for each state, and Manage in Google Play.
- **Task 12, the moments** (D-237): the free-week sheet once, the Reels banner on the last two days, Plans once after the week, and the Read-only banners that wait for Google Play.
- **Task 13, the reminder** (D-238): "Your free week ends tomorrow" the day before, on the Reminders channel, with See plans.
- **Task 14, signing for Play** (D-239): release signing from the owner's upload key, a version code rule, an app bundle script, and a guard against a placeholder licence key or a debug-signed bundle.
- **Task 15, phone tests written** (D-240): the Patrol flows for the free week, read-only and buying on the fake Google Play. Written without a phone.
- **Task 16, the documents:** the learning guide, the later list and the phone check.
- **Task 17, the Play hand-off:** pending (the upload key, the first upload, the products and the licence key).
- **Phone tests**: pending (Task 18): the Patrol flows run on the S24, then the hand checks and the real purchases in [docs/dev-setup.md](docs/dev-setup.md) (Phase 15 check). The phone checks of 12B, 13 and 14 are still pending too.
- **Learning guide**: [docs/learn/phase-15-subscription.md](docs/learn/phase-15-subscription.md) explains the whole phase in plain English, with the real code.

## Running the checks

Use the pinned Flutter through the wrappers in `tool/` (never a global `flutter`):

```bash
tool/check                      # format, analyze, style rules, generated files, all tests, coverage
tool/check_release_permissions  # builds the release APK and confirms it has no INTERNET permission
tool/patrol test -d <device>    # on-device tests (install as "TakeTray Dev")
```

Set-up details: [docs/dev-setup.md](docs/dev-setup.md).

## Project map

| Path | What's there |
|---|---|
| `app/` | The TakeTray Android app |
| `app/pigeons/` | The contract between Flutter and Android for reading videos (Pigeon writes the code on both sides from it) |
| `app/android/app/src/main/kotlin/app/taketray/media/` | The Kotlin side: permissions, video queries, thumbnails, time zone changes |
| `app/android/app/src/main/kotlin/app/taketray/background/` | The Kotlin side of Phase 6: the new-clips job, notifications, reminders, shade buttons, re-arming after a restart |
| `packages/taketray_ui/` | The design system (theme and components) |
| `widgetbook/` | The "TakeTray UI" component catalogue |
| `tool/` | Flutter wrappers and check scripts |
| `design/` | Design tokens, the clickable prototype and icons |
| `docs/decisions.md` | Every meaningful decision and why |
| `docs/flow.md` | How each part of the app runs, step by step |
| `docs/later.md` | Work parked for later phases |
| `docs/learn/` | Learning guides: one per phase, plus how GitHub's automatic checks work |
| `.github/workflows/` | GitHub's automatic checks |
| `docs/superpowers/` | The build design and the phase plans |
