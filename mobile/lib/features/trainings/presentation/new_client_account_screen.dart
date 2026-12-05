import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainees_api.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Lets the trainer create a client account for a person who is not in the
/// studio yet. The person gets an e-mail to set a password and becomes the
/// trainer's trainee at once.
class NewClientAccountScreen extends ConsumerStatefulWidget {
  const NewClientAccountScreen({super.key});

  @override
  ConsumerState<NewClientAccountScreen> createState() =>
      _NewClientAccountScreenState();
}

class _NewClientAccountScreenState
    extends ConsumerState<NewClientAccountScreen> {
  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  bool _saving = false;
  Object? _saveError;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final created = await ref
          .read(traineesApiProvider)
          .createClientAccount(
            email: _emailController.text,
            firstName: _firstNameController.text,
            lastName: _lastNameController.text,
          );
      if (!mounted) {
        return;
      }
      ref.invalidate(ownTraineesProvider);
      ref.invalidate(traineeOverviewsProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.newClientAccountCreated(created.displayName, created.email),
          ),
        ),
      );
      context.pop();
    } catch (e) {
      if (mounted) {
        setState(() => _saveError = e);
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final error = _saveError;

    Widget label(String text) => Padding(
      padding: EdgeInsets.only(top: sp.l, bottom: sp.s),
      child: Text(text, style: ct.text.fieldLabelAbove),
    );

    return EarlierLayouts.off(
      child: ClientFormTheme(
        child: Scaffold(
          backgroundColor: ct.colors.background,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SubPageHeader(
                backLabel: l10n.navTrainees,
                title: l10n.newClientAccountTitle,
              ),
              Expanded(
                child: Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(sp.page, sp.s, sp.page, sp.l),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      label(l10n.newClientAccountFirstName),
                      TextFormField(
                        key: const Key('newClientFirstName'),
                        controller: _firstNameController,
                        enabled: !_saving,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(errorMaxLines: 3),
                        validator: (value) => _validateName(value, l10n),
                      ),
                      label(l10n.newClientAccountLastName),
                      TextFormField(
                        key: const Key('newClientLastName'),
                        controller: _lastNameController,
                        enabled: !_saving,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(errorMaxLines: 3),
                        validator: (value) => _validateName(value, l10n),
                      ),
                      label(l10n.newClientAccountEmail),
                      TextFormField(
                        key: const Key('newClientEmail'),
                        controller: _emailController,
                        enabled: !_saving,
                        keyboardType: TextInputType.emailAddress,
                        autocorrect: false,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _save(),
                        decoration: InputDecoration(
                          helperText: l10n.newClientAccountEmailHint,
                          helperMaxLines: 3,
                          errorMaxLines: 3,
                        ),
                        validator: (value) {
                          final email = value?.trim() ?? '';
                          if (email.isEmpty) {
                            return l10n.newClientAccountRequired;
                          }
                          if (email.length > 254 ||
                              !_emailPattern.hasMatch(email)) {
                            return l10n.newClientAccountEmailInvalid;
                          }
                          return null;
                        },
                      ),
                      InfoStrip(
                        text: l10n.newClientAccountInfo,
                        calm: true,
                        horizontalPadding: sp.m,
                      ),
                      if (error != null)
                        Padding(
                          padding: EdgeInsets.only(top: sp.m),
                          child: Text(
                            _errorMessage(error, l10n),
                            key: const Key('newClientError'),
                            style: ct.text.meta.copyWith(
                              color: ct.colors.orangeText,
                            ),
                          ),
                        ),
                      InkWell(
                        key: const Key('newClientFindExisting'),
                        onTap: _saving
                            ? null
                            : () => context.pushReplacement(
                                newCooperationLocation,
                              ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: sp.l),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${l10n.newClientAccountHasAccount} ',
                                ),
                                TextSpan(
                                  text: l10n.newClientAccountFindExisting,
                                  style: ct.text.meta.copyWith(
                                    color: ct.colors.ink,
                                    decoration: TextDecoration.underline,
                                    decorationColor: ct.colors.ink,
                                  ),
                                ),
                              ],
                            ),
                            style: ct.text.meta,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    sp.page,
                    sp.m,
                    sp.page,
                    sp.section,
                  ),
                  child: AppButton.primary(
                    key: const Key('newClientSubmit'),
                    label: l10n.newClientAccountSubmit,
                    loading: _saving,
                    onPressed: _saving ? null : _save,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String? _validateName(String? value, AppLocalizations l10n) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) {
      return l10n.newClientAccountRequired;
    }
    if (name.length > 80) {
      return l10n.newClientAccountNameTooLong;
    }
    return null;
  }

  static String _errorMessage(Object error, AppLocalizations l10n) {
    if (error is ApiException) {
      return switch (error.statusCode) {
        null => l10n.traineesNetworkError,
        401 || 403 => l10n.traineesAccessError,
        404 => l10n.traineesNoStaffProfile,
        409 => l10n.newClientAccountEmailTaken,
        422 => l10n.newClientAccountTrainerInactive,
        502 => l10n.newClientAccountEmailNotSent,
        _ => l10n.traineesSaveError,
      };
    }
    return l10n.traineesSaveError;
  }
}
