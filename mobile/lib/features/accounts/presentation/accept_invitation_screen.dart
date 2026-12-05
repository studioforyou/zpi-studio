import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/app/router/app_router.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/features/accounts/data/invitation_api.dart';
import 'package:mobile/features/accounts/presentation/widgets/login_page.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Same limits as the backend's accept request.
const invitationPasswordMinLength = 8;
const invitationPasswordMaxLength = 128;

/// What the message slot under the password fields can say.
enum _Notice { tooShort, tooLong, mismatch, network, unknown }

/// Opened from the invitation e-mail link (`/invite?token=…`): the invited
/// client or trainer sets a password and is signed in right away.
class AcceptInvitationScreen extends ConsumerStatefulWidget {
  const AcceptInvitationScreen({super.key, required this.token});

  final String token;

  @override
  ConsumerState<AcceptInvitationScreen> createState() =>
      _AcceptInvitationScreenState();
}

class _AcceptInvitationScreenState
    extends ConsumerState<AcceptInvitationScreen> {
  final _passwordController = TextEditingController();
  final _repeatController = TextEditingController();

  InvitationDetails? _details;
  InvitationFailureReason? _failure;
  bool _submitting = false;

  /// The account is active, but signing in afterwards failed.
  bool _activated = false;
  _Notice? _notice;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _repeatController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _failure = null;
      _details = null;
    });
    if (widget.token.isEmpty) {
      setState(() => _failure = InvitationFailureReason.notFound);
      return;
    }
    try {
      final details = await ref.read(invitationApiProvider).fetch(widget.token);
      if (mounted) {
        setState(() => _details = details);
      }
    } on InvitationFailure catch (e) {
      if (mounted) {
        setState(() => _failure = e.reason);
      }
    }
  }

  Future<void> _activate() async {
    final details = _details!;
    final password = _passwordController.text;
    final notice = password.length < invitationPasswordMinLength
        ? _Notice.tooShort
        : password.length > invitationPasswordMaxLength
        ? _Notice.tooLong
        : password != _repeatController.text
        ? _Notice.mismatch
        : null;
    if (notice != null) {
      setState(() => _notice = notice);
      return;
    }
    setState(() {
      _submitting = true;
      _notice = null;
    });
    try {
      await ref.read(invitationApiProvider).accept(widget.token, password);
    } on InvitationFailure catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _submitting = false;
        switch (e.reason) {
          case InvitationFailureReason.network:
            _notice = _Notice.network;
          case InvitationFailureReason.unknown:
            _notice = _Notice.unknown;
          default:
            _failure = e.reason;
        }
      });
      return;
    }
    try {
      await ref
          .read(authControllerProvider.notifier)
          .login(details.email, password);
      // Signed in: the router has already left this screen.
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _activated = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final failure = _failure;
    if (failure != null) return _failureView(l10n, failure);
    if (_activated) {
      return LoginStateView(
        icon: Icons.check_circle_outline,
        title: l10n.inviteActivatedTitle,
        text: l10n.inviteActivatedText,
        button: l10n.inviteGoToLogin,
        onPressed: () => context.go(loginPath),
      );
    }
    final details = _details;
    if (details == null) {
      return Scaffold(
        backgroundColor: context.ct.colors.background,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    return _form(context, l10n, details);
  }

  Widget _form(
    BuildContext context,
    AppLocalizations l10n,
    InvitationDetails details,
  ) {
    final ct = context.ct;
    final s = ct.sizes;
    final firstName = details.displayName.split(' ').first;
    final role = details.roles.contains('TRAINER')
        ? l10n.inviteRoleTrainer
        : l10n.inviteRoleClient;
    final notice = _notice;
    final fieldError =
        notice == _Notice.tooShort ||
        notice == _Notice.tooLong ||
        notice == _Notice.mismatch;
    return LoginPage(
      actions: [
        IconButton(
          icon: Icon(Icons.network_ping, color: ct.colors.muted),
          tooltip: l10n.pingTitle,
          onPressed: () => context.push(pingPath),
        ),
      ],
      children: [
        LoginHeading(
          title: l10n.inviteTitle,
          intro: l10n.inviteIntro(firstName, role, details.email),
        ),
        SizedBox(height: s.loginFirstFieldGap),
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LoginField(
                label: l10n.loginPasswordLabel,
                controller: _passwordController,
                password: true,
                autofillHints: const [AutofillHints.newPassword],
                textInputAction: TextInputAction.next,
                error: fieldError,
              ),
              SizedBox(height: s.loginFieldGap),
              LoginField(
                label: l10n.inviteRepeatPasswordLabel,
                controller: _repeatController,
                password: true,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) => _submitting ? null : _activate(),
                error: notice == _Notice.mismatch,
              ),
            ],
          ),
        ),
        SizedBox(height: s.loginButtonGap),
        if (notice != null) ...[
          LoginNote(text: _noticeText(l10n, notice)),
          SizedBox(height: ct.spacing.l),
        ],
        AppButton.primary(
          label: l10n.inviteActivateButton,
          loading: _submitting,
          onPressed: _activate,
        ),
        SizedBox(height: s.loginLinkGap - ct.spacing.s),
        LoginLink(
          label: l10n.inviteHaveAccount,
          onPressed: () => context.go(loginPath),
        ),
      ],
    );
  }

  Widget _failureView(AppLocalizations l10n, InvitationFailureReason failure) {
    void toLogin() => context.go(loginPath);
    return switch (failure) {
      InvitationFailureReason.network ||
      InvitationFailureReason.unknown => LoginStateView(
        icon: Icons.cloud_off_outlined,
        title: l10n.inviteLoadFailedTitle,
        text: failure == InvitationFailureReason.network
            ? l10n.loginErrorNetwork
            : l10n.inviteLoadFailedText,
        button: l10n.inviteRetry,
        onPressed: _load,
      ),
      InvitationFailureReason.expired => LoginStateView(
        icon: Icons.schedule,
        title: l10n.inviteExpiredTitle,
        text: l10n.inviteExpiredText,
        button: l10n.inviteGoToLogin,
        onPressed: toLogin,
      ),
      InvitationFailureReason.used => LoginStateView(
        icon: Icons.how_to_reg_outlined,
        title: l10n.inviteUsedTitle,
        text: l10n.inviteUsedText,
        button: l10n.inviteGoToLogin,
        onPressed: toLogin,
      ),
      InvitationFailureReason.notFound => LoginStateView(
        icon: Icons.link_off,
        title: l10n.inviteNotFoundTitle,
        text: l10n.inviteNotFoundText,
        button: l10n.inviteGoToLogin,
        onPressed: toLogin,
      ),
    };
  }

  static String _noticeText(AppLocalizations l10n, _Notice notice) {
    return switch (notice) {
      _Notice.tooShort => l10n.invitePasswordTooShort(
        invitationPasswordMinLength,
      ),
      _Notice.tooLong => l10n.invitePasswordTooLong(
        invitationPasswordMaxLength,
      ),
      _Notice.mismatch => l10n.invitePasswordMismatch,
      _Notice.network => l10n.loginErrorNetwork,
      _Notice.unknown => l10n.inviteActivateFailed,
    };
  }
}
