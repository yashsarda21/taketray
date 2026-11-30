import 'package:flutter/material.dart';
import 'package:taketray_ui/taketray_ui.dart';
import 'package:widgetbook/widgetbook.dart';

/// A phone-like screen under the coach overlay, which owns its targets.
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
    this.dark = false,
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
  final bool dark;

  @override
  State<_Scene> createState() => _SceneState();
}

class _SceneState extends State<_Scene> {
  final _targets = TtCoachTargets();
  var _nudge = 0;

  @override
  void dispose() {
    _targets.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final light = context.scheme.brightness == Brightness.light;
    Widget scene = TtCoachScope(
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
                (light ? TtMetrics.coachScrimLight : TtMetrics.coachScrimDark),
            video: widget.video,
            nudge: _nudge,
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
            // A tap outside the lit control nudges the note.
            onBlockedTap: () => setState(() => _nudge++),
          ),
        ],
      ),
    );
    if (widget.reduced) {
      scene = MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: scene,
      );
    }
    if (widget.dark) {
      scene = Theme(data: TakeTrayTheme.dark(), child: scene);
    }
    return scene;
  }
}

/// A Home-like screen: the Shooting mode card over a reel picture.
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
  if (lookCard) card = TtCoachTarget(id: 'card', radius: 28, child: card);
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
                  color: context.scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

const _onTitle = 'Going out to film? Turn on Shooting mode first.';
const _onBody =
    'While it is on, every new video you record waits for you in To tag.';

/// `TtCoachOverlay`, `TtCoachTarget` and `TtCoachScope`: the practice guide's
/// dim, hole, ring and note over a screen. A tap outside the lit control
/// nudges the note. Text scale comes from the toolbar.
final WidgetbookComponent ttCoachOverlayComponent = WidgetbookComponent(
  name: 'TtCoachOverlay / TtCoachTarget / TtCoachScope',
  useCases: [
    // None is called 'Playground': the use case tap test finds a use case by
    // its name, and the components above have one.
    WidgetbookUseCase(
      name: 'Tap: the switch lit',
      builder: (context) => _Scene(
        screen: _home(switchId: 'switch'),
        litId: 'switch',
        light: TtCoachLight.tap,
        title: _onTitle,
        body: _onBody,
      ),
    ),
    WidgetbookUseCase(
      name: 'Look: the card lit, no ring',
      builder: (context) => _Scene(
        screen: _home(on: true, lookCard: true),
        litId: 'card',
        light: TtCoachLight.look,
        step: 2,
        title: 'Now film like you normally do.',
        body:
            'For practice, TakeTray adds 5 sample clips, as if you had just '
            'filmed them.',
      ),
    ),
    WidgetbookUseCase(
      name: 'Group: the editor list lit',
      builder: (context) => _Scene(
        screen: Builder(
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
        ),
        litId: 'editors',
        light: TtCoachLight.group,
        step: 6,
        title: 'Pick the app you edit in.',
        body: 'Tap the one you use. A practice run sends nothing.',
      ),
    ),
    WidgetbookUseCase(
      name: 'Still: animations removed',
      builder: (context) => _Scene(
        screen: _home(switchId: 'switch'),
        litId: 'switch',
        light: TtCoachLight.tap,
        title: _onTitle,
        body: _onBody,
        reduced: true,
      ),
    ),
    WidgetbookUseCase(
      name: 'Dark: the dim at 70 %',
      builder: (context) => _Scene(
        screen: _home(switchId: 'switch'),
        litId: 'switch',
        light: TtCoachLight.tap,
        title: _onTitle,
        body: _onBody,
        scrim: TtMetrics.coachScrimDark,
        dark: true,
      ),
    ),
    WidgetbookUseCase(
      name: 'Video: the dim at 38 %',
      builder: (context) => _Scene(
        screen: TtTagDone(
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
        ),
        litId: 'seeReels',
        light: TtCoachLight.tap,
        step: 5,
        scrim: TtMetrics.coachScrimVideo,
        video: true,
        title: 'All 5 clips are sorted.',
        body:
            '4 in My first reel, 1 skipped. Next, send them to your editor: '
            'tap See your reels.',
      ),
    ),
  ],
);
