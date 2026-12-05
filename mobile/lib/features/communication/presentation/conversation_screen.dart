import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/auth/app_role.dart';
import 'package:mobile/core/auth/auth_controller.dart';
import 'package:mobile/core/auth/auth_state.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/features/communication/data/attachment_picker.dart';
import 'package:mobile/features/communication/data/conversations_api.dart';
import 'package:mobile/features/communication/data/notifications_api.dart';
import 'package:mobile/features/communication/data/open_conversation.dart';
import 'package:mobile/features/communication/presentation/chat_format.dart';
import 'package:mobile/features/communication/presentation/conversation_media_screen.dart';
import 'package:mobile/features/communication/presentation/widgets/chat_avatar.dart';
import 'package:mobile/features/communication/presentation/widgets/message_attachments.dart';
import 'package:mobile/l10n/generated/app_localizations.dart';
import 'package:mobile/shared/widgets/client/client_widgets.dart';

/// How often new messages are fetched while the conversation is open.
const messagesPollInterval = Duration(seconds: 5);

/// A pause after which the next message starts a new chain, which shows its
/// time above it.
const messageChainGap = Duration(minutes: 10);

/// Longest message, as the backend accepts it.
const maxMessageLength = 2000;

/// Older messages are loaded when the user scrolls this close to the oldest
/// one.
const _loadOlderExtent = 600.0;

/// One conversation: its messages, writing, and its details: all its photos
/// and files and, for a group or class chat, its people and settings.
class ConversationScreen extends ConsumerStatefulWidget {
  const ConversationScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends ConsumerState<ConversationScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  Timer? _timer;
  late final OpenConversation _open;
  StreamSubscription<String>? _arrived;
  Conversation? _conversation;
  List<ChatMessage> _messages = const [];
  bool _hasOlder = false;
  bool _loadingOlder = false;

  /// Loading older messages failed; they load again when the user asks.
  bool _olderFailed = false;
  bool _sending = false;
  bool _polling = false;

  /// Files picked to go with the next message.
  List<OutgoingAttachment> _attachments = const [];

  /// How much of the attachments has been uploaded, while they are sent.
  double? _uploadProgress;

  /// A poll was asked for while one was running, e.g. by a push.
  bool _pollAgain = false;
  Object? _error;
  String? _tappedId;

  /// Where the next poll starts looking for messages deleted by others.
  String? _deletedSince;

  ConversationsApi get _api => ref.read(conversationsApiProvider);

