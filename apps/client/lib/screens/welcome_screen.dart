// The welcome page: a big sign, a name field to enter as a guest, email-code sign-in and Google.
// Owns the three steps (name, email, code) and their messages; server calls stay in AccountService.
// Used by app.dart when nobody is signed in.

import 'package:flutter/widgets.dart';

import '../account/account_service.dart';
import '../design/components.dart';
import '../design/tokens.dart';
import '../design/type.dart';
import '../l10n/strings.dart';
import 'account_screen.dart' show PlainTextButton, accountErrorText;

/// Which step of the welcome page is showing.
enum _Step { name, email, code }

/// The welcome page on paper.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({
    super.key,
    required this.accounts,
    required this.onSignedIn,
  });

  final AccountService accounts;
  final VoidCallback onSignedIn;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

/// Holds the fields, the current step, and the busy and message state.
class _WelcomeScreenState extends State<WelcomeScreen> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _code = TextEditingController();
  _Step _step = _Step.name;
  bool _busy = false;
  String? _message;

  /// True when this build can do Google sign-in and the server's "google_sign_in" switch is on.
  bool _googleOn = false;

  /// Reads the server switch for Google sign-in; off when it cannot be read.
  @override
  void initState() {
    super.initState();
    if (widget.accounts.google == null) return;
    widget.accounts
        .featureFlags()
        .then((flags) {
          if (mounted) {
            setState(() => _googleOn = flags['google_sign_in'] ?? false);
          }
        })
        .catchError((Object _) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Runs one account call: ignores taps while busy, shows a short message on failure.
  /// Returns true when the call finished without an error.
  Future<bool> _run(
    Future<void> Function() action, {
    bool codeStep = false,
  }) async {
    if (_busy) return false;
    final strings = Strings.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    var ok = false;
    try {
      await action();
      ok = true;
    } catch (e) {
      if (mounted) {
        _message = accountErrorText(strings, e, codeStep: codeStep);
      }
    }
    if (mounted) setState(() => _busy = false);
    return ok;
  }

  /// Enters as a guest with the typed name.
  Future<void> _enterAsGuest() async {
    final strings = Strings.of(context);
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _message = strings.nameNeeded);
      return;
    }
    if (await _run(() => widget.accounts.enterAsGuest(name)) && mounted) {
      widget.onSignedIn();
    }
  }

  /// Sends the sign-in code to the typed email.
  Future<void> _sendCode() async {
    final strings = Strings.of(context);
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(() => _message = strings.emailNeeded);
      return;
    }
    if (await _run(() => widget.accounts.sendSignInCode(email)) && mounted) {
      setState(() {
        _code.clear();
        _step = _Step.code;
      });
    }
  }

  /// Signs in with the typed code.
  Future<void> _verify() async {
    final strings = Strings.of(context);
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _message = strings.codeNeeded);
      return;
    }
    final ok = await _run(
      () => widget.accounts.verifySignInCode(_email.text.trim(), code),
      codeStep: true,
    );
    if (ok && mounted) widget.onSignedIn();
  }

  /// Signs in with Google: a new person gets an account, a returning one their own.
  Future<void> _google() async {
    if (await _run(widget.accounts.signInWithGoogle) && mounted) {
      widget.onSignedIn();
    }
  }

  /// Goes to another step and clears the message.
  void _go(_Step step) => setState(() {
    _step = step;
    _message = null;
  });

  /// Builds the page.
  @override
  Widget build(BuildContext context) {
    final strings = Strings.of(context);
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
                    const SizedBox(height: Space.l),
                    Semantics(
                      header: true,
                      child: Text(
                        strings.welcomeSign,
                        style: TextStyles.sign.copyWith(
                          fontSize: 76,
                          height: 0.85,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.xl),
                    ..._stepWidgets(strings),
                    if (_message != null)
                      Padding(
                        padding: const EdgeInsets.only(top: Space.m),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            _message!,
                            style: TextStyles.body.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The fields and buttons of the current step.
  List<Widget> _stepWidgets(Strings strings) {
    switch (_step) {
      case _Step.name:
        return <Widget>[
          SignField(
            label: strings.nameLabel,
            controller: _name,
            maxLength: 40,
            autofocus: true,
            onSubmitted: (_) => _enterAsGuest(),
          ),
          const SizedBox(height: Space.m),
          ActionBar(text: strings.startDrawing, onTap: _enterAsGuest),
          const SizedBox(height: Space.s),
          PlainTextButton(
            text: strings.haveAccount,
            onTap: () => _go(_Step.email),
          ),
        ];
      case _Step.email:
        return <Widget>[
          SignField(
            label: strings.emailLabel,
            autofillHints: const <String>[AutofillHints.email],
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            forceLeftToRight: true,
            autofocus: true,
          ),
          const SizedBox(height: Space.m),
          ActionBar(text: strings.sendCode, onTap: _sendCode),
          if (_googleOn) ...<Widget>[
            const SizedBox(height: Space.s),
            PlainTextButton(text: strings.continueGoogle, onTap: _google),
          ],
          const SizedBox(height: Space.s),
          PlainTextButton(text: strings.back, onTap: () => _go(_Step.name)),
        ];
      case _Step.code:
        return <Widget>[
          Text(strings.codeSentNote, style: TextStyles.body),
          const SizedBox(height: Space.s),
          SignField(
            label: strings.codeLabel,
            autofillHints: const <String>[AutofillHints.oneTimeCode],
            controller: _code,
            keyboardType: TextInputType.number,
            forceLeftToRight: true,
            maxLength: 6,
            autofocus: true,
          ),
          const SizedBox(height: Space.m),
          ActionBar(text: strings.signIn, onTap: _verify),
          const SizedBox(height: Space.s),
          PlainTextButton(text: strings.back, onTap: () => _go(_Step.name)),
        ];
    }
  }
}
