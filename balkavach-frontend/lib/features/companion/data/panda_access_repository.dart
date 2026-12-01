import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/network/api_client.dart';
import '../../authentication/presentation/session_controller.dart';

@immutable
class PandaAccessSettings {
  const PandaAccessSettings({
    required this.childId,
    required this.chatEnabled,
    required this.voiceEnabled,
    required this.textEnabled,
    required this.speechRecognitionEnabled,
  });

  factory PandaAccessSettings.fromJson(Map<String, dynamic> json) =>
      PandaAccessSettings(
        childId: json['child_id'] as String,
        chatEnabled: json['chat_enabled'] as bool? ?? true,
        voiceEnabled: json['voice_enabled'] as bool? ?? true,
        textEnabled: json['text_enabled'] as bool? ?? true,
        speechRecognitionEnabled:
            json['speech_recognition_enabled'] as bool? ?? true,
      );

  final String childId;
  final bool chatEnabled;
  final bool voiceEnabled;
  final bool textEnabled;
  final bool speechRecognitionEnabled;

  Map<String, dynamic> toJson() => {
    'chat_enabled': chatEnabled,
    'voice_enabled': voiceEnabled,
    'text_enabled': textEnabled,
    'speech_recognition_enabled': speechRecognitionEnabled,
  };

  PandaAccessSettings copyWith({
    bool? chatEnabled,
    bool? voiceEnabled,
    bool? textEnabled,
    bool? speechRecognitionEnabled,
  }) => PandaAccessSettings(
    childId: childId,
    chatEnabled: chatEnabled ?? this.chatEnabled,
    voiceEnabled: voiceEnabled ?? this.voiceEnabled,
    textEnabled: textEnabled ?? this.textEnabled,
    speechRecognitionEnabled:
        speechRecognitionEnabled ?? this.speechRecognitionEnabled,
  );
}

class PandaAccessRepository {
  PandaAccessRepository(this._dio);

  final Dio _dio;

  Future<PandaAccessSettings> getSettings(String familyId, String childId) =>
      guardApi(() async {
        final response = await _dio.get<Map<String, dynamic>>(
          '/api/v1/settings/families/$familyId/children/$childId/panda-access',
        );
        return PandaAccessSettings.fromJson(response.data!);
      });

  Future<PandaAccessSettings> childSettings() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/companion/access',
    );
    return PandaAccessSettings.fromJson(response.data!);
  });

  Future<PandaAccessSettings> update(
    String familyId,
    PandaAccessSettings settings,
  ) => guardApi(() async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/api/v1/settings/families/$familyId/children/${settings.childId}/panda-access',
      data: settings.toJson(),
    );
    return PandaAccessSettings.fromJson(response.data!);
  });
}

final pandaAccessRepositoryProvider = Provider<PandaAccessRepository>(
  (ref) => PandaAccessRepository(ref.watch(apiDioProvider)),
);

final pandaAccessSettingsProvider = FutureProvider.autoDispose
    .family<PandaAccessSettings, (String, String)>((ref, args) {
      ref.watch(sessionUserIdProvider);
      return ref
          .watch(pandaAccessRepositoryProvider)
          .getSettings(args.$1, args.$2);
    });

final childPandaAccessSettingsProvider =
    FutureProvider.autoDispose<PandaAccessSettings>(
      (ref) => ref.watch(pandaAccessRepositoryProvider).childSettings(),
    );
