import 'dart:ui' show FontWeight;

/// Component numbers that are not design tokens: blur radii, opacities and
/// corner radii that the TakeTray style (`design/prototype/assets/tt-style.css`)
/// sets for one component.
///
/// The style rule (`tool/check_styles`, D-19) forbids raw numbers in
/// `lib/src/components`; a component that needs one adds it here, named after
/// the component (`navPillHeight`, `glassBlur`), with a comment naming its CSS
/// source. Spacing, radii, sizes, colours, text styles and durations that are
/// tokens come from `context.tt` instead.
abstract final class TtMetrics {
  // ---- Large text ----

  /// The text scale from which layouts change for large text: a button label
  /// wraps to two lines, a list row or banner moves its trailing part under
  /// the text, and the tag panel shows one chip per row. One threshold for
  /// the whole system, so all of them switch together.
  // Not in the prototype: it has no text scaling. At 2x a 164 dp cell, a
  // button or a row beside an action shows only a few letters of its text.
  static const double largeTextScale = 1.5;

  // ---- Glass (floating chrome) ----

  /// Background blur behind glass chrome: the nav pill and glass pills (the
  /// app bar's circle is solid, not glass).
  // tt-style.css: .style-tt .navbar { backdrop-filter: blur(18px) }
  static const double glassBlur = 18;

  /// Opacity of `surfaceContainerHigh` in the glass fill.
  // tt-style.css: .style-tt .ph { --glass: … surface-container-high 78% }
  static const double glassOpacity = 0.78;

  /// Opacity of `onSurface` in the hairline border.
  // tt-style.css: .style-tt .ph { --hair: … on-surface 9% }
  static const double hairlineOpacity = 0.09;

  // ---- Text and badges on media (covers, video) ----

  /// Opacity of white secondary text on media.
  // tt-style.css: .style-tt .rcard .mt { color: rgba(255,255,255,.82) }
  static const double onMediaVariantOpacity = 0.82;

  /// Opacity of black at the end of the media scrim gradient.
  // tt-style.css: .style-tt .rcard .cover::after { … rgba(0,0,0,.8) }
  static const double mediaScrimEndOpacity = 0.8;

  // ---- Buttons ----

  /// Minimum height of a standard button (the 48 dp target is kept by
  /// Material's padded tap target).
  // tt-style.css: .style-tt .btn { min-height: 44px }
  static const double buttonMinHeight = 44;

  /// Horizontal padding inside a standard button.
  // tt-style.css: .style-tt .btn { padding: 0 22px }
  static const double buttonPaddingHorizontal = 22;

  /// Minimum height of a small button (the tap target stays 48 dp).
  // tt-style.css: .style-tt .btn.sm { min-height: 36px; padding: 0 16px }
  static const double buttonMinHeightSmall = 36;

  /// Horizontal padding inside a small button.
  // tt-style.css: .style-tt .btn.sm { min-height: 36px; padding: 0 16px }
  static const double buttonPaddingHorizontalSmall = 16;

  /// Minimum height of a large button.
  // tt-style.css: .style-tt .btn.lg { min-height: 56px }
  static const double buttonMinHeightLarge = 56;

  /// Horizontal padding inside a large button.
  // proto.css: .btn.lg { min-height: 56px; padding: 0 28px }
  static const double buttonPaddingHorizontalLarge = 28;

  /// Horizontal padding inside a text button.
  // proto.css: .btn.text { padding: 0 12px }
  static const double buttonPaddingHorizontalText = 12;

  /// Minimum height of a dialog action button.
  // tt-style.css: .style-tt .dlg .acts .btn { min-height: 48px }
  static const double buttonMinHeightDialog = 48;

  /// Horizontal padding inside a dialog action button.
  // tt-style.css: .style-tt .dlg .acts .btn { padding: 0 12px }
  static const double buttonPaddingHorizontalDialog = 12;

  /// Gap between two buttons of a `TtButtonRow`, across or down.
  // tt-style.css: .style-tt .dlg .acts { gap: 8px }
  // proto.css: .sheet .sh-foot { gap: 8px }
  static const double buttonRowSpacing = 8;

  /// Most lines a dialog action label wraps to before it ends in an
  /// ellipsis (a stacked action at large text keeps its whole label).
  // (not in the prototype: .btn is one line; added for 2x text, D-48)
  static const double buttonDialogMaxLines = 2;

  /// Space above and below the lines of a `wrapLabel` button's label from a
  /// text scale of [largeTextScale], so a label of three lines at 2x text
  /// keeps off the pill's curved ends.
  // (not in the prototype: .btn is one line and the prototype has no text
  // scaling; added for Plans' Subscribe at 2x text, D-234)
  static const double buttonWrapLabelPaddingVertical = 12;

  /// Horizontal padding inside a ghost button (on video).
  // proto.css: .qrow .btn.ghost { padding: 0 18px }
  static const double buttonPaddingHorizontalGhost = 18;

  /// How far a leading icon sits inside the button's side padding.
  // proto.css: .btn .ms { margin-left: -8px }
  static const double buttonIconInset = 8;

  /// How far a leading icon sits inside a text button's side padding.
  // proto.css: .btn.text .ms { margin-left: -4px }
  static const double buttonIconInsetText = 4;

  /// Icon size inside a large button.
  // proto.css: .btn.lg .ms { font-size: 22px }
  static const double buttonIconSizeLarge = 22;

  /// Opacity of white in the ghost button's border.
  // proto.css: .qrow .btn.ghost { border: 1px solid rgba(255,255,255,.35) }
  static const double buttonGhostBorderOpacity = 0.35;

  /// Opacity of `onSurface` in a disabled button's content.
  // proto.css: .btn[disabled] { color: … on-surface 38% }
  static const double disabledContentOpacity = 0.38;

  /// Opacity of `onSurface` in a disabled button's fill and border.
  // proto.css: .btn[disabled] { background: … on-surface 12% }
  static const double disabledContainerOpacity = 0.12;

  // ---- Icon buttons ----

  /// Gap between the 48 dp tap target and the circle drawn inside it.
  // tt-style.css: .style-tt .appbar:not(.sel) .ib::before { inset: 5px }
  static const double iconButtonCircleInset = 5;

  // ---- Floating action button ----

  /// Height of the extended FAB.
  // tt-style.css: .style-tt .fab { height: 52px }
  static const double fabHeight = 52;

  /// Blur radius of the FAB's primary-tinted shadow.
  // tt-style.css: .style-tt .fab { box-shadow: 0 12px 26px -8px … }
  static const double fabShadowBlur = 26;

  /// Vertical offset of the FAB's shadow.
  // tt-style.css: .style-tt .fab { box-shadow: 0 12px 26px -8px … }
  static const double fabShadowOffsetY = 12;

  /// Spread of the FAB's shadow (negative: it shrinks).
  // tt-style.css: .style-tt .fab { box-shadow: 0 12px 26px -8px … }
  static const double fabShadowSpread = -8;

  /// Opacity of `primary` in the FAB's shadow.
  // tt-style.css: .style-tt .fab { … primary 70% }
  static const double fabShadowOpacity = 0.7;

  // ---- Glass panel shadow ----

  /// Blur radius of a glass panel's shadow.
  // tt-style.css: .style-tt .navbar { box-shadow: 0 10px 30px -8px … }
  static const double glassShadowBlur = 30;

  /// Vertical offset of a glass panel's shadow.
  // tt-style.css: .style-tt .navbar { box-shadow: 0 10px 30px -8px … }
  static const double glassShadowOffsetY = 10;

  /// Spread of a glass panel's shadow (negative: it shrinks).
  // tt-style.css: .style-tt .navbar { box-shadow: 0 10px 30px -8px … }
  static const double glassShadowSpread = -8;

  /// Opacity of black in a glass panel's shadow.
  // tt-style.css: .style-tt .navbar { box-shadow: 0 10px 30px -8px … }
  static const double glassShadowOpacity = 0.35;

  // ---- Count badge ----

  /// Minimum width of a count badge.
  // proto.css: .badge { min-width: 20px }
  static const double badgeMinWidth = 20;

  /// Minimum height of a count badge (half of it is its corner radius).
  // proto.css: .badge { height: 18px; border-radius: 9px }
  static const double badgeMinHeight = 18;

  /// Horizontal padding inside a count badge.
  // proto.css: .badge { padding: 0 5px }
  static const double badgePaddingHorizontal = 5;

  /// Width of the ring that separates a count badge from the glass behind it.
  // tt-style.css: .style-tt .badge { box-shadow: 0 0 0 2px … }
  static const double badgeRingWidth = 2;

  /// Weight of the count badge's digits.
  // proto.css: .badge { font: 700 11.5px/18px … }
  static const FontWeight badgeFontWeight = FontWeight.w700;

  /// The largest text scale a count badge draws its number at.
  // Not in the prototype: decorative overlay. The badge sits on the corner of
  // an icon, so at 2x text it would grow over the icon it decorates; 1.3 is
  // the largest scale at which the 18 dp badge keeps its height.
  static const double badgeMaxTextScale = 1.3;

  // ---- Record dot ----

  /// Diameter of the record dot.
  // proto.css: .recdot { width: 10px; height: 10px }
  static const double recDotSize = 10;

  /// Diameter of the compact record dot.
  // proto.css: .stat-strip .recdot { width: 8px; height: 8px }
  static const double recDotCompactSize = 8;

  /// Width of the outline ring around a record dot that has one.
  // proto.css: .shoot .ico .recdot { box-shadow: 0 0 0 2px … }
  static const double recDotOutlineWidth = 2;

  /// Opacity of `record` in the pulse ring of an outlined dot when it starts.
  // proto.css: @keyframes pulseOn { 0% { … 0 0 0 2px … record 70% } }
  static const double recDotOutlinePulseOpacity = 0.7;

  /// Width of the static ring around the record dot.
  // proto.css: .recdot { box-shadow: 0 0 0 3px … record 30% }
  static const double recDotRingWidth = 3;

  /// Opacity of `record` in the static ring.
  // proto.css: .recdot { box-shadow: 0 0 0 3px … record 30% }
  static const double recDotRingOpacity = 0.3;

  /// Furthest the pulse ring spreads.
  // proto.css: @keyframes pulse { 60% { box-shadow: 0 0 0 7px transparent } }
  static const double recDotPulseSpread = 7;

  /// Opacity of `record` in the pulse ring when it starts.
  // proto.css: @keyframes pulse { 0% { box-shadow: 0 0 0 0 … record 60% } }
  static const double recDotPulseOpacity = 0.6;

  /// Fraction of the pulse during which the ring spreads out.
  // proto.css: @keyframes pulse { 60% { … } }
  static const double recDotPulseSpreadFraction = 0.6;

  /// Length of one pulse, in milliseconds.
  // proto.css: .recdot.live { animation: pulse 1.6s … infinite }
  static const double recDotPulseMillis = 1600;

  // ---- Snackbar ----

  /// Corner radius of the floating snackbar.
  // tt-style.css: .style-tt .snack { border-radius: 18px }
  static const double snackbarRadius = 18;

  /// Opacity of `inverseSurface` in the snackbar fill.
  // tt-style.css: .style-tt .snack { background: … inverse-surface 94% }
  static const double snackbarOpacity = 0.94;

  /// Background blur behind the snackbar's 94 % fill (D-174, amending D-48).
  // tt-style.css:130: .style-tt .snack { backdrop-filter: blur(12px) }
  static const double snackbarBlur = 12;

  /// Gap between the snackbar and the screen's left and right edges.
  // tt-style.css: .style-tt .snack { left: 16px; right: 16px }
  static const double snackbarInsetSide = 16;

  /// Gap between the snackbar and the bottom of the screen.
  // proto.css: .snack { bottom: 12px }
  static const double snackbarInsetBottom = 12;

  // ---- Dialog ----

  /// Corner radius of a dialog.
  // tt-style.css: .style-tt .dlg { border-radius: 32px }
  static const double dialogRadius = 32;

  /// Widest a dialog gets (it is narrower on a narrow screen).
  // proto.css: .dlg { width: 100%; max-width: 312px }
  static const double dialogMaxWidth = 312;

  /// Padding above the title of a dialog.
  // tt-style.css: .style-tt .dlg { padding: 26px 22px 18px }
  static const double dialogPaddingTop = 26;

  /// Padding at the sides of a dialog.
  // tt-style.css: .style-tt .dlg { padding: 26px 22px 18px }
  static const double dialogPaddingHorizontal = 22;

  /// Padding under the actions of a dialog.
  // tt-style.css: .style-tt .dlg { padding: 26px 22px 18px }
  static const double dialogPaddingBottom = 18;

  /// Gap between the title of a dialog and what follows it.
  // proto.css: .dlg h2 { margin: 0 0 16px }
  static const double dialogTitleGap = 16;

  /// Gap between the body of a dialog and its custom content.
  // proto.css: .dlg p { margin: 0 0 12px }
  static const double dialogBodyGap = 12;

  /// Gap between the content of a dialog and its actions.
  // tt-style.css: .style-tt .dlg .acts { margin-top: 18px }
  static const double dialogActionsGap = 18;

  /// Padding at the sides of a `TtDialogNote`.
  // proto.css: .dlg .safe { padding: 10px 12px }
  static const double dialogNotePaddingHorizontal = 12;

  /// Padding above and below a `TtDialogNote`.
  // proto.css: .dlg .safe { padding: 10px 12px }
  static const double dialogNotePaddingVertical = 10;

  /// Size of the icon of a `TtDialogNote` (grows with the text size).
  // proto.css: .dlg .safe .ms { font-size: 20px }
  static const double dialogNoteIconSize = 20;

  // ---- Overlays (sheet, dialog, menu) ----

  /// Opacity of the scrim (the page's scrim colour) behind a sheet or dialog.
  // tt-style.css: .style-tt .scrim { background: rgba(0,0,0,.5) }
  static const double scrimOpacity = 0.5;

  /// Background blur behind a sheet or dialog scrim.
  // tt-style.css: .style-tt .scrim { backdrop-filter: blur(3px) }
  static const double scrimBlur = 3;

  /// Blur radius of the shadow of a sheet or dialog.
  // tt-style.css: .style-tt .sheet { box-shadow: 0 20px 50px -10px … }
  static const double overlayShadowBlur = 50;

  /// Vertical offset of the shadow of a sheet or dialog.
  // tt-style.css: .style-tt .sheet { box-shadow: 0 20px 50px -10px … }
  static const double overlayShadowOffsetY = 20;

  /// Spread of the shadow of a sheet or dialog (negative: it shrinks).
  // tt-style.css: .style-tt .sheet { box-shadow: 0 20px 50px -10px … }
  static const double overlayShadowSpread = -10;

  /// Opacity of black in the shadow of a sheet or dialog.
  // tt-style.css: .style-tt .sheet { box-shadow: … rgba(0,0,0,.5) }
  static const double overlayShadowOpacity = 0.5;

  // ---- Sheet ----

  /// Gap between a floating sheet and the screen's sides and bottom.
  // tt-style.css: .style-tt .sheet { left: 8px; right: 8px; bottom: 8px }
  static const double sheetInset = 8;

  /// Corner radius of a floating sheet.
  // tt-style.css: .style-tt .sheet { border-radius: 32px }
  static const double sheetRadius = 32;

  /// Largest share of the screen's height a floating sheet takes.
  // proto.css: .sheet { max-height: 92% }
  static const double sheetMaxHeightFraction = 0.92;

  /// Width of the drag handle.
  // proto.css: .sheet .handle { width: 32px; height: 4px }
  static const double sheetHandleWidth = 32;

  /// Height of the drag handle (half of it is its corner radius).
  // proto.css: .sheet .handle { width: 32px; height: 4px; border-radius: 2px }
  static const double sheetHandleHeight = 4;

  /// Opacity of `onSurfaceVariant` in the drag handle.
  // proto.css: .sheet .handle { … opacity: .4 }
  static const double sheetHandleOpacity = 0.4;

  /// Space above the drag handle.
  // proto.css: .sheet .handle { margin: 16px auto 8px }
  static const double sheetHandleMarginTop = 16;

  /// Space under the drag handle.
  // proto.css: .sheet .handle { margin: 16px auto 8px }
  static const double sheetHandleMarginBottom = 8;

  /// Padding above the title of a sheet.
  // proto.css: .sheet .sh-head { padding: 4px 24px 12px }
  static const double sheetHeaderPaddingTop = 4;

  /// Padding at the sides of the title of a sheet.
  // proto.css: .sheet .sh-head { padding: 4px 24px 12px }
  static const double sheetHeaderPaddingHorizontal = 24;

  /// Padding under the title of a sheet.
  // proto.css: .sheet .sh-head { padding: 4px 24px 12px }
  static const double sheetHeaderPaddingBottom = 12;

  /// Padding above the footer of a sheet.
  // proto.css: .sheet .sh-foot { padding: 12px 16px 16px }
  static const double sheetFooterPaddingTop = 12;

  /// Padding at the sides of the footer of a sheet.
  // proto.css: .sheet .sh-foot { padding: 12px 16px 16px }
  static const double sheetFooterPaddingHorizontal = 16;

  /// Padding under the footer of a sheet.
  // proto.css: .sheet .sh-foot { padding: 12px 16px 16px }
  static const double sheetFooterPaddingBottom = 16;

  // ---- Snack ----

  /// Padding before the content of a snack.
  // proto.css: .snack { padding: 6px 8px 6px 16px }
  static const double snackPaddingStart = 16;

  /// Padding after the content (the action) of a snack.
  // proto.css: .snack { padding: 6px 8px 6px 16px }
  static const double snackPaddingEnd = 8;

  /// Padding above and under the content of a snack.
  // proto.css: .snack { padding: 6px 8px 6px 16px }
  static const double snackPaddingVertical = 6;

  /// Gap between the parts of a snack.
  // proto.css: .snack { gap: 8px }
  static const double snackGap = 8;

  /// Padding above and under the message of a snack.
  // proto.css: .snack .grow { padding: 8px 0 }
  static const double snackMessagePadding = 8;

  /// How far the snack's action colour moves from `inversePrimary` towards
  /// `onInverseSurface`. The 94 % fill lets 6 % of a dark page through, which
  /// takes the dark theme's action to 4.4:1; this brings it above 4.5:1.
  // (not in the prototype: proto.css: .snack .btn.text uses inverse-primary)
  static const double snackActionContrastMix = 0.15;

