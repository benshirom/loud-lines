# 0009: Visual direction A, "sign painter"

Date: 2026-12-18. Status: accepted. Ben chose A from the three directions on the canvas
(https://claude.ai/artifact/8ZpqZR1sq8nAm21ZRoi81z).

## Decision
- **Inks** (`lib/design/tokens.dart`): paper `#F2EBDD`, black `#141414`, red `#E63B2E`, blue `#1F4FD8`,
  white only for text on blue. Flat: no gradients, no shadows, no glass, no rounded card rows.
- **Type** (`lib/design/type.dart`): Karantina (display, tall condensed sign letters) and Rubik (text).
  Both have Hebrew and Latin. Invite codes use Rubik, because Karantina's 7, 2, Q and M are easy to misread.
- **Fonts and licenses**: downloaded with Ben's approval (2026-12-18) from github.com/google/fonts:
  `Karantina-Regular.ttf`, `Karantina-Bold.ttf`, `Rubik[wght].ttf` (saved as `Rubik-wght.ttf`).
  Both are SIL Open Font License 1.1, which allows bundling in an app, including a paid one.
  The OFL texts ship in `assets/fonts/` and are added to the app's license list in `main.dart`.
- **Own components** (`lib/design/components.dart`): `Pressable` (48 px target, keyboard focus, Enter and Space,
  screen reader label and tap), `PenSwatch`, `ToolButton`, `SignTag`, `PresenceDots`, `ActionBar`, `SignPanel`.
  Icons are own paths (`lib/design/icons.dart`); undo mirrors in Hebrew. No Material, no icon font.
- **Motion** (`Motion` in tokens): 120 ms for small changes, 220 ms for pages, no bounce.
  With reduced motion, pages appear without sliding and a friend's line lands at once instead of playing in.
- **Line personalities** (`lib/line/line_style.dart`): brush (thick, thins when fast, tapers out),
  fine liner (thin, even, steady), marker (medium, even, some hand shake). People get them in join order.
  A friend's line plays in at the speed it was drawn, with an ink drop at the tip and a "X is drawing" tag.
  In Hebrew the tag is "הקו של X", so it needs no gender.
- **Board space**: the board is 1 wide and 1.6 tall, in board widths on both axes, so lines never stretch.
  It is centered with a painted black edge where there is room; a touch outside it does not draw,
  and a finger that leaves it draws along the edge (`BoardFrame`). Phase 4 sync uses the same space.
- **Own controls, not a stock sketch app**: pens show a short stroke of the person's own line in that color;
  the eraser is a block eraser; the menu is a painted sign tab ("עוד" / "More"), not a hamburger icon.
- **Launch**: Android and iOS launch screens are paper, not white; Android has an adaptive icon
  (paper background, line art foreground).
- **App icon**: drawn by the app's own line code (`tool/make_icons_test.dart`): a red brush arch and an
  open blue loop on paper, inside the middle 66% so launcher masks cut nothing.

## Changes after Ben's phone check (Galaxy S25 Ultra, 2026-12-18)
- Brush thinner and less tied to speed: size 16 -> 12, thinning 0.65 -> 0.35. Ben: a normal-speed line was too thick.
- S Pen: the width now follows the pen's real pressure (`penThinning` 0.7), not its speed.
  Ben: the pen drew thick lines even when fast. Finger and mouse still use speed.
- Two erasers: "erase part of a line" (only what the eraser passes over; the rest stays as pieces) and
  "erase whole line". One erase gesture is one undo step.
- The board edge is drawn only where the gap to the header or tool bar is over 16 px (it looked like a double line).

## Checks
- `test/rtl1_a11y1_test.dart`: RTL-1 and A11Y-1 for the four Phase 2 screens, in both languages,
  at 4 window sizes and text scale 1.0, 1.3 and 2.0; Flutter's tap target (48 and 44), label and
  text contrast guidelines; WCAG pairs for every text color pair.
- The touch check was proven able to fail: with the target set to 30 px it fails on every control.
  That test first found that the controls had no tap action for screen readers (fixed, see ATTEMPTS.md).
- `test/board_test.dart`: board bounds, erase and undo, reduced motion, the friend's tag mid play-in
  (2 languages x text 1.0 and 2.0 x 412 and 170 px), undo icon mirroring, menu closing.
- Tests load the real Karantina and Rubik files (`test/flutter_test_config.dart`).

## Open
- iOS rejects an alpha channel in the 1024 px store icon. The generated PNGs have one. Fix before Phase 7.
- Phase 2 only, remove or hide in Phase 4: the fake friend, the demo menu items ("Omer draws again",
  "Empty board") and the line lab. The line lab is a tuning tool, not a shipped screen.
- The app has no licenses screen yet; the OFL texts ship as assets. Add an about/licenses page by Phase 8.
- Hebrew sign texts "פשוט לצייר" and "תביאו מישהו לצייר": Ben decided to keep them (2026-12-18).
- Finished lines are painted as vector paths here. Phase 4 uses the baked layer from decision 0003.

## Change (2026-12-18, Ben, before merging Phase 3)
Ben saw that on the board every pen drew with the brush; only the line lab showed the three styles.
Decision: the line style is picked apart from the color. A word switch in the tool bar ("מכחול" / "עט דק" / "טוש")
cycles the style; the three pens set only the color and show their sample in the chosen style. The chosen style is
the person's recognizable line in every color. Lines already drawn keep their style. Saving the choice on the
server (profile) comes with real boards in Phase 4. Evidence: docs/evidence/phase-3/win-board*.png, test/board_test.dart.
