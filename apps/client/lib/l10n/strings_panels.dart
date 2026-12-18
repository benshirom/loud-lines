// Texts of the text panel and the photo panel on the board.
// Owns wording only; the panels pick them with Strings.of(context).
// Used by text_panel.dart and photo_panel.dart.

import 'strings.dart';

extension PanelStrings on Strings {
  bool get _he => language == AppLanguage.he;

  String get textPanelTitle => _he ? 'הוספת טקסט' : 'Add text';
  String get textFieldLabel => _he ? 'טקסט' : 'Text';
  String get textSmall => _he ? 'קטן' : 'Small';
  String get textLarge => _he ? 'גדול' : 'Large';
  String get textPut => _he ? 'לשים על הלוח' : 'Put on the board';
  String get textEmptyHint => _he ? 'כתבו משהו קודם' : 'Write something first';
  String get panelCancel => _he ? 'ביטול' : 'Cancel';

  String get photoPanelTitle => _he ? 'הוספת תמונה' : 'Add a photo';
  String get photoTake => _he ? 'צילום' : 'Take a photo';
  String get photoPick => _he ? 'בחירת תמונה' : 'Pick a photo';
  String get photoPutting =>
      _he ? 'שמים את התמונה על הלוח...' : 'Putting it on the board...';
  String get photoOpenFailed =>
      _he ? 'לא הצלחנו לפתוח את התמונות' : 'Could not open the photos.';
}
