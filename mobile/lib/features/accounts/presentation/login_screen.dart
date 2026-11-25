import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_failure.dart';
import 'package:mobile/features/accounts/presentation/widgets/login_page.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _submitting = false;
  AuthFailureReason? _failure;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _submitting = true;
      _failure = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .login(_emailController.text, _passwordController.text);
    } on AuthFailure catch (e) {
      _failure = e.reason;
    } catch (_) {
      _failure = AuthFailureReason.unknown;
    }
    // On success the router has already left this screen.
    if (mounted) {
      setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final s = ct.sizes;
    final failure = _failure;
    return LoginPage(
      actions: [
        IconButton(
          icon: Icon(Icons.network_ping, color: ct.colors.muted),
          tooltip: l10n.pingTitle,
          onPressed: () => context.push(pingPath),
        ),
      ],
      footer: Text(
        l10n.loginInviteHint,
        textAlign: TextAlign.center,
        style: ct.text.meta.copyWith(
          fontSize: ct.text.button.fontSize,
          height: 1.5,
        ),
      ),
      children: [
        LoginHeading(title: l10n.loginButton, subtitle: l10n.loginSubtitle),
        SizedBox(height: s.loginFirstFieldGap),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LoginField(
                label: l10n.loginEmailLabel,
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.next,
                error: failure != null,
              ),
              SizedBox(height: s.loginFieldGap),
              LoginField(
                label: l10n.loginPasswordLabel,
                controller: _passwordController,
                password: true,
                autofillHints: const [AutofillHints.password],
                onSubmitted: (_) => _submitting ? null : _login(),
                error: failure != null,
              ),
            ],
          ),
        ),
        SizedBox(height: s.loginButtonGap),
        if (failure != null) ...[
          LoginNote(text: _failureMessage(l10n, failure)),
          SizedBox(height: ct.spacing.l),
        ],
        AppButton.primary(
          label: l10n.loginButton,
          loading: _submitting,
          onPressed: _login,
        ),
        SizedBox(height: s.loginLinkGap - ct.spacing.s),
        LoginLink(
          label: l10n.loginForgotPassword,
          onPressed: () => context.push(
            resetPasswordPath,
            extra: _emailController.text.trim(),
          ),
        ),
      ],
    );
  }

  static String _failureMessage(
    AppLocalizations l10n,
    AuthFailureReason reason,
  ) {
    return switch (reason) {
      AuthFailureReason.invalidCredentials => l10n.loginErrorInvalidCredentials,
      AuthFailureReason.tooManyAttempts => l10n.loginErrorTooManyAttempts,
      AuthFailureReason.network => l10n.loginErrorNetwork,
      AuthFailureReason.accountNotFound => l10n.loginErrorAccountNotFound,
      AuthFailureReason.pendingApproval => l10n.loginErrorPendingApproval,
      AuthFailureReason.accountInactive => l10n.loginErrorAccountInactive,
      AuthFailureReason.noSupportedRole => l10n.loginErrorNoSupportedRole,
      AuthFailureReason.unknown => l10n.loginErrorUnknown,
    };
  }
}
