import 'package:flutter_test/flutter_test.dart';
import 'package:taketray/domain/models/copy_root.dart';

void main() {
  test('dir: Movies, Pictures', () {
    expect(CopyRoot.movies.dir, 'Movies');
    expect(CopyRoot.pictures.dir, 'Pictures');
  });

  test('copyFolderPath(pictures, "Goa") is "Pictures/TakeTray/Goa"', () {
    expect(copyFolderPath(CopyRoot.pictures, 'Goa'), 'Pictures/TakeTray/Goa');
    expect(copyFolderPath(CopyRoot.movies, 'Goa'), 'Movies/TakeTray/Goa');
    expect(
      copyFolderPath(CopyRoot.pictures, 'Goa trip (2)'),
      'Pictures/TakeTray/Goa trip (2)',
    );
  });

  test('the stored names are movies and pictures', () {
    expect(CopyRoot.values.map((r) => r.name), ['movies', 'pictures']);
    expect(CopyRoot.values.byName('movies'), CopyRoot.movies);
    expect(CopyRoot.values.byName('pictures'), CopyRoot.pictures);
  });

  test('every new session copies under Pictures (D-202)', () {
    expect(newCopyRoot, CopyRoot.pictures);
  });
}
