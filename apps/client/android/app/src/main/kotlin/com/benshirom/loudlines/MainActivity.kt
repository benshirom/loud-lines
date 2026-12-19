// The Android activity that hosts the Flutter app.
// Owns the native side of the "loudlines/widget" channel (decision 0015): push token, my own widget image,
// widget boards, board list, sign-out, and "open this board" when a widget is tapped (widget rule 5).
// Started by the launcher and by a tap on a board widget.

package com.benshirom.loudlines

import android.content.Intent
import android.os.Bundle
import com.benshirom.loudlines.widget.BoardEntry
import com.benshirom.loudlines.widget.BoardWidget
import com.benshirom.loudlines.widget.WidgetStore
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

/** Hosts Flutter and answers the widget channel. */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private val background = Executors.newSingleThreadExecutor()

    /** A board a widget asked to open before Dart asked for it (cold start from a widget tap). */
    private var pendingBoard: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        pendingBoard = boardFrom(intent)
        super.onCreate(savedInstanceState)
        BoardWidget.renderAll(this)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "loudlines/widget").apply {
            setMethodCallHandler { call, result -> handle(call, result) }
        }
    }

    /** A widget tap while the app is already open: tell Dart now. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val board = boardFrom(intent) ?: return
        channel?.invokeMethod("openBoard", board)
    }

    override fun onDestroy() {
        background.shutdown()
        super.onDestroy()
    }

    /** The board a widget tap asked to open, if the intent carries a valid one. */
    private fun boardFrom(intent: Intent?): String? =
        intent?.getStringExtra(BoardWidget.EXTRA_BOARD)?.takeIf { WidgetStore.isBoardId(it) }

    /** Answers one "loudlines/widget" call from Dart. */
    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pushToken" -> pushToken(result)
            "showImage" -> showImage(call, result)
            "widgetBoards" -> result.success(WidgetStore.widgetBoards(this))
            "setBoards" -> {
                val list = call.argument<List<Map<String, String>>>("boards").orEmpty()
                WidgetStore.setBoards(this, list.mapNotNull { m ->
                    val id = m["id"] ?: return@mapNotNull null
                    BoardEntry(id, m["name"] ?: "")
                })
                BoardWidget.renderAll(this)
                result.success(null)
            }
            "setServer" -> {
                call.argument<String>("url")?.let { WidgetStore.setServer(this, it) }
                result.success(null)
            }
            "clearAll" -> {
                WidgetStore.clearAll(this)
                BoardWidget.renderAll(this)
                result.success(null)
            }
            "takeOpenRequest" -> {
                result.success(pendingBoard)
                pendingBoard = null
            }
            else -> result.notImplemented()
        }
    }

    /** The FCM token, or null in builds without Firebase (CI has no google-services.json). */
    private fun pushToken(result: MethodChannel.Result) {
        if (FirebaseApp.getApps(this).isEmpty()) {
            result.success(null)
            return
        }
        FirebaseMessaging.getInstance().token.addOnCompleteListener { task ->
            result.success(if (task.isSuccessful) task.result else null)
        }
    }

    /** My own new image: kept if newer and if it is one of my boards; decoded off the main thread. */
    private fun showImage(call: MethodCall, result: MethodChannel.Result) {
        val board = call.argument<String>("board")
        val number = call.argument<Number>("number")?.toLong()
        val seq = call.argument<Number>("seq")?.toLong()
        val png = call.argument<ByteArray>("png")
        if (board == null || !WidgetStore.isBoardId(board) || number == null || seq == null || png == null) {
            result.error("bad_args", "board, number, seq and png are needed", null)
            return
        }
        // Kept for every board of mine, so a widget added later shows the drawing at once.
        if (board !in WidgetStore.widgetBoards(this) && WidgetStore.boards(this).none { it.id == board }) {
            result.success(false)
            return
        }
        background.execute {
            val kept = WidgetStore.saveIfNewer(this, board, number, seq, png)
            runOnUiThread {
                if (kept) BoardWidget.renderBoard(this, board)
                result.success(kept)
            }
        }
    }
}
