import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/core/platform/phone_dialer.dart';
import 'package:mobile/features/trainings/data/trainee_overview_api.dart';
import 'package:mobile/features/trainings/data/trainee_profile_api.dart';
import 'package:mobile/features/trainings/data/trainee_profile_history_api.dart';
import 'package:mobile/features/trainings/presentation/trainees_tab.dart';
import 'package:mobile/features/trainings/presentation/widgets/trainee_history_entry.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// The "Profil" tab of a trainee (#281): the change history, the details,
/// a child's guardians, the emergency contact and, at the bottom, ending the
/// cooperation. Phone numbers can be copied or dialled.
class TraineeProfileView extends ConsumerWidget {
  const TraineeProfileView({
    required this.query,
    this.onShowCard,
    this.onEnded,
    super.key,
  });

  final TraineeOverviewQuery query;

  /// Switches the overview to the "Karta" tab, from the change history.
  final VoidCallback? onShowCard;

  /// Leaves the trainee once the cooperation has ended.
  final VoidCallback? onEnded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final provider = traineeProfileProvider(query);
    Future<void> refresh() async {
      ref.invalidate(provider);
      ref.invalidate(traineeProfileHistoryProvider(query));
      try {
        await ref.read(provider.future);
      } catch (_) {
        // The failure is rendered below with a retry action.
      }
    }

    return ref
        .watch(provider)
        .when(
          skipLoadingOnRefresh: true,
          skipLoadingOnReload: false,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ClientErrorState(
            text: error is ApiException && error.statusCode == 404
                ? l10n.traineeProfileUnavailable
                : l10n.traineeProfileLoadError,
            retryLabel: l10n.traineesRetry,
            onRetry: refresh,
          ),
          data: (profile) => RefreshIndicator(
            onRefresh: refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.only(bottom: ct.spacing.section),
              children: [
                TraineeHistoryEntry(
                  query: query,
                  traineeName: profile.displayName,
                  onShowCard: onShowCard,
                ),
                SectionLabel(l10n.traineeProfileDetails),
                _KeyValues([
                  (l10n.traineeProfileBirthDate, _birth(l10n, profile), false),
                  (l10n.traineeProfilePhone, profile.phone, true),
                  (
                    l10n.traineeProfileCooperationSince,
                    _day(profile.assignedAt),
                    false,
                  ),
                ]),
                if (profile.isChild) ...[
                  SectionLabel(l10n.traineeProfileGuardians),
                  if (profile.guardians.isEmpty)
                    _Muted(l10n.traineeProfileNoGuardians)
                  else
                    for (final guardian in profile.guardians)
                      _KeyValues([
                        (
                          guardian.relation == 'PARENT'
                              ? l10n.traineeProfileGuardianParent
                              : l10n.traineeProfileGuardianOther,
                          guardian.displayName,
                          false,
                        ),
                        (l10n.traineeProfilePhone, guardian.phone, true),
                      ]),
                ],
                SectionLabel(l10n.traineeProfileEmergency),
                if (profile.emergencyContactName != null ||
                    profile.emergencyPhone != null)
                  _KeyValues([
                    (
                      l10n.traineeProfileEmergencyPerson,
                      profile.emergencyContactName,
                      false,
                    ),
                    (l10n.traineeProfilePhone, profile.emergencyPhone, true),
                  ])
                else
                  _Muted(l10n.traineeProfileNoEmergency),
                SizedBox(height: ct.spacing.section),
                AppRow(
                  key: const Key('traineeEndCooperation'),
                  title: l10n.traineesEndConfirm,
                  bottomLine: true,
                  onTap: () async {
                    final ended = await endCooperation(
                      context,
                      ref,
                      customerId: query.customerId,
                      name: profile.displayName,
                    );
                    if (ended) onEnded?.call();
                  },
                ),
              ],
            ),
          ),
        );
  }

  static String _day(DateTime date) => DateFormat('d.MM.y', 'pl').format(date);

  static String? _birth(AppLocalizations l10n, TraineeProfile profile) {
    final date = profile.birthDate;
    if (date == null) return null;
    final age = profile.ageOn(DateTime.now());
    return age == null
        ? _day(date)
        : l10n.traineeProfileBirthWithAge(_day(date), age);
  }
}

/// Key-value rows with hairlines; values can be selected and copied, a
/// missing one says so in muted, and a phone number has "Zadzwoń" on the
/// right.
class _KeyValues extends ConsumerWidget {
  const _KeyValues(this.rows);

  /// The label, the value and whether it is a phone number.
  final List<(String, String?, bool)> rows;

  Future<void> _call(BuildContext context, WidgetRef ref, String number) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(phoneDialerProvider).dial(number);
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.traineeProfileCallError)),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final canDial = ref.watch(phoneDialerProvider).canDial;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: sp.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (label, value, phone)) in rows.indexed)
            Container(
              constraints: BoxConstraints(minHeight: ct.sizes.tapTarget),
              padding: EdgeInsets.symmetric(vertical: sp.s),
              decoration: BoxDecoration(
                border: Border(
                  top: ct.hairline,
                  bottom: i == rows.length - 1 ? ct.hairline : BorderSide.none,
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: ct.sizes.keyColumn,
                    child: Text(label, style: ct.text.caption),
                  ),
                  Expanded(
                    child: SelectableText(
                      value ?? l10n.traineeProfileMissing,
                      style: value == null
                          ? ct.text.body.copyWith(color: ct.colors.muted)
                          : ct.text.body,
                    ),
                  ),
                  if (phone && value != null && canDial)
                    TextButton(
                      key: Key('call-$value'),
                      onPressed: () => _call(context, ref, value),
                      child: Text(
                        l10n.traineeProfileCall,
                        style: ct.text.buttonGhost.copyWith(
                          color: ct.colors.ink,
                          decoration: TextDecoration.underline,
                          decorationColor: ct.colors.ink,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: ct.spacing.page),
      child: Text(text, style: ct.text.body.copyWith(color: ct.colors.muted)),
    );
  }
}
