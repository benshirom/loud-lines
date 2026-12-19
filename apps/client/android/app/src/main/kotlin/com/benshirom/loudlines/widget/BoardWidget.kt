// Draws the home screen widgets, each from the newest image of its own board (decision 0015, WIDGET-2).
// Owns the widget states (choose a board, waiting, hidden, not on this board anymore, the drawing) and the tap.
// Used by BoardWidgetProvider, BoardMessagingService, WidgetConfigActivity and MainActivity's channel.

package com.benshirom.loudlines.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import com.benshirom.loudlines.MainActivity
import com.benshirom.loudlines.R

/** Builds and pushes RemoteViews for the board widgets. */
object BoardWidget {
    /** The extra on the app intent that names the board to open (widget rule 5). */
    const val EXTRA_BOARD = "com.benshirom.loudlines.board"

    /** All widget ids of this app on the home screen. */
    fun allIds(context: Context): IntArray =
        AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, BoardWidgetProvider::class.java))

    /** Redraws every widget. Returns how many were drawn. */
    fun renderAll(context: Context): Int = render(context, allIds(context))

    /** Redraws only the widgets set to [board]. Returns how many were drawn. */
    fun renderBoard(context: Context, board: String): Int =
        render(context, allIds(context).filter { WidgetStore.boardOf(context, it) == board }.toIntArray())

    /** Redraws the given widgets. */
    fun render(context: Context, ids: IntArray): Int {
        val manager = AppWidgetManager.getInstance(context)
        for (id in ids) {
            // A picture the system refuses must never crash the app or the push service (review M2).
            try {
                manager.updateAppWidget(id, buildViews(context, id))
            } catch (e: RuntimeException) {
                android.util.Log.w("LLWIDGET", "FAIL render widget=$id ${e.javaClass.simpleName}")
            }
        }
        return ids.size
    }

    /** Builds one widget's views: chooser, not a member, hidden, waiting, or the board image. */
    private fun buildViews(context: Context, widgetId: Int): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.board_widget)
        val board = WidgetStore.boardOf(context, widgetId)
        if (board == null) {
            showMessage(views, null, context.getString(R.string.widget_choose_board))
            views.setOnClickPendingIntent(R.id.board_root, configIntent(context, widgetId))
            return views
        }
        val name = WidgetStore.nameOf(context, board)
        views.setOnClickPendingIntent(R.id.board_root, openIntent(context, widgetId, board))
        when {
            WidgetStore.isGone(context, board) ->
                showMessage(views, name, context.getString(R.string.widget_not_member))
            WidgetStore.isHidden(context, board) ->
                showMessage(views, name, context.getString(R.string.widget_hidden))
            else -> {
                val file = WidgetStore.imageFile(context, board)
                val bitmap = if (file.exists()) BitmapFactory.decodeFile(file.path) else null
                if (bitmap == null) {
                    // Only before this board's first image arrives; later the last good image stays (rule 4).
                    showMessage(views, name, context.getString(R.string.widget_waiting))
                } else {
                    views.setImageViewBitmap(R.id.board_image, bitmap)
                    views.setViewVisibility(R.id.board_image, View.VISIBLE)
                    views.setViewVisibility(R.id.board_message, View.GONE)
                    setName(views, name)
                }
            }
        }
        return views
    }

    /** Shows a short text on paper instead of an image. */
    private fun showMessage(views: RemoteViews, name: String?, message: String) {
        views.setViewVisibility(R.id.board_image, View.GONE)
        views.setViewVisibility(R.id.board_message, View.VISIBLE)
        views.setTextViewText(R.id.board_message, message)
        setName(views, name)
    }

    /** Shows the board name under the picture, or hides the name line. */
    private fun setName(views: RemoteViews, name: String?) {
        views.setViewVisibility(R.id.board_name, if (name.isNullOrEmpty()) View.GONE else View.VISIBLE)
        views.setTextViewText(R.id.board_name, name ?: "")
    }

    /** Opens the app on [board]. One distinct intent per widget, so two widgets never share one. */
    private fun openIntent(context: Context, widgetId: Int, board: String): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .setData(Uri.parse("loudlines://widget/$widgetId"))
            .putExtra(EXTRA_BOARD, board)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context,
            widgetId,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    /** Opens the board chooser for a widget that has no board yet. */
    private fun configIntent(context: Context, widgetId: Int): PendingIntent {
        val intent = Intent(context, WidgetConfigActivity::class.java)
            .setAction(AppWidgetManager.ACTION_APPWIDGET_CONFIGURE)
            .setData(Uri.parse("loudlines://configure/$widgetId"))
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
        return PendingIntent.getActivity(
            context,
            widgetId,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }
}