  /// How long a snack stays, in milliseconds.
  // proto: app.js snack(): opts.undo ? 6000 : 4000
  static const double snackDurationMillis = 4000;

  /// How long a snack with an action (Undo) stays, in milliseconds: time to
  /// undo a bulk action.
  // proto: app.js snack(): opts.undo ? 6000 : 4000
  static const double snackDurationWithActionMillis = 6000;

  /// Size of the leading icon of a snack.
  // proto.css: .snack .ms.lead { font-size: 20px }
  static const double snackIconSize = 20;

  // ---- Menu ----

  /// Corner radius of a menu.
  // tt-style.css: .style-tt .menu { border-radius: 20px }
  static const double menuRadius = 20;

  /// Corner radius of a menu item.
  // tt-style.css: .style-tt .menu .mi { border-radius: 14px }
  static const double menuItemRadius = 14;

  /// Minimum height of a menu item that has a subtitle.
  // proto.css: .menu .mi.tall { min-height: 60px }
  static const double menuItemTallHeight = 60;

  /// Padding around the items of a menu.
  // tt-style.css: .style-tt .menu { padding: 6px }
  static const double menuPadding = 6;

  /// Narrowest a menu gets.
  // proto.css: .menu { min-width: 200px }
  static const double menuMinWidth = 200;

  /// Widest a menu gets.
  // proto.css: .menu { max-width: 300px }
  static const double menuMaxWidth = 300;

  /// Horizontal padding inside a menu item.
  // proto.css: .menu .mi { padding: 0 16px }
  static const double menuItemPaddingHorizontal = 16;

  /// Elevation of a menu. Flutter has no spread or offset on a Material's
  /// shadow, so this approximates the CSS shadow.
  // tt-style.css: .style-tt .menu { box-shadow: 0 12px 30px -6px … .4 }
  static const double menuElevation = 6;

  /// How much room a menu panel leaves at each edge of the overlay: its
  /// largest size is the overlay's less this much on each side (a limit on the
  /// panel's size, measured from the whole overlay and not the safe area). It
  /// does not place the panel: the placement is the anchor's, moved in only as
  /// far as the safe area needs.
  // Flutter material/menu_anchor.dart: const double _kMenuViewPadding = 8;
  // (what `MenuAnchor` used to place the menu with; D-176 keeps its numbers)
  static const double menuEdgeInset = 8;

  // ---- Switch ----

  /// Width of the switch track.
  // proto.css: .sw { width: 52px; height: 32px; border-radius: 16px }
  static const double switchTrackWidth = 52;

  /// Height of the switch track (half of it is its corner radius).
  // proto.css: .sw { width: 52px; height: 32px; border-radius: 16px }
  static const double switchTrackHeight = 32;

  /// Width of the switch track's border.
  // proto.css: .sw { border: 2px solid var(--md-outline) }
  static const double switchTrackBorder = 2;

  /// Diameter of the thumb when the switch is off.
  // proto.css: .sw::after { width: 16px; height: 16px }
  static const double switchThumbSizeOff = 16;

  /// Diameter of the thumb when the switch is on.
  // proto.css: .sw.on::after { width: 24px; height: 24px }
  static const double switchThumbSizeOn = 24;

  /// Gap between the track's inside edge and the off thumb (left and top).
  // proto.css: .sw::after { left: 6px; top: 6px }
  static const double switchThumbInsetOff = 6;

  /// Gap between the track's inside left edge and the on thumb.
  // proto.css: .sw.on::after { left: 22px; top: 2px }
  static const double switchThumbInsetOnStart = 22;

  /// Gap between the track's inside top edge and the on thumb.
  // proto.css: .sw.on::after { left: 22px; top: 2px }
  static const double switchThumbInsetOnTop = 2;

  /// Size of the check icon in the on thumb.
  // proto.css: .sw.on .ms { font-size: 16px }
  static const double switchCheckSize = 16;

  /// Opacity of the foreground colour in the inverted switch's off track.
  // proto.css: .sw.inv { background: color-mix(… --c-shoot-fg 20% …) }
  static const double switchInvertedTrackOpacity = 0.2;

  // ---- Check and radio marks ----

  /// Side of the check mark box.
  // proto.css: .cbox { width: 18px; height: 18px }
  static const double checkMarkSize = 18;

  /// Corner radius of the check mark box.
  // proto.css: .cbox { border-radius: 3px }
  static const double checkMarkRadius = 3;

  /// Width of the check mark box's border.
  // proto.css: .cbox { border: 2px solid … }
  static const double checkMarkBorder = 2;

  /// Size of the tick inside the check mark box.
  // proto.css: .cbox .ms { font-size: 16px }
  static const double checkMarkTickSize = 16;

  /// Weight of the tick inside the check mark box.
  // proto.css: .cbox .ms { font-variation-settings: … 'wght' 700 … }
  static const double checkMarkTickWeight = 700;

  /// Diameter of the radio mark.
  // proto.css: .radio { width: 20px; height: 20px }
  static const double radioMarkSize = 20;

  /// Width of the radio mark's ring.
  // proto.css: .radio { border: 2px solid … }
  static const double radioMarkBorder = 2;

  /// Gap between the radio ring's inside edge and its dot.
  // proto.css: .radio.on::after { inset: 3px }
  static const double radioMarkDotInset = 3;

  // ---- Pill tabs and suggestion chip ----

  /// Visual height of a pill tab or suggestion chip (the tap target stays
  /// 48 dp).
  // tt-style.css: .style-tt .fchip { height: 36px }
  static const double pillTabHeight = 36;

  /// Horizontal padding inside a pill tab or suggestion chip.
  // tt-style.css: .style-tt .fchip { padding: 0 15px }
  static const double pillTabPaddingHorizontal = 15;

  /// Gap between a chip's icon and its label.
  // proto.css: .fchip { gap: 6px }
  static const double pillTabIconGap = 6;

  /// Width of the suggestion chip's dashed outline.
  // tt-style.css: .style-tt .sugg .fchip { border: 1.5px dashed … }
  static const double suggestionBorderWidth = 1.5;

  /// Length of one dash of the suggestion chip's outline (the browser's
  /// dashed border for a 1.5 px line, 3 x the width).
  // tt-style.css: .style-tt .sugg .fchip { border: 1.5px dashed … }
  static const double suggestionDashLength = 4.5;

  /// Gap between the dashes of the suggestion chip's outline.
  // tt-style.css: .style-tt .sugg .fchip { border: 1.5px dashed … }
  static const double suggestionDashGap = 3;

  // ---- Text field ----

  /// Corner radius of the text field box.
  // proto.css: .tf .box { border-radius: 12px }
  static const double textFieldRadius = 12;

  /// Padding inside the text field box (on every side; the 2 dp focus border
  /// is drawn outside it).
  // proto.css: .tf .box { padding: 16px 16px; min-height: 56px }
  static const double textFieldPadding = 16;

  /// Width of the text field border at rest.
  // proto.css: .tf .box { border: 1px solid var(--md-outline) }
  static const double textFieldBorder = 1;

  /// Width of the text field border when focused or in error.
  // proto.css: .tf.focus .box { border: 2px solid var(--md-primary) }
  static const double textFieldBorderActive = 2;

  /// Lines a multiline field shows at least (72 dp of 24 dp lines).
  // proto.css: .tf textarea { min-height: 72px; line-height: 24px }
  static const double textFieldMultilineLines = 3;

  /// Lines a multiline field grows to before it scrolls.
  // (not in the prototype: a limit so the field cannot take the screen)
  static const double textFieldMultilineMaxLines = 6;

  /// Size of the error icon in the help row.
  // proto.css: .tf .help .ms { font-size: 16px }
  static const double textFieldHelpIconSize = 16;

  /// Gap between the error icon and the error text.
  // proto.css: .tf .help .ms { margin-right: 2px }
  static const double textFieldHelpIconGap = 2;

  /// Gap between the box and the help row.
  // proto.css: .tf .help { padding: 4px 16px 0 }
  static const double textFieldHelpGap = 4;

  /// Horizontal padding of the help row (aligns it with the text).
  // proto.css: .tf .help { padding: 4px 16px 0 }
  static const double textFieldHelpPaddingHorizontal = 16;

  // ---- Status pill ----

  /// Height of a status pill.
  // proto.css: .pill { height: 24px }
  static const double statusPillHeight = 24;

  /// Height of a large status pill.
  // proto.css: .pill.big { height: 32px }
  static const double statusPillHeightLarge = 32;

  /// Padding before the icon of a status pill.
  // proto.css: .pill { padding: 0 8px 0 6px }
  static const double statusPillPaddingStart = 6;

  /// Padding after the label of a status pill.
  // proto.css: .pill { padding: 0 8px 0 6px }
  static const double statusPillPaddingEnd = 8;

  /// Padding before the icon of a large status pill.
  // proto.css: .pill.big { padding: 0 10px 0 8px }
  static const double statusPillPaddingStartLarge = 8;

  /// Padding after the label of a large status pill.
  // proto.css: .pill.big { padding: 0 10px 0 8px }
  static const double statusPillPaddingEndLarge = 10;

  /// Icon size in a status pill.
  // proto.css: .pill .ms { font-size: 16px }
  static const double statusPillIconSize = 16;

  /// Icon size in a large status pill.
  // proto.css: .pill.big .ms { font-size: 18px }
  static const double statusPillIconSizeLarge = 18;

  /// Size of the caret that marks a pressable status pill.
  // proto.css: .pill .caret { font-size: 18px }
  static const double statusPillCaretSize = 18;

  /// Gap between the label and the caret: the pill's 4 dp gap plus the
  /// caret's 2 dp margin.
  // proto.css: .pill { gap: 4px }  .pill .caret { margin-left: 2px }
  static const double statusPillCaretGap = 6;

  /// How far the caret sits inside the pill's end padding.
  // proto.css: .pill .caret { margin-right: -4px }
  static const double statusPillCaretInset = 4;

  // ---- Clip tile ----

  /// Height of the dark scrim behind the time and duration, as a fraction of
  /// the tile.
  // proto.css: .tile .scr-b { height: 44% }
  static const double clipTileScrimHeightFactor = 0.44;

  /// Opacity of black at the bottom of the scrim.
  // proto.css: .tile .scr-b { … linear-gradient(transparent, rgba(0,0,0,.66)) }
  static const double clipTileScrimOpacity = 0.66;

  /// Gap between the tile's bottom edge and the time and duration.
  // proto.css: .tile .tm, .tile .du { bottom: 5px }
  static const double clipTileTextBottom = 5;

  /// Gap between the tile's side edges and the time and duration.
  // proto.css: .tile .tm { left: 7px }  .tile .du { right: 7px }
  static const double clipTileTextInset = 7;

  /// Weight of the time and duration.
  // proto.css: .tile .tm, .tile .du { font: 700 12px/16px … }
  static const FontWeight clipTileTextWeight = FontWeight.w700;

  /// Blur of the shadow under the time and duration.
  // proto.css: .tile .tm, .tile .du { text-shadow: 0 1px 2px rgba(0,0,0,.5) }
  static const double clipTileTextShadowBlur = 2;

  /// Vertical offset of the shadow under the time and duration.
  // proto.css: .tile .tm, .tile .du { text-shadow: 0 1px 2px rgba(0,0,0,.5) }
  static const double clipTileTextShadowOffsetY = 1;

  /// Opacity of black in the shadow under the time and duration.
  // proto.css: .tile .tm, .tile .du { text-shadow: 0 1px 2px rgba(0,0,0,.5) }
  static const double clipTileTextShadowOpacity = 0.5;

  /// Gap between the tile's edge and the corner badges (reel count,
  /// horizontal, VN folder).
  // proto.css: .tile .multi { left: 5px; top: 5px }  .tile .hz { right: 5px }
  static const double clipTileBadgeInset = 5;

  /// Height of the reel count badge and side of the horizontal badge.
  // proto.css: .tile .multi { height: 22px }  .tile .hz { width: 22px }
  static const double clipTileBadgeSize = 22;

  /// Corner radius of the reel count and horizontal badges.
  // proto.css: .tile .multi { border-radius: 6px }
  static const double clipTileBadgeRadius = 6;

  /// Opacity of the badge fill (dark, over the picture).
  // proto.css: .tile .multi { background: rgba(16,14,22,.72) }
  static const double clipTileBadgeOpacity = 0.72;

  /// Padding before the layers icon in the reel count badge.
  // proto.css: .tile .multi { padding: 0 6px 0 4px }
  static const double clipTileMultiPaddingStart = 4;

  /// Padding after the count in the reel count badge.
  // proto.css: .tile .multi { padding: 0 6px 0 4px }
  static const double clipTileMultiPaddingEnd = 6;

  /// Gap between the layers icon and the count.
  // proto.css: .tile .multi { gap: 2px }
  static const double clipTileMultiGap = 2;

  /// Size of the layers icon in the reel count badge.
  // proto.css: .tile .multi .ms { font-size: 14px }
  static const double clipTileMultiIconSize = 14;

  /// Size of the crop icon in the horizontal badge.
  // proto.css: .tile .hz .ms { font-size: 15px }
  static const double clipTileHorizontalIconSize = 15;

  /// Weight of the count in the reel count badge and the text of the mark.
  // proto.css: .tile .multi { font: 700 11.5px/1 … }
  static const FontWeight clipTileBadgeTextWeight = FontWeight.w700;

  /// Diameter of the selection circle.
  // proto.css: .tile .selc { width: 24px; height: 24px }
  static const double clipTileSelectSize = 24;

  /// Gap between the tile's edge and the selection circle.
  // proto.css: .tile .selc { right: 6px; top: 6px }
  static const double clipTileSelectInset = 6;

  /// Width of the selection circle's ring.
  // proto.css: .tile .selc { border: 2px solid #fff }
  static const double clipTileSelectBorder = 2;

  /// Opacity of black in the empty selection circle.
  // proto.css: .tile .selc { background: rgba(0,0,0,.25) }
  static const double clipTileSelectFillOpacity = 0.25;

  /// Size of the tick in the selected circle.
  // proto.css: .tile .selc .ms { font-size: 18px }
  static const double clipTileSelectTickSize = 18;

  /// Weight of the tick in the selected circle.
  // proto.css: .tile .selc .ms { font-variation-settings: … 'wght' 700 … }
  static const double clipTileSelectTickWeight = 700;

  /// How much the picture shrinks in a selected tile.
  // proto.css: .tile.sel .img { transform: scale(.86) }
  static const double clipTileSelectedScale = 0.86;

  /// Opacity of the surface colour over a marked tile.
  // proto.css: .tile .mark { background: color-mix(… surface 55% …) }
  static const double clipTileMarkScrimOpacity = 0.55;

  /// Padding around the mark label inside a marked tile.
  // proto.css: .tile .mark { padding: 8px }
  static const double clipTileMarkInset = 8;

  /// Corner radius of the mark label.
  // proto.css: .tile .mark > span { border-radius: 6px }
  static const double clipTileMarkRadius = 6;

  /// Horizontal padding inside the mark label.
  // proto.css: .tile .mark > span { padding: 3px 6px }
  static const double clipTileMarkPaddingHorizontal = 6;

  /// Vertical padding inside the mark label.
  // proto.css: .tile .mark > span { padding: 3px 6px }
  static const double clipTileMarkPaddingVertical = 3;

  /// Gap between the mark's icon and its text.
  // proto.css: .tile .mark > span { gap: 3px }
  static const double clipTileMarkGap = 3;

  /// Size of the mark's icon.
  // proto.css: .tile .mark .ms { font-size: 14px }
  static const double clipTileMarkIconSize = 14;

  /// Gap between the tile's left edge and the VN folder mark.
  // proto.css: .tile .vnmark { left: 5px; bottom: 24px }
  static const double clipTileVnInsetStart = 5;

  /// Gap between the VN folder mark and the time and length below it
  /// (24 from the bottom, less the 5 + 16 of the text line).
  // proto.css: .tile .vnmark { bottom: 24px }, .tile .tm { bottom: 5px }
  static const double clipTileVnGap = 3;

  /// Height of the time and length line (kept free for the VN mark when
  /// they are hidden).
  // proto.css: .tile .tm { font: 700 12px/16px … }
  static const double clipTileTextHeight = 16;

  /// Size of the photo symbol where a video's length is (Phase 13, D-200):
  /// the length's 16 px line ([clipTileTextHeight]), and spec §2 "Tiles
  /// show the photo symbol in the corner where a video shows its length".
  // proto.css:457: .tile .tm, .tile .du { position: absolute; bottom: 5px; color: #fff; font: 700 12px/16px var(--font); text-shadow: 0 1px 2px rgba(0,0,0,.5); }
  // proto.css:459: .tile .du { right: 7px; }
  static const double clipTilePhotoIconSize = 16;

  /// Height of the VN folder mark.
  // screens/ui.js: the vnmark pill, style="height:20px"
  static const double clipTileVnHeight = 20;

  /// Padding before the icon of the VN folder mark.
  // ui.js: the vnmark pill, style="padding:0 6px 0 4px"
  static const double clipTileVnPaddingStart = 4;

  /// Padding after the text of the VN folder mark.
  // ui.js: the vnmark pill, style="padding:0 6px 0 4px"
  static const double clipTileVnPaddingEnd = 6;

  /// Font size of the VN folder mark's label (`label-medium` at 11 px).
  // ui.js: h.tile's vnmark pill, style="height:20px;font-size:11px;…"
  static const double clipTileVnFontSize = 11;

  /// Size of the VN folder mark's icon.
  // ui.js: icon('folder_copy', 's16')
  static const double clipTileVnIconSize = 16;

  // ---- Missing clip tile ----

  /// Width of the dashed border.
  // proto.css: .tile.miss { border: 1px dashed var(--md-outline) }
  static const double clipTileMissingBorder = 1;

  /// Length of one dash of the border (the browser's dashed border, 3 x the
  /// width).
  // proto.css: .tile.miss { border: 1px dashed var(--md-outline) }
  static const double clipTileMissingDashLength = 3;

  /// Gap between the dashes of the border.
  // proto.css: .tile.miss { border: 1px dashed var(--md-outline) }
  static const double clipTileMissingDashGap = 2;