  @override
  void initState() {
    super.initState();
    // Older messages load by themselves as the user scrolls up to them.
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < _loadOlderExtent && !_olderFailed) {
        _loadOlder();
      }
    });
    _load();
    _timer = Timer.periodic(messagesPollInterval, (_) => _poll());
    // A push about a new message here shows it at once.
    _open = ref.read(openConversationProvider)..id = widget.conversationId;
    _arrived = _open.arrived
        .where((id) => id == widget.conversationId)
        .listen((_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _arrived?.cancel();
    if (_open.id == widget.conversationId) {
      _open.id = null;
    }
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final conversation = await _api.fetchConversation(widget.conversationId);
      final page = await _api.fetchMessages(widget.conversationId);
      if (!mounted) {
        return;
      }
      setState(() {
        _conversation = conversation;
        _messages = page.items;
        _hasOlder = page.hasMore;
        _deletedSince = page.nextDeletedSince;
      });
      _fillScreen();
      _markRead();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e);
      }
    }
  }

  /// Fetches messages newer than the last one, the ones deleted since the last
  /// poll and the conversation's current settings and membership.
  Future<void> _poll() async {
    if (_conversation == null || !mounted) {
      return;
    }
    if (_polling) {
      _pollAgain = true;
      return;
    }
    _polling = true;
    try {
      final conversation = await _api.fetchConversation(widget.conversationId);
      final after = _messages.lastOrNull?.id;
      final page = await _api.fetchMessages(
        widget.conversationId,
        after: after,
        deletedSince: _deletedSince,
      );
      if (!mounted) {
        return;
      }
      final known = {for (final message in _messages) message.id};
      final fresh = [
        for (final message in page.items)
          if (!known.contains(message.id)) message,
      ];
      final deleted = page.deletedIds.toSet();
      setState(() {
        _conversation = conversation;
        _messages = [
          for (final message in _messages)
            deleted.contains(message.id) && !message.isDeleted
                ? _deleted(message)
                : message,
          ...fresh,
        ];
        _deletedSince = page.nextDeletedSince ?? _deletedSince;
      });
      if (fresh.any((message) => !message.isMine)) {
        _markRead();
      }
    } catch (_) {
      // The next poll tries again.
    } finally {
      _polling = false;
      if (_pollAgain) {
        _pollAgain = false;
        unawaited(_poll());
      }
    }
  }

  Future<void> _loadOlder() async {
    final first = _messages.firstOrNull;
    if (first == null || !_hasOlder || _loadingOlder) {
      return;
    }
    setState(() {
      _loadingOlder = true;
      _olderFailed = false;
    });
    try {
      final page = await _api.fetchMessages(
        widget.conversationId,
        before: first.id,
      );
      if (mounted) {
        // The list is reversed, so the older messages are added above
        // without moving the ones on screen.
        setState(() {
          _messages = [...page.items, ..._messages];
          _hasOlder = page.hasMore;
        });
        _fillScreen();
      }
    } catch (_) {
      if (mounted) setState(() => _olderFailed = true);
    } finally {
      if (mounted) {
        setState(() => _loadingOlder = false);
      }
    }
  }

  /// Loads older messages while the loaded ones do not fill the screen:
  /// there is nothing to scroll that would load them.
  void _fillScreen() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _scroll.hasClients &&
          _scroll.position.extentAfter < _loadOlderExtent) {
        _loadOlder();
      }
    });
  }

  void _markRead() {
    _api.markRead(widget.conversationId).then((_) {
      if (mounted) _refreshUnread();
    }, onError: (_) {});
  }

  /// The conversation is read, and with it the notifications about it: the
  /// badges and the bell show it.
  void _refreshUnread() {
    final session = switch (ref.read(authControllerProvider)) {
      Authenticated(:final session) => session,
      _ => null,
    };
    if (session == null) return;
    ref
      ..invalidate(unreadMessagesProvider(session.accountId))
      ..invalidate(unreadCountProvider)
      ..invalidate(inboxProvider);
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    final attachments = _attachments;
    if ((text.isEmpty && attachments.isEmpty) || _sending) {
      return;
    }
    setState(() {
      _sending = true;
      _uploadProgress = attachments.isEmpty ? null : 0;
    });
    try {
      final message = await _api.send(
        widget.conversationId,
        text,
        attachments: attachments,
        onProgress: attachments.isEmpty
            ? null
            : (progress) {
                if (mounted) setState(() => _uploadProgress = progress);
              },
      );
      if (!mounted) {
        return;
      }
      _input.clear();
      setState(() {
        _attachments = const [];
        if (!_messages.any((known) => known.id == message.id)) {
          _messages = [..._messages, message];
        }
      });
      // Writing reads the conversation.
      _refreshUnread();
    } catch (e) {
      // The text and the files stay, so the user can send them again.
      _showError(e, sending: true);
      unawaited(_poll());
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _uploadProgress = null;
        });
      }
    }
  }

  /// Asks where the attachment comes from and adds what the user picks.
  Future<void> _attach() async {
    final l10n = AppLocalizations.of(context);
    final remaining = maxAttachments - _attachments.length;
    if (remaining <= 0) {
      _snack(l10n.chatAttachmentsLimit(maxAttachments));
      return;
    }
    final source = context.inClientTheme
        ? await _pickClientSource(l10n)
        : await showModalBottomSheet<_AttachmentSource>(
            context: context,
            showDragHandle: true,
            builder: (context) => SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    leading: const Icon(Icons.photo_camera_outlined),
                    title: Text(l10n.chatAttachCamera),
                    onTap: () =>
                        Navigator.of(context).pop(_AttachmentSource.camera),
                  ),
                  ListTile(
                    leading: const Icon(Icons.photo_library_outlined),
                    title: Text(l10n.chatAttachGallery),
                    onTap: () =>
                        Navigator.of(context).pop(_AttachmentSource.gallery),
                  ),
                  ListTile(
                    leading: const Icon(Icons.description_outlined),
                    title: Text(l10n.chatAttachDocument),
                    subtitle: Text(l10n.chatAttachDocumentHint),
                    onTap: () =>
                        Navigator.of(context).pop(_AttachmentSource.document),
                  ),
                ],
              ),
            ),
          );
    if (source == null || !mounted) {
      return;
    }
    final picker = ref.read(attachmentPickerProvider);
    List<OutgoingAttachment> picked;
    try {
      picked = switch (source) {
        _AttachmentSource.camera => await picker.takePhoto(),
        _AttachmentSource.gallery => await picker.pickPhotos(remaining),
        _AttachmentSource.document => await picker.pickDocuments(),
      };
    } catch (_) {
      _snack(l10n.chatAttachmentPickError);
      return;
    }
    if (mounted && picked.isNotEmpty) {
      _addAttachments(
        picked,
        l10n,
        fromFiles: source == _AttachmentSource.document,
      );
    }
  }

  /// The client app's sheet asking where the attachment comes from.
  Future<_AttachmentSource?> _pickClientSource(AppLocalizations l10n) =>
      showAppSheet<_AttachmentSource>(
        context,
        builder: (sheetContext) {
          final ct = sheetContext.ct;
          Widget row(
            _AttachmentSource source,
            IconData icon,
            String title, {
            String? subtitle,
          }) => AppRow(
            leading: Icon(icon, size: ct.sizes.icon, color: ct.colors.ink),
            title: title,
            subtitle: subtitle,
            horizontalPadding: 0,
            trailing: const SizedBox.shrink(),
            onTap: () => Navigator.of(sheetContext).pop(source),
          );
          return AppSheet(
            kicker: l10n.chatAttachLimitCaption(maxAttachments),
            title: l10n.chatAttach,
            titleSmall: true,
            children: [
              SizedBox(height: ct.spacing.l),
              row(
                _AttachmentSource.camera,
                Icons.photo_camera_outlined,
                l10n.chatAttachCamera,
              ),
              row(
                _AttachmentSource.gallery,
                Icons.photo_library_outlined,
                l10n.chatAttachGallery,
              ),
              row(
                _AttachmentSource.document,
                Icons.description_outlined,
                l10n.chatAttachDocument,
                subtitle: l10n.chatAttachDocumentHint,
              ),
            ],
          );
        },
      );

  /// Adds the picked files the backend will accept, and says why the others
  /// were left out. A HEIC photo is taken only from the gallery, which sends
  /// it as JPEG.
  void _addAttachments(
    List<OutgoingAttachment> picked,
    AppLocalizations l10n, {
    required bool fromFiles,
  }) {
    final accepted = [..._attachments];
    String? problem;
    for (final attachment in picked) {
      final total = accepted.fold(0, (sum, file) => sum + file.sizeBytes);
      final extension = _extension(attachment.name);
      if (accepted.length >= maxAttachments) {
        problem = l10n.chatAttachmentsLimit(maxAttachments);
        break;
      } else if (fromFiles && heicExtensions.contains(extension)) {
        problem = l10n.chatHeicFromGallery;
      } else if (!documentExtensions.contains(extension) &&
          (fromFiles || !heicExtensions.contains(extension))) {
        problem = l10n.chatAttachmentTypeNotAllowed;
      } else if (attachment.sizeBytes > maxAttachmentBytes) {
        problem = l10n.chatAttachmentTooLarge(attachment.name);
      } else if (total + attachment.sizeBytes > maxAttachmentsTotalBytes) {
        problem = l10n.chatAttachmentsTooLarge;
      } else {
        accepted.add(attachment);
      }
    }
    setState(() => _attachments = accepted);
    if (problem != null) {
      _snack(problem);
    }
  }

  static String _extension(String name) {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _showMessageMenu(ChatMessage message, Offset position) async {
    final l10n = AppLocalizations.of(context);
    final canCopy = !message.isDeleted && (message.body ?? '').isNotEmpty;
    if (!canCopy && !message.canDelete) {
      return;
    }
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        position & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        if (!message.isDeleted && (message.body ?? '').isNotEmpty)
          PopupMenuItem(
            value: 'copy',
            child: ListTile(
              leading: const Icon(Icons.content_copy),
              title: Text(l10n.chatCopy),
            ),
          ),
        if (message.canDelete)
          PopupMenuItem(
            value: 'delete',
            child: ListTile(
              leading: Icon(
                Icons.delete,
                color: Theme.of(context).colorScheme.error,
              ),
              title: Text(
                l10n.chatDeleteMessage,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
      ],
    );
    if (!mounted) {
      return;
    }
    switch (action) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: message.body ?? ''));
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(l10n.chatCopied)));
        }
      case 'delete':
        try {
          await _api.deleteMessage(widget.conversationId, message.id);
          if (mounted) {
            setState(() {
              _messages = [
                for (final known in _messages)
                  known.id == message.id ? _deleted(known) : known,
              ];
            });
          }
        } catch (e) {
          _showError(e);
        }
    }
  }

  Future<void> _hide() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.chatHideTitle),
        content: Text(l10n.chatHideText),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.chatCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.chatHide),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      await _api.hide(widget.conversationId);
      if (mounted) {
        ref.invalidate(conversationsProvider);
        context.pop();
      }
    } catch (e) {
      _showError(e);
    }
  }

  Future<void> _showInfo() async {
    final conversation = _conversation;
    if (conversation == null) {
      return;
    }
    final client = context.inClientTheme;
    await (client
        ? showAppSheet<void>(context, builder: (_) => _info(conversation))
        : showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            isScrollControlled: true,
            builder: (_) => _info(conversation),
          ));
  }

  Widget _info(Conversation conversation) => _InfoSheet(
    conversation: conversation,
    accountId: _accountId(),
    subtitle: _subtitle(conversation, AppLocalizations.of(context)),
    onOpen: _openMedia,
    onClientsCanReply: (value) async {
      try {
        final updated = await _api.setClientsCanReply(conversation.id, value);
        if (mounted) {
          setState(() => _conversation = updated);
        }
        return updated;
      } catch (e) {
        _showError(e);
        return null;
      }
    },
  );

  /// Opens all the photos or files of the conversation, above its details.
  void _openMedia(AttachmentKind kind) {
    final conversation = _conversation;
    if (conversation == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => switch (kind) {
          AttachmentKind.photo => ConversationPhotosScreen(
            conversationId: conversation.id,
            title: conversation.title,
          ),
          AttachmentKind.file => ConversationFilesScreen(
            conversationId: conversation.id,
            title: conversation.title,
          ),
        },
      ),
    );
  }

  /// Opens a photo full screen among all the photos of the conversation: the
  /// ones loaded here, newest first, and the older ones as the user swipes to
  /// them.
  void _openPhoto(ChatAttachment photo) {
    final photos = [
      for (final message in _messages.reversed)
        if (!message.isDeleted)
          for (final item in ConversationAttachment.ofMessage(message).reversed)
            if (item.attachment.isImage) item,
    ];
    final index = photos.indexWhere((item) => item.attachment.id == photo.id);
    if (index < 0) return;
    openPhotoViewer(
      context,
      conversationId: widget.conversationId,
      photos: photos,
      initialIndex: index,
      hasOlder: _hasOlder,
    );
  }

  String? _accountId() => switch (ref.read(authControllerProvider)) {
    Authenticated(:final session) => session.accountId,
    _ => null,
  };

  void _showError(Object error, {bool sending = false}) {
    if (!mounted) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final status = error is ApiException ? error.statusCode : null;
    final message = sending && status != 404 && status != 413 && status != 422
        ? l10n.messagesSendError
        : messagesErrorMessage(error, l10n);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final conversation = _conversation;
    final error = _error;
    if (conversation == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: error == null
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 16,
                    children: [
                      const Icon(Icons.error_outline),
                      Text(
                        messagesErrorMessage(error, l10n, loading: true),
                        textAlign: TextAlign.center,
                      ),
                      OutlinedButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.refresh),
                        label: Text(l10n.messagesRetry),
                      ),
                    ],
                  ),
                ),
        ),
      );
    }

    final client = context.inClientTheme;
    return Scaffold(
      appBar: client
          ? null
          : AppBar(
              titleSpacing: 0,
              shape: Border(
                bottom: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              title: Row(
                spacing: 10,
                children: [
                  ConversationAvatar(
                    kind: conversation.kind,
                    title: conversation.title,
                    counterpart: conversation.counterpart,
                    size: 40,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          conversation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          _subtitle(conversation, l10n),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: l10n.chatInfo,
                  onPressed: _showInfo,
                  icon: const Icon(Icons.info_outline),
                ),
                if (conversation.canHide)
                  PopupMenuButton<void>(
                    itemBuilder: (_) => [
                      PopupMenuItem(onTap: _hide, child: Text(l10n.chatHide)),
                    ],
                  ),
              ],
            ),
      body: Column(
        children: [
          if (client)
            _ClientChatHeader(
              conversation: conversation,
              subtitle: _subtitle(conversation, l10n),
              onInfo: _showInfo,
              onHide: conversation.canHide ? _hide : null,
            ),
          Expanded(child: _messageList(conversation, l10n)),
          if (conversation.canWrite)
            _InputBar(
              controller: _input,
              sending: _sending,
              onSend: _send,
              attachments: _attachments,
              uploadProgress: _uploadProgress,
              onAttach: _sending ? null : _attach,
              onRemoveAttachment: (attachment) => setState(
                () => _attachments = [
                  for (final known in _attachments)
                    if (known != attachment) known,
                ],
              ),
            )
          else
            _Banner(
              icon: conversation.hasLeft || conversation.isClosed
                  ? Icons.info
                  : Icons.campaign,
              text: conversation.hasLeft
                  ? l10n.chatLeftBanner
                  : conversation.isClosed
                  ? l10n.chatClosedBanner
                  : l10n.chatReadOnlyBanner,
            ),
        ],
      ),
    );
  }

  Widget _messageList(Conversation conversation, AppLocalizations l10n) {
    if (_messages.isEmpty) {
      return Center(child: Text(l10n.chatEmpty));
    }
    final now = DateTime.now();
    final count = _messages.length + (_hasOlder ? 1 : 0);
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      itemCount: count,
      itemBuilder: (context, index) {
        if (index == _messages.length) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: _olderFailed && !_loadingOlder
                  ? TextButton.icon(
                      onPressed: _loadOlder,
                      icon: const Icon(Icons.refresh),
                      label: Text(l10n.chatLoadOlderError),
                    )
                  : const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
            ),
          );
        }
        final position = _messages.length - 1 - index;
        final message = _messages[position];
        final previous = position > 0 ? _messages[position - 1] : null;
        final next = position < _messages.length - 1
            ? _messages[position + 1]
            : null;
        final newDay =
            previous == null ||
            !isSameDay(previous.createdAt, message.createdAt);
        final startsChain =
            newDay ||
            message.createdAt.difference(previous.createdAt) >= messageChainGap;
        final startsRun =
            newDay || previous.senderAccountId != message.senderAccountId;
        final endsRun =
            next == null ||
            !isSameDay(next.createdAt, message.createdAt) ||
            next.senderAccountId != message.senderAccountId;
        return _MessageRow(
          // The list is reversed, so a new message takes the place of the
          // one before it: the key keeps a message's photos with it.
          key: ValueKey(message.id),
          conversationId: conversation.id,
          message: message,
          showName: conversation.isGroup && !message.isMine && startsRun,
          showAvatar: !message.isMine && endsRun,
          topGap: previous == null ? 0 : (startsChain || startsRun ? 14 : 3),
          startsChain: startsChain,
          timeLabel: formatChainTime(message.createdAt, l10n, now),
          tapped: _tappedId == message.id,
          onTap: () => setState(
            () => _tappedId = _tappedId == message.id ? null : message.id,
          ),
          onLongPress: (position) => _showMessageMenu(message, position),
          onOpenPhoto: _openPhoto,
        );
      },
    );
  }

  String _subtitle(Conversation conversation, AppLocalizations l10n) {
    if (!conversation.isGroup) {
      // A trainer writes to a trainee, a client to a trainer.
      final isTrainer = switch (ref.read(authControllerProvider)) {
        Authenticated(:final session) => session.activeRole == AppRole.trainer,
        _ => false,
      };
      return isTrainer ? l10n.chatTrainee : l10n.chatTrainer;
    }
    if (conversation.hasLeft) {
      return l10n.chatLeftBanner;
    }
    return [
      // The client app counts the trainers too.
      l10n.chatMembers(
        conversation.members.length +
            (context.inClientTheme ? conversation.leaders.length : 0),
      ),
      // The client app says only that clients cannot reply.
      if (!conversation.clientsCanReply)
        l10n.chatOnlyLeaders
      else if (!context.inClientTheme)
        l10n.chatClientsCanReply,
    ].join(' · ');
  }

  static ChatMessage _deleted(ChatMessage message) => ChatMessage(
    id: message.id,
    senderAccountId: message.senderAccountId,
    senderName: message.senderName,
    isMine: message.isMine,
    body: null,
    isDeleted: true,
    createdAt: message.createdAt,
    canDelete: false,
  );
}

