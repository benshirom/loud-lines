# 0005: Android widget updated by a silent FCM push, handled in Kotlin

Date: 2026-12-18. Status: accepted for the spike; confirm at Gate A.

## Decision
- The widget is a native Android `AppWidgetProvider` (`apps/client/android/.../widget/`).
- A **data-only** Firebase Cloud Messaging push says "a new board image is ready". A Kotlin
  `FirebaseMessagingService` handles it without starting Flutter: it fetches the image, keeps it only
  if it is complete and newer than the current one (widget rules 2 and 4), and redraws the widget.
- Normal push priority (plan section 4).
- Firebase settings come from `google-services.json` outside the repo, read by Gradle into resources.
  No Google Services plugin. Without the file the app still builds (CI) but has no push.

Firebase project `loud-lines-app`, Android app registered 2026-12-18 with Ben's OK.
Service account key for sending: `C:\dev\secrets\firebase-admin.json`, created by Ben in the console.

## Measured (spike S3, 2026-12-18, Ben's S25 Ultra, screen on, USB connected, Wi-Fi)
`evals/widget1_s3.mjs`: for each run, press Home and let the system kill the app (`am kill`, which is like a
user leaving the app, not force-stop). Then send one push and wait for the phone to log that the widget shows it.
Phone and PC clocks are compared over adb before each run.

| Runs | App closed | Widget updated within 60 s | p50 | Max |
|---|---|---|---|---|
| 20 | 20 of 20 | **20 of 20** | 430 ms | 493 ms |

**WIDGET-1 passes** (needs 19 of 20). Evidence: `docs/evidence/phase-1/s3-widget1-normal-*.json`,
`s3-widget-home.png`.

## What this did not test (honest limits)
- **Image download.** The spike puts a tiny PNG inside the push (limit 4 KB), so no storage was needed.
  The real path downloads from a private bucket; that adds a few hundred ms (not measured).
- **The full chain.** The 20 s drawing pause, image export and upload come before the push. With them,
  the expected total is about 20 to 25 s, still under 60 s, but not measured.
- **Phone asleep on battery.** While charging over USB, Android does not enter Doze. A sleeping phone may
  delay normal-priority pushes (plan section 4). WIDGET-1 covers "awake and online" only.
- **Samsung app sleeping.** Samsung can put rarely used apps to sleep, which blocks their pushes. Check in
  Phase 5 and tell users how to exclude the app if needed.
- Real users swipe the app away from recent apps; `am kill` was used instead (same effect: process gone,
  app not stopped). A force-stopped app gets no pushes at all; that is Android's rule.
- The push token was read from logcat. The real app stores it in the `devices` table.

## Reviewer fix (2026-12-18, after the 20 runs)
The service logged "shown" even when no widget was on the home screen, so the eval could pass without a widget.
Now `renderAll` returns how many widgets it updated, and `S3WIDGET` is logged only when that is above 0
(otherwise `S3NOWIDGET`). The 20 runs above were made with the widget placed (`s3-widget-home.png`, taken just
before), so the result stands, but **the fixed code has not been re-run on the phone yet** (it builds; not verified).
