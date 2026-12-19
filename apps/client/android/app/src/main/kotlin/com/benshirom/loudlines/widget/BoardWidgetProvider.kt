// The widget entry point the Android home screen talks to.
// Owns nothing; it forwards system update requests to BoardWidget and forgets removed widgets.
// Declared in AndroidManifest.xml with res/xml/board_widget_info.xml.

package com.benshirom.loudlines.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context

/** Called by the home screen when widgets are added, need redrawing or are removed. */
class BoardWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        BoardWidget.render(context, ids)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        WidgetStore.forgetWidgets(context, ids)
    }
}
