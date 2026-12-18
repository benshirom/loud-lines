# Google sign-in: setup steps for Ben

Code is ready (decision 0010, `apps/client/lib/account/native_sign_in.dart`). Only Ben can do steps 1-3
(his Google account). Never paste the client secret in chat; put it where step 4 says.

1. Google Cloud console, project behind Firebase "loud-lines-app" -> APIs & Services -> OAuth consent screen:
   External, app name "Loud Lines", support email, scopes: email, profile, openid. Testing mode is fine for now.
2. Credentials -> Create OAuth client ID, three times:
   - **Web application**: authorized redirect URI `https://lryqzlblhmaixhgjjmyd.supabase.co/auth/v1/callback`.
     Keep its client ID and client secret.
   - **Android**: package `com.benshirom.loudlines`, SHA-1 of this PC's debug key
     `F0:1F:7A:87:B6:9F:1D:04:E9:C5:F8:E4:5D:FC:42:8E:2A:1A:D8:CE`
     (from `%USERPROFILE%\.android\debug.keystore`; builds made on another machine or in CI have another SHA-1).
     The release key's SHA-1 is added when the release keystore exists (Phase 7/8).
   - **iOS** (can wait for Phase 7): bundle `com.benshirom.loudlines`.
3. Supabase dashboard -> Authentication -> Sign In / Providers -> Google: enable; Client IDs = web client ID first,
   then the Android (and iOS) client IDs, comma separated; Client Secret = the web client's secret.
4. Tell Claude "the Google clients exist". Claude then:
   - turns on the `google_sign_in` row in `public.feature_flags` (a new migration);
   - builds the app with `--dart-define=LL_GOOGLE_WEB_CLIENT_ID=<web client id>` (an ID, not a secret);
   - runs GUEST-1 for Google on Ben's phone: guest draws, "Continue with Google", same user id, board kept.
