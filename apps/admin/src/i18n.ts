// Texts of the admin site in Hebrew and English, and the current language.
// Owns every visible word; pages call t("key"). Used by all screens. Hebrew is the default (right to left).

export type Lang = "he" | "en";

const TEXTS = {
  site_name: { he: "Loud Lines · ניהול", en: "Loud Lines · admin" },
  switch_lang: { he: "English", en: "עברית" },
  sign_out: { he: "יציאה", en: "Sign out" },
  loading: { he: "טוען…", en: "Loading…" },
  saved: { he: "נשמר.", en: "Saved." },
  cancel: { he: "ביטול", en: "Cancel" },
  confirm: { he: "אישור", en: "Confirm" },
  reason: { he: "סיבה (נשמרת ביומן)", en: "Reason (kept in the log)" },
  none: { he: "אין", en: "None" },
  yes: { he: "כן", en: "Yes" },
  no: { he: "לא", en: "No" },

  // Sign-in
  signin_title: { he: "כניסת מנהל", en: "Admin sign-in" },
  email: { he: "מייל", en: "Email" },
  send_code: { he: "שליחת קוד", en: "Send code" },
  code_sent: { he: "שלחנו קוד למייל. הוא תקף לכמה דקות.", en: "We emailed you a code. It works for a few minutes." },
  email_code: { he: "הקוד מהמייל", en: "Code from the email" },
  next: { he: "המשך", en: "Continue" },
  step_two_title: { he: "שלב שני", en: "Second step" },
  app_code: { he: "הקוד מאפליקציית האימות", en: "Code from the authenticator app" },
  enroll_title: { he: "חיבור אפליקציית אימות", en: "Connect an authenticator app" },
  enroll_help: {
    he: "סרוק את הקוד באפליקציית אימות (למשל Google Authenticator), ואז הקלד את 6 הספרות שהיא מראה.",
    en: "Scan this with an authenticator app (for example Google Authenticator), then type the 6 digits it shows.",
  },
  enroll_secret: { he: "או הקלד את המפתח הזה באפליקציה:", en: "Or type this key into the app:" },
  not_admin: {
    he: "החשבון הזה אינו חשבון מנהל. יצאנו ממנו.",
    en: "This account is not an admin account. You are signed out.",
  },

  // Navigation
  nav_users: { he: "משתמשים", en: "Users" },
  nav_plans: { he: "תוכניות", en: "Plans" },
  nav_reports: { he: "דיווחים", en: "Reports" },
  nav_support: { he: "תמיכה", en: "Support" },
  nav_system: { he: "מערכת", en: "System" },
  nav_audit: { he: "יומן", en: "Log" },

  // Users
  users_search: { he: "חיפוש לפי מייל, שם או מזהה", en: "Search by email, name or id" },
  search: { he: "חיפוש", en: "Search" },
  col_name: { he: "שם", en: "Name" },
  col_email: { he: "מייל", en: "Email" },
  col_kind: { he: "סוג", en: "Kind" },
  col_plan: { he: "תוכנית", en: "Plan" },
  col_boards: { he: "לוחות", en: "Boards" },
  col_created: { he: "נוצר", en: "Created" },
  col_last_seen: { he: "נכנס לאחרונה", en: "Last sign-in" },
  col_joined: { he: "הצטרף", en: "Joined" },
  col_reason: { he: "סיבה", en: "Reason" },
  guest: { he: "אורח", en: "Guest" },
  account: { he: "חשבון", en: "Account" },
  blocked: { he: "חסום", en: "Blocked" },
  no_results: { he: "לא נמצא אף אחד.", en: "Nobody found." },
  user_boards: { he: "לוחות", en: "Boards" },
  user_devices: { he: "מכשירים", en: "Devices" },
  owner: { he: "בעלים", en: "Owner" },
  member: { he: "חבר", en: "Member" },
  view_only: { he: "קריאה בלבד", en: "View only" },
  members: { he: "אנשים", en: "People" },
  widgets: { he: "ווידג'טים", en: "Widgets" },
  open_tickets: { he: "פניות פתוחות", en: "Open tickets" },
  reports_against: { he: "דיווחים עליו", en: "Reports about them" },
  block_user: { he: "חסימת משתמש", en: "Block user" },
  unblock_user: { he: "ביטול חסימה", en: "Unblock" },
  set_plan: { he: "שינוי תוכנית", en: "Change plan" },
  plan_kind: { he: "סוג", en: "Kind" },
  kind_set: { he: "קבועה", en: "Ongoing" },
  kind_gift: { he: "מתנה", en: "Gift" },
  kind_trial: { he: "ניסיון", en: "Trial" },
  ends_at: { he: "תאריך סיום", en: "End date" },
  delete_user: { he: "מחיקת חשבון לפי בקשה", en: "Delete account on request" },
  delete_warning: {
    he: "המחיקה סופית. לוחות שלו עוברים לחבר הוותיק ביותר. אם זה אדם אמיתי – זה שער D: צריך אישור של בן קודם.",
    en: "Deleting is final. Their boards go to the longest-standing member. For a real person this is Gate D: Ben approves first.",
  },
  confirm_email: { he: "הקלד את המייל של החשבון לאישור", en: "Type the account's email to confirm" },
  guest_no_delete: { he: "לאורח אין מייל, אי אפשר למחוק מכאן.", en: "A guest has no email and cannot be deleted here." },

  // Shared list words
  col_date: { he: "תאריך", en: "Date" },
  col_status: { he: "מצב", en: "Status" },
  col_note: { he: "הערה", en: "Note" },
  col_board: { he: "לוח", en: "Board" },
  col_page: { he: "עמוד", en: "Page" },
  filter: { he: "הצגה", en: "Show" },
  status_open: { he: "פתוח", en: "Open" },
  status_dismissed: { he: "נדחה", en: "Dismissed" },
  status_actioned: { he: "טופל", en: "Actioned" },
  status_closed: { he: "סגור", en: "Closed" },
  status_all: { he: "הכול", en: "All" },
  remove: { he: "הסרה", en: "Remove" },
  older: { he: "ישנים יותר", en: "Older" },
  change: { he: "שינוי", en: "Change" },

  // Plans
  edit_limits: { he: "עריכת מגבלות", en: "Edit limits" },
  total_cap: { he: "תקרה כוללת של לוחות", en: "Total board cap" },
  board_kind: { he: "סוג לוח", en: "Board kind" },
  max_boards: { he: "לוחות", en: "Boards" },
  max_members: { he: "אנשים בלוח", en: "People per board" },
  add_kind: { he: "הוספת סוג", en: "Add kind" },
  active_users: { he: "משתמשים פעילים בתוכנית", en: "Users on this plan" },
  plan_default: { he: "ברירת המחדל: כל מי שלא שויך לתוכנית אחרת", en: "The default: everyone not given another plan" },
  limits_note: {
    he: "מגבלת אנשים חלה על לוחות שייפתחו מעכשיו. לוח קיים שומר את המגבלה שהייתה כשנפתח.",
    en: "People limits apply to boards made from now on. An existing board keeps the limit it was made with.",
  },

  // Reports
  col_reporter: { he: "מדווח", en: "Reporter" },
  col_reported: { he: "על מי", en: "About" },
  open_board: { he: "פתיחת הלוח", en: "Open board" },
  open_board_rule: {
    he: "הלוח נפתח רק בגלל הדיווח, והפתיחה נרשמת ביומן עם הסיבה.",
    en: "The board opens only because of the report, and the opening is logged with the reason.",
  },
  pages_list: { he: "עמודים", en: "Pages" },
  lines_count: { he: "קווים", en: "lines" },
  cleared: { he: "נוקה", en: "Cleared" },
  live_page: { he: "עמוד חי", en: "Live page" },
  close_dismissed: { he: "סגירה: אין בעיה", en: "Close: no problem" },
  close_actioned: { he: "סגירה: טופל", en: "Close: actioned" },
  block_board: { he: "חסימת הלוח", en: "Block board" },
  unblock_board: { he: "ביטול חסימת הלוח", en: "Unblock board" },
  photo_of_page: { he: "תמונה מהלוח", en: "Photo on the board" },

  // Support
  ticket_body: { he: "הפנייה", en: "Message" },
  device: { he: "מכשיר ואפליקציה", en: "Device and app" },
  show_user: { he: "פתיחת המשתמש", en: "Open user" },
  close_ticket: { he: "סגירת פנייה", en: "Close ticket" },

  // Log
  col_admin: { he: "מנהל", en: "Admin" },
  col_action: { he: "פעולה", en: "Action" },
  col_target: { he: "על מה", en: "Target" },
  col_details: { he: "פרטים", en: "Details" },

  // System
  sys_people: { he: "אנשים", en: "People" },
  sys_guests: { he: "אורחים", en: "Guests" },
  sys_new_7d: { he: "חדשים ב-7 ימים", en: "New in 7 days" },
  sys_signed_in_7d: { he: "נכנסו ב-7 ימים", en: "Signed in, 7 days" },
  sys_boards: { he: "לוחות", en: "Boards" },
  sys_drawn_7d: { he: "ציירו עליהם ב-7 ימים", en: "Drawn on, 7 days" },
  sys_drawing_by_day: { he: "ציור לפי יום (14 ימים)", en: "Drawing per day (14 days)" },
  sys_operations: { he: "פעולות", en: "Actions" },
  sys_people_drawing: { he: "מציירים", en: "People drawing" },
  sys_realtime: { he: "הודעות חיות מול המכסה", en: "Live messages against the quota" },
  sys_minutes: { he: "דקות ציור ב-30 ימים", en: "Drawing minutes, 30 days" },
  sys_messages_upper: { he: "הודעות ב-30 ימים (הערכה עליונה)", en: "Messages in 30 days (upper estimate)" },
  sys_quota: { he: "מכסה לחודש", en: "Quota per month" },
  sys_share: { he: "חלק מהמכסה", en: "Share of quota" },
  sys_cost_upper: { he: "עלות מעל המכסה (הערכה עליונה, דולר)", en: "Cost above quota (upper estimate, USD)" },
  sys_estimate_note: {
    he: "הערכה מהטבלאות שלנו: דקות ציור × תקציב המנות לדקה × מספר האנשים בלוח, כאילו כולם היו מחוברים. המספר האמיתי בדף Usage של Supabase.",
    en: "Estimated from our own tables: drawing minutes × the batch budget per minute × people on the board, as if everyone was online. The real number is on Supabase's Usage page.",
  },
  sys_devices: { he: "מכשירים עם ווידג'ט", en: "Devices with widgets" },
  sys_open: { he: "עבודה פתוחה", en: "Open work" },
  sys_flags: { he: "מתגים", en: "Switches" },
  sys_on: { he: "פועל", en: "On" },
  sys_off: { he: "כבוי", en: "Off" },
  sys_turn_on: { he: "הדלקה", en: "Turn on" },
  sys_turn_off: { he: "כיבוי", en: "Turn off" },
  sys_min_versions: { he: "גרסה מינימלית", en: "Minimum app version" },
  sys_settings: { he: "הגדרות להשוואה", en: "Comparison settings" },
  sys_errors: { he: "שגיאות", en: "Errors" },
  sys_errors_note: {
    he: "שגיאות האפליקציה נאספות ב-Sentry. פתחו את פרויקט Loud Lines שם.",
    en: "App errors are collected in Sentry. Open the Loud Lines project there.",
  },
  new_value: { he: "ערך חדש", en: "New value" },
  version: { he: "גרסה (למשל 1.2.0)", en: "Version (for example 1.2.0)" },

  // Errors from the server (by code)
  err_report_not_open: { he: "הדיווח כבר סגור.", en: "The report is already closed." },
  err_ticket_not_open: { he: "הפנייה כבר סגורה.", en: "The ticket is already closed." },
  err_unknown_plan: { he: "התוכנית לא קיימת.", en: "Unknown plan." },
  err_bad_limits: { he: "המגבלות לא תקינות.", en: "The limits are not valid." },
  err_unknown_board: { he: "הלוח לא נמצא.", en: "Board not found." },
  err_unknown_page: { he: "העמוד לא נמצא.", en: "Page not found." },
  err_bad_outcome: { he: "סוג הסגירה לא תקין.", en: "Bad closing type." },
  err_unknown_setting: { he: "ההגדרה לא קיימת.", en: "Unknown setting." },
  err_unknown_flag: { he: "המתג לא קיים.", en: "Unknown switch." },
  err_unknown_platform: { he: "הפלטפורמה לא מוכרת.", en: "Unknown platform." },
  err_not_admin: { he: "אין הרשאת מנהל, או שהשלב השני חסר. היכנס מחדש.", en: "No admin rights, or the second step is missing. Sign in again." },
  err_reason_needed: { he: "צריך לכתוב סיבה.", en: "Please write a reason." },
  err_unknown_user: { he: "המשתמש לא נמצא.", en: "User not found." },
  err_already_blocked: { he: "כבר חסום.", en: "Already blocked." },
  err_not_blocked: { he: "לא חסום.", en: "Not blocked." },
  err_cannot_block_self: { he: "אי אפשר לחסום את עצמך.", en: "You cannot block yourself." },
  err_bad_end_date: { he: "תאריך הסיום לא מתאים: למתנה ולניסיון צריך תאריך בעתיד (עד שנתיים).", en: "Bad end date: a gift or trial needs a future date (up to two years)." },
  err_email_does_not_match: { he: "המייל לא תואם לחשבון.", en: "The email does not match the account." },
  err_cannot_delete_admin: { he: "אי אפשר למחוק חשבון מנהל מכאן.", en: "An admin account cannot be deleted here." },
  err_no_report_or_consent: { he: "אפשר לפתוח לוח רק כשיש עליו דיווח פתוח או הסכמה של חבר.", en: "A board opens only with an open report or a member's consent." },
  err_sign_in_not_changed: {
    he: "החסימה נשמרה, אבל חסימת הכניסה לא עודכנה. לחץ שוב כדי להשלים.",
    en: "The block is saved, but the sign-in ban did not change. Press again to finish.",
  },
  err_network: { he: "אין חיבור לשרת. בדוק את החיבור ונסה שוב.", en: "Cannot reach the server. Check the connection and try again." },
  err_generic: { he: "משהו השתבש:", en: "Something went wrong:" },
} as const satisfies Record<string, { he: string; en: string }>;

