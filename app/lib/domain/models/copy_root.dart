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
}

/// Where every new editing session copies (D-202's answer: VN, CapCut and
/// Edits all list a `Pictures/TakeTray/<folder>/` album, and Android takes
/// both videos and photos there).
const CopyRoot newCopyRoot = CopyRoot.pictures;

/// `Pictures/TakeTray/Goa`: the path shown to the user for [folder] under
/// [root].
String copyFolderPath(CopyRoot root, String folder) =>
    '${root.dir}/TakeTray/$folder';
