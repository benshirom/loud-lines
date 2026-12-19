// The account page: link an email to a guest, move boards, export data, sign out, delete.
// Owns the page flow and the short human error messages; all server calls stay in AccountService.
// Used by app.dart, opened from the board menu. Welcome screen reuses its error text and buttons.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:supabase/supabase.dart';

import '../app_version.dart';
import '../account/account_service.dart';
import '../design/components.dart';
import '../design/icons.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import '../platform/file_export.dart';

/// One short message for a failed account call. Never shows the raw error text.
/// [codeStep] is true when the person was typing an emailed code.
String accountErrorText(
  Strings strings,
  Object error, {
  required bool codeStep,
}) {
  if (error is AuthRetryableFetchException ||
      error is SocketException ||
      error is TimeoutException) {
    return strings.errNetwork;
  }
  if (error is AuthException) {
    final code = error.code ?? '';
    if (code == 'otp_disabled' || code == 'user_not_found') {
      return strings.errNoAccount;
    }
    if (code == 'otp_expired' || code == 'invalid_credentials') {
      return strings.errBadCode;
    }
    return codeStep ? strings.errBadCode : strings.errGeneric;
  }
  return strings.errGeneric;
}

/// A quiet text button: underlined text, or a framed box when [boxed].
class PlainTextButton extends StatelessWidget {
  const PlainTextButton({
    super.key,
    required this.text,
    required this.onTap,
    this.boxed = false,
    this.semanticLabel,
  });

  final String text;
  final VoidCallback onTap;
  final bool boxed;

  /// What a screen reader says, when [text] alone is not clear (for example "Unblock Omer").
  final String? semanticLabel;

  /// Builds the button inside a full touch target.
  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      textAlign: boxed ? TextAlign.center : null,
      style: TextStyles.body.copyWith(
        fontWeight: FontWeight.w700,
        decoration: boxed ? null : TextDecoration.underline,
      ),
    );
    return Align(
      alignment: boxed
          ? AlignmentDirectional.center
          : AlignmentDirectional.centerStart,
      child: Pressable(
        label: semanticLabel ?? text,
        onTap: onTap,
        child: boxed
            ? Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.l,
                  vertical: Space.s,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: Ink.black, width: Sizes.border),
                ),
                child: label,
              )
            : Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.s),
                child: label,
              ),
      ),
    );
  }
}

/// Which part of the page is showing.
enum _Step { form, linkCode, moveOffer, moveCode }

/// Which confirm question is open.
enum _Confirm { none, signOut, delete }

/// The account page on paper.
class AccountScreen extends StatefulWidget {
  const AccountScreen({
    super.key,
    required this.accounts,
    required this.flags,
    required this.onClose,
    required this.onSignedOut,
    this.email,
    this.exportFile = exportJsonFile,
  });

  final AccountService accounts;

  /// Server feature switches, for example "google_sign_in".
  final Map<String, bool> flags;
  final VoidCallback onClose;
  final VoidCallback onSignedOut;

  /// The account's email, when the caller knows it.
  final String? email;

  /// Writes the export file; replaced in tests.
  final ExportFile exportFile;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

/// Holds the fields, the current step, and the busy and message state.
class _AccountScreenState extends State<AccountScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  _Step _step = _Step.form;
  _Confirm _confirm = _Confirm.none;
  PendingMove? _move;
  bool _busy = false;
  bool _linked = false;
  String? _error;
  String? _notice;

  /// The support message box: open or not, its text, and the line under it after sending.
  bool _supportOpen = false;
  final TextEditingController _supportText = TextEditingController();
  String? _supportLine;

