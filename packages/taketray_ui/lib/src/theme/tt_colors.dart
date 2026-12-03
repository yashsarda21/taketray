import 'package:flutter/material.dart';
import 'package:taketray_ui/src/theme/tt_metrics.dart';
import 'package:taketray_ui/src/tokens/tokens.g.dart';

/// Colours Material 3 has no role for. Read them as `context.tt.colors`; the
/// Material roles are on `context.scheme`.
@immutable
class TtColors {
  /// Colours with every role given. Use [TtColors.fromScheme].
  const new({
    required this.waiting,
    required this.onWaiting,
    required this.waitingContainer,
    required this.onWaitingContainer,
    required this.record,
    required this.onRecord,
    required this.recordContainer,
    required this.onRecordContainer,
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.hairline,
    required this.glass,
    required this.glassOnMedia,
    required this.onMedia,
    required this.onMediaVariant,
    required this.mediaScrimEnd,
    required this.missingOnMedia,
    required this.readyOnMedia,
    required this.videoBackground,
    required this.videoScrimTop,
    required this.videoScrimBottom,
    required this.onVideo,
    required this.onVideoVariant,
    required this.railGlass,
    required this.dockChipGlass,
    required this.dockNewChipGlass,
    required this.dockNewChipBorder,
    required this.shootingTint,
    required this.coachGlow,
    required this.coachStepInk,
    required this.practiceArt,
    required this.practiceBadge,
    required this.onPracticeBadge,
    required this.coachScrim,
  });

  /// The TakeTray colours for [scheme] (light or dark by its brightness).
  ///
  /// [scheme] is the scheme the theme uses, after the OLED override, so the
  /// glass and hairline match the surfaces they sit on.
  factory fromScheme(ColorScheme scheme) {
    final light = scheme.brightness == Brightness.light;
    return TtColors(
      waiting: scheme.tertiary,
      onWaiting: scheme.onTertiary,
      waitingContainer: scheme.tertiaryContainer,
      onWaitingContainer: scheme.onTertiaryContainer,
      record: light ? TtColorTokens.lightRecord : TtColorTokens.darkRecord,
      onRecord: light
          ? TtColorTokens.lightOnRecord
          : TtColorTokens.darkOnRecord,
      recordContainer: light
          ? TtColorTokens.lightRecordContainer
          : TtColorTokens.darkRecordContainer,
      onRecordContainer: light
          ? TtColorTokens.lightOnRecordContainer
          : TtColorTokens.darkOnRecordContainer,
      success: light ? TtColorTokens.lightSuccess : TtColorTokens.darkSuccess,
      onSuccess: light
          ? TtColorTokens.lightOnSuccess
          : TtColorTokens.darkOnSuccess,
      successContainer: light
          ? TtColorTokens.lightSuccessContainer
          : TtColorTokens.darkSuccessContainer,
      onSuccessContainer: light
          ? TtColorTokens.lightOnSuccessContainer
          : TtColorTokens.darkOnSuccessContainer,
      hairline: scheme.onSurface.withValues(alpha: TtMetrics.hairlineOpacity),
      glass: scheme.surfaceContainerHigh.withValues(
        alpha: TtMetrics.glassOpacity,
      ),
      // tt-style.css: .style-tt .rcard .cover .pill { rgba(14,12,20,.58) }
      glassOnMedia: const Color(0x940E0C14),
      // tt-style.css: .style-tt .rcard .nm { color: #fff }
      onMedia: const Color(0xFFFFFFFF),
      onMediaVariant: const Color(0xFFFFFFFF)
          .withValues(alpha: TtMetrics.onMediaVariantOpacity),
      mediaScrimEnd: const Color(0xFF000000)
          .withValues(alpha: TtMetrics.mediaScrimEndOpacity),
      // tt-style.css: .style-tt .rcard .mt .miss { color: #FFB4AB }
      missingOnMedia: const Color(0xFFFFB4AB),
      // tt-style.css: .rcard .cover .pill.ready .ms: the dark theme's
      // primary, in both themes (the player's Ready button).
      readyOnMedia: ttDarkScheme.primary,
      videoBackground: TtColorTokens.videoBackground,
      videoScrimTop: TtColorTokens.videoScrimTop,
      videoScrimBottom: TtColorTokens.videoScrimBottom,
      onVideo: TtColorTokens.onVideo,
      onVideoVariant: TtColorTokens.onVideoVariant,
      // player2.css:33: .p2-rb { background: rgba(18,19,22,.74) }
      railGlass: const Color(0xBD121316),
      // player2.css:44: .rchip.dk { background: rgba(30,32,36,.84) }
      dockChipGlass: const Color(0xD61E2024),
      // player2.css:50: .rchip.new.dk { background: rgba(30,32,36,.55) }
      dockNewChipGlass: const Color(0x8C1E2024),
      // player2.css:50: .rchip.new.dk { border: 1.5px dashed
      // rgba(255,255,255,.55) }
      dockNewChipBorder: const Color(0x8CFFFFFF),
      // home2.css:11: .h2-shoot.on::before { … rgba(36, 49, 66, …) }: the
      // same in light and dark (the brand's dark blue).
      shootingTint: const Color(0xFF243142),
      // guide.css: .gd { --gd-glow: #FFB952 } (light), .rh-dark .gd
      // { --gd-glow: #FAA800 }: the dark scheme's tertiary and its container.
      coachGlow: light ? ttDarkScheme.tertiary : ttDarkScheme.tertiaryContainer,
      // guide.css: .gd { --gd-ink: #825500 }, and .rh-dark .gd-dots i.on the
      // same: the light scheme's tertiary in both themes.
      coachStepInk: ttLightScheme.tertiary,
      // guide.css: .gd { --gd-scrim: rgba(0, 0, 0, …) }: black; the overlay
      // gives it its opacity (TtMetrics.coachScrimLight and the others).
      coachScrim: const Color(0xFF000000),
      // guide.css:122: .gd-art { background: #15171a }, the same in both
      // themes: the neutral stand-in for an editor, never its own look.
      // style-check: allow guide.css:122 .gd-art background #15171a
      practiceArt: const Color(0xFF15171A),
      // guide.css:133: .gd-ed-tl b { background: #FFB952; color: #291800 },
      // the same in both themes.
      // style-check: allow guide.css:133 .gd-ed-tl b background #FFB952
      practiceBadge: const Color(0xFFFFB952),
      // style-check: allow guide.css:133 .gd-ed-tl b color #291800
      onPracticeBadge: const Color(0xFF291800),
    );
  }

