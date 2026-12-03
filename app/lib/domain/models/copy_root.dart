/// Where a copy folder is (D-203): `Movies/TakeTray/` or `Pictures/TakeTray/`.
///
/// Every editing session before Phase 13 copied under Movies; every new one
/// copies under [newCopyRoot]. The native copy messages carry the root with
/// the folder name, so refs, deletes and "existing copies" are always
/// resolved under one root, never by trying both.
///
/// Stored by its `name` (D-54): reordering or adding values is safe, renaming
/// or removing one changes what is on users' phones.
library;

/// The two copy roots.
enum CopyRoot { movies, pictures }

/// The root's folder on the phone's own storage.
extension CopyRootDir on CopyRoot {
  /// `Movies` or `Pictures`.
  String get dir => switch (this) {
    CopyRoot.movies => 'Movies',
    CopyRoot.pictures => 'Pictures',
  };

  /// Whether a photo can be copied into a folder under this root (R13-15,
  /// D-204): the one rule for every copy path. Android refuses an image in
  /// the Images collection under Movies, so a session made before Phase 13
  /// copies its videos only; a photo joins only an edit started again.
  bool get acceptsPhotos => this != CopyRoot.movies;
}

/// Where every new editing session copies (D-202's answer: VN, CapCut and
/// Edits all list a `Pictures/TakeTray/<folder>/` album, and Android takes
/// both videos and photos there).
const CopyRoot newCopyRoot = CopyRoot.pictures;

/// `Pictures/TakeTray/Goa`: the path shown to the user for [folder] under
/// [root].
String copyFolderPath(CopyRoot root, String folder) =>
    '${root.dir}/TakeTray/$folder';