/// Where a new attachment comes from.
enum _AttachmentSource { camera, gallery, document }

/// The header of a conversation in the client app: one row with a hairline
/// under it, the back arrow, the square avatar, the name with a grey line
/// under it and the details button.
class _ClientChatHeader extends StatelessWidget {
  const _ClientChatHeader({
    required this.conversation,
    required this.subtitle,
    required this.onInfo,
    required this.onHide,
  });

  final Conversation conversation;
  final String subtitle;
  final VoidCallback onInfo;

  /// Removes the conversation from the list; `null` when it cannot be.
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.background,
        border: Border(bottom: ct.hairline),
      ),
      child: SafeArea(
        bottom: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: ct.sizes.headerHeight),
          child: Row(
            children: [
              SizedBox(width: sp.xs),
              BackButton(color: c.ink),
              ConversationAvatar(
                kind: conversation.kind,
                title: conversation.title,
                counterpart: conversation.counterpart,
                size: ct.sizes.chatHeaderAvatar,
              ),
              SizedBox(width: sp.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      conversation.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ct.text.chatTitle,
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ct.text.meta,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: l10n.chatInfo,
                onPressed: onInfo,
                icon: Icon(
                  Icons.info_outline,
                  size: ct.sizes.icon,
                  color: c.ink,
                ),
              ),
              if (onHide case final hide?)
                PopupMenuButton<void>(
                  icon: Icon(
                    Icons.more_vert,
                    size: ct.sizes.icon,
                    color: c.ink,
                  ),
                  itemBuilder: (_) => [
                    PopupMenuItem(onTap: hide, child: Text(l10n.chatHide)),
                  ],
                ),
              SizedBox(width: sp.xs),
            ],
          ),
        ),
      ),
    );
  }
}

