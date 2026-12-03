import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray_ui/taketray_ui.dart';

import '../support/fixtures.dart';
import '../support/tt_golden.dart';

/// A phone screen, 640 dp tall, with the coach overlay over it.
class _Scene extends StatefulWidget {
  const new({
    required this.screen,
    required this.litId,
    required this.light,
    required this.title,
    required this.body,
    this.step = 1,
    this.scrim,
    this.video = false,
    this.reduced = false,
  });

  final Widget screen;
  final String litId;
  final TtCoachLight light;
  final String title;
  final String body;
  final int step;
  final double? scrim;
  final bool video;
  final bool reduced;

  @override
  State<_Scene> createState() => _SceneState();
}

class _SceneState extends State<_Scene> {
  final _targets = TtCoachTargets();

  @override
  void dispose() {
    _targets.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final light = context.scheme.brightness == Brightness.light;
    final scene = SizedBox(
      height: 640,
      child: TtCoachScope(
        targets: _targets,
        child: Stack(
          fit: StackFit.expand,
          children: [
            widget.screen,
            TtCoachOverlay(
              targets: _targets,
              litId: widget.litId,
              light: widget.light,
              move: TtCoachMove.glide,
              scrimOpacity:
                  widget.scrim ??
                  (light
                      ? TtMetrics.coachScrimLight
                      : TtMetrics.coachScrimDark),
              video: widget.video,
              note: (side, arrowX) => TtCoachNote(
                stepLabel: 'Step ${widget.step} of 7',
                step: widget.step,
                title: widget.title,
                body: widget.body,
                skipLabel: 'Skip guide',
                onSkip: () {},
                side: side,
                arrowX: arrowX,
                semanticsLabel: 'Practice guide, step ${widget.step} of 7',
              ),
              onBlockedTap: () {},
            ),
          ],
        ),
      ),
    );
    if (!widget.reduced) return scene;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: scene,
    );
  }
}

/// A Home-like screen: the Shooting mode card, a reel card and a row.
Widget _home({bool on = false, String? switchId, bool lookCard = false}) {
  Widget card = TtShootingModeCard(
    on: on,
    title: on ? 'Shooting' : 'Shooting mode',
    subtitle: on ? 'Since 9:41 AM' : 'Turn on before you film',
    semanticLabel: on ? 'Shooting mode, on' : 'Shooting mode, off',
    switchSemanticLabel: 'Shooting mode',
    onChanged: (_) {},
    switchCoachId: switchId,
    cameraLabel: on ? 'Open camera' : null,
    onOpenCamera: on ? () {} : null,
  );
  if (lookCard) {
    card = TtCoachTarget(id: 'card', radius: 28, child: card);
  }
  return Builder(
    builder: (context) => ColoredBox(
      color: context.scheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            card,
            Text('Your reels', style: context.tt.text.material.titleMedium),
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  image: DecorationImage(
                    image: fixtureThumb(2),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The editor list: three rows lit as one group.
Widget _editors() => Builder(
  builder: (context) => Material(
    color: context.scheme.surface,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: TtCoachTarget(
          id: 'editors',
          radius: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final name in ['CapCut', 'Edits', 'Other app…'])
                ListTile(title: Text(name), onTap: () {}),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// The tag player's All done, lit on See your reels.
Widget _done() => TtTagDone(
  title: 'All done!',
  body: '5 clips sorted. Nice work.',
  rows: const [
    TtTagDoneRow(name: 'My first reel', count: '+4'),
    TtTagDoneRow(name: 'Skipped', count: '1'),
  ],
  primaryLabel: 'See your reels',
  onPrimary: () {},
  secondaryLabel: 'Back to To tag',
  onSecondary: () {},
  primaryCoachId: 'seeReels',
);

/// The halo never settles: take it at a fixed time.
Future<void> _at800(WidgetTester tester) async {
  await ttDecodeImages(tester);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 800));
}

const _onTitle = 'Going out to film? Turn on Shooting mode first.';
const _onBody =
    'While it is on, every new video you record waits for you in To tag.';

void main() {
  ttGoldenTest(
    'Coach overlay, a tap target',
    fileName: 'coach_overlay_tap',
    pumpBeforeTest: _at800,
    scenarios: [
      TtScenario(
        'the switch lit, the note below',
        _Scene(
          screen: _home(switchId: 'switch'),
          litId: 'switch',
          light: TtCoachLight.tap,
          title: _onTitle,
          body: _onBody,
        ),
      ),
    ],
  );

  ttGoldenTest(
    'Coach overlay, a look target',
    fileName: 'coach_overlay_look',
    pumpBeforeTest: _at800,
    brightnesses: const [Brightness.light],
    scenarios: [
      TtScenario(
        'the card lit with no ring',
        _Scene(
          screen: _home(on: true, lookCard: true),
          litId: 'card',
          light: TtCoachLight.look,
          step: 2,
          title: 'Now film like you normally do.',
          body:
              'For practice, TakeTray adds 5 sample clips, as if you had '
              'just filmed them.',
        ),
      ),
    ],
  );

  ttGoldenTest(
    'Coach overlay, a group',
    fileName: 'coach_overlay_group',
    pumpBeforeTest: _at800,
    brightnesses: const [Brightness.light],
    scenarios: [
      TtScenario(
        'the editor list lit, the note above',
        _Scene(
          screen: _editors(),
          litId: 'editors',
          light: TtCoachLight.group,
          step: 6,
          title: 'Pick the app you edit in.',
          body: 'Tap the one you use. A practice run sends nothing.',
        ),
      ),
    ],
  );

  ttGoldenTest(
    'Coach overlay, reduced motion',
    fileName: 'coach_overlay_still',
    pumpBeforeTest: _at800,
    scenarios: [
      TtScenario(
        'the still ring',
        _Scene(
          screen: _home(switchId: 'switch'),
          litId: 'switch',
          light: TtCoachLight.tap,
          title: _onTitle,
          body: _onBody,
          reduced: true,
        ),
      ),
    ],
  );

  ttGoldenTest(
    'Coach overlay, the tag player',
    fileName: 'coach_overlay_video',
    pumpBeforeTest: _at800,
    brightnesses: const [Brightness.dark],
    scenarios: [
      TtScenario(
        'All done at 38 %',
        _Scene(
          screen: _done(),
          litId: 'seeReels',
          light: TtCoachLight.tap,
          step: 5,
          scrim: TtMetrics.coachScrimVideo,
          video: true,
          title: 'All 5 clips are sorted.',
          body:
              '4 in My first reel, 1 skipped. Next, send them to your '
              'editor: tap See your reels.',
        ),
      ),
    ],
  );
}