  /// The people the user blocked: null until the list is opened.
  List<BlockedPerson>? _blocked;
  String? _blockedLine;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _supportText.dispose();
    super.dispose();
  }

  /// A move started but the boards have not moved yet (for example the network failed
  /// right after the account sign-in). The page then offers to try again.
  PendingMove? get _unfinishedMove => _move ?? widget.accounts.pendingMove;

  bool get _isGuest =>
      (widget.accounts.state == AccountState.guest ||
          _unfinishedMove != null) &&
      !_linked;

  /// True when the account is signed in but the guest's boards still have to move.
  bool get _mustRetryMove =>
      _unfinishedMove != null && widget.accounts.state == AccountState.account;

  /// Runs one account call: ignores taps while busy and turns errors into a short message.
  Future<void> _run(
    Future<void> Function() action, {
    bool codeStep = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final strings = Strings.of(context);
    try {
      await action();
    } on SignInCancelled {
      // The person closed the sign-in sheet: not an error.
    } catch (e) {
      if (mounted) {
        _error = accountErrorText(strings, e, codeStep: codeStep);
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Asks to link the typed email to this guest.
  Future<void> _linkEmail() async {
    final strings = Strings.of(context);
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _error = strings.emailNeeded);
      return;
    }
    await _run(() async {
      final result = await widget.accounts.linkEmail(email);
      _code.clear();
      _step = result == LinkEmailResult.codeSent
          ? _Step.linkCode
          : _Step.moveOffer;
    });
  }

  /// Confirms the linking code and shows the account view.
  Future<void> _confirmLink() async {
    final strings = Strings.of(context);
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = strings.codeNeeded);
      return;
    }
    await _run(() async {
      await widget.accounts.confirmLinkCode(_email.text.trim(), code);
      _linked = true;
      _step = _Step.form;
      _notice = strings.linked;
    }, codeStep: true);
  }

  /// Starts the move of the guest's boards to the existing account.
  Future<void> _startMove() async {
    await _run(() async {
      _move = await widget.accounts.startMoveToAccount(
        email: _email.text.trim(),
      );
      _code.clear();
      _step = _Step.moveCode;
    });
  }

  /// Signs in to the account with the code and moves the boards.
  Future<void> _finishMove() async {
    final strings = Strings.of(context);
    final move = _move;
    final code = _code.text.trim();
    if (move == null) return;
    if (code.isEmpty) {
      setState(() => _error = strings.codeNeeded);
      return;
    }
    await _run(() async {
      try {
        final count = await widget.accounts.finishMoveWithEmailCode(move, code);
        _moved(strings, count);
      } on MoveNeedsRestart {
        _restartMove(strings);
      }
    }, codeStep: true);
  }

  /// Tries the move again after a failure; the account is already signed in.
  Future<void> _retryMove() async {
    final strings = Strings.of(context);
    final move = _unfinishedMove;
    if (move == null) return;
    await _run(() async {
      try {
        _moved(strings, await widget.accounts.claimMove(move));
      } on MoveNeedsRestart {
        _restartMove(strings);
      }
    });
  }

  /// The boards moved: show the account view.
  void _moved(Strings strings, int count) {
    _linked = true;
    _move = null;
    _step = _Step.form;
    _notice = strings.boardsMoved(count);
  }

  /// The transfer code ran out: the app is the guest again; start from the email step.
  void _restartMove(Strings strings) {
    _move = null;
    _step = _Step.form;
    _error = strings.moveRestart;
  }

  /// Signs in with Google or Apple; a guest's boards may move to that account.
  Future<void> _nativeSignIn(Future<int> Function() signIn) async {
    final strings = Strings.of(context);
    await _run(() async {
      try {
        final moved = await signIn();
        _linked = true;
        _notice = moved > 0 ? strings.boardsMoved(moved) : strings.linked;
      } on MoveNeedsRestart {
        _restartMove(strings);
      }
    });
  }

  /// Sends the support message with the device type, app version and language (Phase 6).
  Future<void> _sendSupport() async {
    final strings = Strings.of(context);
    final text = _supportText.text.trim();
    if (text.isEmpty) {
      setState(() => _supportLine = strings.supportEmpty);
      return;
    }
    try {
      await widget.accounts.contactSupport(text, <String, Object?>{
        'platform': Platform.operatingSystem,
        'os_version': Platform.operatingSystemVersion,
        'app_version': appVersion,
        'language': strings.language.name,
      });
      _supportText.clear();
      if (mounted) {
        setState(() {
          _supportOpen = false;
          _supportLine = strings.supportSent;
        });
      }
    } on PostgrestException catch (e) {
      if (mounted) {
        setState(
          () => _supportLine = e.message == 'too_many_tickets'
              ? strings.supportTooMany
              : strings.errGeneric,
        );
      }
    } catch (_) {
      if (mounted) setState(() => _supportLine = strings.errGeneric);
    }
  }

  /// The support button, or the open message box with its send button.
  List<Widget> _supportPart(Strings strings) {
    return <Widget>[
      if (_supportLine case final line?)
        Semantics(liveRegion: true, child: Text(line, style: TextStyles.body)),
      if (!_supportOpen)
        PlainTextButton(
          text: strings.contactSupport,
          onTap: () => setState(() {
            _supportOpen = true;
            _supportLine = null;
          }),
        )
      else ...<Widget>[
        SignField(
          label: strings.supportLabel,
          controller: _supportText,
          maxLength: 2000,
          maxLines: 5,
          autofocus: true,
        ),
        const SizedBox(height: Space.xs),
        Text(strings.supportNote, style: TextStyles.label),
        const SizedBox(height: Space.s),
        ActionBar(text: strings.supportSend, onTap: _sendSupport),
      ],
    ];
  }

  /// Opens the list of people the user blocked.
  Future<void> _openBlocked() async {
    final strings = Strings.of(context);
    try {
      final people = await widget.accounts.blockedPeople();
      if (mounted) {
        setState(() {
          _blocked = people;
          _blockedLine = people.isEmpty ? strings.blockedNone : null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _blockedLine = strings.errGeneric);
    }
  }

  /// Lifts one block and takes the person off the list.
  Future<void> _unblock(BlockedPerson person) async {
    final strings = Strings.of(context);
    try {
      await widget.accounts.unblockPerson(person.userId);
      if (mounted) {
        setState(() {
          _blocked = <BlockedPerson>[
            for (final p in _blocked ?? const <BlockedPerson>[])
              if (p.userId != person.userId) p,
          ];
          _blockedLine = strings.unblockedDone(person.name);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _blockedLine = strings.errGeneric);
    }
  }

  /// The "people you blocked" button, or the open list with an unblock button per person.
  List<Widget> _blockedPart(Strings strings) {
    final people = _blocked;
    return <Widget>[
      if (people == null)
        PlainTextButton(text: strings.blockedPeople, onTap: _openBlocked)
      else ...<Widget>[
        Text(strings.blockedPeople, style: TextStyles.label),
        for (final person in people)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.m,
            children: <Widget>[
              Text(person.name, style: TextStyles.body),
              PlainTextButton(
                text: strings.unblock,
                semanticLabel: strings.unblockLabel(person.name),
                onTap: () => _unblock(person),
              ),
            ],
          ),
      ],
      if (_blockedLine case final line?)
        Semantics(liveRegion: true, child: Text(line, style: TextStyles.body)),
    ];
  }

  /// Saves everything the server stores about the user as a JSON file.
  Future<void> _export() async {
    final strings = Strings.of(context);
    await _run(() async {
      final data = await widget.accounts.exportData();
      final result = await widget.exportFile(data);
      _notice = result.shared
          ? strings.exportReady
          : strings.exportSaved(result.path);
    });
  }

  /// Signs out, then tells the app.
  Future<void> _signOut() async {
    var done = false;
    await _run(() async {
      await widget.accounts.signOut();
      done = true;
    });
    if (done && mounted) widget.onSignedOut();
  }

  /// Deletes the account, then tells the app.
  Future<void> _delete() async {
    var done = false;
    await _run(() async {
      await widget.accounts.deleteAccount();
      done = true;
    });
    if (done && mounted) widget.onSignedOut();
  }

  /// A sign-out tap: a guest must confirm first.
  void _askSignOut() {
    if (_isGuest) {
      setState(() {
        _confirm = _Confirm.signOut;
        _error = null;
        _notice = null;
      });
    } else {
      _signOut();
    }
  }

  /// Builds the page.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
    final shownEmail = widget.email ?? (_linked ? _email.text.trim() : null);
    return ColoredBox(
      color: Ink.paper,
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(Space.l),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: ToolButton(
                        icon: SignIcon.close,
                        label: strings.close,
                        onTap: widget.onClose,
                      ),
                    ),
                    Semantics(
                      header: true,
                      child: Text(
                        strings.accountTitle,
                        style: TextStyles.sign.copyWith(
                          fontSize: 56,
                          height: 0.9,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.l),
                    if (_isGuest)
                      ..._guestPart(strings)
                    else if (shownEmail != null && shownEmail.isNotEmpty)
                      ..._emailPart(strings, shownEmail),
                    if (_error != null) _message(_error!),
                    if (_notice != null) _message(_notice!),
                    const SizedBox(height: Space.l),
                    ..._dangerPart(strings),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A short message that a screen reader speaks when it appears.
  Widget _message(String text) {
    return Padding(
      padding: const EdgeInsets.only(top: Space.m),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: TextStyles.body.copyWith(
            fontWeight: FontWeight.w700,
            color: Ink.black,
          ),
        ),
      ),
    );
  }

  /// The signed-in email line.
  List<Widget> _emailPart(Strings strings, String email) {
    return <Widget>[
      Text(strings.signedInAs, style: TextStyles.label),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text(
          email,
          textDirection: TextDirection.ltr,
          style: TextStyles.body,
        ),
      ),
    ];
  }

  /// What a guest sees: the note, the link-email steps, and the native sign-ins.
  List<Widget> _guestPart(Strings strings) {
    final googleOn =
        widget.accounts.google != null &&
        (widget.flags['google_sign_in'] ?? false);
    final appleOn =
        widget.accounts.apple != null &&
        (widget.flags['apple_sign_in'] ?? false);
    return <Widget>[
      Text(strings.guestNote, style: TextStyles.body),
      const SizedBox(height: Space.m),
      if (_mustRetryMove) ...<Widget>[
        Text(strings.moveNotFinished, style: TextStyles.body),
        const SizedBox(height: Space.m),
        ActionBar(text: strings.tryAgain, onTap: _retryMove),
      ] else if (_step == _Step.form) ...<Widget>[
        _emailField(strings),
        const SizedBox(height: Space.m),
        ActionBar(text: strings.keepBoards, onTap: _linkEmail),
      ] else if (_step == _Step.linkCode) ...<Widget>[
        Text(strings.codeSentNote, style: TextStyles.body),
        const SizedBox(height: Space.s),
        _codeField(strings),
        const SizedBox(height: Space.m),
        ActionBar(text: strings.confirmCode, onTap: _confirmLink),
      ] else if (_step == _Step.moveOffer) ...<Widget>[
        SignPanel(
          child: Text(strings.emailHasAccountNote, style: TextStyles.body),
        ),
        const SizedBox(height: Space.m),
        ActionBar(text: strings.moveBoards, onTap: _startMove),
      ] else ...<Widget>[
        Text(strings.codeSentNote, style: TextStyles.body),
        const SizedBox(height: Space.s),
        _codeField(strings),
        const SizedBox(height: Space.m),
        ActionBar(text: strings.moveBoards, onTap: _finishMove),
      ],
      if (_step == _Step.form && !_mustRetryMove && googleOn)
        PlainTextButton(
          text: strings.continueGoogle,
          onTap: () => _nativeSignIn(widget.accounts.signInWithGoogle),
        ),
      if (_step == _Step.form && !_mustRetryMove && appleOn)
        PlainTextButton(
          text: strings.continueApple,
          onTap: () => _nativeSignIn(widget.accounts.signInWithApple),
        ),
    ];
  }

  /// The email field: always left to right.
  Widget _emailField(Strings strings) => SignField(
    label: strings.emailLabel,
    autofillHints: const <String>[AutofillHints.email],
    controller: _email,
    keyboardType: TextInputType.emailAddress,
    forceLeftToRight: true,
  );

  /// The code field: six digits, always left to right.
  Widget _codeField(Strings strings) => SignField(
    label: strings.codeLabel,
    autofillHints: const <String>[AutofillHints.oneTimeCode],
    controller: _code,
    keyboardType: TextInputType.number,
    forceLeftToRight: true,
    maxLength: 6,
  );

  /// Export, sign out and delete, with their confirm steps.
  List<Widget> _dangerPart(Strings strings) {
    return <Widget>[
      ..._supportPart(strings),
      ..._blockedPart(strings),
      PlainTextButton(text: strings.exportData, onTap: _export),
      if (_confirm == _Confirm.signOut)
        ..._confirmBox(strings, strings.signOutGuestWarn, _signOut)
      else
        PlainTextButton(text: strings.signOut, onTap: _askSignOut),
      if (_confirm == _Confirm.delete)
        ..._confirmBox(strings, strings.deleteWarn, _delete)
      else
        PlainTextButton(
          text: strings.deleteAccount,
          onTap: () => setState(() {
            _confirm = _Confirm.delete;
            _error = null;
            _notice = null;
          }),
        ),
    ];
  }

  /// A question with Yes and No.
  List<Widget> _confirmBox(Strings strings, String question, VoidCallback yes) {
    return <Widget>[
      SignPanel(child: Text(question, style: TextStyles.body)),
      const SizedBox(height: Space.s),
      Row(
        children: <Widget>[
          Expanded(
            child: PlainTextButton(text: strings.yes, onTap: yes, boxed: true),
          ),
          const SizedBox(width: Space.s),
          Expanded(
            child: PlainTextButton(
              text: strings.no,
              boxed: true,
              onTap: () => setState(() => _confirm = _Confirm.none),
            ),
          ),
        ],
      ),
    ];
  }
}