export type TextKey = keyof typeof TEXTS;
export const textKeys = Object.keys(TEXTS) as TextKey[];
export const allTexts: Record<string, { he: string; en: string }> = TEXTS;

let lang: Lang = (localStorage.getItem("ll-admin-lang") as Lang) === "en" ? "en" : "he";

/** The current language. */
export function currentLang(): Lang {
  return lang;
}

/** Sets the language, remembers it, and turns the page right to left for Hebrew. */
export function setLang(next: Lang) {
  lang = next;
  localStorage.setItem("ll-admin-lang", next);
  document.documentElement.lang = next;
  document.documentElement.dir = next === "he" ? "rtl" : "ltr";
}

/** The text for a key in the current language. */
export function t(key: TextKey): string {
  return TEXTS[key][lang];
}

/** The text for a server error code, or a general message that includes the code. */
export function errorText(code: string): string {
  const key = `err_${code}` as TextKey;
  if (key in TEXTS) return t(key);
  return `${t("err_generic")} ${code}`;
}

/** A date and time in the current language, or a dash. */
export function when(value: string | null | undefined): string {
  if (!value) return "–";
  return new Date(value).toLocaleString(lang === "he" ? "he-IL" : "en-GB", { dateStyle: "medium", timeStyle: "short" });
}

setLang(lang);