  /// "Clips waiting" marigold (the scheme's tertiary).
  final Color waiting;

  /// Content on [waiting].
  final Color onWaiting;

  /// Vivid marigold fill for "clips waiting" (the scheme's tertiary
  /// container).
  final Color waitingContainer;

  /// Content on [waitingContainer].
  final Color onWaitingContainer;

  /// REC red: Shooting mode on, "Recording" status.
  final Color record;

  /// Content on [record].
  final Color onRecord;

  /// Soft REC red fill.
  final Color recordContainer;

  /// Content on [recordContainer].
  final Color onRecordContainer;

  /// Success green: "Published", "All caught up".
  final Color success;

  /// Content on [success].
  final Color onSuccess;

  /// Soft success fill.
  final Color successContainer;

  /// Content on [successContainer].
  final Color onSuccessContainer;

  /// Hairline border on cards and floating chrome (onSurface at 9 %).
  final Color hairline;

  /// Glass fill of floating chrome (surfaceContainerHigh at 78 %), drawn over
  /// a background blur of `TtMetrics.glassBlur`.
  final Color glass;

  /// Dark glass behind badges on media.
  final Color glassOnMedia;

  /// Text and icons on media (white).
  final Color onMedia;

  /// Secondary text on media (white at 82 %).
  final Color onMediaVariant;

  /// End of the scrim gradient under text on media (black at 80 %).
  final Color mediaScrimEnd;

  /// "Missing clips" text on media.
  final Color missingOnMedia;

  /// "Ready" icon on video (the player's Ready button).
  final Color readyOnMedia;

  /// Behind video in the tag player and clip viewer (true black).
  final Color videoBackground;

  /// Scrim at the top of a video, under its controls.
  final Color videoScrimTop;

  /// Scrim at the bottom of a video, under its controls.
  final Color videoScrimBottom;

  /// Text and icons on video.
  final Color onVideo;

  /// Secondary text on video.
  final Color onVideoVariant;

