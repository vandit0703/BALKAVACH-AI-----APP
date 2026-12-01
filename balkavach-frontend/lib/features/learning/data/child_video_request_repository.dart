import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/json_utils.dart';
import '../../authentication/presentation/session_controller.dart';

@immutable
class ChildVideoPermissionRequest {
  const ChildVideoPermissionRequest({
    required this.id,
    required this.childId,
    required this.videoId,
    required this.youtubeVideoId,
    required this.title,
    required this.thumbnailUrl,
    required this.status,
    required this.requestedAt,
    this.decidedAt,
  });

  factory ChildVideoPermissionRequest.fromJson(Map<String, dynamic> json) =>
      ChildVideoPermissionRequest(
        id: json['id'] as String,
        childId: json['child_id'] as String,
        videoId: json['video_id'] as String,
        youtubeVideoId: json['youtube_video_id'] as String,
        title: json['title'] as String,
        thumbnailUrl: json['thumbnail_url'] as String,
        status: json['status'] as String,
        requestedAt: DateTime.parse(json['requested_at'] as String),
        decidedAt: json['decided_at'] == null
            ? null
            : DateTime.parse(json['decided_at'] as String),
      );

  final String id;
  final String childId;
  final String videoId;
  final String youtubeVideoId;
  final String title;
  final String thumbnailUrl;
  final String status;
  final DateTime requestedAt;
  final DateTime? decidedAt;
}

class ChildVideoRequestRepository {
  ChildVideoRequestRepository(this._dio);

  final Dio _dio;

  Future<List<ChildVideoPermissionRequest>> childRequests() => guardApi(
    () async {
      final response = await _dio.get<List<dynamic>>(
        '/api/v1/video-requests/me',
      );
      return parseJsonList(response.data, ChildVideoPermissionRequest.fromJson);
    },
  );

  Future<ChildVideoPermissionRequest> request({
    required String youtubeVideoId,
    required String title,
    required String thumbnailUrl,
  }) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/video-requests/me',
      data: {
        'youtube_video_id': youtubeVideoId,
        'title': title,
        'thumbnail_url': thumbnailUrl,
      },
    );
    return ChildVideoPermissionRequest.fromJson(response.data!);
  });

  Future<List<ChildVideoPermissionRequest>> familyChildRequests({
    required String familyId,
    required String childId,
  }) => guardApi(() async {
    final response = await _dio.get<List<dynamic>>(
      '/api/v1/video-requests/families/$familyId/children/$childId',
    );
    return parseJsonList(response.data, ChildVideoPermissionRequest.fromJson);
  });

  Future<void> decide({
    required String familyId,
    required String childId,
    required String requestId,
    required String action,
  }) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/video-requests/families/$familyId/children/$childId/$requestId/decision',
      data: {'action': action},
    );
  });
}

final childVideoRequestRepositoryProvider =
    Provider<ChildVideoRequestRepository>(
      (ref) => ChildVideoRequestRepository(ref.watch(apiDioProvider)),
    );

final childVideoRequestsProvider = FutureProvider.autoDispose
    .family<List<ChildVideoPermissionRequest>, String>((ref, childId) {
      ref.watch(sessionUserIdProvider);
      return ref.watch(childVideoRequestRepositoryProvider).childRequests();
    });

final familyChildVideoRequestsProvider = FutureProvider.autoDispose
    .family<List<ChildVideoPermissionRequest>, (String, String)>((ref, args) {
      ref.watch(sessionUserIdProvider);
      return ref
          .watch(childVideoRequestRepositoryProvider)
          .familyChildRequests(familyId: args.$1, childId: args.$2);
    });