  /// Horizontal padding inside the missing tile.
  // proto.css: .tile.miss { padding: 8px 6px }
  static const double clipTileMissingPaddingHorizontal = 6;

  /// Size of the missing tile's icon.
  // proto.css: .tile.miss .ms { font-size: 26px }
  static const double clipTileMissingIconSize = 26;

  /// Extra gap above the Remove button.
  // proto.css: .tile.miss .btn { margin-top: 2px }
  static const double clipTileMissingButtonGap = 2;

  // ---- Skeleton ----

  /// Width of the skeleton bar that stands in for a short value, such as the
  /// count at the end of a list row ("none", "12 new").
  // handoff: Loading, "a skeleton bar (48 x 16 dp, 8 dp radius)"
  static const double skeletonCountWidth = 48;

  /// Height of that bar.
  // handoff: Loading, "a skeleton bar (48 x 16 dp, 8 dp radius)"
  static const double skeletonCountHeight = 16;

  /// Height of a skeleton line.
  // proto.css: .skel-line { height: 12px }
  static const double skeletonLineHeight = 12;

  /// Corner radius of a skeleton line.
  // proto.css: .skel-line { border-radius: 6px }
  static const double skeletonLineRadius = 6;

  /// Angle of the shimmer's gradient, in degrees (CSS: 0 is up, 90 right).
  // proto.css: .tile.skel::before { background: linear-gradient(100deg, … }
  static const double skeletonShimmerAngle = 100;

  /// Where the shimmer's bright band starts to fade in.
  // proto.css: .tile.skel::before { … transparent 20%, … 50%, transparent 80% }
  static const double skeletonShimmerStart = 0.2;

  /// Where the shimmer's bright band is brightest.
  // proto.css: .tile.skel::before { … transparent 20%, … 50%, transparent 80% }
  static const double skeletonShimmerMiddle = 0.5;

  /// Where the shimmer's bright band has faded out.
  // proto.css: .tile.skel::before { … transparent 20%, … 50%, transparent 80% }
  static const double skeletonShimmerEnd = 0.8;

  /// Opacity of `onSurface` at the brightest point of the shimmer.
  // proto.css: .tile.skel::before { … on-surface 7% … }
  static const double skeletonShimmerOpacity = 0.07;

  /// Width of the shimmer's gradient layer, as a multiple of the tile.
  // proto.css: .tile.skel::before { background-size: 220% 100% }
  static const double skeletonShimmerLayerWidth = 2.2;

  /// Where the layer starts (as a CSS background position, 1.2 = 120 %); it
  /// ends at the negative of this.
  // proto.css: @keyframes shimmer { from { background-position: 120% 0 } … }
  static const double skeletonShimmerTravel = 1.2;

  /// Length of one shimmer sweep, in milliseconds.
  // proto.css: .tile.skel::before { animation: shimmer 1.4s linear infinite }
  static const double skeletonShimmerMillis = 1400;

  // ---- Reel card ----

  /// Width over height of a reel card's cover (3:4).
  // home2.css:58: .h2-card .h2-cv { width: 100%; aspect-ratio: 3 / 4; … }
  static const double reelCardAspect = 0.75;

  /// Corner radius of a reel card's cover.
  // home2.css:58: .h2-card .h2-cv { …; border-radius: 20px }
  static const double reelCardRadius = 20;

  /// Gap between the cover and the caption under it.
  // home2.css:56: .h2-card { display: flex; flex-direction: column; gap: 8px }
  static const double reelCardGap = 8;

  /// Size of the movie icon on a cover that has no picture.
  // home2.css:59: .h2-card .h2-cv.empty .ms { font-size: 28px }
  static const double reelCardEmptyIconSize = 28;

  /// How far a reel card shrinks while it is pressed (reduced motion: not at
  /// all).
  // home2.css:57: .h2-card:active { transform: scale(.98) }, and :56:
  // transition: transform var(--dur-short3) var(--ease-standard)
  static const double reelCardPressScale = 0.98;

  /// Space at each side of the caption under the cover.
  // home2.css:60: .h2-cap { …; padding: 0 4px; … }
  static const double reelCardCaptionInset = 4;

  /// Gap between the name, the status mark, the meta and the notes.
  // home2.css:60: .h2-cap { display: flex; flex-direction: column; gap: 2px }
  static const double reelCardCaptionGap = 2;

  /// Size of the status mark's icon.
  // home2.css:36: .h2-st .ms { font-size: 14px }
  static const double reelCardStatusIconSize = 14;

  /// Gap between the status mark's icon and its word.
  // home2.css:35: .h2-st { display: inline-flex; align-items: center;
  // gap: 4px }
  static const double reelCardStatusGap = 4;

  /// Space between two notes on a line.
  // home2.css:41: .h2-xs { display: flex; flex-wrap: wrap; gap: 4px 10px }
  static const double reelCardNotesSpacing = 10;

  /// Space between two lines of notes.
  // home2.css:41: .h2-xs { display: flex; flex-wrap: wrap; gap: 4px 10px }
  static const double reelCardNotesRunSpacing = 4;

  /// Size of a note's icon.
  // home2.css:43: .h2-x .ms { font-size: 14px }
  static const double reelCardNoteIconSize = 14;

  /// Gap between a note's icon and its text.
  // home2.css:42: .h2-x { display: inline-flex; align-items: center; gap: 3px }
  static const double reelCardNoteGap = 3;

  // ---- Reference card ----

  /// Least height of the tappable part of a reference card.
  // proto.css: .ref-main { min-height: 66px }
  static const double referenceCardMinHeight = 66;

  /// Padding before the art of a reference card.
  // proto.css: .ref-main { padding: 8px 4px 8px 10px }
  static const double referenceCardPaddingStart = 10;

  /// Padding after the "Open" mark of a reference card.
  // proto.css: .ref-main { padding: 8px 4px 8px 10px }
  static const double referenceCardPaddingEnd = 4;

  /// Width of a reference's art.
  // proto.css: .ref-art { width: 36px; height: 48px }
  static const double referenceArtWidth = 36;

  /// Height of a reference's art.
  // proto.css: .ref-art { width: 36px; height: 48px }
  static const double referenceArtHeight = 48;

  /// Size of the play icon on a reference's art.
  // proto.css: .ref-art > .ms { font-size: 22px }
  static const double referenceArtIconSize = 22;

  /// Width of one stripe of a reference's art.
  // proto.css: .ref-art { repeating-linear-gradient(135deg, … 5px, … 10px) }
  static const double referenceArtStripe = 5;

  /// Direction of the art's stripes, in degrees (CSS: 135deg).
  // proto.css: .ref-art { repeating-linear-gradient(135deg, …) }
  static const double referenceArtStripeAngle = 135;

  /// Share of `secondaryContainer` in the art's darker stripe.
  // proto.css: .ref-art { … color-mix(in srgb, secondary-container 60%, … ) }
  static const double referenceArtStripeMix = 0.6;

  /// How far the source icon hangs past the art's bottom and end corner.
  // proto.css: .ref-src { right: -6px; bottom: -6px }
  static const double referenceSourceOffset = 6;

  /// Gap between the title and the subtitle.
  // proto.css: .ref-t > span { margin-top: 2px }
  static const double referenceSubtitleGap = 2;

  /// Widest the "Open" mark may grow (not in the prototype, which never
  /// wraps it; this keeps a long label from squeezing the title away).
  static const double referenceOpenMaxWidth = 120;

  /// The font size the "Open" mark reads the text scale from: it is asked
  /// how large 14 sp has become.
  static const double referenceOpenProbeSize = 14;

  /// From this scaled size on (21 sp, which is 150 % of the 14 sp probe) the
  /// "Open" mark shows only its icon, so the word does not take half the row
  /// (not in the prototype, which never scales text).
  static const double referenceOpenIconOnlyFrom = 21;

  // ---- Add-reference tile ----

  /// Least height of the add-reference tile.
  // proto.css: .ref-add { min-height: 56px }
  static const double addReferenceMinHeight = 56;

  /// Padding after the add-reference tile's plus.
  // proto.css: .ref-add { padding: 8px 12px 8px 16px }
  static const double addReferencePaddingEnd = 12;

  /// Width of the add-reference tile's dashed outline.
  // proto.css: .ref-add { border: 1.5px dashed … }
  static const double addReferenceBorder = 1.5;

  /// Length of a dash in the add-reference tile's outline (3 x the width, as
  /// in the missing-clip tile).
  // proto.css: .ref-add { border: 1.5px dashed … }
  static const double addReferenceDash = 4.5;

  /// Gap between dashes in the add-reference tile's outline.
  // proto.css: .ref-add { border: 1.5px dashed … }
  static const double addReferenceDashGap = 3;

  // ---- Shooting mode card (D-187, D-193) ----

  /// Corner radius of the Shooting mode card (not `tt.radii.xxl`, which is 28).
  // home2.css:8: .h2-shoot { position: relative; margin: 4px 16px 12px;
  // border-radius: 24px; overflow: hidden }
  static const double shootingCardRadius = 24;

  /// Space above the Shooting mode card on Home.
  // home2.css:8: .h2-shoot { position: relative; margin: 4px 16px 12px; … }
  static const double shootingCardMarginTop = 4;

  /// Space at each side of the Shooting mode card on Home.
  // home2.css:8: .h2-shoot { position: relative; margin: 4px 16px 12px; … }
  static const double shootingCardMarginSide = 16;

  /// Space under the Shooting mode card on Home.
  // home2.css:8: .h2-shoot { position: relative; margin: 4px 16px 12px; … }
  static const double shootingCardMarginBottom = 12;

  // ---- Home, the calm grid (D-187, D-196) ----

  /// Padding at each side of Home's grid of reels.
  // home2.css:55: .h2-grid { display: grid; grid-template-columns:
  // repeat(2, minmax(0, 1fr)); gap: 16px 12px; padding: 0 16px;
  // align-items: start }
  static const double homeGridPaddingHorizontal = 16;

  /// Space between two rows of Home's grid.
  // home2.css:55: .h2-grid { … gap: 16px 12px; … }
  static const double homeGridRowGap = 16;

  /// Space between the two columns of Home's grid.
  // home2.css:55: .h2-grid { … gap: 16px 12px; … }
  static const double homeGridColumnGap = 12;

  /// Space above and below Home's words for a tab with no reels.
  // home2.css:46: .h2-none { margin: 24px 16px; display: flex;
  // flex-direction: column; align-items: center; gap: 8px;
  // text-align: center; color: var(--md-on-surface-variant) }
  static const double homeEmptyTabMarginVertical = 24;

  /// Space at each side of Home's words for a tab with no reels.
  // home2.css:46: .h2-none { margin: 24px 16px; … }
  static const double homeEmptyTabMarginHorizontal = 16;

  /// Space between those words and the Show all reels button.
  // home2.css:46: .h2-none { … gap: 8px; … }
  static const double homeEmptyTabGap = 8;

  /// Padding at the start of the off card.
  // home2.css:9: .h2-shoot.off { display: flex; align-items: center;
  // gap: 12px; padding: 10px 6px 10px 12px; … }
  static const double shootingOffPaddingStart = 12;

  /// Padding at the top and the bottom of the off card.
  // home2.css:9: .h2-shoot.off { … padding: 10px 6px 10px 12px; … }
  static const double shootingOffPaddingVertical = 10;

  /// Padding at the end of the off card (the switch has its own room).
  // home2.css:9: .h2-shoot.off { … padding: 10px 6px 10px 12px; … }
  static const double shootingOffPaddingEnd = 6;

  /// Padding on every side of the on card.
  // home2.css:10: .h2-shoot.on { display: flex; flex-direction: column;
  // gap: 12px; padding: 12px; background: #000; color: #fff }
  static const double shootingOnPadding = 12;

  /// Gap between the rows of the on card (row 1, then Open camera and the
  /// chips).
  // home2.css:10: .h2-shoot.on { … gap: 12px; padding: 12px; … }
  static const double shootingRowGap = 12;

  /// Gap between the tile, the texts and the switch in row 1.
  // home2.css:18: .h2-row { display: flex; align-items: center; gap: 12px }
  // and :9 (the off card's own gap: 12px)
  static const double shootingTopGap = 12;

  /// Side of the Shooting mode card's icon tile.
  // home2.css:19: .h2-ico { position: relative; flex: none; width: 40px;
  // height: 40px; border-radius: 14px; … }
  static const double shootingIconSize = 40;

  /// Corner radius of the Shooting mode card's icon tile.
  // home2.css:19: .h2-ico { … border-radius: 14px; … }
  static const double shootingIconRadius = 14;

  /// Size of the videocam glyph in the icon tile.
  // home2.css:20: .h2-ico .ms { font-size: 22px }
  static const double shootingIconGlyphSize = 22;

  /// How far the record dot sits outside the icon tile's top end corner.
  // home2.css:21: .h2-ico .recdot { position: absolute; top: -2px;
  // right: -2px; box-shadow: 0 0 0 2px #000 }
  static const double shootingRecDotOutset = 2;

  /// Opacity of the backdrop picture on the "on" card.
  // home2.css:17: .h2-media img { width: 100%; height: 100%;
  // object-fit: cover; opacity: .55 }
  static const double shootingBackdropOpacity = 0.55;

  /// Opacity of white in the icon tile on the "on" card.
  // home2.css:13: .h2-shoot.on .h2-ico { background: rgba(255, 255, 255, .16);
  // color: #fff }
  static const double shootingIconFillOpacity = 0.16;

  /// Blur behind the icon tile on the "on" card (kept from Phase 12; the
  /// prototype's `backdrop-filter: blur(8px)` is in tt-style.css).
  // tt-style.css: .style-tt .shoot.on .ico { backdrop-filter: blur(8px) }
  static const double shootingIconBlur = 8;

  /// Opacity of white in the subtitle on the "on" card.
  // home2.css:15: .h2-shoot.on .h2-txt span { color: rgba(255, 255, 255, .85) }
  static const double shootingSubtitleOpacity = 0.85;

  /// Angle of the brand tint over the backdrop, in degrees.
  // home2.css:11: .h2-shoot.on::before { … background:
  // linear-gradient(160deg, rgba(36, 49, 66, .86),
  // rgba(36, 49, 66, .4) 60%, rgba(0, 0, 0, .55)) }
  static const double shootingTintAngle = 160;

  /// Opacity of the brand colour at the start of the tint.
  // home2.css:11: … linear-gradient(160deg, rgba(36, 49, 66, .86), …
  static const double shootingTintStartOpacity = 0.86;

  /// Opacity of the brand colour in the middle of the tint.
  // home2.css:11: … rgba(36, 49, 66, .4) 60%, …
  static const double shootingTintMiddleOpacity = 0.40;

  /// Where the middle of the tint is.
  // home2.css:11: … rgba(36, 49, 66, .4) 60%, …
  static const double shootingTintMiddleStop = 0.60;

  /// Opacity of black at the end of the tint.
  // home2.css:11: … rgba(0, 0, 0, .55)) }
  static const double shootingTintEndOpacity = 0.55;

  /// Gap between Open camera and the chips, across and down.
  // home2.css:25: .h2-row2 { display: flex; flex-wrap: wrap; gap: 8px }
  static const double shootingRow2Gap = 8;

  /// Visible height of the Open camera pill and of a chip.
  // home2.css:26: .h2-cam { … min-height: 40px; … } and :28 .h2-chip
  // { … min-height: 40px; … }
  static const double shootingPillHeight = 40;

  /// Padding before the icon of the Open camera pill.
  // home2.css:26: .h2-cam { … padding: 0 16px 0 12px; … }
  static const double shootingCameraPaddingStart = 12;

  /// Padding after the text of the Open camera pill.
  // home2.css:26: .h2-cam { … padding: 0 16px 0 12px; … }
  static const double shootingCameraPaddingEnd = 16;

  /// Gap between the icon and the text of the Open camera pill.
  // home2.css:26: .h2-cam { display: inline-flex; align-items: center;
  // gap: 6px; … }
  static const double shootingCameraGap = 6;

  /// Size of the icon in the Open camera pill.
  // home2.css:27: .h2-cam .ms { font-size: 20px }
  static const double shootingCameraIconSize = 20;

  /// Padding before the icon of a chip.
  // home2.css:28: .h2-chip { … padding: 0 14px 0 10px; … }
  static const double shootingChipPaddingStart = 10;

  /// Padding after the text of a chip.
  // home2.css:28: .h2-chip { … padding: 0 14px 0 10px; … }
  static const double shootingChipPaddingEnd = 14;

  /// Gap between the icon and the text of a chip.
  // home2.css:28: .h2-chip { display: inline-flex; align-items: center;
  // gap: 6px; … }
  static const double shootingChipGap = 6;

  /// Size of the icon in a chip.
  // home2.css:29: .h2-chip .ms { font-size: 18px }
  static const double shootingChipIconSize = 18;

  /// Opacity of white in a chip's glass.
  // home2.css:28: .h2-chip { … background: rgba(255, 255, 255, .14); … }
  static const double shootingChipFillOpacity = 0.14;

  /// Opacity of black laid under the white of a chip's glass.
  ///
  /// Not in home2.css: `:28` has only `background: rgba(255, 255, 255, .14)`.
  /// Added for AA (R12B-6, D-193): the handoff's Accessibility line wins. The
  /// chips sit where the tint is lightest, and over a pure white frame their
  /// white text was 4.27:1 ("References · 4"), 4.14:1 ("Earlier videos") and
  /// 3.29:1 at 2x with the white .14 alone; with this black under it the
  /// worst is 4.56:1. At .22 the worst is 4.50:1, with no margin.
  // home2.css:28: .h2-chip { … background: rgba(255, 255, 255, .14); … }
  static const double shootingChipShadeOpacity = 0.23;

  /// Blur behind a chip.
  // home2.css:28: .h2-chip { … backdrop-filter: blur(10px); … }
  static const double shootingChipBlur = 10;

  // ---- Stat strip ----

  /// Padding after the stat strip's action.
  // proto.css: .stat-strip { padding: 0 8px 0 16px }
  static const double statStripPaddingEnd = 8;

  // ---- Tag player stage ----

  /// The most of a clip the tag player's stage may cut off to cover the
  /// screen: a clip that covering would cut more of is shown whole on black
  /// (`BoxFit.contain`, D-171, D-180).
  // design/handoff/tag-player-full-screen.md, "The clip": "If covering would
  // trim more than 20 % of the clip, show it whole (BoxFit.contain) on black."
  static const double tagStageMaxCoverCrop = 0.20;