  /// Glass of a rail button (Skip, Same) over the clip: ink at 74 %. The
  /// same in light and dark, as the player is always dark.
  final Color railGlass;

  /// Glass of an idle on-video reel chip: ink at 84 %.
  final Color dockChipGlass;

  /// Glass of the on-video New reel chip: ink at 55 %.
  final Color dockNewChipGlass;

  /// The dashed border of the on-video New reel chip: white at 55 %.
  final Color dockNewChipBorder;

  /// The brand colour of the tint over the "on" Shooting mode card's picture
  /// (rgba(36, 49, 66), the same in light and dark); the card gives it its
  /// opacities.
  final Color shootingTint;

  /// The marigold of the practice guide's ring, halo and the nudge's outline
  /// (#FFB952 in light, #FAA800 in dark).
  final Color coachGlow;

  /// The practice guide's current-step dot on a note: #825500 in both themes.
  final Color coachStepInk;

  /// The practice guide's neutral editor card (`#15171A`, both themes).
  final Color practiceArt;

  /// The marigold badge numbering the hand-off page's clips (`#FFB952`).
  final Color practiceBadge;

  /// The number on [practiceBadge] (`#291800`; 10:1 on the badge).
  final Color onPracticeBadge;

  /// The base colour of the practice guide's dim: black. The overlay gives it
  /// its opacity.
  final Color coachScrim;

  /// Linearly interpolates every colour between this and [other].
  TtColors lerp(TtColors other, double t) {
    final a = this;
    final b = other;
    Color mix(Color x, Color y) => Color.lerp(x, y, t)!;
    return TtColors(
      waiting: mix(a.waiting, b.waiting),
      onWaiting: mix(a.onWaiting, b.onWaiting),
      waitingContainer: mix(a.waitingContainer, b.waitingContainer),
      onWaitingContainer: mix(a.onWaitingContainer, b.onWaitingContainer),
      record: mix(a.record, b.record),
      onRecord: mix(a.onRecord, b.onRecord),
      recordContainer: mix(a.recordContainer, b.recordContainer),
      onRecordContainer: mix(a.onRecordContainer, b.onRecordContainer),
      success: mix(a.success, b.success),
      onSuccess: mix(a.onSuccess, b.onSuccess),
      successContainer: mix(a.successContainer, b.successContainer),
      onSuccessContainer: mix(a.onSuccessContainer, b.onSuccessContainer),
      hairline: mix(a.hairline, b.hairline),
      glass: mix(a.glass, b.glass),
      glassOnMedia: mix(a.glassOnMedia, b.glassOnMedia),
      onMedia: mix(a.onMedia, b.onMedia),
      onMediaVariant: mix(a.onMediaVariant, b.onMediaVariant),
      mediaScrimEnd: mix(a.mediaScrimEnd, b.mediaScrimEnd),
      missingOnMedia: mix(a.missingOnMedia, b.missingOnMedia),
      readyOnMedia: mix(a.readyOnMedia, b.readyOnMedia),
      videoBackground: mix(a.videoBackground, b.videoBackground),
      videoScrimTop: mix(a.videoScrimTop, b.videoScrimTop),
      videoScrimBottom: mix(a.videoScrimBottom, b.videoScrimBottom),
      onVideo: mix(a.onVideo, b.onVideo),
      onVideoVariant: mix(a.onVideoVariant, b.onVideoVariant),
      railGlass: mix(a.railGlass, b.railGlass),
      dockChipGlass: mix(a.dockChipGlass, b.dockChipGlass),
      dockNewChipGlass: mix(a.dockNewChipGlass, b.dockNewChipGlass),
      dockNewChipBorder: mix(a.dockNewChipBorder, b.dockNewChipBorder),
      shootingTint: mix(a.shootingTint, b.shootingTint),
      coachGlow: mix(a.coachGlow, b.coachGlow),
      coachStepInk: mix(a.coachStepInk, b.coachStepInk),
      practiceArt: mix(a.practiceArt, b.practiceArt),
      practiceBadge: mix(a.practiceBadge, b.practiceBadge),
      onPracticeBadge: mix(a.onPracticeBadge, b.onPracticeBadge),
      coachScrim: mix(a.coachScrim, b.coachScrim),
    );
  }
}
