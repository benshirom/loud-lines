// Spike S3: draws the home screen widget from the last saved board image.
// Owns the image file, its order number, and pushing RemoteViews to every widget.
// Used by BoardWidgetProvider (system asks for an update) and BoardMessagingService (new image arrived).

package com.benshirom.loudlines.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.widget.RemoteViews
import com.benshirom.loudlines.MainActivity
import com.benshirom.loudlines.R
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Keeps the last good board image and shows it on every widget. */
object BoardWidget {
    private const val PREFS = "board_widget"
    private const val KEY_SEQ = "seq"
    private const val KEY_SHOWN_AT = "shown_at"

    /** The last good image. Replaced only by a complete, newer one. */
    fun imageFile(context: Context): File = File(context.filesDir, "widget/board.png")

    /** Order number of the image on screen; -1 before the first one. */
    fun currentSeq(context: Context): Long =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getLong(KEY_SEQ, -1)

    /** Records that the image with order number [seq] is now the current one. */
    fun markShown(context: Context, seq: Long) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putLong(KEY_SEQ, seq)
            .putLong(KEY_SHOWN_AT, System.currentTimeMillis())
            .apply()
    }

    /** Redraws all widgets from the saved image. Returns how many widgets were updated. */
    fun renderAll(context: Context): Int {
        val manager = AppWidgetManager.getInstance(context)
        val ids = manager.getAppWidgetIds(ComponentName(context, BoardWidgetProvider::class.java))
        if (ids.isEmpty()) return 0
        manager.updateAppWidget(ids, buildViews(context))
        return ids.size
    }

    private fun buildViews(context: Context): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.board_widget)
        val file = imageFile(context)
        val bitmap = if (file.exists()) BitmapFactory.decodeFile(file.path) else null
        if (bitmap != null) {
            views.setImageViewBitmap(R.id.board_image, bitmap)
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val time = SimpleDateFormat("HH:mm:ss", Locale.ROOT)
                .format(Date(prefs.getLong(KEY_SHOWN_AT, 0)))
            views.setTextViewText(R.id.board_status, "#${currentSeq(context)}  $time")
        } else {
            // Only before the very first image. Later the last good image always stays.
            views.setTextViewText(R.id.board_status, "Open the app once")
        }
        // A tap opens the app (the real widget opens its own board: widget rule 5).
        val open = PendingIntent.getActivity(
            context,
            0,
            Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        views.setOnClickPendingIntent(R.id.board_root, open)
        return views
    }
}
