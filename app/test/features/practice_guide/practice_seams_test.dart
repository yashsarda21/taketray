import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/features/practice_guide/practice_seams.dart';

/// The practice's once-only exit (D-218): one run, however many pages ask.
void main() {
  ProviderContainer container(List<PracticeEnd> ends, {Exception? fail}) =>
      ProviderContainer.test(
        overrides: [
          practiceExitProvider.overrideWithValue((how) async {
            ends.add(how);
            if (fail != null) throw fail;
          }),
        ],
      );

  test('two callers, one exit', () async {
    final ends = <PracticeEnd>[];
    final ender = container(ends).read(practiceEnderProvider);
    await ender.end(PracticeEnd.skip);
    await ender.end(PracticeEnd.finish);
    expect(ends, [PracticeEnd.skip]);
    expect(ender.ending, isTrue);
  });

  test('a second call while the first is pending does nothing', () async {
    final ends = <PracticeEnd>[];
    final gate = Completer<void>();
    final c = ProviderContainer.test(
      overrides: [
        practiceExitProvider.overrideWithValue((how) async {
          ends.add(how);
          await gate.future;
        }),
      ],
    );
    final ender = c.read(practiceEnderProvider);
    final first = ender.end(PracticeEnd.skip);
    final second = ender.end(PracticeEnd.finish);
    expect(ends, [PracticeEnd.skip]);
    gate.complete();
    await Future.wait([first, second]);
    expect(ends, [PracticeEnd.skip]);
  });

  test('a failed exit is not ending, so it can be tried again', () async {
    final ends = <PracticeEnd>[];
    final ender = container(
      ends,
      fail: Exception('no'),
    ).read(practiceEnderProvider);
    await ender.end(PracticeEnd.skip);
    expect(ender.ending, isFalse);
    await ender.end(PracticeEnd.finish);
    expect(ends, [PracticeEnd.skip, PracticeEnd.finish]);
  });

  test('the same container gives the same ender to every caller', () {
    final c = container([]);
    expect(
      identical(c.read(practiceEnderProvider), c.read(practiceEnderProvider)),
      isTrue,
    );
  });
}
