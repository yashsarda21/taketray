import 'dart:io';

/// The generated billing contract (D-229), read as text from the package
/// root (`flutter test` runs there).
const billingApiGeneratedPath = 'lib/platform/billing_api.g.dart';

/// Every field of every generated message class (`class …Msg`) in
/// [billingApiGeneratedPath], as `Class.field`, in file order.
///
/// Read from the source text, not by reflection, so a field that no test
/// builds is still seen.
List<String> billingMessageFields() {
  final lines = File(billingApiGeneratedPath).readAsLinesSync();
  final classStart = RegExp(r'^class (\w+Msg) \{$');
  // `(?! )`: a field is declared at two spaces; a deeper line such as
  // `      return false;` is code, not a field.
  final field = RegExp(r'^  (?! )(?:final |late )?[\w<>?, ]+ (\w+);$');
  final fields = <String>[];
  String? current;
  for (final line in lines) {
    final start = classStart.firstMatch(line);
    if (start != null) {
      current = start.group(1);
      continue;
    }
    if (line == '}') {
      current = null;
      continue;
    }
    final name = current == null ? null : field.firstMatch(line)?.group(1);
    if (name != null) fields.add('$current.$name');
  }
  return fields;
}

/// The fields of [billingMessageFields] whose name holds any of [forbidden]
/// (case ignored). R15-3: a purchase token, an offer token, an order id, a
/// signature, purchase JSON or an account never crosses to Dart, so the
/// claim "TakeTray never sees your payment details" (Task 8) and the bridge's
/// own shape test both call this with those words and expect nothing.
List<String> billingMessageFieldsWith(List<String> forbidden) {
  final words = [for (final w in forbidden) w.toLowerCase()];
  return [
    for (final f in billingMessageFields())
      if (words.any(f.split('.').last.toLowerCase().contains)) f,
  ];
}
