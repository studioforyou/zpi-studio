import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/communication/presentation/chat_format.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// Longest chat name the studio accepts.
const maxChatTitleLength = 120;

/// The trainer's form of a new chat of a fixed group or of one class. Pops
/// with the id of the conversation to open.
class NewGroupChatScreen extends ConsumerStatefulWidget {
  const NewGroupChatScreen({super.key, this.eventId});

  /// Opens the form on this class (from its sheet in the schedule).
  final String? eventId;

  @override
  ConsumerState<NewGroupChatScreen> createState() => _NewGroupChatScreenState();
}

/// A group or class the chat can be created for.
class _Target {
  const _Target({
    required this.id,
    required this.name,
    this.startsAt,
    required this.count,
    required this.defaultTitle,
    required this.conversationId,
  });

  final String id;
  final String name;

  /// When a class starts; `null` for a group.
  final DateTime? startsAt;
  final int count;
  final String defaultTitle;
  final String? conversationId;
}

class _NewGroupChatScreenState extends ConsumerState<NewGroupChatScreen> {
  bool _forClass = true;
  String? _groupId;
  late String? _eventId = widget.eventId;

  /// Whether the name of the class opened with was filled in.
  bool _filledForEvent = false;
  final _title = TextEditingController();
  bool _clientsCanReply = true;
  bool _saving = false;

  /// The name filled in for the selected target, replaced when the user picks
  /// another target without editing it.
  String? _filledTitle;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  List<_Target> _targets(GroupChatTargets targets) => _forClass
      ? [
          for (final event in targets.events)
            _Target(
              id: event.eventId,
              name: event.title,
              startsAt: event.startsAt,
              count: event.participantCount,
              defaultTitle: _limit(
                '${event.title} · '
                '${DateFormat('d.MM', 'pl').format(event.startsAt)}',
              ),
              conversationId: event.conversationId,
            ),
        ]
      : [
          for (final group in targets.groups)
            _Target(
              id: group.trainingGroupId,
              name: group.name,
              count: group.memberCount,
              defaultTitle: _limit(group.name),
              conversationId: group.conversationId,
            ),
        ];

  static String _limit(String title) => title.length <= maxChatTitleLength
      ? title
      : title.substring(0, maxChatTitleLength);

  void _select(_Target target) {
    setState(() {
      if (_forClass) {
        _eventId = target.id;
      } else {
        _groupId = target.id;
      }
      if (_title.text.trim().isEmpty || _title.text == _filledTitle) {
        _title.text = target.defaultTitle;
        _filledTitle = target.defaultTitle;
      }
    });
  }

