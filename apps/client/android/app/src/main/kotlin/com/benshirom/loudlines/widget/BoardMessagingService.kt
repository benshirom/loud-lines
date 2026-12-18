// Spike S3: receives the silent push "a new board image is ready", downloads it and updates the widget.
// Owns the download and the rule "never replace a newer image with an older one" (widget rule 2).
// Started by Firebase even when the app is closed; no Flutter engine is needed.

package com.benshirom.loudlines.widget

import android.graphics.BitmapFactory
import android.util.Base64
import android.util.Log
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

/** Handles data-only push messages with keys: url (https or a data: PNG), seq, sentAt. */
class BoardMessagingService : FirebaseMessagingService() {

    override fun onMessageReceived(message: RemoteMessage) {
        val receivedAt = System.currentTimeMillis()
        val data = message.data
        val url = data["url"] ?: return
        val seq = data["seq"]?.toLongOrNull() ?: return
        val sentAt = data["sentAt"] ?: "?"
        if (seq <= BoardWidget.currentSeq(this)) {
            Log.i(TAG, "S3SKIP seq=$seq older than current")
            return
        }
        // Firebase gives this method about 10 s on a background thread, enough for a small image.
        val ok = download(url, BoardWidget.imageFile(this))
        if (!ok) {
            // Keep the last good image on screen (widget rule 4).
            Log.w(TAG, "S3FAIL seq=$seq download failed")
            return
        }
        BoardWidget.markShown(this, seq)
        // The eval counts a run only when a widget on screen was really updated (reviewer finding).
        val widgets = BoardWidget.renderAll(this)
        if (widgets == 0) {
            Log.w(TAG, "S3NOWIDGET seq=$seq image saved but no widget is placed")
            return
        }
        val shownAt = System.currentTimeMillis()
        Log.i(TAG, "S3WIDGET seq=$seq widgets=$widgets sentAt=$sentAt receivedAt=$receivedAt shownAt=$shownAt")
    }

    override fun onNewToken(token: String) {
        Log.i(TAG, "S3TOKEN $token")
    }

    /** Downloads to a temp file and moves it in place only if it is a valid image. */
    private fun download(url: String, target: File): Boolean {
        val temp = File(target.parentFile, "board.tmp")
        return try {
            target.parentFile?.mkdirs()
            if (url.startsWith(DATA_PREFIX)) {
                // Spike only: a tiny image sent inside the push itself (push data is limited to 4 KB).
                temp.writeBytes(Base64.decode(url.removePrefix(DATA_PREFIX), Base64.DEFAULT))
            } else {
                val connection = URL(url).openConnection() as HttpURLConnection
                connection.connectTimeout = 5000
                connection.readTimeout = 5000
                connection.inputStream.use { input ->
                    temp.outputStream().use { input.copyTo(it) }
                }
            }
            if (BitmapFactory.decodeFile(temp.path) == null) return false
            temp.renameTo(target)
        } catch (error: Exception) {
            Log.w(TAG, "download error: $error")
            false
        } finally {
            temp.delete()
        }
    }

    companion object {
        private const val TAG = "S3"
        private const val DATA_PREFIX = "data:image/png;base64,"
    }
}