class _MessageRow extends StatelessWidget {
  const _MessageRow({
    super.key,
    required this.conversationId,
    required this.message,
    required this.showName,
    required this.showAvatar,
    required this.topGap,
    required this.startsChain,
    required this.timeLabel,
    required this.tapped,
    required this.onTap,
    required this.onLongPress,
    required this.onOpenPhoto,
  });

  final String conversationId;
  final ChatMessage message;

  /// Whether the sender's name is shown above the bubble: the first message
  /// of a run of someone else's messages in a group chat.
  final bool showName;

  /// Whether the sender's avatar is shown next to the bubble: the last message
  /// of a run of someone else's messages.
  final bool showAvatar;

  /// Space above the message; larger between different people's messages.
  final double topGap;

  /// Whether the message is the first of a chain (after a new day or a pause
  /// of [messageChainGap]), whose day and time are always shown above it.
  final bool startsChain;

  /// The day and time shown above the message, e.g. `wczoraj, 18:30`.
  final String timeLabel;

  /// Whether the user tapped the message, which shows its day and time above
  /// it.
  final bool tapped;
  final VoidCallback onTap;
  final ValueChanged<Offset> onLongPress;
  final ValueChanged<ChatAttachment> onOpenPhoto;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final mine = message.isMine;
    final background = message.isDeleted
        ? Colors.transparent
        : mine
        ? (tapped
              ? Color.lerp(scheme.primary, Colors.black, 0.2)!
              : scheme.primary)
        : (tapped
              ? scheme.surfaceContainerHighest
              : scheme.surfaceContainerHigh);
    final foreground = message.isDeleted
        ? scheme.outline
        : (mine ? scheme.onPrimary : scheme.onSurface);
    // The client app rounds its bubbles only slightly and gives them no tail.
    final client = context.inClientTheme;
    final radius = client
        ? Radius.circular(context.ct.shape.bubbleRadius)
        : const Radius.circular(18);
    final tail = client ? radius : const Radius.circular(6);
    final body = message.body ?? '';
    final attachments = message.isDeleted
        ? const <ChatAttachment>[]
        : message.attachments;