  /// Size of the play disc over a paused clip.
  // player2.css:11: .p2-vid .ctr .ms { width: 64px; height: 64px;
  // border-radius: 50%; background: rgba(0,0,0,.45); font-size: 36px }
  static const double tagStagePlayDiscSize = 64;

  /// Opacity of the play disc's black.
  static const double tagStagePlayDiscOpacity = 0.45;

  /// Size of the play icon in that disc.
  static const double tagStagePlayIconSize = 36;

  /// How far the finger must drag the tag player's clip up or down for the
  /// swipe to go to the next or previous clip, in dp.
  // design/handoff/tag-player-full-screen.md, "Gestures": "A drag over
  // 64 dp, or a fling over 800 dp/s, goes. Less springs back with the
  // standard easing."
  static const double tagSwipeDistance = 64;

  /// How fast a fling must be, in dp per second, for a shorter swipe to go.
  // design/handoff/tag-player-full-screen.md, "Gestures": "A drag over
  // 64 dp, or a fling over 800 dp/s, goes."
  static const double tagSwipeVelocity = 800;

  /// Where a clip coming in without a drag starts, as a share of the stage's
  /// height: below it going on, above it going back.
  // player2.css:19: @keyframes p2Up { from { transform: translateY(16%);
  // opacity: .3; } } (:20, p2Down, from translateY(-16%))
  static const double tagStageSlideFrom = 0.16;

  /// The opacity a clip coming in without a drag starts at.
  // player2.css:19: @keyframes p2Up { from { … opacity: .3; } }
  static const double tagStageSlideFromOpacity = 0.3;

  /// How long a move between clips crossfades when the phone removes
  /// animations, in milliseconds: a fixed length, because the reduced
  /// `TtMotion` durations are all zero.
  // design/handoff/tag-player-full-screen.md, "Motion": "Reduced motion | A
  // 150 ms crossfade, no travel (as before)."
  static const double reducedMotionCrossfadeMillis = 150;

  /// Opacity of black over a loading clip's picture, behind the spinner.
  // player2.css:12: .p2-vid .ld { background: rgba(0,0,0,.35) }
  static const double tagStageLoadingOpacity = 0.35;

  // ---- Video surface ----

  /// Height of the gradient scrim under the top controls on video.
  // proto.css: .viewer .vtop { padding: 32px 4px 24px } around a 56 px row
  static const double videoScrimTopHeight = 112;

  /// Height of the gradient scrim under the bottom controls on video.
  // proto.css: .viewer .vbot { padding: 40px 0 28px } around its content
  static const double videoScrimBottomHeight = 168;

  /// The share of the bottom scrim, counted from the bottom edge, that stays
  /// at full strength before it fades out.
  // proto.css: .viewer .vbot { background: linear-gradient(transparent,
  // rgba(0,0,0,.78) 30%) }: clear at the inner end, full from 30 % on.
  static const double videoScrimBottomSolid = 0.7;

  // ---- Segment progress bar ----

  /// Height of the segment progress bar.
  // proto.css: .player .pbar { height: 3px }
  static const double segmentBarHeight = 3;

  /// Gap between two segments.
  // proto.css: .player .pbar { gap: 2px }
  static const double segmentBarGap = 2;

  /// Corner radius of a segment.
  // proto.css: .player .pbar i { border-radius: 2px }
  static const double segmentBarRadius = 2;

  /// Opacity of white in a segment that is not yet reached.
  // proto.css: .player .pbar i { background: rgba(255,255,255,.25) }
  static const double segmentBarTrackOpacity = 0.25;

  /// The most clips that get one segment each; above this the bar collapses
  /// to three segments.
  // screens.js: routes.player `total <= 40`
  static const int segmentBarMaxClips = 40;

  // ---- Player header ----

  /// Minimum height of the tag player header.
  // proto.css: .player .ptop { height: 56px }
  static const double playerHeaderHeight = 56;

  // ---- Stage arrows ----

  /// Opacity of black in the stage arrow's disc.
  // proto.css: .stage .arrow { background: rgba(0,0,0,.35) }
  static const double stageArrowFillOpacity = 0.35;

  /// Opacity of a disabled stage arrow, disc and chevron together.
  // proto.css: .stage .arrow[disabled] { opacity: .3 }
  static const double stageArrowDisabledOpacity = 0.3;

  // ---- Scrub bar ----

  /// Height of the track.
  // proto.css: .scrub .trk { height: 4px }
  static const double scrubTrackHeight = 4;

  /// Height of the track when the clip is long.
  // proto.css: .scrub.big .trk { height: 6px }
  static const double scrubTrackHeightLarge = 6;

  /// Corner radius of the track.
  // proto.css: .scrub .trk { border-radius: 2px }
  static const double scrubTrackRadius = 2;

  /// Diameter of the thumb.
  // proto.css: .scrub .trk b { width: 14px; height: 14px }
  static const double scrubThumbSize = 14;

  /// Diameter of the thumb when the clip is long.
  // proto.css: .scrub.big .trk b { width: 20px; height: 20px }
  static const double scrubThumbSizeLarge = 20;

  /// Width of the halo around the large thumb.
  // proto.css: .scrub.big .trk b { box-shadow: 0 0 0 6px rgba(255,255,255,.2) }
  static const double scrubThumbHalo = 6;

  /// Opacity of white in the large thumb's halo.
  // proto.css: .scrub.big .trk b { box-shadow: 0 0 0 6px rgba(255,255,255,.2) }
  static const double scrubThumbHaloOpacity = 0.2;

  /// Opacity of white in the part of the track not yet played.
  // proto.css: .scrub .trk { background: rgba(255,255,255,.25) }
  static const double scrubTrackOpacity = 0.25;

  /// Opacity of white in the time texts.
  // proto.css: .scrub { color: rgba(255,255,255,.85) }
  static const double scrubTextOpacity = 0.85;

  /// Gap between the times and the track.
  // proto.css: .scrub { gap: 10px }
  static const double scrubGap = 10;

  /// Weight of the time texts and the hint.
  // proto.css: .scrub { font: 600 12px/1 var(--font) }
  static const FontWeight scrubTextWeight = FontWeight.w600;

  /// How far the hint's bottom edge sits above the middle of the track.
  // proto.css: .scrub .hint { bottom: 18px } on a 22 px bar whose track is
  // centred 6 px above its bottom
  static const double scrubHintLift = 12;

  /// Opacity of black behind the hint.
  // proto.css: .scrub .hint { background: rgba(0,0,0,.6) }
  static const double scrubHintOpacity = 0.6;

  /// Corner radius of the hint.
  // proto.css: .scrub .hint { border-radius: 6px }
  static const double scrubHintRadius = 6;

  /// Height of the drawn scrub row: the track, fill and thumb.
  // proto.css: .scrub { padding: 10px 16px 0 } around a 12 px line is 22 px
  // tall. The gesture area is the 48 dp touch target around it (D-92).
  static const double scrubRowHeight = 22;

  /// How far the scrub bar's gesture area reaches past each end of the track,
  /// so the thumb at 0 % or 100 % lies inside it. Half the large thumb.
  // No CSS source: the CSS thumb overhangs the track by half its width and
  // has no separate touch area (D-92).
  static const double scrubTrackOverhang = 10;

  /// How far a screen reader's increase or decrease moves the scrub bar, as
  /// a fraction of the clip.
  // No CSS source: the prototype has no adjustable slider semantics.
  static const double scrubSemanticStep = 0.05;

  // ---- Reel grid at large text ----

  /// The text scale from which the dock and the All reels sheet lay their
  /// chips out one per row and a chip's name may take two lines. Below it:
  /// two columns, one line.
  // Not in the prototype: large-text layout (D-47). At 2x a 164 dp cell shows
  // about 5 letters of a name, so reel names that share a first word cannot
  // be told apart; one full-width chip shows about 12.
  /// The same threshold as [largeTextScale]: the dock (D-179) and the chips
  /// read it by this name.
  static const double reelDockSingleColumnTextScale = largeTextScale;

  // ---- Reel chip ----

  /// Corner radius of a chip.
  // tt-style.css: .style-tt .rchip { border-radius: 18px }
  static const double reelChipRadius = 18;

  /// Width of the cover.
  // proto.css: .rchip .cv { width: 34px }
  static const double reelChipCoverWidth = 34;

  /// Height of the cover.
  // proto.css: .rchip .cv { height: 44px }
  static const double reelChipCoverHeight = 44;

  /// Corner radius of the cover.
  // tt-style.css: .style-tt .rchip .cv { border-radius: 10px }
  static const double reelChipCoverRadius = 10;

  /// Padding before the cover and above and below the content.
  // proto.css: .rchip { padding: 6px 10px 6px 6px }
  static const double reelChipPaddingStart = 6;

  /// Padding after the content.
  // proto.css: .rchip { padding: 6px 10px 6px 6px }
  static const double reelChipPaddingEnd = 10;

  /// Gap between the cover, the texts and the check mark.
  // proto.css: .rchip { gap: 10px }
  static const double reelChipGap = 10;

  /// Width of the border (transparent unless picked).
  // proto.css: .rchip { border: 1px solid transparent }
  static const double reelChipBorder = 1;

  /// Scale of a chip that has just been tagged.
  // proto.css: .rchip.done { transform: scale(.97) }
  static const double reelChipDoneScale = 0.97;

  /// Opacity of the count under the name on a picked chip.
  // proto.css: .rchip.pick .t span { opacity: .8 }
  static const double reelChipPickedCountOpacity = 0.8;

  /// Opacity of the count under the name on a tagged chip.
  // proto.css: .rchip.done .t span { opacity: .85 }
  static const double reelChipDoneCountOpacity = 0.85;

  /// Size of the film icon that stands in for a missing cover.
  // proto.css: .rchip .cv .ms { font-size: 20px }
  static const double reelChipCoverIconSize = 20;

  /// Size of the check that replaces the cover on a tagged chip.
  // proto.css: .rchip.done .cv .ms { font-size: 24px }
  static const double reelChipDoneIconSize = 24;

  /// Weight of that check.
  // proto.css: .rchip.done .cv .ms { 'wght' 700 }
  static const double reelChipDoneIconWeight = 700;

  // ---- New reel chip ----

  /// Width of the dashed outline of the "New reel" chip.
  // proto.css: .rchip.new { border: 1.5px dashed var(--md-outline) }
  static const double newReelChipBorder = 1.5;

  /// Length of a dash in that outline (3 x the width, as in the
  /// add-reference tile).
  // proto.css: .rchip.new { border: 1.5px dashed var(--md-outline) }
  static const double newReelChipDash = 4.5;

  /// Gap between dashes in that outline.
  // proto.css: .rchip.new { border: 1.5px dashed var(--md-outline) }
  static const double newReelChipDashGap = 3;

  /// Size of the plus in the "New reel" chip's cover.
  // proto.css: .rchip .cv .ms { font-size: 20px }
  static const double newReelChipIconSize = 20;

  // ---- Rail button (D-178) ----

  /// Width and height of a rail button: its minimum, it grows with its text.
  // player2.css:33: .p2-rb { width: 64px; min-height: 64px }
  static const double railButtonSize = 64;

  /// Corner radius of a rail button.
  // player2.css:33: .p2-rb { border-radius: 20px }
  static const double railButtonRadius = 20;

  /// Standard deviation of the blur behind a rail button.
  // player2.css:33: .p2-rb { backdrop-filter: blur(12px) }
  static const double railButtonBlur = 12;

  /// Padding above and below a rail button's content.
  // player2.css:33: .p2-rb { padding: 8px 4px }
  static const double railButtonPaddingVertical = 8;

  /// Padding beside a rail button's content.
  // player2.css:33: .p2-rb { padding: 8px 4px }
  static const double railButtonPaddingHorizontal = 4;

  /// Gap between a rail button's icon, label and detail.
  // player2.css:33: .p2-rb { gap: 1px }
  static const double railButtonLineGap = 1;

  /// Size of a rail button's icon.
  // player2.css:34: .p2-rb .ms { font-size: 24px }
  static const double railButtonIconSize = 24;

  /// Widest a rail button's second line is at a text scale of 1; at larger
  /// text it grows with the scale, as the button does.
  // player2.css:35: .p2-rb small { max-width: 56px }
  static const double railButtonDetailMaxWidth = 56;

  /// Opacity of a rail button's second line (white at this).
  // player2.css:35: .p2-rb small { color: rgba(255,255,255,.85) }
  static const double railButtonDetailOpacity = 0.85;

  /// How much of its fill and content an off rail button keeps (Same with
  /// nothing tagged yet). Faded in the colours, never with an `Opacity`
  /// round the glass (F8: that can drop the blur).
  // player2.css:36: .p2-rb.dis { opacity: .45 }
  static const double railButtonDisabledOpacity = 0.45;

  // ---- The full-screen tag player: rail, snack and All reels (D-181) ----

  /// Distance from the screen's end edge to the rail of Skip and Same.
  // player2.css:32: .p2-rail { right: 12px }
  static const double railInsetEnd = 12;

  /// Gap between the bottom of the rail and the top of the dock.
  // player2.css:32: .p2-rail { bottom: calc(100% + 4px) }
  static const double railAboveDock = 4;

  /// Gap between the two rail buttons.
  // player2.css:32: .p2-rail { gap: 10px }
  static const double railGap = 10;

  /// Distance from the screen's start edge to a snack in the tag player.
  // design/handoff/tag-player-full-screen.md, "Snack": inset 12 on the left
  // (player2.css:38 keeps the prototype's .snack left)
  static const double playerSnackInsetStart = 12;

  /// Distance from the screen's end edge to a snack in the tag player while
  /// the rail is its 64 dp: 12, the rail, and 12. A rail that grows with its
  /// text widens this by as much.
  // player2.css:38: .p2-snack .snack { right: 88px }
  static const double playerSnackInsetEnd = 88;

  /// Gap between the bottom of a snack in the tag player and the dock's top.
  // player2.css:38: .p2-snack .snack { bottom: 8px }
  static const double playerSnackAboveDock = 8;

  /// Padding above a section label ("Collecting", "Other reels") in the All
  /// reels sheet.
  // proto.css:726: .chipgrid .lbl { padding: 6px 8px 0 }
  static const double allReelsLabelPaddingTop = 6;

  // ---- Reel chip on video (D-178) ----

  /// Minimum height of an on-video chip (with its 30 x 40 cover it is 54).
  // player2.css:44: .rchip.dk { min-height: 52px }
  static const double reelChipOnVideoMinHeight = 52;

  /// Standard deviation of the blur behind an on-video chip.
  // player2.css:44: .rchip.dk { backdrop-filter: blur(14px) }
  static const double reelChipOnVideoBlur = 14;

  /// Opacity of the count under the name of an idle on-video chip, and of
  /// the subtitle of the on-video New reel chip (white at this).
  // player2.css:45: .rchip.dk .t span { color: rgba(255,255,255,.78) }
  static const double reelChipOnVideoCountOpacity = 0.78;

  /// Width of the cover of an on-video chip.
  // player2.css:46: .rchip.dk .cv { width: 30px }
  static const double reelChipOnVideoCoverWidth = 30;

  /// Height of the cover of an on-video chip.
  // player2.css:46: .rchip.dk .cv { height: 40px }
  static const double reelChipOnVideoCoverHeight = 40;

  /// Opacity of the count on a picked or tagged on-video chip.
  // player2.css:49: .rchip.dk.done .t span, .rchip.dk.pick .t span
  // { opacity: .85 }
  static const double reelChipOnVideoStateCountOpacity = 0.85;

  // ---- Reel dock and the player's scrims (D-179) ----

  /// Padding above the dock's first row.
  // player2.css:31: .p2-dock { padding: 28px 12px 22px }
  static const double reelDockPaddingTop = 28;

  /// Padding at each side of the dock.
  // player2.css:31: .p2-dock { padding: 28px 12px 22px }
  static const double reelDockPaddingSide = 12;

  /// Padding under the dock's last row, before the gesture inset.
  // player2.css:31: .p2-dock { padding: 28px 12px 22px }
  static const double reelDockPaddingBottom = 22;

  /// Gap between the dock's rows (scrub, header, grid, footer).
  // player2.css:31: .p2-dock { display: flex; flex-direction: column;
  // gap: 8px }
  static const double reelDockGap = 8;

  /// Alpha of the dock scrim's first colour stop after the clear top.
  // player2.css:31: .p2-dock { background: linear-gradient(transparent 0,
  // rgba(0,0,0,.74) 26px, rgba(0,0,0,.9) 50%) }
  static const double reelDockScrimMidOpacity = 0.74;

  /// Where the dock scrim reaches [reelDockScrimMidOpacity], from the top
  /// (the stop is clamped to [reelDockScrimEndStop] on a short dock).
  // player2.css:31: .p2-dock { background: linear-gradient(transparent 0,
  // rgba(0,0,0,.74) 26px, rgba(0,0,0,.9) 50%) }
  static const double reelDockScrimMidAt = 26;

  /// Alpha of the dock scrim from [reelDockScrimEndStop] to the bottom.
  // player2.css:31: .p2-dock { background: linear-gradient(transparent 0,
  // rgba(0,0,0,.74) 26px, rgba(0,0,0,.9) 50%) }
  static const double reelDockScrimEndOpacity = 0.90;

  /// Where the dock scrim reaches [reelDockScrimEndOpacity], as a share of
  /// its height.
  // player2.css:31: .p2-dock { background: linear-gradient(transparent 0,
  // rgba(0,0,0,.74) 26px, rgba(0,0,0,.9) 50%) }
  static const double reelDockScrimEndStop = 0.5;

  /// Padding at each side of the dock's scrub line.
  // player2.css:39: .p2-scrub { padding: 0 4px 2px }
  static const double reelDockScrubPaddingSide = 4;

  /// Padding under the dock's scrub line.
  // player2.css:39: .p2-scrub { padding: 0 4px 2px }
  static const double reelDockScrubPaddingBottom = 2;

  /// Least height of the dock's header row.
  // player2.css:40: .p2-dh { min-height: 40px }
  static const double reelDockHeaderHeight = 40;