  Future<void> _create(_Target target) async {
    final existing = target.conversationId;
    if (existing != null) {
      Navigator.of(context).pop(existing);
      return;
    }
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final conversation = await ref
          .read(conversationsApiProvider)
          .createGroupChat(
            trainingGroupId: _forClass ? null : target.id,
            eventId: _forClass ? target.id : null,
            title: _title.text.trim(),
            clientsCanReply: _clientsCanReply,
          );
      if (mounted) {
        Navigator.of(context).pop(conversation.id);
      }
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(messagesErrorMessage(e, l10n))),
      );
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
    final accountId = switch (ref.watch(authControllerProvider)) {
      Authenticated(:final session) => session.accountId,
      _ => null,
    };
    if (accountId == null) {
      return const SizedBox();
    }
    final provider = groupChatTargetsProvider(accountId);
    final targets = ref.watch(provider);
    final list = targets.value == null
        ? const <_Target>[]
        : _targets(targets.value!);
    final selectedId = _forClass ? _eventId : _groupId;
    final selected = list.where((t) => t.id == selectedId).firstOrNull;
    final hasChat = selected?.conversationId != null;
    if (!_filledForEvent && _forClass && selected != null) {
      _filledForEvent = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _select(selected);
      });
    }
    final canCreate =
        selected != null &&
        !_saving &&
        (hasChat || _title.text.trim().isNotEmpty);
    return EarlierLayouts.off(
      child: ClientFormTheme(
        child: Scaffold(
          backgroundColor: ct.colors.background,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SubPageHeader(
                backLabel: l10n.navMessages,
                title: l10n.newChatTitle,
              ),
              Expanded(
                child: targets.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => ClientErrorState(
                    text: messagesErrorMessage(error, l10n, loading: true),
                    retryLabel: l10n.messagesRetry,
                    onRetry: () => ref.invalidate(provider),
                  ),
                  data: (_) => _form(context, l10n, list, selected, hasChat),
                ),
              ),
              if (list.isNotEmpty)
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      ct.spacing.page,
                      ct.spacing.m,
                      ct.spacing.page,
                      ct.spacing.section,
                    ),
                    child: AppButton.primary(
                      key: const Key('newChatCreate'),
                      label: hasChat
                          ? l10n.newChatOpenExisting
                          : l10n.newChatCreate,
                      loading: _saving,
                      onPressed: canCreate ? () => _create(selected) : null,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    AppLocalizations l10n,
    List<_Target> targets,
    _Target? selected,
    bool hasChat,
  ) {
    final ct = context.ct;
    final sp = ct.spacing;
    final label = ct.text.fieldLabelAbove;
    return ListView(
      padding: EdgeInsets.only(top: sp.s, bottom: sp.l),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: sp.page),
          child: AppSegmented<bool>(
            segments: [
              AppSegment(true, l10n.newChatSingleClass),
              AppSegment(false, l10n.newChatFixedGroup),
            ],
            selected: _forClass,
            onChanged: (value) => setState(() {
              _forClass = value;
              if (_title.text == _filledTitle) {
                _title.clear();
                _filledTitle = null;
              }
            }),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(sp.page, sp.m, sp.page, 0),
          child: Text(
            _forClass ? l10n.newChatClassInfo : l10n.newChatGroupInfo,
            style: ct.text.meta,
          ),
        ),
        if (targets.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(sp.page, sp.section, sp.page, 0),
            child: Text(
              _forClass ? l10n.newChatNoClasses : l10n.newChatNoGroups,
              style: ct.text.body.copyWith(color: ct.colors.muted),
            ),
          )
        else ...[
          SectionLabel(
            _forClass ? l10n.newChatClassesHeader : l10n.newChatGroupsHeader,
          ),
          for (final (i, target) in targets.indexed)
            _TargetRow(
              target: target,
              forClass: _forClass,
              selected: target.id == selected?.id,
              last: i == targets.length - 1,
              onTap: () => target.conversationId != null
                  ? Navigator.of(context).pop(target.conversationId)
                  : _select(target),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(sp.page, sp.section, sp.page, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.newChatName, style: label),
                SizedBox(height: sp.s),
                TextField(
                  key: const Key('newChatName'),
                  controller: _title,
                  enabled: !hasChat,
                  maxLength: maxChatTitleLength,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(counterText: ''),
                  onChanged: (_) => setState(() {}),
                ),
                SizedBox(height: sp.l),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: sp.xxs,
                        children: [
                          Text(
                            l10n.newChatClientsReply,
                            style: ct.text.rowTitle,
                          ),
                          Text(
                            l10n.newChatClientsReplyHint,
                            style: ct.text.meta,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: sp.m),
                    AppSwitch(
                      key: const Key('newChatClientsReply'),
                      value: _clientsCanReply,
                      semanticLabel: l10n.newChatClientsReply,
                      onChanged: hasChat
                          ? null
                          : (value) => setState(() => _clientsCanReply = value),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A class with its day and time, or a group, with how many people it has
/// and whether it already has a chat; the radio on the right.
class _TargetRow extends StatelessWidget {
  const _TargetRow({
    required this.target,
    required this.forClass,
    required this.selected,
    required this.last,
    required this.onTap,
  });

  final _Target target;
  final bool forClass;
  final bool selected;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final startsAt = target.startsAt;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: InkWell(
        key: Key('newChatTarget-${target.id}'),
        onTap: onTap,
        child: Container(
          color: selected ? c.primarySoft : null,
          padding: EdgeInsets.symmetric(horizontal: sp.page, vertical: sp.m),
          foregroundDecoration: BoxDecoration(
            border: Border(
              top: ct.hairline,
              bottom: last ? ct.hairline : BorderSide.none,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(target.name, style: ct.text.rowTitle),
                    Text(
                      [
                        if (startsAt != null) formatClassStart(startsAt),
                        forClass
                            ? l10n.newChatClassParticipants(target.count)
                            : l10n.newChatGroupMembers(target.count),
                      ].join(' · '),
                      style: ct.text.meta,
                    ),
                    if (target.conversationId != null)
                      Text(
                        l10n.newChatHasChat,
                        style: ct.text.meta.copyWith(color: c.ink),
                      ),
                  ],
                ),
              ),
              SizedBox(width: sp.m),
              Icon(
                selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: c.ink,
                size: ct.sizes.icon,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