    final maxBubbleWidth = MediaQuery.sizeOf(context).width * 0.74;
    final bubble = GestureDetector(
      onTap: onTap,
      onLongPressStart: (details) => onLongPress(details.globalPosition),
      child: Container(
        constraints: BoxConstraints(maxWidth: maxBubbleWidth),
        padding: const EdgeInsets.symmetric(
          horizontal: _bubblePaddingX,
          vertical: 9,
        ),
        decoration: BoxDecoration(
          color: background,
          border: message.isDeleted
              ? Border.all(color: scheme.outlineVariant)
              : null,
          borderRadius: BorderRadius.only(
            topLeft: radius,
            topRight: radius,
            bottomLeft: mine ? radius : tail,
            bottomRight: mine ? tail : radius,
          ),
        ),
        child: Text(
          message.isDeleted ? l10n.messagesDeleted : body,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: foreground,
            fontStyle: message.isDeleted ? FontStyle.italic : null,
          ),
        ),
      ),
    );

    // Attachments above the text, as separate pieces of the same message.
    final content = attachments.isEmpty
        ? bubble
        : Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              MessageAttachments(
                conversationId: conversationId,
                message: message,
                maxWidth: maxBubbleWidth,
                onLongPress: onLongPress,
                onOpenPhoto: onOpenPhoto,
              ),
              if (body.isNotEmpty) bubble,
            ],
          );

    return Padding(
      padding: EdgeInsets.only(top: topGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (startsChain || tapped)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                timeLabel,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          if (showName)
            Padding(
              padding: const EdgeInsets.only(left: 52, bottom: 3),
              child: Text(
                message.senderName,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          Row(
            mainAxisAlignment: mine
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            // In the client app the avatar sits in the middle of a bubble of
            // up to two lines, and at the bottom of a longer one.
            crossAxisAlignment: client && _lines(context, maxBubbleWidth) <= 2
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.end,
            spacing: 8,
            children: [
              if (!mine)
                showAvatar
                    ? PersonAvatar(
                        name: message.senderName,
                        seed: message.senderAccountId,
                        size: 32,
                      )
                    : const SizedBox(width: 32),
              content,
            ],
          ),
        ],
      ),
    );
  }

  /// How many lines the text of the message takes in its bubble.
  int _lines(BuildContext context, double maxBubbleWidth) {
    final l10n = AppLocalizations.of(context);
    final painter = TextPainter(
      text: TextSpan(
        text: message.isDeleted ? l10n.messagesDeleted : message.body ?? '',
        style: Theme.of(context).textTheme.bodyLarge,
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxBubbleWidth - 2 * _bubblePaddingX);
    final lines = painter.computeLineMetrics().length;
    painter.dispose();
    return lines;
  }
}