  /// Padding before the dock header's title.
  // player2.css:40: .p2-dh { padding-left: 4px }
  static const double reelDockHeaderPaddingStart = 4;

  /// Gap between the dock header's title and its actions.
  // player2.css:40: .p2-dh { gap: 2px }
  static const double reelDockHeaderGap = 2;

  /// Gap between the chips of the dock's grid, both ways.
  // player2.css:43: .p2-grid { gap: 8px }
  static const double reelDockGridGap = 8;

  /// Padding above the dock's footer (on top of the row gap).
  // player2.css:51: .p2-foot { padding-top: 4px }
  static const double reelDockFooterGap = 4;

  /// Padding round the dock's empty text.
  // player2.css:52: .p2-none { padding: 8px }
  static const double reelDockEmptyPadding = 8;

  /// Opacity of the dock's empty text (white at this).
  // player2.css:52: .p2-none { color: rgba(255,255,255,.85) }
  static const double reelDockEmptyTextOpacity = 0.85;

  /// Tallest the dock's grid gets before it scrolls. The CSS caps it only at
  /// large text; the dock caps it at every text scale, because in Pick
  /// several the grid can hold many picked reels and the clip keeps its room
  /// (D-179). At 1x the grid is two short rows, far under it.
  // player2.css:56: .fs2 .p2-grid { max-height: 260px; overflow-y: auto }
  static const double reelDockGridMaxHeight = 260;

  /// Alpha of the top scrim at its top edge.
  // player2.css:21: .p2-top { background: linear-gradient(rgba(0,0,0,.78) 0,
  // rgba(0,0,0,.7) calc(100% - 24px), transparent 100%) }
  static const double playerTopScrimStartOpacity = 0.78;

  /// Alpha of the top scrim from its top to [playerTopScrimFade] above its
  /// bottom.
  // player2.css:21: .p2-top { background: linear-gradient(rgba(0,0,0,.78) 0,
  // rgba(0,0,0,.7) calc(100% - 24px), transparent 100%) }
  static const double playerTopScrimHoldOpacity = 0.70;

  /// The length of the top scrim's fade to clear, at its bottom.
  // player2.css:21: .p2-top { background: linear-gradient(rgba(0,0,0,.78) 0,
  // rgba(0,0,0,.7) calc(100% - 24px), transparent 100%) }
  static const double playerTopScrimFade = 24;

  /// Opacity of a header chevron at either end of the session.
  // player2.css:6: .p2 .ib.off { opacity: .35; pointer-events: none }
  static const double playerChevronDisabledOpacity = 0.35;

  /// Opacity of the scene line under the player header's title (white at
  /// this): the tag player's, not the clip viewer's 78 % token.
  // player2.css:30: .p2-where span { color: rgba(255,255,255,.82) }
  static const double playerSceneLineOpacity = 0.82;

  /// Padding at each side of the title between the header's chevrons.
  // player2.css:25: .p2-where { padding: 0 2px }
  static const double playerChevronTitlePadding = 2;

  // ---- Tag done ----

  /// Side of the round check badge.
  // proto.css: .done-scr .big { width: 96px; height: 96px }
  static const double tagDoneBadgeSize = 96;

  /// Size of the check in the badge.
  // screens.js: icon('check', 's48')
  static const double tagDoneBadgeIconSize = 48;

  /// Scale the badge starts from when it pops in.
  // proto.css: @keyframes pop { from { transform: scale(.4) } }
  static const double tagDoneBadgePopScale = 0.4;

  /// Space between the stacked parts of the screen.
  // proto.css: .done-scr { gap: 10px }
  static const double tagDoneGap = 10;

  /// Space above the title, in addition to the gap.
  // proto.css: .done-scr h2 { margin: 8px 0 0 }
  static const double tagDoneTitleTop = 8;

  /// Opacity of the body line under the title.
  // proto.css: .done-scr p { color: rgba(255,255,255,.75) }
  static const double tagDoneBodyOpacity = 0.75;

  /// Widest the summary list grows.
  // proto.css: .done-scr .sum { max-width: 300px }
  static const double tagDoneSummaryMaxWidth = 300;

  /// Opacity of the summary's white fill.
  // proto.css: .done-scr .sum { background: rgba(255,255,255,.08) }
  static const double tagDoneSummaryFillOpacity = 0.08;

  /// Corner radius of the summary.
  // tt-style.css: .style-tt .done-scr .sum { border-radius: 22px }
  static const double tagDoneSummaryRadius = 22;

  /// Padding above and below the rows of the summary.
  // proto.css: .done-scr .sum { padding: 6px 16px }
  static const double tagDoneSummaryPaddingVertical = 6;

  /// Space above the summary (below it is the same plus the button gap).
  // proto.css: .done-scr .sum { margin: 10px 0 16px }
  static const double tagDoneSummaryMarginTop = 10;

  /// Space under the summary.
  // proto.css: .done-scr .sum { margin: 10px 0 16px }
  static const double tagDoneSummaryMarginBottom = 16;

  /// Padding above and below the text of a summary row.
  // proto.css: .done-scr .sum div { padding: 10px 0 }
  static const double tagDoneRowPaddingVertical = 10;

  /// Gap between a row's name and its count.
  // proto.css: .done-scr .sum div { gap: 12px }
  static const double tagDoneRowGap = 12;

  /// Opacity of the white line between summary rows.
  // proto.css: .done-scr .sum div { border-bottom: 1px solid
  // rgba(255,255,255,.1) }
  static const double tagDoneDividerOpacity = 0.1;

  // ---- Grouped rows and list rows ----

  /// Corner radius of the outer corners of a group of rows.
  // tt-style.css: .style-tt .scroll > .li { border-radius: 6px }, and the
  // first/last row's outer corners { 22px }
  static const double groupedRowsOuterRadius = 22;

  /// Corner radius of the inner corners of a group of rows.
  // tt-style.css: .style-tt .scroll > .li { border-radius: 6px }
  static const double groupedRowsInnerRadius = 6;

  /// Gap between the rows of a group.
  // tt-style.css: .style-tt .scroll > .li + .li { margin-top: 2px }
  static const double groupedRowsGap = 2;

  /// Space above a group label.
  // tt-style.css: .style-tt .li-h { padding: 22px 28px 8px }
  static const double groupLabelPaddingTop = 22;

  /// Space before and after a group label.
  // tt-style.css: .style-tt .li-h { padding: 22px 28px 8px }
  static const double groupLabelPaddingHorizontal = 28;

  /// Minimum height of a list row.
  // proto.css: .li { min-height: 56px }
  static const double listRowMinHeight = 56;

  /// Weight of a list row's title.
  // proto.css: .li .txt b { font-weight: 500 }
  static const FontWeight listRowTitleWeight = FontWeight.w500;

  /// Minimum height of a tall list row (two lines and a trailing part).
  // proto.css: .li.tall { min-height: 72px }
  static const double listRowTallMinHeight = 72;

  /// Weight of the title of a list row that is off.
  // proto.css: .ev-row[aria-disabled="true"] .txt b { font-weight: 400 }
  static const FontWeight listRowOffTitleWeight = FontWeight.w400;

  /// Distance of the editor sheet's **Choose clips instead** button from the
  /// sheet's edge: the head's 24 dp side padding less the button's -12 dp
  /// margin.
  // editflow.css:19: .sh-head .ed-choose { margin: 4px 0 0 -12px }
  static const double sheetChooseInset = 12;

  /// Space between a list row's title and its tag pill ("Last used").
  // editflow.css:18: .ed-last { margin-left: 8px; ... }
  static const double listRowTagGap = 8;

  /// Side padding of a list row's tag pill.
  // editflow.css:18: .ed-last { padding: 1px 8px; border-radius: 999px; ... }
  static const double listRowTagPaddingH = 8;

  /// Top and bottom padding of a list row's tag pill.
  // editflow.css:18: .ed-last { padding: 1px 8px; border-radius: 999px; ... }
  static const double listRowTagPaddingV = 1;

  /// Minimum height of the count pill at the end of a list row.
  // proto.css: .ev-row .ev-trail .n { min-height: 28px }
  static const double rowCountMinHeight = 28;

  /// Side of the spinner that replaces a row's chevron while it works.
  // proto.css: .ev-spin { width: 20px; height: 20px }
  static const double rowSpinnerSize = 20;

  /// Stroke of that spinner.
  // proto.css: .ev-spin { border-width: 2px }
  static const double rowSpinnerStroke = 2;

  /// The arc a spinner shows while animations are removed (a quarter turn).
  // Not in the prototype: its spinner always turns. Without animations the
  // spinner stands still, and an arc tells it from a full ring.
  static const double rowSpinnerStillValue = 0.25;

  /// Text scale from which a list row's trailing value or button moves
  /// under the text, because beside it the title would break inside words.
  /// Not in the prototype (it has no text scaling); the same threshold as
  /// [reelDockSingleColumnTextScale].
  static const double listRowStackTrailingTextScale = largeTextScale;

  /// Side of the box behind a boxed row icon.
  // proto.css: .li .lead.box { width: 40px; height: 40px }
  static const double rowIconBoxSize = 40;

  /// Corner radius of the box behind a boxed row icon.
  // tt-style.css: .style-tt .li .lead.box { border-radius: 14px }
  static const double rowIconBoxRadius = 14;

  // ---- Banners, callouts and the info bar ----

  /// Minimum height of a banner.
  // proto.css: .banner { min-height: 56px }
  static const double bannerMinHeight = 56;

  /// Space above a banner.
  // proto.css: .banner { margin: 4px 16px 8px }
  static const double bannerMarginTop = 4;

  /// Space between the title and the body of a banner.
  // proto.css: .banner .grow span { margin-top: 1px }
  static const double bannerBodyGap = 1;

  /// Space above and below the content of a VN banner.
  // proto.css: .banner.vn { padding: 14px 16px }
  static const double bannerVnPaddingVertical = 14;

  /// Text scale from which a banner's action moves under its text, because
  /// beside it the action would squeeze the text to a few letters per line.
  /// Not in the prototype (it has no text scaling); the same threshold as
  /// [reelDockSingleColumnTextScale].
  static const double bannerActionBelowTextScale = largeTextScale;

  /// Space before and after the content of a callout.
  // proto.css: .callout { padding: 12px 14px }
  static const double calloutPaddingHorizontal = 14;

  /// Space under the title of a callout.
  // proto.css: .callout > div > b:first-child { margin-bottom: 2px }
  static const double calloutTitleGap = 2;

  /// Gap between the icon and the text of an info bar.
  // proto.css: .infobar { gap: 10px }
  static const double infoBarGap = 10;

  /// Space above and below the text of an info bar.
  // proto.css: .infobar { padding: 10px 16px }
  static const double infoBarPaddingVertical = 10;

  // ---- Expandable card and step list ----

  /// Minimum height of the header of an expandable card.
  // proto.css: .acc .ah { min-height: 56px }
  static const double expandCardHeaderMinHeight = 56;

  /// Corner radius of the badge in an expandable card's header ("Your phone").
  // proto.css: .acc .you { border-radius: 6px }
  static const double expandCardBadgeRadius = 6;

  /// Space above and below the text of that badge.
  // proto.css: .acc .you { padding: 3px 8px }
  static const double expandCardBadgePaddingVertical = 3;

  /// Space between two items of a step list.
  // proto.css: .acc .ab ol { gap: 6px }
  static const double stepListGap = 6;

  // ---- Progress bar ----

  /// Height of the progress bar.
  // proto.css: .prog { height: 4px }
  static const double progressHeight = 4;

  /// Corner radius of the progress bar.
  // proto.css: .prog { border-radius: 2px }
  static const double progressRadius = 2;

  /// Share of the track the moving bar of an indeterminate progress bar
  /// covers. Not in the prototype (`.prog` has no indeterminate look).
  static const double progressIndeterminateFraction = 0.4;

  /// Time the moving bar of an indeterminate progress bar takes to cross the
  /// track. Not in the prototype; the same pace as the skeleton shimmer.
  static const double progressIndeterminateMillis = 1400;

  // ---- Illustrations and empty states ----

  /// Width of an illustration.
  // proto.css: .empty .ill { width: 168px } (viewBox 0 0 168 140)
  static const double illustrationWidth = 168;

  /// Height of an illustration.
  // proto.css: .empty .ill { height: 140px } (viewBox 0 0 168 140)
  static const double illustrationHeight = 140;

  /// Space under the illustration of an empty state, on top of the gap.
  // proto.css: .empty .ill { margin-bottom: 12px }
  static const double emptyIllustrationMargin = 12;

  /// Space under the body text of an empty state, on top of the gap.
  // proto.css: .empty p { margin: 0 0 12px }
  static const double emptyBodyMargin = 12;

  /// Widest the body text of an empty state grows.
  // proto.css: .empty p { max-width: 280px }
  static const double emptyBodyMaxWidth = 280;

  // ---- App bar ----

  /// Height of the large app bar (the page title of a tab screen), with
  /// [appBarLargePaddingTop] above its content.
  // tt-style.css: .style-tt .appbar.big { height: 80px; padding-top: 10px }
  static const double appBarLargeHeight = 80;

  /// Space above the content of the large app bar.
  // tt-style.css: .style-tt .appbar.big { height: 80px; padding-top: 10px }
  static const double appBarLargePaddingTop = 10;

  /// The largest text scale an app bar draws its title and subtitle at.
  // Not in the prototype: it has no text scaling. The bar is fixed chrome
  // (64 dp, or 80 dp large), so a title and subtitle at 2x would not fit;
  // 1.5 is the largest scale at which both stay inside 64 dp.
  static const double appBarMaxTextScale = 1.5;

  /// Height of the quiet tabs' pills and of the header pill (their tap
  /// targets stay 48 dp).
  // home2.css:52: .h2-tab { min-height: 40px }
  // home2.css:4: .h2 .appbar .h2-new { min-height: 40px }
  static const double quietPillHeight = 40;

  /// Side padding of the quiet tabs' row.
  // home2.css:50: .h2-tabs { padding: 0 12px 10px }
  static const double quietTabsPaddingHorizontal = 12;

  /// Space under the quiet tabs' row.
  // home2.css:50: .h2-tabs { padding: 0 12px 10px }
  static const double quietTabsPaddingBottom = 10;

  /// Gap between two quiet tabs.
  // home2.css:50: .h2-tabs { gap: 4px }
  static const double quietTabsGap = 4;

  /// Side padding inside a quiet tab.
  // home2.css:52: .h2-tab { padding: 0 14px }
  static const double quietTabPaddingHorizontal = 14;

  /// Gap between a quiet tab's label and its count.
  // home2.css:52: .h2-tab { gap: 6px }
  static const double quietTabCountGap = 6;

  /// Opacity of a quiet tab's count.
  // home2.css:53: .h2-tab span { font-variant-numeric: tabular-nums;
  //   opacity: .8 }
  static const double quietTabCountOpacity = 0.8;

  /// Padding before the header pill's icon.
  // home2.css:4: .h2 .appbar .h2-new { padding: 0 16px 0 12px }
  static const double headerPillPaddingStart = 12;

  /// Padding after the header pill's label.
  // home2.css:4: .h2 .appbar .h2-new { padding: 0 16px 0 12px }
  static const double headerPillPaddingEnd = 16;

  /// Gap between the header pill's icon and its label.
  // home2.css:4: .h2 .appbar .h2-new { gap: 4px }
  static const double headerPillGap = 4;

  /// Size of the header pill's icon.
  // home2.css:5: .h2 .appbar .h2-new .ms { font-size: 20px }
  static const double headerPillIconSize = 20;

  /// Space between the header pill and the edge of the screen.
  // home2.css:4: .h2 .appbar .h2-new { margin-right: 12px }
  static const double headerPillMarginEnd = 12;

  // ---- Floating nav pill ----

  /// Height of the floating navigation pill.
  // tt-style.css: .style-tt .navbar { height: 64px }
  static const double navPillHeight = 64;

  /// How much the nav pill saturates what it blurs: the filter composes
  /// `saturate(1.4)` after the blur (D-175).
  // tt-style.css:33-37: .style-tt .navbar {
  //   backdrop-filter: blur(18px) saturate(1.4) }
  static const double navPillSaturation = 1.4;

  /// Corner radius of the pill.
  // tt-style.css: .style-tt .navbar { border-radius: 32px }
  static const double navPillRadius = 32;

  /// Padding between the pill's edge and its items.
  // tt-style.css: .style-tt .navbar { padding: 6px }
  static const double navPillPadding = 6;

  /// Distance from the pill to the bottom edge of the screen (above the
  /// safe area).
  // tt-style.css: .style-tt .navbar { left: 20px; right: 20px; bottom: 10px }
  static const double navPillInsetBottom = 10;

  /// Corner radius of a nav item and of its selected fill.
  // tt-style.css: .style-tt .navbar .it { border-radius: 26px }
  static const double navItemRadius = 26;

  /// Gap between a nav item's icon and its label.
  // tt-style.css: .style-tt .navbar .it { gap: 1px }
  static const double navItemGap = 1;

  /// How far right of the icon's middle the count badge starts.
  // tt-style.css: .style-tt .badge { left: calc(50% + 4px) }
  static const double navBadgeOffsetX = 4;

  /// How far below the icon's top the count badge starts (above it when
  /// negative).
  // tt-style.css: .style-tt .badge { top: -4px }
  static const double navBadgeOffsetY = -4;

  /// The largest text scale a nav label is drawn at.
  // Not in the prototype: it has no text scaling. The pill is fixed at
  // 64 dp, so a label at 2x (28 dp of text under a 24 dp icon) would not fit
  // in the 52 dp inside the padding; at 1.5 it does.
  static const double navPillMaxTextScale = 1.5;

  // ---- Date range calendar and picker (D-79) ----

  /// Height of the row of weekday letters above the days.
  // proto.css: .evp-wd { min-height: 40px }
  static const double calendarWeekdayHeight = 40;

  /// Gap between a month button's name and its arrow.
  // proto.css: .evp-mbtn { gap: 2px }
  static const double calendarMonthButtonGap = 2;

  /// Weight of a day's number.
  // proto.css: .evd { font-weight: 600 }
  static const FontWeight calendarDayWeight = FontWeight.w600;

  /// Weight of the number of a day of another month.
  // proto.css: .evd-c.out .evd { font-weight: 500 }
  static const FontWeight calendarDayOutWeight = FontWeight.w500;

