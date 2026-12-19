// Receives the silent push "a new board image is ready" (decision 0015), downloads it and redraws that board's widgets.
// Owns the push checks: a URL only on our server's host, newer images only, a size limit, one board per message.
// Started by Firebase even when the app is closed; no Flutter engine is needed.

package com.benshirom.loudlines.widget

import android.util.Log
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL

/** Handles data-only pushes with keys: board, number, seq, url, sentAt. */
class BoardMessagingService : FirebaseMessagingService() {

    override fun onMessageReceived(message: RemoteMessage) {
        val receivedAt = System.currentTimeMillis()
        val data = message.data
        val board = data["board"]
        val number = data["number"]?.toLongOrNull()
        val seq = data["seq"]?.toLongOrNull()
        val url = data["url"]
        if (board == null || !WidgetStore.isBoardId(board) || number == null || seq == null || url == null) {
            Log.w(TAG, "LLWIDGET BAD message without board, number, seq or url")
            return
        }
        // A board no widget shows (any more): nothing to download (privacy and battery).
        if (board !in WidgetStore.widgetBoards(this)) {
            Log.i(TAG, "LLWIDGET NOWIDGET board=$board seq=$seq")
            return
        }
        if (!WidgetStore.isNewer(this, board, number, seq)) {
            Log.i(TAG, "LLWIDGET SKIP board=$board number=$number seq=$seq older than current")
            return
        }
        if (!allowedUrl(url)) {
            Log.w(TAG, "LLWIDGET BADURL board=$board host not our server")
            return
        }
        // Firebase gives this method about 10 s on a background thread, enough for a ~100 KB image.
        val bytes = download(url)
        if (bytes == null || !WidgetStore.saveIfNewer(this, board, number, seq, bytes)) {
            // Keep the last good image on screen (widget rule 4).
            Log.w(TAG, "LLWIDGET FAIL board=$board seq=$seq download or decode failed")
            return
        }
        val widgets = BoardWidget.renderBoard(this, board)
        val shownAt = System.currentTimeMillis()
        // evals read this line: one per shown image, with the phone's own times.
        Log.i(
            TAG,
            "LLWIDGET SHOWN board=$board number=$number seq=$seq widgets=$widgets " +
                "sentAt=${data["sentAt"]} receivedAt=$receivedAt shownAt=$shownAt",
        )
    }

    override fun onNewToken(token: String) {
        // The app sends the new token to the server on its next start (DeviceRegistration in Dart).
        Log.i(TAG, "LLWIDGET new push token")
    }

    /** Only https on the server the app uses (http only when that server itself is http, a local stack). */
    private fun allowedUrl(url: String): Boolean {
        val server = WidgetStore.server(this) ?: return false
        return try {
            val target = URL(url)
            val ours = URL(server)
            target.host == ours.host && target.port == ours.port &&
                (target.protocol == "https" || (ours.protocol == "http" && target.protocol == "http"))
        } catch (error: Exception) {
            false
        }
    }

    /** Downloads at most [MAX_BYTES]; null on any failure. */
    private fun download(url: String): ByteArray? = try {
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = 5000
        connection.readTimeout = 5000
        connection.instanceFollowRedirects = false
        if (connection.responseCode != 200) {
            null
        } else {
            connection.inputStream.use { input ->
                val out = ByteArrayOutputStream()
                val buffer = ByteArray(16 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    out.write(buffer, 0, read)
                    if (out.size() > MAX_BYTES) return null
                }
                out.toByteArray()
            }
        }
    } catch (error: Exception) {
        Log.w(TAG, "download error: $error")
        null
    }

    companion object {
        private const val TAG = "LLWIDGET"
        private const val MAX_BYTES = 3 * 1024 * 1024
    }
}
