import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:taketray/l10n/gen/app_localizations.dart';
import 'package:taketray/router/routes.dart';
import 'package:taketray_ui/taketray_ui.dart';

/// One section of a legal page: a heading over one paragraph.
typedef LegalSection = ({String heading, String body});

/// The layout of the in-app Terms and Privacy pages (D-233): a top bar with
/// Back and the [title], then the [sections] in a scroll view.
///
/// Each section is a `titleSmall` heading in `onSurfaceVariant` over a
/// `bodyMedium` paragraph, with the 16 dp gutters. The pages are read-only:
/// no link goes anywhere and nothing can be changed. Their text is the text
/// the Play listing and the website reuse (Phase 11), so it stays plain.
///
/// A heading is a heading for a screen reader. At large text the title
/// wraps and the bar grows (`wrapTitle`), so the title is read in full, and
/// every paragraph wraps inside the gutters.
class LegalPage extends StatelessWidget {
  const new({required this.title, required this.sections, super.key});

  /// The page's name, shown in the top bar.
  final String title;

  /// The sections, in reading order.
  final List<LegalSection> sections;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tt = context.tt;
    final text = tt.text.material;
    final scheme = context.scheme;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The bar is the first child of the body, not the Scaffold's
          // `appBar`: that slot has a fixed height, and a title that wraps at
          // large text grows the bar (as the notifications help screen's).
          TtAppBar(
            title: title,
            wrapTitle: true,
            leading: TtIconButton(
              icon: Symbols.arrow_back_rounded,
              semanticLabel: l10n.navBack,
              style: TtIconButtonStyle.circle,
              // Opened from Plans or from Settings, Back returns there; a
              // page opened with nothing under it (a deep link) goes to Reels.
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go(Routes.reels),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                tt.spacing.gutter,
                tt.spacing.s,
                tt.spacing.gutter,
                tt.spacing.xl,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: tt.spacing.l,
                children: [
                  for (final section in sections)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: tt.spacing.xs,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            section.heading,
                            style: text.titleSmall!.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        Text(section.body, style: text.bodyMedium),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