  /// Weight of the number of the first and the last chosen day.
  // proto.css: .evd-c.sel .evd { font-weight: 700 }
  static const FontWeight calendarDaySelectedWeight = FontWeight.w700;

  /// Weight of the number of a day that is off.
  // proto.css: .evd[disabled] { font-weight: 400 }
  static const FontWeight calendarDayOffWeight = FontWeight.w400;

  /// Width of a pill in the year and month grid, in ems of its label (the
  /// grid has fewer columns at large text).
  // proto.css: .evp-pills { grid-template-columns: repeat(auto-fill,
  // minmax(5em, 1fr)) }
  static const double calendarPillMinWidthEms = 5;

  /// How far a new month slides in, and how far the picker rises.
  // proto.css: @keyframes evpNext { from { transform: translateX(24px) } },
  // @keyframes evpIn { from { transform: translateY(24px) } }
  static const double calendarSlideTravel = 24;

  /// How far a horizontal drag on the days must go to change the month when
  /// it is too slow to count as a fling.
  // Not in the prototype (it has no swipe): the width of a day.
  static const double calendarSwipeDistance = 48;

  // ---- Reel header (the top of a reel's detail screen) ----

  /// Gap between the name and the meta row of the reel header.
  // proto.css: .rd-head { gap: 10px }
  static const double reelHeaderGap = 10;

  /// Weight of the "N missing" text in the reel header.
  // screens.js: routes.reel, the `.er` span with `font-weight:600`
  static const FontWeight reelHeaderMissingWeight = FontWeight.w600;

  /// Space before and after the text of the Shot ideas block.
  // proto.css: .desc { padding: 12px 14px }
  static const double shotIdeasPaddingHorizontal = 14;

  /// Size of the lightbulb in the Shot ideas block.
  // proto.css: .desc .dh .ms { font-size: 16px }
  static const double shotIdeasIconSize = 16;

  /// Gap between the lightbulb and the title of the Shot ideas block.
  // proto.css: .desc .dh { gap: 6px }
  static const double shotIdeasHeadGap = 6;

  /// How many lines of the Shot ideas show before "Show more".
  // proto.css: .clamp2 { -webkit-line-clamp: 2 }
  static const int shotIdeasMaxLines = 2;

  // ---- Viewer chrome (the full-screen clip viewer, always dark) ----

  /// Opacity of white in the fill of a reel tag on the viewer.
  // proto.css: .viewer .inreels .tagc { background: rgba(255,255,255,.16) }
  static const double reelTagFillOpacity = 0.16;

  /// Height of a reel tag.
  // proto.css: .viewer .inreels .tagc { height: 28px }
  static const double reelTagHeight = 28;

  /// Space before and after the name in a reel tag.
  // proto.css: .viewer .inreels .tagc { padding: 0 10px }
  static const double reelTagPaddingHorizontal = 10;

  /// Size of the icon in a reel tag.
  // screens.js: routes.viewer, `icon('video_library', 's16')`
  static const double reelTagIconSize = 16;

  /// Gap between the reel tags (and the "In" label) of the viewer.
  // proto.css: .viewer .inreels { gap: 6px }
  static const double reelTagGap = 6;

  /// Opacity of white in the "In" label before the reel tags.
  // proto.css: .viewer .inreels { color: rgba(255,255,255,.8) }
  static const double reelTagLabelOpacity = 0.8;

  /// Minimum height of an action in the viewer's action bar.
  // proto.css: .viewer .vacts button { min-height: 64px }
  static const double viewerActionMinHeight = 64;

  /// Fewest actions the viewer's action bar holds.
  // screens.js: routes.viewer shows 4 columns; Phase 4 hides Share (3).
  static const int viewerActionsMin = 3;

  /// Most actions the viewer's action bar holds.
  // proto.css: .viewer .vacts { grid-template-columns: repeat(4, 1fr) }
  static const int viewerActionsMax = 4;

  // ---- Reel pick rows (the reel picker sheet) ----

  /// Width of the cover in a reel pick row.
  // screens.js: sheets.picker, `.thumb` style="width:40px;height:52px"
  static const double pickRowCoverWidth = 40;

  /// Height of the cover in a reel pick row.
  // screens.js: sheets.picker, `.thumb` style="width:40px;height:52px"
  static const double pickRowCoverHeight = 52;

  /// Size of the film icon that stands in for a missing cover.
  // proto.css: .li .thumb .ms { font-size: 20px }
  static const double pickRowCoverIconSize = 20;

  /// Minimum height of a reel pick row.
  // proto.css: .li { min-height: 56px }
  static const double pickRowMinHeight = 56;

  /// Size of the box of the "New reel" row.
  // proto.css: .li .lead.box { width: 40px; height: 40px }
  static const double pickNewBoxSize = 40;

  /// Weight of the name in a pick row.
  // proto.css: .li .txt b { font-weight: 500 }
  static const FontWeight pickRowNameWeight = FontWeight.w500;

  // ---- Add videos (the folder list and the video grid, Phase 7) ----

  /// Side of a folder's preview (the 2×2 mosaic) in the Add videos list.
  // screens.js: routes['add-folders'], `.thumb` style="width:56px;height:56px"
  static const double folderPreviewSize = 56;

  /// Gap between the pictures of a folder's preview.
  // screens.js: routes['add-folders'], the mosaic's `gap:2px`
  static const double folderPreviewGap = 2;

  /// Size of the folder icon of a preview with no pictures.
  // proto.css: .li .thumb .ms { font-size: 20px }
  static const double folderPreviewIconSize = 20;

  // ---- Storage bar (the VN space check, Phase 8) ----

  /// Height of the storage bar's track.
  // proto.css: .storage .bar { height: 14px }
  static const double storageBarHeight = 14;

  /// Corner radius of the storage bar's track (half its height).
  // proto.css: .storage .bar { border-radius: 7px }
  static const double storageBarRadius = 7;

  /// The least share of the track the copies' segment is drawn with, so a
  /// small need still shows.
  // screens.js: routes['vn-space'], `Math.max(4, (need / free) * 100)`
  static const double storageMinNeedFraction = 0.04;

  /// Thickness of a stripe of the hatched shortfall, measured across the
  /// stripe (the CSS gradient length, not the width along the bar).
  // proto.css: .storage .bar .over { repeating-linear-gradient(45deg,
  // … 6px … 12px) }
  static const double storageHatchStripe = 6;

  /// Opacity of the second stripe of the hatch (error at 70 %).
  // proto.css: .storage .bar .over { color-mix(in srgb, error 70%,
  // transparent) }
  static const double storageHatchShade = 0.7;

  /// Side of a legend swatch.
  // proto.css: .storage .legend i { width: 10px; height: 10px }
  static const double storageSwatchSize = 10;

  /// Corner radius of a legend swatch.
  // proto.css: .storage .legend i { border-radius: 3px }
  static const double storageSwatchRadius = 3;

  /// Gap between a legend swatch and its text.
  // proto.css: .storage .legend span { gap: 6px }
  static const double storageSwatchGap = 6;

  /// Gap between two legend items on a line.
  // proto.css: .storage .legend { gap: 6px 14px }
  static const double storageLegendItemGap = 14;

  /// Gap between two lines of the legend.
  // proto.css: .storage .legend { gap: 6px 14px }
  static const double storageLegendLineGap = 6;

  // ---- Illustrated steps (the VN "Ready" screen, Phase 8) ----

  /// Width of a step's picture.
  // proto.css: .vstep { grid-template-columns: 112px … }
  static const double stepMockWidth = 112;

  /// Height of a step's picture.
  // proto.css: .vstep .mock { height: 132px }
  static const double stepMockHeight = 132;

  /// Corner radius of a step's picture.
  // proto.css: .vstep .mock { border-radius: 14px }
  static const double stepMockRadius = 14;

  /// Gap between a step's picture and its text.
  // proto.css: .vstep { gap: 14px }
  static const double stepMockGap = 14;

  /// Gap between the parts inside a picture (bars, folder rows).
  // proto.css: .vstep .mock { gap: 5px }
  static const double stepMockInnerGap = 5;

  /// Height of a grey bar in the New project picture.
  // proto.css: .vstep .mock .bar { height: 8px }
  static const double stepBarHeight = 8;

  /// Width of the first grey bar, as a share of the picture's inner width.
  // screens.js: routes['vn-ready'], `style="width:60%"`
  static const double stepBarFirstFraction = 0.6;

  /// Width of the second grey bar, as a share of the picture's inner width.
  // screens.js: routes['vn-ready'], `style="width:40%"`
  static const double stepBarSecondFraction = 0.4;

  /// Side of the big plus button in the New project picture.
  // proto.css: .vstep .mock .plus { width: 56px; height: 56px }
  static const double stepPlusSize = 56;

  /// Width of the ring round the plus button.
  // proto.css: .vstep .mock .plus { box-shadow: 0 0 0 4px tertiary-container }
  static const double stepPlusRing = 4;

  /// Height of a folder row in the folders picture.
  // proto.css: .vstep .mock .fl { height: 20px }
  static const double stepFolderHeight = 20;

  /// Corner radius of a folder row.
  // proto.css: .vstep .mock .fl { border-radius: 6px }
  static const double stepFolderRadius = 6;

  /// Inner space at each side of a folder row, and between its icon and name.
  // proto.css: .vstep .mock .fl { padding: 0 5px; gap: 5px }
  static const double stepFolderPadding = 5;

  /// Font size of a folder name in the picture. The picture is a drawing, so
  /// its text does not follow the text size setting.
  // proto.css: .vstep .mock .fl { font: 600 9.5px/1 }
  static const double stepFolderFontSize = 9.5;

  /// Weight of a folder name in the picture.
  // proto.css: .vstep .mock .fl { font: 600 9.5px/1 }
  static const FontWeight stepFolderWeight = FontWeight.w600;

  /// Size of the folder icon in a folder row.
  // proto.css: .vstep .mock .fl .ms { font-size: 13px }
  static const double stepFolderIconSize = 13;

  /// Most folder rows the folders picture holds (the prototype shows four).
  // 4 rows of 20 dp with 5 dp gaps fill 95 of the 116 dp inside the picture;
  // a fifth would not fit.
  static const int stepFoldersMax = 4;

  /// Most thumbnails the tiles picture holds: two rows of three.
  // screens.js: routes['vn-ready'], `slice(0, 6)`
  static const int stepTilesMax = 6;

  /// Tiles on a row of the tiles picture.
  // proto.css: .vstep .mock .tg { grid-template-columns: repeat(3, 1fr) }
  static const int stepTileColumns = 3;

  /// Gap between the tiles of the tiles picture.
  // proto.css: .vstep .mock .tg { gap: 3px }
  static const double stepTileGap = 3;

  /// Corner radius of a tile of the tiles picture.
  // proto.css: .vstep .mock .tg i { border-radius: 3px }
  static const double stepTileRadius = 3;

  /// Width of a tile over its height (3:4).
  // proto.css: .vstep .mock .tg i { aspect-ratio: 3/4 }
  static const double stepTileAspect = 3 / 4;

  /// Side of a tile's number badge.
  // proto.css: .vstep .mock .tg i b { width: 12px; height: 12px }
  static const double stepBadgeSize = 12;

  /// Distance of a number badge from its tile's top and start edges.
  // proto.css: .vstep .mock .tg i b { left: 2px; top: 2px }
  static const double stepBadgeInset = 2;

  /// Font size of a number badge (a drawing: not scaled with the text size).
  // proto.css: .vstep .mock .tg i b { font: 700 8px/12px }
  static const double stepBadgeFontSize = 8;

  /// Weight of a number badge.
  // proto.css: .vstep .mock .tg i b { font: 700 8px/12px }
  static const FontWeight stepBadgeWeight = FontWeight.w700;

  /// Vertical space round a step's title.
  // proto.css: .vstep > div > b { margin: 2px 0 }
  static const double stepTitleMargin = 2;

  // ---- Status layout (the VN copy screens, Phase 8) ----

  /// Size of the icon of a status layout.
  // screens.js: routes['vn-copy'], `class="ms s48"`; proto.css:
  // .ms.s48 { font-size: 48px }
  static const double statusIconSize = 48;

  // ---- App icon (an editor's icon, Phase 8) ----

  /// Side of an app icon.
  // Phase 8 plan, Task 8: 40 dp (the prototype's `.appic-g` is 48 px)
  static const double appIconSize = 40;

  /// Font size of the letters of the placeholder icon (a drawing: not scaled
  /// with the text size).
  // proto.css: .appic-g { font: 800 14px } at 48 px, scaled to 40 dp
  static const double appIconLetterSize = 12;

  /// Weight of the letters of the placeholder icon.
  // proto.css: .appic-g { font: 800 14px }
  static const FontWeight appIconLetterWeight = FontWeight.w800;

  // ---- Selection dock (Phase 12B, D-190) ----

  /// Corner radius of the dock's top corners.
  // editflow.css:5: .sel-dock { border-radius: 28px 28px 0 0 }
  static const double selectionDockRadius = 28;

  /// Padding above the rows.
  // editflow.css:5: .sel-dock { padding: 10px 16px 22px }
  static const double selectionDockPaddingTop = 10;

  /// Padding at each side.
  // editflow.css:5: .sel-dock { padding: 10px 16px 22px }
  static const double selectionDockPaddingHorizontal = 16;

  /// Padding under the rows, before the gesture inset is added.
  // editflow.css:5: .sel-dock { padding: 10px 16px 22px }
  static const double selectionDockPaddingBottom = 22;

  /// Gap between the actions row and the Edit button or the note.
  // editflow.css:5: .sel-dock { flex-direction: column; gap: 8px }
  static const double selectionDockRowGap = 8;

  /// Vertical offset of the dock's shadow (negative: it falls upwards).
  // editflow.css:5: .sel-dock { box-shadow: 0 -8px 24px rgba(0, 0, 0, .16) }
  static const double selectionDockShadowOffsetY = -8;

  /// Blur radius of the dock's shadow.
  // editflow.css:5: .sel-dock { box-shadow: 0 -8px 24px rgba(0, 0, 0, .16) }
  static const double selectionDockShadowBlur = 24;

  /// Opacity of the black in the dock's shadow.
  // editflow.css:5: .sel-dock { box-shadow: 0 -8px 24px rgba(0, 0, 0, .16) }
  static const double selectionDockShadowOpacity = 0.16;

  /// How far below its place the dock starts, as a fraction of its own
  /// height.
  // editflow.css:6: @keyframes sdIn { from { transform: translateY(100%) } }
  static const double selectionDockSlideFrom = 1;

  /// Gap between the actions (and between their rows at large text).
  // editflow.css:7: .sd-acts { gap: 4px }
  static const double selectionDockActionGap = 4;

  /// Height of an action, at least.
  // editflow.css:8: .sd-act { min-height: 56px }
  static const double selectionDockActionHeight = 56;

  /// Corner radius of an action's tap area.
  // editflow.css:8: .sd-act { border-radius: 16px }
  static const double selectionDockActionRadius = 16;

  /// Padding above and below an action's icon and label.
  // editflow.css:8: .sd-act { padding: 4px 2px }
  static const double selectionDockActionPaddingVertical = 4;

  /// Padding at the sides of an action's icon and label.
  // editflow.css:8: .sd-act { padding: 4px 2px }
  static const double selectionDockActionPaddingHorizontal = 2;

  /// Gap between an action's icon and its label.
  // editflow.css:8: .sd-act { gap: 2px }
  static const double selectionDockActionLineGap = 2;

  /// Size of an action's icon.
  // editflow.css:9: .sd-act .ms { font-size: 24px }
  static const double selectionDockActionIconSize = 24;

  /// Opacity of an action that is off.
  // editflow.css:10: .sd-act[aria-disabled="true"] { opacity: .38 }
  static const double selectionDockActionOffOpacity = 0.38;

  /// Height of the Edit button, at least.
  // editflow.css:11: .sd-edit { min-height: 56px }
  static const double selectionDockEditHeight = 56;

  /// Gap between the Edit button's icon, label and length.
  // editflow.css:11: .sd-edit { gap: 8px }
  static const double selectionDockEditGap = 8;

  /// Weight of the length on the Edit button.
  // editflow.css:12: .sd-edit .sd-len { font-weight: 500 }
  static const FontWeight selectionDockEditDetailWeight = FontWeight.w500;

  /// Opacity of the length on the Edit button.
  // editflow.css:12: .sd-edit .sd-len { opacity: .8 }
  static const double selectionDockEditDetailOpacity = 0.8;

  /// Padding above the note.
  // editflow.css:14: .sd-note { padding: 2px 4px 4px }
  static const double selectionDockNotePaddingTop = 2;

  /// Padding at the sides of the note.
  // editflow.css:14: .sd-note { padding: 2px 4px 4px }
  static const double selectionDockNotePaddingHorizontal = 4;

  /// Padding under the note.
  // editflow.css:14: .sd-note { padding: 2px 4px 4px }
  static const double selectionDockNotePaddingBottom = 4;

  /// Gap between the note's icon and its text.
  // editflow.css:14: .sd-note { gap: 8px }
  static const double selectionDockNoteGap = 8;

  /// Size of the note's icon.
  // editflow.css:15: .sd-note .ms { font-size: 18px }
  static const double selectionDockNoteIconSize = 18;

  // ---- The practice guide's coach note (D-215, `guide.css`, `guide.js`) ----

  /// How far past the control the lit hole reaches on each side.
  // guide.js:278: const pad = 6
  static const double coachHolePad = 6;

  /// The least the hole's left edge is from the area's left.
  // guide.js:280: x = Math.max(4, x)
  static const double coachHoleMinLeft = 4;

  /// How far the hole's right edge stays from the area's right.
  // guide.js:280: w = Math.min(w, W - 4 - x)
  static const double coachHoleRightMargin = 4;

  /// The gap between the hole and the note.
  // guide.js:285: gap = 14
  static const double coachNoteGap = 14;

  /// The least the note is from the top of the area, as the hole's note
  /// finds room above it.
  // guide.js:285: minTop = video ? 40 : 8
  static const double coachNoteMinTop = 8;

  /// The same on a video screen, where the player's own chrome is at the top.
  // guide.js:285: minTop = video ? 40 : 8
  static const double coachNoteMinTopVideo = 40;

