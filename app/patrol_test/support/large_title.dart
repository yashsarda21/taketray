import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The expanded heading of a page whose header is `TtLargeSliverAppBar`
/// (Home, D-195), by the words [title] says.
///
/// Material builds that header's title twice: the page title in the flexible
/// space, and the bar's small one in the toolbar, which is there at opacity 0
/// until the page has scrolled. A finder by the words alone finds both, so a
/// "one title" check found 2 on the phone (the first S24 run of Phase 12B).
/// The toolbar's one sits under a `NavigationToolbar`; the heading does not
/// (the same way the header's own `_LargeTitle` tells them apart).
Finder expandedLargeTitle(String title) => find.byElementPredicate(
  (e) =>
      e.widget is Text &&
      (e.widget as Text).data == title &&
      e.findAncestorWidgetOfExactType<NavigationToolbar>() == null,
  description: 'the expanded large title "$title" (not the toolbar copy)',
);
