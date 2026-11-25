import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Which chats the client's list shows: Wszystkie, Prywatne or Grupowe.
enum ChatListFilter { all, private, group }

final chatListFilterStorageProvider = Provider<FlutterSecureStorage>(
  (ref) => const FlutterSecureStorage(),
);

/// The client's chat list filter. Unlike the rest of a tab it is kept when
/// the client switches tabs, and on this device after the app restarts, per
/// account.
class ChatListFilterController extends Notifier<ChatListFilter> {
  ChatListFilterController(this.accountId);

  final String accountId;

  /// Set once the client picks a filter, so a late read does not undo it.
  var _picked = false;

  String get _key => 'client_chat_filter.$accountId';

  @override
  ChatListFilter build() {
    unawaited(_restore());
    return ChatListFilter.all;
  }

  Future<void> _restore() async {
    try {
      final value = await ref
          .read(chatListFilterStorageProvider)
          .read(key: _key);
      if (_picked) return;
      for (final filter in ChatListFilter.values) {
        if (filter.name == value) state = filter;
      }
    } catch (_) {
      // Without storage the list starts on Wszystkie.
    }
  }

  void set(ChatListFilter filter) {
    _picked = true;
    state = filter;
    unawaited(
      ref
          .read(chatListFilterStorageProvider)
          .write(key: _key, value: filter.name)
          .catchError((_) {}),
    );
  }
}

final chatListFilterProvider =
    NotifierProvider.family<ChatListFilterController, ChatListFilter, String>(
      ChatListFilterController.new,
    );
