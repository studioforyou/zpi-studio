import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

// The sign-in screens (login, password reset, invitation) in the client
// style (#281): a plain page, a big title, labelled fields and one primary
// button. Every value comes from the client theme config.

/// The page of a sign-in screen: a top bar with [leading] on the left and
/// [actions] on the right, the [children] centred in the space left and an
/// optional [footer] at the bottom. The keyboard shrinks the page, so the
/// form scrolls and the footer rides above the keyboard.
class LoginPage extends StatelessWidget {
  const LoginPage({
    super.key,
    required this.children,
    this.leading,
    this.actions = const [],
    this.footer,
  });

  final List<Widget> children;
  final Widget? leading;
  final List<Widget> actions;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final s = ct.sizes;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: ct.colors.background,
        body: SafeArea(
          child: ClientFormTheme(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: s.loginTopBar,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: ct.spacing.s),
                    child: Row(
                      children: [?leading, const Spacer(), ...actions],
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: EdgeInsets.symmetric(
                        horizontal: s.loginGutter,
                        vertical: s.loginGutter,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: box.maxHeight - 2 * s.loginGutter,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        ),
                      ),
                    ),
                  ),
                ),
                if (footer != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      s.loginGutter,
                      0,
                      s.loginGutter,
                      s.loginFooterBottom,
                    ),
                    child: footer,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The big title of a sign-in screen and the line or paragraph under it.
class LoginHeading extends StatelessWidget {
  const LoginHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.intro,
  });

  final String title;

  /// A short muted line ("do studioforyou").
  final String? subtitle;

  /// A paragraph in ink.
  final String? intro;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: ct.text.loginTitle)),
        if (subtitle != null) ...[
          SizedBox(height: ct.spacing.s + 2),
          Text(subtitle!, style: ct.text.body.copyWith(color: ct.colors.muted)),
        ],
        if (intro != null) ...[
          SizedBox(height: ct.spacing.m + 2),
          Text(intro!, style: ct.text.loginIntro),
        ],
      ],
    );
  }
}

/// A form field with its label above it. A password field gets a toggle that
/// shows what was typed.
class LoginField extends StatefulWidget {
  const LoginField({
    super.key,
    required this.label,
    required this.controller,
    this.password = false,
    this.keyboardType,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.error = false,
  });

  final String label;
  final TextEditingController controller;
  final bool password;
  final TextInputType? keyboardType;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  /// Frames the field in orange; the message is shown elsewhere.
  final bool error;

  @override
  State<LoginField> createState() => _LoginFieldState();
}

class _LoginFieldState extends State<LoginField> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final l10n = AppLocalizations.of(context);
    final textHeight = ct.text.field.fontSize! * (ct.text.field.height ?? 1.2);
    final vertical = (ct.sizes.fieldHeight - textHeight) / 2;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: ct.radius,
      borderSide: BorderSide(color: color, width: ct.shape.hairline),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.label, style: ct.text.fieldLabelAbove),
        SizedBox(height: ct.spacing.s),
        TextField(
          controller: widget.controller,
          obscureText: widget.password && !_shown,
          keyboardType: widget.keyboardType,
          autofillHints: widget.autofillHints,
          textInputAction: widget.textInputAction,
          onSubmitted: widget.onSubmitted,
          style: ct.text.field,
          decoration: InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(
              horizontal: ct.spacing.m + 2,
              vertical: vertical,
            ),
            enabledBorder: border(widget.error ? c.orange : c.line),
            focusedBorder: border(widget.error ? c.orange : c.ink),
            border: border(c.line),
            suffixIcon: widget.password
                ? IconButton(
                    tooltip: _shown
                        ? l10n.loginHidePassword
                        : l10n.loginShowPassword,
                    onPressed: () => setState(() => _shown = !_shown),
                    icon: Icon(
                      _shown
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      color: c.muted,
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// A full-width note above the main button: an error on an orange tint, or
/// with [success] a confirmation on soft teal with a tick.
class LoginNote extends StatelessWidget {
  const LoginNote({super.key, required this.text, this.success = false});

  final String text;
  final bool success;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final c = ct.colors;
    final style = ct.text.strip.copyWith(
      fontSize: ct.text.link.fontSize! - 0.5,
      color: success ? c.ink : c.orangeText,
    );
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: ct.spacing.m + 2,
        vertical: ct.spacing.m,
      ),
      color: success ? c.primarySoft : c.orangeTint,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (success) ...[
            Icon(Icons.check, size: ct.sizes.icon - 2, color: c.accent),
            SizedBox(width: ct.spacing.s + 2),
          ],
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

/// A centred underlined link under the main button.
class LoginLink extends StatelessWidget {
  const LoginLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Center(
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: ct.spacing.m,
            vertical: ct.spacing.s,
          ),
          child: Text(
            label,
            style: ct.text.link.copyWith(
              decoration: TextDecoration.underline,
              decorationColor: ct.colors.faint,
            ),
          ),
        ),
      ),
    );
  }
}

/// A sign-in screen that only says something: an icon, a title, a line and
/// one button, a little above the middle.
class LoginStateView extends StatelessWidget {
  const LoginStateView({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
    required this.button,
    required this.onPressed,
  });

  final IconData icon;
  final String title;
  final String text;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    final s = ct.sizes;
    return Scaffold(
      backgroundColor: ct.colors.background,
      body: SafeArea(
        child: Align(
          alignment: const Alignment(0, -0.2),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(s.loginGutter),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(icon, size: s.emptyIcon, color: ct.colors.accent),
                SizedBox(height: ct.spacing.l),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: ct.text.loginTitle.copyWith(
                    fontSize: ct.text.profileName.fontSize,
                  ),
                ),
                SizedBox(height: ct.spacing.m + 2),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: ct.text.loginIntro,
                ),
                SizedBox(height: s.loginButtonGap),
                AppButton.primary(label: button, onPressed: onPressed),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