/// Space between the side of a bubble and its text.
const _bubblePaddingX = 12.0;

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.sending,
    required this.onSend,
    required this.attachments,
    required this.uploadProgress,
    required this.onAttach,
    required this.onRemoveAttachment,
  });

  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;

  /// Files picked to go with the message, shown above the text field.
  final List<OutgoingAttachment> attachments;

  /// How much of the attachments has been uploaded, while they are sent.
  final double? uploadProgress;

  /// Adds an attachment; `null` while a message is being sent.
  final VoidCallback? onAttach;
  final ValueChanged<OutgoingAttachment> onRemoveAttachment;

  @override
  Widget build(BuildContext context) {
    if (context.inClientTheme) return _client(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final progress = uploadProgress;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (attachments.isNotEmpty)
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(8, 4, 0, 8),
                  itemCount: attachments.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, index) => _PendingAttachment(
                    attachment: attachments[index],
                    onRemove: sending
                        ? null
                        : () => onRemoveAttachment(attachments[index]),
                  ),
                ),
              ),
            if (progress != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 4, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 4,
                  children: [
                    LinearProgressIndicator(
                      value: progress,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    Text(
                      l10n.chatSendingAttachments((progress * 100).round()),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              spacing: 4,
              children: [
                IconButton(
                  tooltip: l10n.chatAttach,
                  onPressed: onAttach,
                  icon: const Icon(Icons.add_circle_outline),
                ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: maxMessageLength,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: l10n.chatInputHint,
                      counterText: '',
                      filled: true,
                      fillColor: scheme.surfaceContainerHigh,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton.filled(
                  tooltip: l10n.chatSend,
                  onPressed: sending ? null : onSend,
                  iconSize: 24,
                  style: IconButton.styleFrom(
                    fixedSize: const Size(48, 48),
                    // Round in the client app too, where buttons are square.
                    shape: const CircleBorder(),
                  ),
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

extension on _InputBar {
  /// The client app's input: the picked files with their sending progress,
  /// then "+" in the accent colour, a hairline-framed field and the send
  /// arrow.
  Widget _client(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final progress = uploadProgress;
    final frame = OutlineInputBorder(
      borderRadius: ct.radius,
      borderSide: ct.hairline,
    );
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(top: ct.hairline)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(sp.xs, sp.s, sp.xs, sp.s),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (attachments.isNotEmpty)
                SizedBox(
                  height: ct.sizes.attachmentThumb + sp.s,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.fromLTRB(sp.s, 0, sp.s, sp.s),
                    itemCount: attachments.length,
                    separatorBuilder: (_, _) => SizedBox(width: sp.s),
                    itemBuilder: (_, index) => _ClientPendingAttachment(
                      attachment: attachments[index],
                      onRemove: sending
                          ? null
                          : () => onRemoveAttachment(attachments[index]),
                    ),
                  ),
                ),
              if (progress != null)
                Padding(
                  padding: EdgeInsets.fromLTRB(sp.s, 0, sp.s, sp.s),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: sp.xs,
                    children: [
                      Text(
                        l10n.chatSendingAttachments((progress * 100).round()),
                        style: ct.text.meta,
                      ),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: ct.sizes.progressLine,
                        color: c.accent,
                        backgroundColor: c.line,
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  IconButton(
                    tooltip: l10n.chatAttach,
                    onPressed: onAttach,
                    icon: Icon(Icons.add, size: ct.sizes.navIcon),
                    color: c.accent,
                    disabledColor: c.faint,
                  ),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: maxMessageLength,
                      textCapitalization: TextCapitalization.sentences,
                      style: ct.text.body,
                      decoration: InputDecoration(
                        hintText: l10n.chatInputHint,
                        hintStyle: ct.text.body.copyWith(color: c.muted),
                        counterText: '',
                        filled: false,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: sp.m,
                          vertical: sp.m,
                        ),
                        border: frame,
                        enabledBorder: frame,
                        focusedBorder: frame.copyWith(
                          borderSide: ct.hairline.copyWith(color: c.ink),
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: l10n.chatSend,
                    onPressed: sending ? null : onSend,
                    icon: Icon(Icons.send_outlined, size: ct.sizes.navIcon),
                    color: c.accent,
                    disabledColor: c.faint,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A file picked for the next message in the client app: a photo's square
/// thumbnail, or a chip with the file's icon, name and size, each with a
/// small dark X that takes it out, hidden while the message is sent.
class _ClientPendingAttachment extends StatelessWidget {
  const _ClientPendingAttachment({
    required this.attachment,
    required this.onRemove,
  });

  final OutgoingAttachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final c = ct.colors;
    final sp = ct.spacing;
    final s = ct.sizes;
    final pixels = MediaQuery.devicePixelRatioOf(context);
    final remove = onRemove == null
        ? null
        : Tooltip(
            message: l10n.chatRemoveAttachment,
            child: InkWell(
              onTap: onRemove,
              child: Container(
                width: s.attachmentRemove,
                height: s.attachmentRemove,
                color: c.removeBadge,
                child: Icon(
                  Icons.close,
                  size: s.attachmentRemoveGlyph,
                  color: c.onRemoveBadge,
                ),
              ),
            ),
          );
    if (attachment.isImage) {
      return SizedBox.square(
        dimension: s.attachmentThumb,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: c.surface,
              child: Image.file(
                File(attachment.path),
                fit: BoxFit.cover,
                cacheWidth: (s.attachmentThumb * pixels).round(),
                errorBuilder: (_, _, _) =>
                    Icon(Icons.image_outlined, color: c.muted),
              ),
            ),
            if (remove != null) Positioned(top: 0, right: 0, child: remove),
          ],
        ),
      );
    }
    return Container(
      width: s.attachmentChipWidth,
      height: s.attachmentThumb,
      padding: EdgeInsets.only(left: sp.s),
      decoration: BoxDecoration(
        border: Border.all(color: c.line, width: ct.shape.hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: sp.m),
            child: Icon(Icons.description_outlined, size: s.icon, color: c.ink),
          ),
          SizedBox(width: sp.s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  attachment.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ct.text.rowTitle,
                ),
                Text(formatFileSize(attachment.sizeBytes), style: ct.text.meta),
              ],
            ),
          ),
          SizedBox(width: sp.xs),
          remove ?? SizedBox(width: s.attachmentRemove),
        ],
      ),
    );
  }
}

/// A file picked for the next message: a photo's thumbnail or a document's
/// icon and name, with a button that takes it out.
class _PendingAttachment extends StatelessWidget {
  const _PendingAttachment({required this.attachment, required this.onRemove});

  final OutgoingAttachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pixels = MediaQuery.devicePixelRatioOf(context);
    final Widget preview = attachment.isImage
        ? Image.file(
            File(attachment.path),
            fit: BoxFit.cover,
            cacheWidth: (64 * pixels).round(),
            errorBuilder: (_, _, _) =>
                Icon(Icons.image_outlined, color: scheme.onSurfaceVariant),
          )
        : Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 2,
              children: [
                Icon(
                  Icons.description_outlined,
                  size: 22,
                  color: scheme.onSurfaceVariant,
                ),
                Text(
                  attachment.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 9),
                ),
              ],
            ),
          );
    return SizedBox.square(
      dimension: 64,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ColoredBox(
                color: scheme.surfaceContainerHigh,
                child: Center(child: preview),
              ),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: Material(
              color: scheme.inverseSurface,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: Tooltip(
                  message: l10n.chatRemoveAttachment,
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      Icons.close,
                      size: 14,
                      color: scheme.onInverseSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 14),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 12,
          children: [
            Icon(icon, size: 20, color: scheme.primary),
            Flexible(child: Text(text, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}

/// The details of a conversation: the person of a 1:1 conversation or the
/// title, people and settings of a group or class chat, and the way to all
/// its photos and files.
class _InfoSheet extends StatefulWidget {
  const _InfoSheet({
    required this.conversation,
    required this.accountId,
    required this.subtitle,
    required this.onOpen,
    required this.onClientsCanReply,
  });

  final Conversation conversation;
  final String? accountId;

  /// Who the other person of a 1:1 conversation is, e.g. `klient`.
  final String subtitle;

  /// Opens all the photos or all the files of the conversation.
  final ValueChanged<AttachmentKind> onOpen;
  final Future<Conversation?> Function(bool value) onClientsCanReply;

  @override
  State<_InfoSheet> createState() => _InfoSheetState();
}

class _InfoSheetState extends State<_InfoSheet> {
  /// Members shown before "show all".
  static const _collapsedMembers = 5;

  late Conversation _conversation = widget.conversation;
  bool _showAll = false;
  bool _saving = false;

  Future<void> _setClientsCanReply(bool value) async {
    setState(() => _saving = true);
    final updated = await widget.onClientsCanReply(value);
    if (mounted) {
      setState(() {
        _saving = false;
        if (updated != null) {
          _conversation = updated;
        }
      });
    }
  }

  /// The client app's details (#281): a client sheet with "Informacje o
  /// czacie", the person or chat, "Zdjęcia" and "Pliki", then for a group
  /// its people and, for its leader, whether clients can reply.
  Widget _client(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ct = context.ct;
    final sp = ct.spacing;
    final members = _showAll
        ? _conversation.members
        : _conversation.members.take(_collapsedMembers).toList();
    return AppSheet(
      kicker: l10n.chatInfo,
      children: [
        SizedBox(height: sp.s),
        Row(
          children: [
            ConversationAvatar(
              kind: _conversation.kind,
              title: _conversation.title,
              counterpart: _conversation.counterpart,
              size: ct.sizes.avatar,
            ),
            SizedBox(width: sp.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_conversation.title, style: ct.text.chatInfoName),
                  Text(widget.subtitle, style: ct.text.meta),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: sp.xl),
        Row(
          children: [
            Expanded(
              child: _MediaButton(
                icon: Icons.photo_library_outlined,
                label: l10n.chatPhotos,
                onTap: () => widget.onOpen(AttachmentKind.photo),
              ),
            ),
            SizedBox(width: sp.s),
            Expanded(
              child: _MediaButton(
                icon: Icons.insert_drive_file_outlined,
                label: l10n.chatFiles,
                onTap: () => widget.onOpen(AttachmentKind.file),
              ),
            ),
          ],
        ),
        if (_conversation.isLeader)
          Container(
            margin: EdgeInsets.only(top: sp.xl),
            padding: EdgeInsets.only(top: sp.m),
            decoration: BoxDecoration(border: Border(top: ct.hairline)),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: sp.xxs,
                    children: [
                      Text(l10n.newChatClientsReply, style: ct.text.rowTitle),
                      Text(l10n.chatRepliesHint, style: ct.text.meta),
                    ],
                  ),
                ),
                SizedBox(width: sp.m),
                AppSwitch(
                  value: _conversation.clientsCanReply,
                  semanticLabel: l10n.newChatClientsReply,
                  onChanged: _saving ? null : _setClientsCanReply,
                ),
              ],
            ),
          ),
        if (_conversation.isGroup) ...[
          SizedBox(height: sp.l),
          _ClientSection(l10n.chatLeaders),
          for (final person in _conversation.leaders)
            _clientPerson(person, l10n),
          _ClientSection(l10n.chatMembersHeader(_conversation.members.length)),
          for (final person in members) _clientPerson(person, l10n),
          if (!_showAll && _conversation.members.length > _collapsedMembers)
            Padding(
              padding: EdgeInsets.only(top: sp.s),
              child: AppButton.ghost(
                label: l10n.chatShowAll,
                onPressed: () => setState(() => _showAll = true),
              ),
            ),
        ],
      ],
    );
  }

  Widget _clientPerson(ChatPerson person, AppLocalizations l10n) {
    final ct = context.ct;
    return Container(
      padding: EdgeInsets.symmetric(vertical: ct.spacing.s),
      decoration: BoxDecoration(border: Border(bottom: ct.hairline)),
      child: Row(
        children: [
          PersonAvatar(
            name: person.displayName,
            seed: person.accountId,
            size: ct.sizes.avatarSmall,
          ),
          SizedBox(width: ct.spacing.m),
          Expanded(
            child: Text(
              person.accountId == widget.accountId
                  ? l10n.chatYou(person.displayName)
                  : person.displayName,
              style: ct.text.body,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (context.inClientTheme) return _client(context);
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final members = _showAll
        ? _conversation.members
        : _conversation.members.take(_collapsedMembers).toList();
    final section = theme.textTheme.labelLarge?.copyWith(
      color: theme.colorScheme.primary,
    );
    final counterpart = _conversation.counterpart;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.8,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            if (_conversation.isGroup)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  _conversation.title,
                  style: theme.textTheme.titleLarge,
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Row(
                  spacing: 14,
                  children: [
                    PersonAvatar(
                      name: _conversation.title,
                      seed: counterpart?.accountId ?? _conversation.id,
                      size: 48,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _conversation.title,
                            style: theme.textTheme.titleLarge,
                          ),
                          Text(
                            widget.subtitle,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: _MediaButton(
                      icon: Icons.photo_library_outlined,
                      label: l10n.chatPhotos,
                      onTap: () => widget.onOpen(AttachmentKind.photo),
                    ),
                  ),
                  Expanded(
                    child: _MediaButton(
                      icon: Icons.insert_drive_file_outlined,
                      label: l10n.chatFiles,
                      onTap: () => widget.onOpen(AttachmentKind.file),
                    ),
                  ),
                ],
              ),
            ),
            if (_conversation.isLeader)
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                title: Text(l10n.newChatClientsReply),
                subtitle: Text(l10n.chatRepliesHint),
                value: _conversation.clientsCanReply,
                onChanged: _saving
                    ? null
                    : (value) async {
                        setState(() => _saving = true);
                        final updated = await widget.onClientsCanReply(value);
                        if (mounted) {
                          setState(() {
                            _saving = false;
                            if (updated != null) {
                              _conversation = updated;
                            }
                          });
                        }
                      },
              ),
            if (_conversation.isGroup) ...[
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 4),
                child: Text(l10n.chatLeaders, style: section),
              ),
              for (final person in _conversation.leaders) _person(person, l10n),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
                child: Text(
                  l10n.chatMembersHeader(_conversation.members.length),
                  style: section,
                ),
              ),
              for (final person in members) _person(person, l10n),
              if (!_showAll && _conversation.members.length > _collapsedMembers)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: const Icon(Icons.expand_more),
                  title: Text(l10n.chatShowAll),
                  onTap: () => setState(() => _showAll = true),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _person(ChatPerson person, AppLocalizations l10n) => ListTile(
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
    leading: PersonAvatar(
      name: person.displayName,
      seed: person.accountId,
      size: 32,
    ),
    title: Text(
      person.accountId == widget.accountId
          ? l10n.chatYou(person.displayName)
          : person.displayName,
      style: Theme.of(context).textTheme.bodyLarge,
    ),
  );
}

/// A small grey heading of the client app's chat details ("Prowadzący").
class _ClientSection extends StatelessWidget {
  const _ClientSection(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final ct = context.ct;
    return Padding(
      padding: EdgeInsets.only(top: ct.spacing.l, bottom: ct.spacing.xs),
      child: Text(text, style: ct.text.caption),
    );
  }
}

/// One of the ways from a conversation's details to all its photos or files.
class _MediaButton extends StatelessWidget {
  const _MediaButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The client app: an ordinary secondary button with the icon.
    if (context.inClientTheme) {
      return AppButton(
        label: label,
        icon: icon,
        expand: true,
        onPressed: onTap,
      );
    }
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: Column(
            spacing: 6,
            children: [
              Icon(icon, color: scheme.primary),
              Text(label, style: theme.textTheme.labelLarge),
            ],
          ),
        ),
      ),
    );
  }
}