  /// How far the note stays from the bottom of the area (and from the
  /// navigation bar's top when there is one).
  // guide.js:287: below = H - (y + hh) - gap - 8
  static const double coachNoteBottomMargin = 8;

  /// The note's distance from each side of the area.
  // guide.css: .gd-note { left: 16px; width: calc(100% - 32px) }
  static const double coachNoteSide = 16;

  /// The note's corner radius.
  // guide.css: .gd-note { border-radius: 20px }
  static const double coachNoteRadius = 20;

  /// The note's corner radius from a text scale of [largeTextScale].
  // guide.css: .fs2 .gd-note { border-radius: 24px }
  static const double coachNoteRadiusLarge = 24;

  /// Padding above the note's top row.
  // guide.css: .gd-in { padding: 6px 16px 14px; gap: 4px }
  static const double coachNotePadTop = 6;

  /// Padding at the sides of the note's rows.
  // guide.css: .gd-in { padding: 6px 16px 14px; gap: 4px }
  static const double coachNotePadSide = 16;

  /// Padding under the note's last row.
  // guide.css: .gd-in { padding: 6px 16px 14px; gap: 4px }
  static const double coachNotePadBottom = 14;

  /// The gap between the note's rows.
  // guide.css: .gd-in { padding: 6px 16px 14px; gap: 4px }
  static const double coachNoteRowGap = 4;

  /// The gap above the control inside the note (step 2's button).
  // guide.css: .gd-film { margin-top: 10px }
  static const double coachNoteControlGap = 10;

  /// The note's title weight.
  // guide.css: .gd-t { font-weight: 700 }
  static const FontWeight coachNoteTitleWeight = FontWeight.w700;

  /// The arrow's side (a square, turned).
  // guide.css: .gd-arrow { width: 14px; height: 14px }
  static const double coachArrowSize = 14;

  /// How far the arrow hangs over the note's edge that faces the hole.
  // guide.css: .gd-note[data-side="below"] .gd-arrow { top: -6px }
  static const double coachArrowOverlap = 6;

  /// The arrow's corner radius.
  // guide.css: .gd-arrow { border-radius: 2px }
  static const double coachArrowRadius = 2;

  /// The arrow's turn: 45 degrees, one eighth of a turn.
  // guide.css: .gd-arrow { transform: rotate(45deg) }
  static const double coachArrowTurns = 0.125;

  /// The least the arrow's left is from the note's left.
  // guide.js:295: Math.max(18, …)
  static const double coachArrowMinInset = 18;

  /// The arrow's left stays this far in from the note's right edge, less its
  /// own width: its left is at most `noteWidth - 32`, which leaves 18 dp
  /// to the corner.
  // guide.js:295: Math.min(W - 32 - 32, …) with W the area and the note
  // W - 32 wide
  static const double coachArrowMaxInset = 32;

  /// The height of the top row (step, dots, Skip guide), at least.
  // guide.css: .gd-top { min-height: 40px; gap: 8px }
  static const double coachTopRowHeight = 40;

  /// The gap between the top row's parts.
  // guide.css: .gd-top { min-height: 40px; gap: 8px }
  static const double coachTopRowGap = 8;

  /// The height of the top row on a full guide page.
  // guide.css: .gd-page .gd-top { min-height: 48px }
  static const double coachPageTopRowHeight = 48;

  /// A progress dot's width and height.
  // guide.css: .gd-dots i { width: 6px; height: 6px }
  static const double coachDotSize = 6;

  /// The gap between progress dots.
  // guide.css: .gd-dots { gap: 4px }
  static const double coachDotGap = 4;

  /// The width of the current step's dot (a pill).
  // guide.css: .gd-dots i.on { width: 16px }
  static const double coachDotCurrentWidth = 16;

  /// Opacity of a done step's dot, over the note's text colour.
  // guide.css: .gd-dots i.done { color-mix(… 55%, transparent) }
  static const double coachDotDoneOpacity = 0.55;

  /// Opacity of a step's dot that is still to come.
  // guide.css: .gd-dots i { color-mix(… 20%, transparent) }
  static const double coachDotOpacity = 0.20;

  /// Opacity of a done step's dot on a full page.
  // guide.css: .gd-page .gd-dots i.done { color-mix(… 50%, transparent) }
  static const double coachPageDotDoneOpacity = 0.50;

  /// Opacity of a step's dot that is still to come on a full page.
  // guide.css: .gd-page .gd-dots i { color-mix(… 18%, transparent) }
  static const double coachPageDotOpacity = 0.18;

  /// The height of the Skip guide button's face.
  // guide.css: .gd-skip { min-height: 40px; padding: 0 10px }
  static const double coachSkipHeight = 40;

  /// The padding at each side of the Skip guide label.
  // guide.css: .gd-skip { min-height: 40px; padding: 0 10px }
  static const double coachSkipPadSide = 10;

  /// How far Skip guide reaches into the note's side padding.
  // guide.css: .gd-skip { margin-right: -8px }
  static const double coachSkipEndOverhang = 8;

  /// Opacity of the note's muted text over the dark note.
  // guide.css: .rh-dark .gd { --gd-note-mute: color-mix(in srgb,
  // var(--md-inverse-on-surface) 78%, transparent) }
  static const double coachNoteMutedOpacityDark = 0.78;

  /// The width of the ring round a lit control (and of the nudge's outline).
  // guide.css: .gd-hole { box-shadow: 0 0 0 3px var(--gd-glow) }
  static const double coachRingWidth = 3;

  /// How far the halo spreads past the ring at its widest.
  // guide.css: @keyframes gdGlow { 70%, 100% { 0 0 0 12px … 0% } }
  static const double coachHaloSpread = 12;

  /// How far a button's halo spreads past its ring at its widest: 12 dp from
  /// the control, 3 dp of which are the ring.
  // guide.css: @keyframes gdBtnGlow { 70%, 100% { 0 0 0 3px glow, 0 0 0 12px
  // … 0% } } (the second shadow's 12 dp is from the control, not the ring)
  static const double coachButtonHaloSpread = 9;

  /// The halo's opacity as it starts.
  // guide.css: @keyframes gdGlow { 0% { 0 0 0 0 … 75% } }
  static const double coachHaloStartOpacity = 0.75;

  /// Where in the breath the halo reaches full spread and no opacity (the
  /// rest of the breath it stays there).
  // guide.css: @keyframes gdGlow { 70%, 100% { … } }
  static const double coachHaloPeakAt = 0.7;

  /// The length of one breath of the halo, in milliseconds: the REC dot's
  /// rhythm.
  // guide.css: .gd-hole::after { animation: gdGlow 1.6s … infinite }
  static const double coachHaloMillis = 1600;

  /// How far the still outer ring reaches at reduced motion.
  // guide.css: .gd.rm .gd-hole { 0 0 0 3px glow, 0 0 0 7px glow 38% }
  static const double coachStillRingSpread = 7;

  /// The still outer ring's opacity at reduced motion.
  // guide.css: .gd.rm .gd-hole { 0 0 0 3px glow, 0 0 0 7px glow 38% }
  static const double coachStillRingOpacity = 0.38;

  // ---- The practice guide's overlay (D-216, `guide.css`, the handoff) ----

  /// The dim's opacity in the light theme.
  // guide.css: .gd { --gd-scrim: rgba(0, 0, 0, .62) }
  static const double coachScrimLight = 0.62;

  /// The dim's opacity in the dark theme.
  // guide.css: .rh-dark .gd { --gd-scrim: rgba(0, 0, 0, .70) }
  static const double coachScrimDark = 0.70;

  /// The dim's opacity in the tag player and on All done, so the clip stays
  /// watchable.
  // guide.css: .gd.light { --gd-scrim: rgba(0, 0, 0, .38) }
  static const double coachScrimVideo = 0.38;

  /// How far out the ring starts when the hole pops onto a new control.
  // guide.css: @keyframes gdPop { from { box-shadow: 0 0 0 10px … 0% … } }
  static const double coachPopSpread = 10;

  /// The note's scale at the top of a nudge.
  // guide.css: @keyframes gdNudge { 40% { transform: scale(1.03); } }
  static const double coachNudgeScale = 1.03;

  /// Where in the nudge the note is largest.
  // guide.css: @keyframes gdNudge { 40% { transform: scale(1.03); } }
  static const double coachNudgeScalePeakAt = 0.4;

  /// The length of the nudge's scale, in milliseconds.
  // guide.css: .gd-note.nudge { animation: gdNudge 240ms … }
  static const double coachNudgeMillis = 240;

  /// How long the nudge's outline stays (and the halo's flash lasts), in
  /// milliseconds.
  // practice-guide.md Motion: "a 3 dp marigold outline for 600 ms";
  // guide.css: .gd.nudging .gd-hole::after { animation: gdFlash 600ms }
  static const double coachNudgeOutlineMillis = 600;

  /// How far past the ring the halo flashes on a nudge.
  // guide.css: @keyframes gdFlash { 35% { 0 0 0 8px … 70% … } }
  static const double coachFlashSpread = 8;

  /// The flash's opacity at its widest.
  // guide.css: @keyframes gdFlash { 35% { 0 0 0 8px … 70% … } }
  static const double coachFlashOpacity = 0.7;

  /// Where in the flash it is widest.
  // guide.css: @keyframes gdFlash { 35% { … } }
  static const double coachFlashPeakAt = 0.35;

  /// How far the note moves as it comes in.
  // guide.css: @keyframes gdIn { from { transform: translateY(-8px) } };
  // practice-guide.md Motion: "moves 8 dp toward the control"
  static const double coachNoteEnterOffset = 8;

  /// The note's fade at reduced motion, in milliseconds.
  // practice-guide.md Motion: "Notes: fade only, 150 ms"
  static const double coachReducedFadeMillis = 150;

  // ---- The practice guide's hand-off and done pages (D-218, `guide.css`) ----

  /// The page body's padding above its first row.
  // guide.css:106: .gd-pbody { padding: 4px 24px 8px }
  static const double practicePagePadTop = 4;

  /// The page body's padding at each side.
  // guide.css:106: .gd-pbody { padding: 4px 24px 8px }
  static const double practicePagePadSide = 24;

  /// The page body's padding under its last row.
  // guide.css:106: .gd-pbody { padding: 4px 24px 8px }
  static const double practicePagePadBottom = 8;

  /// The gap between the page body's rows.
  // guide.css:106: .gd-pbody { gap: 16px }
  static const double practicePageGap = 16;

  /// The pinned button's padding above it.
  // guide.css:107: .gd-pfoot { padding: 8px 24px 24px }
  static const double practiceFootPadTop = 8;

  /// The pinned button's padding under it.
  // guide.css:107: .gd-pfoot { padding: 8px 24px 24px }
  static const double practiceFootPadBottom = 24;

  /// The gap between the headline and the body text of a page.
  // guide.css:115: .gd-copy { gap: 8px }
  static const double practiceCopyGap = 8;

  /// The editor card's corner radius.
  // guide.css:122: .gd-art { border-radius: 24px }
  static const double practiceArtRadius = 24;

  /// The editor card's padding.
  // guide.css:122: .gd-art { padding: 12px }
  static const double practiceArtPad = 12;

  /// The gap between the editor card's rows.
  // guide.css:122: .gd-art { gap: 10px }
  static const double practiceArtGap = 10;

  /// The card's head row height.
  // guide.css:123: .gd-ed-head { min-height: 36px }
  static const double practiceArtHeadHeight = 36;

  /// The editor tile's side in the card's head.
  // guide.css:124: .gd-ed-head .appic-g { width: 32px; height: 32px }
  static const double practiceArtIcon = 32;

  /// The gap between the tile, the name and the tag in the card's head.
  // guide.css:123: .gd-ed-head { gap: 10px }
  static const double practiceArtHeadGap = 10;

  /// The "Practice preview" tag's vertical padding.
  // guide.css:126: .gd-ed-head span:last-child { padding: 3px 8px }
  static const double practiceArtTagPadV = 3;

  /// The tag's horizontal padding.
  // guide.css:126: .gd-ed-head span:last-child { padding: 3px 8px }
  static const double practiceArtTagPadH = 8;

  /// The tag's fill opacity (white on the dark card).
  // guide.css:126: background: rgba(255, 255, 255, .12)
  static const double practiceArtTagOpacity = 0.12;

  /// The tag's text opacity (white on the dark card).
  // guide.css:126: color: rgba(255, 255, 255, .8)
  static const double practiceArtTagTextOpacity = 0.8;

  /// The preview's height.
  // guide.css:127: .gd-ed-prev { height: 150px }
  static const double practicePreviewHeight = 150;

  /// The preview's height from a text scale of [largeTextScale].
  // guide.css:135: .fs2 .gd-ed-prev { height: 110px }
  static const double practicePreviewHeightLarge = 110;

  /// The preview's corner radius.
  // guide.css:127: .gd-ed-prev { border-radius: 14px }
  static const double practicePreviewRadius = 14;

  /// How opaque the preview's picture is over its black.
  // guide.css:128: .gd-ed-prev img { opacity: .85 }
  static const double practicePreviewOpacity = 0.85;

  /// The play mark's size.
  // guide.css:129: .gd-ed-prev .ms { font-size: 40px }
  static const double practicePlaySize = 40;

  /// The timeline's padding.
  // guide.css:130: .gd-ed-tl { padding: 8px }
  static const double practiceTimelinePad = 8;

  /// The gap between the timeline's clips.
  // guide.css:130: .gd-ed-tl { gap: 6px }
  static const double practiceTimelineGap = 6;

  /// The timeline's corner radius.
  // guide.css:130: .gd-ed-tl { border-radius: 12px }
  static const double practiceTimelineRadius = 12;

  /// The timeline's fill opacity (white on the dark card).
  // guide.css:130: background: rgba(255, 255, 255, .08)
  static const double practiceTimelineOpacity = 0.08;

  /// A timeline clip's corner radius.
  // guide.css:131: .gd-ed-tl li { border-radius: 8px }
  static const double practiceThumbRadius = 8;

  /// A timeline clip's width over its height.
  // guide.css:131: .gd-ed-tl li { aspect-ratio: 3 / 4 }
  static const double practiceThumbAspect = 3 / 4;

  /// How many clips the timeline has columns for.
  // guide.css:130: grid-template-columns: repeat(4, minmax(0, 1fr))
  static const int practiceTimelineColumns = 4;

  /// The number badge's least width and its height.
  // guide.css:133: .gd-ed-tl b { min-width: 20px; height: 20px }
  static const double practiceBadgeSize = 20;

  /// The number badge's corner radius.
  // guide.css:133: .gd-ed-tl b { border-radius: 10px }
  static const double practiceBadgeRadius = 10;

  /// The number badge's distance from the clip's top and left.
  // guide.css:133: .gd-ed-tl b { left: 4px; top: 4px }
  static const double practiceBadgeInset = 4;

  /// The number badge's horizontal padding.
  // guide.css:133: .gd-ed-tl b { padding: 0 5px }
  static const double practiceBadgePadH = 5;

  /// The number's size.
  // guide.css:133: .gd-ed-tl b { font: 800 12px/20px }
  static const double practiceBadgeFontSize = 12;

  /// The number's weight.
  // guide.css:133: .gd-ed-tl b { font: 800 12px/20px }
  static const FontWeight practiceBadgeFontWeight = FontWeight.w800;

  /// How far a timeline clip starts to the right of its place.
  // guide.css:134: @keyframes gdSlide { from { transform: translateX(28px) } }
  static const double practiceSlideDx = 28;

  /// The time between one clip's slide and the next, in milliseconds.
  // guide.css:131: animation-delay: calc(var(--i) * 110ms + 200ms)
  static const double practiceSlideStaggerMillis = 110;

  /// The time before the first clip slides, in milliseconds.
  // guide.css:131: animation-delay: calc(var(--i) * 110ms + 200ms)
  static const double practiceSlideDelayMillis = 200;

  /// The loop's tile size.
  // guide.css:140: .gd-loop .ic { width: 52px; height: 52px }
  static const double practiceLoopTile = 52;

  /// The loop's tile corner radius.
  // guide.css:140: .gd-loop .ic { border-radius: 18px }
  static const double practiceLoopTileRadius = 18;

  /// The loop's icon size.
  // guide.css:141: .gd-loop .ic .ms { font-size: 26px }
  static const double practiceLoopIcon = 26;

  /// The small loop's tile size (the start card's).
  // guide.css:146: .gd-loop.mini .ic { width: 40px; height: 40px }
  static const double practiceLoopTileMini = 40;

  /// The small loop's tile corner radius.
  // guide.css:146: .gd-loop.mini .ic { border-radius: 14px }
  static const double practiceLoopTileMiniRadius = 14;

  /// The small loop's icon size.
  // guide.css:147: .gd-loop.mini .ic .ms { font-size: 20px }
  static const double practiceLoopIconMini = 20;

  /// The loop's chevron side.
  // guide.css:139: .gd-loop li + li::before { width: 8px; height: 8px }
  static const double practiceLoopChevron = 8;

  /// The loop's chevron stroke.
  // guide.css:139: .gd-loop li + li::before { border-top: 2px solid … }
  static const double practiceLoopChevronStroke = 2;

  /// The chevron's distance to the left of its tile's column.
  // guide.css:139: .gd-loop li + li::before { left: -10px }
  static const double practiceLoopChevronLeft = -10;

  /// The chevron's distance from the top of its column.
  // guide.css:139: .gd-loop li + li::before { top: 21px }
  static const double practiceLoopChevronTop = 21;

  /// The same for the small loop.
  // guide.css:149: .gd-loop.mini li + li::before { top: 15px }
  static const double practiceLoopChevronTopMini = 15;

  /// The gap between the loop's columns.
  // guide.css:137: .gd-loop { gap: 4px }
  static const double practiceLoopGap = 4;

  /// The gap between a tile and its label.
  // guide.css:138: .gd-loop li { gap: 6px }
  static const double practiceLoopLabelGap = 6;

  /// The gap between the rows of the loop as a list.
  // guide.css:151: .fs2 .gd-loop { gap: 8px }
  static const double practiceLoopListGap = 8;

  /// The gap between a list row's tile and its label.
  // guide.css:152: .fs2 .gd-loop li { gap: 14px }
  static const double practiceLoopListLabelGap = 14;

