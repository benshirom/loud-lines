// The board chooser that Android opens when a board widget is added or reconfigured (decision 0015).
// Owns the choice of board and the "hide on home screen" switch for one widget. A small native screen,
// so it works with the app closed; the board list comes from the app (WidgetStore.setBoards).

package com.benshirom.loudlines.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.graphics.Typeface
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.benshirom.loudlines.MainActivity
import com.benshirom.loudlines.R

/** Lets the person pick the board of one widget. Cancelled (no widget) when nothing is picked. */
class WidgetConfigActivity : Activity() {
    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        // Leaving without a choice must not leave an empty widget behind.
        setResult(RESULT_CANCELED, resultIntent())
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }
        setContentView(buildScreen())
    }

    /** Builds the chooser: a button per board and the "hide" box, or a message with an open-app button. */
    private fun buildScreen(): ScrollView {
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(24), dp(24), dp(24))
            setBackgroundColor(getColor(R.color.paper))
        }
        column.addView(text(getString(R.string.config_title), 20f, bold = true))
        val boards = WidgetStore.boards(this)
        if (boards.isEmpty()) {
            column.addView(text(getString(R.string.config_no_boards), 16f))
            column.addView(button(getString(R.string.config_open_app)) {
                startActivity(Intent(this, MainActivity::class.java))
                finish()
            })
        } else {
            val current = WidgetStore.boardOf(this, widgetId)
            val hide = CheckBox(this).apply {
                text = getString(R.string.config_hide)
                setTextColor(getColor(R.color.ink))
                isChecked = current != null && WidgetStore.isHidden(this@WidgetConfigActivity, current)
            }
            for (board in boards) {
                column.addView(button(if (board.id == current) "✓ ${board.name}" else board.name) {
                    choose(board.id, hide.isChecked)
                })
            }
            column.addView(hide)
            column.addView(text(getString(R.string.config_hide_note), 13f))
        }
        return ScrollView(this).apply {
            setBackgroundColor(getColor(R.color.paper))
            addView(column, MATCH_PARENT, WRAP_CONTENT)
        }
    }

    /** Saves the choice, draws the widget and closes. The app sends the widget list to the server on its next start. */
    private fun choose(board: String, hidden: Boolean) {
        WidgetStore.setBoardOf(this, widgetId, board)
        WidgetStore.setHidden(this, board, hidden)
        BoardWidget.render(this, intArrayOf(widgetId))
        setResult(RESULT_OK, resultIntent())
        finish()
    }

    /** The answer the home screen expects, naming this widget. */
    private fun resultIntent() = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)

    /** A line of ink text in the app style. */
    private fun text(value: String, sizeSp: Float, bold: Boolean = false) = TextView(this).apply {
        text = value
        setTextColor(getColor(R.color.ink))
        setTextSize(TypedValue.COMPLEX_UNIT_SP, sizeSp)
        if (bold) typeface = Typeface.DEFAULT_BOLD
        setPadding(0, dp(8), 0, dp(8))
    }

    /** A full-width button in the app style. */
    private fun button(label: String, onClick: () -> Unit) = Button(this).apply {
        text = label
        isAllCaps = false
        gravity = Gravity.CENTER
        minHeight = dp(48)
        setOnClickListener { onClick() }
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8) }
    }

    /** Density pixels to screen pixels. */
    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()
}
