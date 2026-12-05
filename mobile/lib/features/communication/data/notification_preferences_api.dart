import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/core/network/api_exception.dart';
import 'package:mobile/core/network/dio_provider.dart';

/// The preferences of one login in one role (`CLIENT` or `TRAINER`).
typedef NotificationPreferencesScope = ({String accountId, String role});

/// Whether notifications of one type are shown on the phone screen and kept
/// in the app's inbox.
class NotificationPreference {
  const NotificationPreference({
    required this.type,
    required this.push,
    required this.inApp,
    this.leadTimesMinutes = const [],
  });

  factory NotificationPreference.fromJson(Map<String, dynamic> json) =>
      NotificationPreference(
        type: json['type'] as String,
        push: json['push'] as bool,
        inApp: json['inApp'] as bool,
        leadTimesMinutes: [
          for (final minutes in (json['leadTimesMinutes'] as List?) ?? const [])
            minutes as int,
        ],
      );

  /// e.g. `CLASS_REMINDER`.
  final String type;
  final bool push;
  final bool inApp;

  /// For a reminder: how long before the start the studio sends it, longest
  /// first.
  final List<int> leadTimesMinutes;

  NotificationPreference copyWith({bool? push, bool? inApp}) =>
      NotificationPreference(
        type: type,
        push: push ?? this.push,
        inApp: inApp ?? this.inApp,
        leadTimesMinutes: leadTimesMinutes,
      );

  Map<String, dynamic> toChangeJson() => {
    'type': type,
    'push': push,
    'inApp': inApp,
  };
}

class NotificationPreferencesApi {
  const NotificationPreferencesApi(this._dio);

  final Dio _dio;

  static const _path = '/api/v1/me/notification-preferences';

  /// The types the studio sends to the role, with their channels.
  Future<List<NotificationPreference>> fetch(String role) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        _path,
        queryParameters: {'role': role},
      );
      return _items(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  /// Sets the channels of the given types; returns all the role's
  /// preferences after the change.
  Future<List<NotificationPreference>> update(
    String role,
    List<NotificationPreference> changes,
  ) async {
    try {
      final response = await _dio.put<Map<String, dynamic>>(
        _path,
        queryParameters: {'role': role},
        data: {
          'items': [for (final change in changes) change.toChangeJson()],
        },
      );
      return _items(response.data!);
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  static List<NotificationPreference> _items(Map<String, dynamic> json) => [
    for (final item in json['items'] as List)
      NotificationPreference.fromJson(item as Map<String, dynamic>),
  ];
}

final notificationPreferencesApiProvider = Provider<NotificationPreferencesApi>(
  (ref) => NotificationPreferencesApi(ref.watch(dioProvider)),
);

/// The role's preferences, changed right away when the person flips a switch.
class NotificationPreferencesController
    extends AsyncNotifier<List<NotificationPreference>> {
  NotificationPreferencesController(this.scope);

  final NotificationPreferencesScope scope;

  NotificationPreferencesApi get _api =>
      ref.read(notificationPreferencesApiProvider);

  @override
  Future<List<NotificationPreference>> build() => _api.fetch(scope.role);

  /// Sets both channels of the types: shown at once, saved in the background.
  /// On failure the previous values come back and the error is rethrown.
  Future<void> change(
    Iterable<String> types, {
    required bool push,
    required bool inApp,
  }) async {
    final previous = state.value;
    if (previous == null) return;
    final selected = types.toSet();
    final changes = [
      for (final item in previous)
        if (selected.contains(item.type))
          item.copyWith(push: push, inApp: inApp),
    ];
    if (changes.isEmpty) return;
    state = AsyncData([
      for (final item in previous)
        if (selected.contains(item.type))
          item.copyWith(push: push, inApp: inApp)
        else
          item,
    ]);
    try {
      state = AsyncData(await _api.update(scope.role, changes));
    } catch (_) {
      state = AsyncData(previous);
      rethrow;
    }
  }
}

final notificationPreferencesProvider = AsyncNotifierProvider.autoDispose
    .family<
      NotificationPreferencesController,
      List<NotificationPreference>,
      NotificationPreferencesScope
    >(NotificationPreferencesController.new);
