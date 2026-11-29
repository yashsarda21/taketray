package app.taketray.editors

/**
 * Where a copy folder is (D-203): `Movies/TakeTray/` (every session made
 * before Phase 13) or `Pictures/TakeTray/` (every new one, D-202). Dart's
 * `CopyRoot`; the bridges carry it as `CopyRootMsg` and `EditorsRootMsg`.
 */
enum class CopyRoot(val dir: String) { MOVIES("Movies"), PICTURES("Pictures") }

/** The one folder match the guard and the copy engine share, per root. */
object CopyFolderPath {
    /** `<root>/TakeTray/`, for example `Pictures/TakeTray/`. */
    fun rootPath(root: CopyRoot): String = "${root.dir}/TakeTray/"

    fun relativePath(
        root: CopyRoot,
        folder: String,
    ): String = "${rootPath(root)}$folder/"

    /**
     * Exactly `<root>/TakeTray/<folder>/`, ignoring ASCII case only; never
     * another root, a deeper folder, "TakeTray Test" or a Unicode lookalike
     * (a Kelvin sign for k, a dotless i): Kotlin's `ignoreCase` would fold
     * those onto ASCII.
     */
    fun isInFolder(
        rowRelativePath: String?,
        root: CopyRoot,
        folder: String,
    ): Boolean = rowRelativePath != null && equalsAscii(rowRelativePath, relativePath(root, folder))

    /** [path] begins with [root]'s `<root>/TakeTray/`, ignoring ASCII case only. */
    fun startsWithRoot(
        path: String,
        root: CopyRoot,
    ): Boolean {
        val prefix = rootPath(root)
        return path.length >= prefix.length && equalsAscii(path.substring(0, prefix.length), prefix)
    }

    fun isOwn(ownerPackage: String?, ourPackage: String): Boolean = ownerPackage == ourPackage

    /**
     * A photo's type: it begins with `image/` in ASCII case (`IMAGE/HEIC`
     * too, a dotless i never), as Dart's `isPhotoMimeType` says. A photo is
     * copied into the Images collection, anything else into Video.
     */
    fun isImageType(mimeType: String): Boolean = mimeType.length >= IMAGE.length && equalsAscii(mimeType.substring(0, IMAGE.length), IMAGE)

    private const val IMAGE = "image/"

    private fun equalsAscii(a: String, b: String): Boolean = a.length == b.length && a.indices.all { asciiLower(a[it]) == asciiLower(b[it]) }

    private fun asciiLower(c: Char): Char = if (c in 'A'..'Z') c + ('a' - 'A') else c
}
