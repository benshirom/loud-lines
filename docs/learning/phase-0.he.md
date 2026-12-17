# שלב 0: מה למדנו על Flutter

## אפליקציה בלי Material
- ב־Flutter 3.50 החבילה `material.dart` סומנה כמיושנת ועברה לחבילה נפרדת (`material_ui`).
- אנחנו לא צריכים אותה בכלל: Loud Lines יקבל שפה חזותית משלו בשלב 2.
- לכן [main.dart](../../apps/client/lib/main.dart) משתמש רק ב־`package:flutter/widgets.dart`.
- `WidgetsApp` הוא הבסיס ש־`MaterialApp` בנוי מעליו. הוא דורש `pageRouteBuilder`, כי אין לו מעברי מסך מובנים.

## בדיקת widget ראשונה
- [widget_test.dart](../../apps/client/test/widget_test.dart) בונה את האפליקציה בזיכרון (`pumpWidget`) ומחפש widget לפי `Key`.
- חיפוש לפי `Key` יציב יותר מחיפוש לפי טקסט, כי הטקסט ישתנה כשנוסיף עברית.

## שלושה מזהים, מקום אחד
- `flutter create --org com.benshirom --project-name loudlines` נותן את `com.benshirom.loudlines`
  גם ב־Android (`applicationId`), גם ב־iOS (`PRODUCT_BUNDLE_IDENTIFIER`).
- המזהה הזה לא ישתנה אחרי פרסום בחנויות.

## Windows
- שם החלון מוגדר בקוד C++ ב־[main.cpp](../../apps/client/windows/runner/main.cpp), לא ב־Dart.
