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

  // Errors from the server (by code)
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
