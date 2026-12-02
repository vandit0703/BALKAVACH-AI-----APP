import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/network/api_client.dart';
import '../../authentication/presentation/session_controller.dart';

/// The two feeds a parent turns on or off for a child.
enum FeedKind { videos, shorts }

/// What the apps show for one feed.
enum FeedAccessStatus {
  enabled,
  disabled,

  /// The child asked; a parent has not answered yet.
  pending;

  static FeedAccessStatus parse(Object? value) => switch (value) {
    'enabled' => enabled,
    'pending' => pending,
    // Anything unknown is treated as off: the server is the authority and
    // the feeds stay empty without its permission anyway.
    _ => disabled,
  };
}

/// One child's server-side feed permission (`/api/v1/feed-permission`).
///
/// It is a one-time parent permission for the video and Shorts feeds, not an
/// approval of individual videos: every content-safety rule and the daily
/// video time still apply on the server.
@immutable
class FeedPermission {
  const FeedPermission({
    required this.childId,
    required this.available,
    required this.videosStatus,
    required this.shortsStatus,
    required this.requestStatus,
    required this.canRequest,
    this.requestAvailableAt,
  });

  factory FeedPermission.fromJson(Map<String, dynamic> json) => FeedPermission(
    childId: json['child_id'] as String,
    available: json['available'] as bool? ?? false,
    videosStatus: FeedAccessStatus.parse(json['videos_status']),
    shortsStatus: FeedAccessStatus.parse(json['shorts_status']),
    requestStatus: json['request_status'] as String? ?? 'none',
    canRequest: json['can_request'] as bool? ?? false,
    requestAvailableAt: json['request_available_at'] == null
        ? null
        : DateTime.tryParse(json['request_available_at'] as String),
  );

  final String childId;

  /// False while the server has not been migrated: nothing can be requested.
  final bool available;
  final FeedAccessStatus videosStatus;
  final FeedAccessStatus shortsStatus;

  /// `none`, `pending`, `approved` or `rejected`.
  final String requestStatus;

  /// The child may send a request now (the server enforces it too).
  final bool canRequest;

  /// After a parent said no or turned access off: when the child may ask again.
  final DateTime? requestAvailableAt;

  FeedAccessStatus statusOf(FeedKind kind) =>
      kind == FeedKind.videos ? videosStatus : shortsStatus;

  bool allows(FeedKind kind) => statusOf(kind) == FeedAccessStatus.enabled;

  bool get videosEnabled => allows(FeedKind.videos);
  bool get shortsEnabled => allows(FeedKind.shorts);
  bool get isPending => requestStatus == 'pending';
}

class FeedPermissionRepository {
  FeedPermissionRepository(this._dio);

  final Dio _dio;

  static String _parentPath(String familyId, String childId) =>
      '/api/v1/feed-permission/families/$familyId/children/$childId';

  /// The signed-in child's permission.
  Future<FeedPermission> mine() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/feed-permission/me',
    );
    return FeedPermission.fromJson(response.data!);
  });

  /// The child's one-time request. Safe to repeat: the server keeps a single
  /// pending request and notifies parents once.
  Future<FeedPermission> request() => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/feed-permission/me/request',
    );
    return FeedPermission.fromJson(response.data!);
  });

  Future<FeedPermission> forChild(String familyId, String childId) =>
      guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          _parentPath(familyId, childId),
        );
        return FeedPermission.fromJson(response.data!);
      });

  Future<FeedPermission> set({
    required String familyId,
    required String childId,
    required bool videosEnabled,
    required bool shortsEnabled,
  }) => guardApi(() async {
    final response = await _dio.put<Map<String, dynamic>>(
      _parentPath(familyId, childId),
      data: {'videos_enabled': videosEnabled, 'shorts_enabled': shortsEnabled},
    );
    return FeedPermission.fromJson(response.data!);
  });

  /// `approve` turns both feeds on; `reject` leaves them as they are.
  Future<FeedPermission> decide({
    required String familyId,
    required String childId,
    required String action,
  }) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '${_parentPath(familyId, childId)}/decision',
      data: {'action': action},
    );
    return FeedPermission.fromJson(response.data!);
  });
}

final feedPermissionRepositoryProvider = Provider<FeedPermissionRepository>(
  (ref) => FeedPermissionRepository(ref.watch(apiDioProvider)),
);

/// The signed-in child's feed permission.
final childFeedPermissionProvider = FutureProvider.autoDispose<FeedPermission>((
  ref,
) {
  ref.watch(sessionUserIdProvider);
  return ref.watch(feedPermissionRepositoryProvider).mine();
});

/// A parent's view of one child's feed permission: `(familyId, childId)`.
final familyChildFeedPermissionProvider = FutureProvider.autoDispose
    .family<FeedPermission, (String, String)>((ref, args) {
      ref.watch(sessionUserIdProvider);
      return ref
          .watch(feedPermissionRepositoryProvider)
          .forChild(args.$1, args.$2);
    });