  /// The safety line's icon size.
  // guide.css:120: .gd-small .ms { font-size: 18px }
  static const double practiceSafeIcon = 18;

  /// The gap between the safety line's icon and text.
  // guide.css:119: .gd-small { gap: 8px }
  static const double practiceSafeGap = 8;

  // ---- The practice guide's start card (D-222, `guide.css`) ----

  /// The start card's text area: 12 dp above the loop, 24 dp at the sides,
  /// 20 dp under the footnote, with 10 dp between the pieces.
  // guide.css:156: .gd-start .sh-body { padding: 12px 24px 20px; gap: 10px }
  static const double practiceStartPadTop = 12;

  /// The start card's side padding (text, buttons and footnote).
  // guide.css:156: .gd-start .sh-body { padding: 12px 24px 20px; gap: 10px }
  static const double practiceStartPadSide = 24;

  /// The start card's padding under the footnote.
  // guide.css:156: .gd-start .sh-body { padding: 12px 24px 20px; gap: 10px }
  static const double practiceStartPadBottom = 20;

  /// The gap between the start card's loop, title, text, buttons and
  /// footnote.
  // guide.css:156: .gd-start .sh-body { padding: 12px 24px 20px; gap: 10px }
  static const double practiceStartGap = 10;

  /// The gap between the start card's Start and Skip buttons.
  // guide.css:160: .gd-start .gd-acts { gap: 4px; margin-top: 10px }
  static const double practiceStartActionsGap = 4;

  /// The extra space above the start card's buttons.
  // guide.css:160: .gd-start .gd-acts { gap: 4px; margin-top: 10px }
  static const double practiceStartActionsTop = 10;

  /// The space above the start card's small loop.
  // guide.css:157: .gd-start .gd-loop { margin: 4px 0 8px }
  static const double practiceStartLoopTop = 4;

  /// The space under the start card's small loop.
  // guide.css:157: .gd-start .gd-loop { margin: 4px 0 8px }
  static const double practiceStartLoopBottom = 8;

  // ---- The practice guide's step 2, the sample clips (D-221) ----

  /// The time between one sample clip landing and the next, in milliseconds.
  // guide.js:486: setTimeout(land, 450)
  static const double practiceLandMillis = 450;

  /// The time from the tap to the first sample clip, in milliseconds.
  // guide.js:490: setTimeout(land, quick ? 0 : 300)
  static const double practiceFirstLandMillis = 300;

  /// How long step 2 stays after the fifth clip, in milliseconds.
  // guide.js:487: setTimeout(() => { … filming = false … }, 1600)
  static const double practiceFilmedHoldMillis = 1600;

  /// The height of the face of the Add 5 sample clips button.
  // practice-guide.md: "a filled button (40 dp, videocam + labelLarge)"
  static const double practiceFilmButtonHeight = 40;

  /// A sample slot's width.
  // practice-guide.md: "five 40 × 53 dp slots (radius 8, dashed outlines)"
  static const double practiceSlotWidth = 40;

  /// A sample slot's height.
  // practice-guide.md: "five 40 × 53 dp slots (radius 8, dashed outlines)"
  static const double practiceSlotHeight = 53;

  /// A sample slot's width from a text scale of [largeTextScale] (its
  /// height keeps the slot's shape).
  // guide.css:96: .fs2 .gd-slots i { width: 32px }
  static const double practiceSlotWidthLarge = 32;

  /// A sample slot's corner radius.
  // practice-guide.md: "five 40 × 53 dp slots (radius 8, dashed outlines)"
  static const double practiceSlotRadius = 8;

  /// The gap between the sample slots.
  // guide.css:92: .gd-slots { gap: 6px }
  static const double practiceSlotGap = 6;

  /// The width of an empty slot's dashed outline.
  // guide.css:93: .gd-slots i { outline: 1.5px dashed … }
  static const double practiceSlotDash = 1.5;

  /// The length of a dash in that outline (3 x the width, as in the New
  /// reel chip).
  // guide.css:93: .gd-slots i { outline: 1.5px dashed … }
  static const double practiceSlotDashLength = 4.5;

  /// The gap between the dashes of that outline.
  // guide.css:93: .gd-slots i { outline: 1.5px dashed … }
  static const double practiceSlotDashGap = 3;

  /// How opaque an empty slot's outline is (of the note's text colour).
  // guide.css:93: outline: … color-mix(in srgb, var(--gd-note-fg) 25%, …)
  static const double practiceSlotOutlineOpacity = 0.25;

  /// How opaque an empty slot's fill is (of the note's text colour).
  // guide.css:93: background: color-mix(in srgb, var(--gd-note-fg) 10%, …)
  static const double practiceSlotFillOpacity = 0.10;

  /// The scale a landed slot pops from (over `short4`).
  // proto.css:753: @keyframes pop { from { transform: scale(.4); opacity: 0 } }
  static const double practiceSlotPopFrom = 0.4;

  // ---- Phase 15: the plan card, the day bar, the tag pill, the busy button
  // (D-232) ----

  /// The least height of a plan card, border included.
  // proto.css:1248: .pl-plan { min-height: 72px; box-sizing: border-box }
  static const double planCardMinHeight = 72;

  /// The padding of a plan card that is not picked, beside its 1 dp border,
  /// top and bottom.
  // proto.css:1248: .pl-plan { padding: 14px 16px }
  static const double planCardPaddingVertical = 14;

  /// The same, left and right.
  // proto.css:1248: .pl-plan { padding: 14px 16px }
  static const double planCardPaddingHorizontal = 16;

  /// The padding of the picked card, top and bottom: one less than the
  /// other, as its border is 1 dp thicker, so the text does not move.
  // proto.css:1249: .pl-plan[aria-checked="true"] { padding: 13px 15px }
  static const double planCardPickedPaddingVertical = 13;

  /// The same, left and right.
  // proto.css:1249: .pl-plan[aria-checked="true"] { padding: 13px 15px }
  static const double planCardPickedPaddingHorizontal = 15;

  /// The border of a plan card that is not picked.
  // proto.css:1248: .pl-plan { border: 1px solid var(--md-outline-variant) }
  static const double planCardBorder = 1;

  /// The border of the picked plan card.
  // proto.css:1249: .pl-plan[aria-checked="true"] { border: 2px solid … }
  static const double planCardPickedBorder = 2;

  /// The gap between the radio mark and the text, and between the name and
  /// the price column.
  // proto.css:1248: .pl-plan { column-gap: 12px }
  static const double planCardColumnGap = 12;

  /// The gap between a card's name row and its sub-line.
  // proto.css:1248: .pl-plan { row-gap: 2px }
  static const double planCardRowGap = 2;

  /// The gap between the cards of a group.
  // proto.css:1247: .pl-plans { gap: 10px }
  static const double planGroupGap = 10;

  /// The gap between a plan's name and its badge, and the gap between
  /// badge lines that wrap.
  // proto.css:1255: .pl-name { gap: 4px 8px }
  static const double planNameGap = 8;

  /// The gap between name lines when the badge wraps under the name.
  // proto.css:1255: .pl-name { gap: 4px 8px }
  static const double planNameRunGap = 4;

  /// How opaque the period of a price is ("first year", "a month").
  // proto.css:1260: .pl-price span { opacity: .85 }
  static const double planPricePeriodOpacity = 0.85;

  /// How thick the line through a crossed-out price is.
  // proto.css:1308: .pl-price s { text-decoration-thickness: 1.5px }
  static const double planPriceStrikeThickness = 1.5;

  /// The gap between the parts of the price when it sits under the name, in
  /// one line (strike, price, period).
  // proto.css:1300: .fs2 .pl-price { gap: 6px }
  static const double planPriceInlineGap = 6;

  /// The extra space after the crossed-out price in that line.
  // proto.css:1313: .fs2 .pl-price s { margin-right: 4px }
  static const double planPriceStrikeInlineMargin = 4;

  /// The text scale from which a plan card puts the price under the name
  /// (`.fs2 .pl-plan`): the same threshold as [largeTextScale].
  // proto.css:1299: .fs2 .pl-plan { grid-template-columns: auto minmax(0,
  // 1fr) }
  static const double planCardInlinePriceTextScale = largeTextScale;

  /// The width of the second line of a loading plan card (the first is 40 %,
  /// the `TtSkeletonLine` default).
  // subs.js: .pl-plan.skel > .skel-line style="width:65%"
  static const double planSkeletonSecondLine = 0.65;

  /// The gap between the two lines of a loading plan card.
  // proto.css:1251: .pl-plan.skel { gap: 10px }
  static const double planSkeletonGap = 10;

  /// The number of segments of a day bar.
  // subs.js: dots(), [1, 2, 3, 4, 5, 6, 7]
  static const int dayBarSegments = 7;

  /// The gap between the segments of a day bar.
  // proto.css:1267: .pl-days { gap: 4px }
  static const double dayBarGap = 4;

  /// The height of a segment of a day bar.
  // proto.css:1268: .pl-days i { height: 6px }
  static const double dayBarHeight = 6;

  /// The corner radius of a segment of a day bar.
  // proto.css:1268: .pl-days i { border-radius: 3px }
  static const double dayBarRadius = 3;

  /// The icon of a tag pill.
  // proto.css:1307: .pl-tag .ms { font-size: 16px }
  static const double tagPillIconSize = 16;

  /// The gap between a tag pill's icon and its label.
  // proto.css:1306: .pl-tag { gap: 4px }
  static const double tagPillGap = 4;

  /// The padding of a tag pill, top and bottom (and of a plan badge).
  // proto.css:1306: .pl-tag { padding: 2px 10px 2px 8px }
  static const double tagPillPaddingVertical = 2;

  /// The padding at the start of a tag pill (its icon side), and at both
  /// sides of a plan badge.
  // proto.css:1306: .pl-tag { padding: 2px 10px 2px 8px }; 1257: .pl-save
  static const double tagPillPaddingStart = 8;

  /// The padding at the end of a tag pill with an icon.
  // proto.css:1306: .pl-tag { padding: 2px 10px 2px 8px }
  static const double tagPillPaddingEndWithIcon = 10;

  /// The spinner in a busy button, in place of the icon.
  // Not in the prototype's CSS (it reuses `.ev-spin`, 20 dp): the plan's
  // ruling for D-232 is 18 dp, to sit on the 56 dp button's label line.
  static const double buttonSpinnerSize = 18;

  /// The stroke of that spinner.
  // proto.css:1091: .ev-spin { border-width: 2px }
  static const double buttonSpinnerStroke = 2;

  // ---- Phase 15: Plans (hub 41, D-234) ----------------------------------

  /// The gap between Plans' title and its line.
  // proto.css:1236: .pl-hero { gap: 6px; padding: 0 16px 4px }
  static const double plansHeroGap = 6;

  /// The space under Plans' title block (the sides are the gutter).
  // proto.css:1236: .pl-hero { padding: 0 16px 4px }
  static const double plansHeroPaddingBottom = 4;

  /// The space above a Plans section ("Choose a plan", "Your subscription
  /// includes"); the sides are the gutter.
  // proto.css:1239: .pl-sec { padding: 12px 16px 4px; gap: 10px }
  static const double plansSectionPaddingTop = 12;

  /// The space under a Plans section.
  // proto.css:1239: .pl-sec { padding: 12px 16px 4px }
  static const double plansSectionPaddingBottom = 4;

  /// The gap between a Plans section's heading and what follows it.
  // proto.css:1239: .pl-sec { gap: 10px }
  static const double plansSectionGap = 10;

  /// The gap between "Choose a plan" and the Launch offer tag when they
  /// wrap.
  // proto.css:1305: .pl-hrow { gap: 8px }
  static const double plansHeadingRowGap = 8;

  /// The gap between the lines of "Your subscription includes".
  // proto.css:1241: .pl-incl { gap: 10px }
  static const double plansIncludesGap = 10;

  /// The icon of one "includes" line.
  // proto.css:1243: .pl-incl li .ms { font-size: 20px; margin-top: 1px }
  static const double plansIncludeIconSize = 20;

  /// How far that icon sits below the line's top, to meet the first line of
  /// text.
  // proto.css:1243: .pl-incl li .ms { margin-top: 1px }
  static const double plansIncludeIconOffset = 1;

  /// The gap between an "includes" icon and its text.
  // proto.css:1242: .pl-incl li { gap: 12px }
  static const double plansIncludeIconGap = 12;

  /// The space above the "Always free" note.
  // proto.css:1245: .pl-free { margin: 2px 0 0 }
  static const double plansFreeMarginTop = 2;

  /// The "Always free" note's padding, top and bottom.
  // proto.css:1245: .pl-free { padding: 10px 12px }
  static const double plansFreePaddingVertical = 10;

  /// The "Always free" note's padding at the sides.
  // proto.css:1245: .pl-free { padding: 10px 12px }
  static const double plansFreePaddingHorizontal = 12;

  /// The "Always free" note's shield icon.
  // proto.css:1246: .pl-free .ms { font-size: 18px }
  static const double plansFreeIconSize = 18;

  /// The gap between that icon and the note's text.
  // proto.css:1245: .pl-free { gap: 10px }
  static const double plansFreeIconGap = 10;

  /// The gap between Restore purchase, Terms and Privacy.
  // proto.css:1263: .pl-links { gap: 0 4px; padding: 8px 8px 0 }
  static const double plansLinksGap = 4;

  /// The space above those links, and at their sides.
  // proto.css:1263: .pl-links { padding: 8px 8px 0 }
  static const double plansLinksPadding = 8;

  /// The bottom bar's padding at the top.
  // proto.css:1264: .pl-foot { padding: 12px 16px 16px }
  static const double plansFootPaddingTop = 12;

  /// The bottom bar's padding at the sides.
  // proto.css:1264: .pl-foot { padding: 12px 16px 16px }
  static const double plansFootPaddingHorizontal = 16;

  /// The bottom bar's padding at the bottom.
  // proto.css:1264: .pl-foot { padding: 12px 16px 16px }
  static const double plansFootPaddingBottom = 16;

  /// The gap between the bottom bar's parts.
  // proto.css:1264: .pl-foot { gap: 6px }
  static const double plansFootGap = 6;

  /// How strong the 1 dp hairline over the bottom bar is (a `BorderSide`'s
  /// own width): `onSurface` at this opacity.
  // proto.css:1264: .pl-foot { border-top: 1px solid
  // color-mix(in srgb, var(--md-on-surface) 9%, transparent) }
  static const double plansFootHairlineOpacity = 0.09;

  /// The text scale from which the bottom bar scrolls with the page instead
  /// of staying fixed: the same threshold as [largeTextScale].
  // proto.css:1303: .fs2 .pl-foot { position: static }; handoff: "At large
  // text (font scale ≥ 1.5) the bar scrolls with the page"
  static const double plansFootScrollsTextScale = largeTextScale;

  /// The check icon of the "Cancel anytime" line.
  // proto.css:1312: .pl-cancel .ms { font-size: 18px }
  static const double plansCancelIconSize = 18;

  /// The gap between that icon and the line.
  // proto.css:1310: .pl-cancel { gap: 8px }
  static const double plansCancelIconGap = 8;

  /// The space under the "Cancel anytime" line, beside the bar's gap.
  // proto.css:1310: .pl-cancel { margin: 0 0 2px }
  static const double plansCancelMarginBottom = 2;

  // ---- Phase 15: the locked sheet (hub 43, D-235) -----------------------

  /// The circle the lock sits in, over the locked sheet's title.
  // proto.css:1274: .pl-lock { width: 44px; height: 44px; border-radius: 50% }
  static const double lockedCircleSize = 44;

  /// The lock in that circle.
  // proto.css:1274: .pl-lock (a filled .ms icon at its default 24px)
  static const double lockedIconSize = 24;

  /// The space between the circle and the title under it.
  // proto.css:1274: .pl-lock { margin-bottom: 8px }
  static const double lockedCircleMarginBottom = 8;

  /// The gap between a sheet's stacked buttons (See plans, Not now).
  // proto.css:1272: .pl-sheet-acts { gap: 4px }
  static const double sheetActionsGap = 4;

  /// The space between a sheet's note and its stacked buttons.
  // proto.css:1272: .pl-sheet-acts { margin-top: 8px }
  static const double sheetActionsMarginTop = 8;

  /// The side margins of the note and the stacked buttons in a sheet's body.
  // proto.css:1273: .sheet .sh-body > .pl-free, … > .pl-sheet-acts {
  // margin-inline: 16px }
  static const double sheetActionsMarginSide = 16;

  // ---- Phase 15: Settings > Subscription (hub 44, D-236) ----------------

  /// The space above the state card, and the page's top padding.
  // proto.css:1275: .pl-card { margin: 4px 16px 12px }
  static const double subscriptionCardMarginTop = 4;

  /// The space under the state card.
  // proto.css:1275: .pl-card { margin: 4px 16px 12px }
  static const double subscriptionCardMarginBottom = 12;

  /// The gap between the card's icon and its title.
  // proto.css:1276: .pl-card .row { gap: 10px }
  static const double subscriptionCardIconGap = 10;

  /// The card's icon (a filled `.ms` at its default 24px).
  // proto.css:1277: .pl-card .row .ms (default .ms size)
  static const double subscriptionCardIconSize = 24;

  /// The space above the card's buttons, beside the card's own gap.
  // proto.css:1281: .pl-acts { margin-top: 4px }
  static const double subscriptionCardActionsMarginTop = 4;

  /// The gap between the card's buttons, across and down.
  // proto.css:1281: .pl-acts { gap: 8px }
  static const double subscriptionCardActionsGap = 8;

  /// The space above the page's closing note.
  // proto.css:1283: .pl-note { margin: 8px 16px 0 }
  static const double subscriptionNoteMarginTop = 8;

  // ---- Phase 15: the free-week sheet (hub 42, D-237) --------------------

  /// The sides of the free-week sheet's body (the day bar and the lines).
  // proto.css:1270: .pl-offer { padding: 0 16px 8px }
  static const double freeWeekOfferPaddingHorizontal = 16;

  /// The space under the free-week sheet's lines, above its buttons.
  // proto.css:1270: .pl-offer { padding: 0 16px 8px }
  static const double freeWeekOfferPaddingBottom = 8;

  /// The gap between the free-week sheet's day bar, day line and lines.
  // proto.css:1270: .pl-offer { gap: 10px }
  static const double freeWeekOfferGap = 10;
}
