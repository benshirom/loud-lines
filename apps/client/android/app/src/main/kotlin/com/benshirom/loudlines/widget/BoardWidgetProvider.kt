// Spike S3: the widget entry point the Android home screen talks to.
// Owns nothing; it only forwards system update requests to BoardWidget.
// Declared in AndroidManifest.xml with res/xml/board_widget_info.xml.

package com.benshirom.loudlines.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/** Called by the home screen when a widget is added or needs redrawing. */
class BoardWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        BoardWidget.renderAll(context)
    }
}
