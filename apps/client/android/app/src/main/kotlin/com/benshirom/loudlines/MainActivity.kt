// The Android activity that hosts the Flutter app.
// Owns Android-only start-up work: for spike S3 it logs the push token and refreshes the widget.
// Started by the launcher and by a tap on the widget.

package com.benshirom.loudlines

import android.os.Bundle
import android.util.Log
import com.benshirom.loudlines.widget.BoardWidget
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.embedding.android.FlutterActivity

/** Hosts Flutter; adds the S3 push token log on start. */
class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        BoardWidget.renderAll(this)
        // Builds without google-services.json (CI) have no Firebase: skip push.
        if (FirebaseApp.getApps(this).isEmpty()) {
            Log.w("S3", "Firebase not configured: no push")
            return
        }
        // The token is the address of this device for pushes. Spike only: read from logcat
        // on this PC. The real app stores it in the devices table (plan section 5).
        FirebaseMessaging.getInstance().token.addOnSuccessListener { token ->
            Log.i("S3", "S3TOKEN $token")
        }
    }
}
