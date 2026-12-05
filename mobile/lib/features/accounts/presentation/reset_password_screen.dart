import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/auth_failure.dart';
import 'package:mobile/core/auth/auth_repository.dart';
import 'package:mobile/features/accounts/presentation/widgets/login_page.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// How long the user has to wait before asking for the reset e-mail again.
const passwordResetCooldown = Duration(seconds: 30);

/// What the message slot under the e-mail field can say.
enum _Notice { sent, invalidEmail, tooManyAttempts, network, unknown }

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, this.initialEmail = ''});

  /// E-mail already typed on the login screen.
  final String initialEmail;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  late final _emailController = TextEditingController(
    text: widget.initialEmail,
  );

  Timer? _ticker;
  bool _submitting = false;
  bool _requested = false;
  int _secondsLeft = 0;
  _Notice? _notice;

  @override
  void dispose() {
    _ticker?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_submitting || _secondsLeft > 0) {
      return;
    }
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _notice = _Notice.invalidEmail);
      return;
    }
    setState(() {
      _submitting = true;
      _notice = null;
    });
    _Notice notice;
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(email);
      notice = _Notice.sent;
    } on PasswordResetFailure catch (e) {
      notice = switch (e.reason) {
        PasswordResetFailureReason.invalidEmail => _Notice.invalidEmail,
        PasswordResetFailureReason.tooManyAttempts => _Notice.tooManyAttempts,
        PasswordResetFailureReason.network => _Notice.network,
        PasswordResetFailureReason.unknown => _Notice.unknown,
      };
    } catch (_) {
      notice = _Notice.unknown;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _submitting = false;
      _notice = notice;
      if (notice == _Notice.sent) {
        _requested = true;
        _startCooldown();
      }
    });
  }

  void _startCooldown() {
    _ticker?.cancel();
    _secondsLeft = passwordResetCooldown.inSeconds;
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) {
        timer.cancel();
      }
    });
  }

  void _backToLogin() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(loginPath);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final s = ct.sizes;
    final waiting = _secondsLeft > 0;
    final notice = _notice;
    final sent = notice == _Notice.sent || _requested;
    return LoginPage(
      leading: IconButton(
        icon: Icon(Icons.arrow_back, color: ct.colors.ink),
        tooltip: l10n.resetBackToLogin,
        onPressed: _backToLogin,
      ),
      children: [
        LoginHeading(title: l10n.resetTitle, intro: l10n.resetIntro),
        SizedBox(height: s.loginFirstFieldGap),
        LoginField(
          label: l10n.loginEmailLabel,
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _send(),
          error: notice != null && notice != _Notice.sent,
        ),
        SizedBox(height: s.loginButtonGap),
        if (notice != null) ...[
          LoginNote(
            text: _noticeText(l10n, notice),
            success: notice == _Notice.sent,
          ),
          SizedBox(height: ct.spacing.l),
        ],
        if (sent) ...[
          AppButton.primary(
            label: l10n.resetBackToLogin,
            onPressed: _backToLogin,
          ),
          SizedBox(height: ct.spacing.m),
          AppButton(
            label: waiting
                ? l10n.resetResendCountdown(_secondsLeft)
                : l10n.resetResendButton,
            expand: true,
            large: true,
            loading: _submitting,
            onPressed: waiting ? null : _send,
          ),
        ] else ...[
          AppButton.primary(
            label: l10n.resetSendButton,
            loading: _submitting,
            onPressed: _send,
          ),
          SizedBox(height: s.loginLinkGap - ct.spacing.s),
          LoginLink(label: l10n.resetBackToLogin, onPressed: _backToLogin),
        ],
      ],
    );
  }

  static String _noticeText(AppLocalizations l10n, _Notice notice) {
    return switch (notice) {
      _Notice.sent => l10n.resetSent,
      _Notice.invalidEmail => l10n.resetErrorInvalidEmail,
      _Notice.tooManyAttempts => l10n.resetErrorTooManyAttempts,
      _Notice.network => l10n.resetErrorNetwork,
      _Notice.unknown => l10n.resetErrorUnknown,
    };
  }
}
