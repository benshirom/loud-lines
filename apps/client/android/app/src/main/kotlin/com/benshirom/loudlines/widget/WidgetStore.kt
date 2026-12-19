// What the home screen widgets remember on this phone (decision 0015): which board each widget shows, board
// names, hidden boards, the newest image per board and its (page number, page_seq), and the server host.
// Used by BoardWidget, BoardMessagingService, WidgetConfigActivity and the "loudlines/widget" channel.

package com.benshirom.loudlines.widget

import android.content.Context
import android.content.SharedPreferences
import android.graphics.BitmapFactory
import java.io.File

/** One board the signed-in person is a member of. */
data class BoardEntry(val id: String, val name: String)

/** Widget memory, in one SharedPreferences file plus one image file per board. */
object WidgetStore {
    private const val PREFS = "board_widgets"
    private const val KEY_BOARDS = "boards"          // "id\tname" lines, from the app
    private const val KEY_BOARDS_KNOWN = "boards_known" // true once the app sent a list
    private const val KEY_HIDDEN = "hidden"
    private const val KEY_SERVER = "server"
    private const val WIDGET_PREFIX = "widget_"      // widget_<appWidgetId> -> board id
    private const val NUMBER_PREFIX = "number_"      // number_<board> -> page number of the image
    private const val SEQ_PREFIX = "seq_"            // seq_<board> -> page_seq of the image

    private val UUID = Regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")

    private fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** True for a board id the store accepts (it becomes part of a file name). */
    fun isBoardId(id: String?): Boolean = id != null && UUID.matches(id)

    /** The board widget [widgetId] shows, or null before it was set up. */
    fun boardOf(context: Context, widgetId: Int): String? =
        prefs(context).getString(WIDGET_PREFIX + widgetId, null)

    /** Sets the board of one widget. */
    fun setBoardOf(context: Context, widgetId: Int, board: String) {
        require(isBoardId(board)) { "not a board id" }
        prefs(context).edit().putString(WIDGET_PREFIX + widgetId, board).apply()
    }

    /** Forgets removed widgets, and the images of boards no widget shows anymore. */
    fun forgetWidgets(context: Context, widgetIds: IntArray) {
        val edit = prefs(context).edit()
        for (id in widgetIds) edit.remove(WIDGET_PREFIX + id)
        edit.commit()
        dropUnusedImages(context)
    }

    /** The distinct boards of all set-up widgets. */
    fun widgetBoards(context: Context): List<String> =
        prefs(context).all.filterKeys { it.startsWith(WIDGET_PREFIX) }.values
            .filterIsInstance<String>().distinct()

    /** The person's boards, as the app last sent them (empty before the first sign-in). */
    fun boards(context: Context): List<BoardEntry> =
        (prefs(context).getString(KEY_BOARDS, "") ?: "").lines().mapNotNull { line ->
            val parts = line.split('\t', limit = 2)
            if (parts.size == 2 && isBoardId(parts[0])) BoardEntry(parts[0], parts[1]) else null
        }

    /** Stores the person's boards; a widget of a board not in the list shows "not on this board anymore". */
    fun setBoards(context: Context, boards: List<BoardEntry>) {
        val text = boards.filter { isBoardId(it.id) }
            .joinToString("\n") { "${it.id}\t${it.name.replace('\n', ' ').replace('\t', ' ')}" }
        prefs(context).edit().putString(KEY_BOARDS, text).putBoolean(KEY_BOARDS_KNOWN, true).apply()
    }

    /** True when the app sent a board list and [board] is not in it (left, removed or deleted). */
    fun isGone(context: Context, board: String): Boolean =
        prefs(context).getBoolean(KEY_BOARDS_KNOWN, false) && boards(context).none { it.id == board }

    /** The board's name, or null when unknown. */
    fun nameOf(context: Context, board: String): String? = boards(context).firstOrNull { it.id == board }?.name

    /** True when this phone hides the drawing of [board] on the home screen (widget rule 6). */
    fun isHidden(context: Context, board: String): Boolean =
        prefs(context).getStringSet(KEY_HIDDEN, emptySet())!!.contains(board)

    /** Hides or shows the drawing of [board] on this phone's widgets. */
    fun setHidden(context: Context, board: String, hidden: Boolean) {
        val set = prefs(context).getStringSet(KEY_HIDDEN, emptySet())!!.toMutableSet()
        if (hidden) set.add(board) else set.remove(board)
        prefs(context).edit().putStringSet(KEY_HIDDEN, set).apply()
    }

    /** The server's address (from the app), for the push URL check. */
    fun server(context: Context): String? = prefs(context).getString(KEY_SERVER, null)

    /** Remembers our server address; pushed image URLs must point there. */
    fun setServer(context: Context, url: String) {
        prefs(context).edit().putString(KEY_SERVER, url).apply()
    }

    /** The newest image of [board] on this phone. */
    fun imageFile(context: Context, board: String): File {
        require(isBoardId(board)) { "not a board id" }
        return File(context.filesDir, "widget/$board.png")
    }

    /** True when (number, seq) is newer than the image this phone has for [board] (widget rule 2). */
    fun isNewer(context: Context, board: String, number: Long, seq: Long): Boolean {
        val p = prefs(context)
        val haveNumber = p.getLong(NUMBER_PREFIX + board, -1)
        val haveSeq = p.getLong(SEQ_PREFIX + board, -1)
        return number > haveNumber || (number == haveNumber && seq > haveSeq)
    }

    /** Largest image side kept; the app sends 500 x 800. */
    const val MAX_SIDE = 1000

    /**
     * Keeps [bytes] as the image of [board] only if it is newer, not too large and decodes (widget rules 2 and 4).
     * Returns true when kept. The old image stays on any failure.
     */
    @Synchronized
    fun saveIfNewer(context: Context, board: String, number: Long, seq: Long, bytes: ByteArray): Boolean {
        if (!isNewer(context, board, number, seq)) return false
        // Size first, without decoding: a tiny file can hold a huge picture the widget cannot show (review M2).
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth !in 1..MAX_SIDE || bounds.outHeight !in 1..MAX_SIDE) return false
        if (BitmapFactory.decodeByteArray(bytes, 0, bytes.size) == null) return false
        val target = imageFile(context, board)
        target.parentFile?.mkdirs()
        val temp = File(target.parentFile, "$board.tmp")
        temp.writeBytes(bytes)
        if (!temp.renameTo(target)) {
            target.delete()
            if (!temp.renameTo(target)) {
                temp.delete()
                return false
            }
        }
        prefs(context).edit().putLong(NUMBER_PREFIX + board, number).putLong(SEQ_PREFIX + board, seq).commit()
        return true
    }

    /** Sign-out: forget boards, names, images and which board each widget showed. */
    fun clearAll(context: Context) {
        val server = server(context)
        prefs(context).edit().clear().apply { if (server != null) putString(KEY_SERVER, server) }.commit()
        File(context.filesDir, "widget").listFiles()?.forEach { it.delete() }
    }

    /** Deletes image files of boards that no widget shows and that are not my boards anymore. */
    private fun dropUnusedImages(context: Context) {
        val used = widgetBoards(context).toSet() + boards(context).map { it.id }
        val edit = prefs(context).edit()
        File(context.filesDir, "widget").listFiles()?.forEach { file ->
            val board = file.nameWithoutExtension
            if (board !in used) {
                file.delete()
                edit.remove(NUMBER_PREFIX + board).remove(SEQ_PREFIX + board)
            }
        }
        edit.apply()
    }
}
