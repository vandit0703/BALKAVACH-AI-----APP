import 'package:flutter/foundation.dart';

import 'mission_titles.dart';

DateTime? _parseDate(Object? value) =>
    value == null ? null : DateTime.parse(value as String);

/// `TaskCategoryPublic`.
@immutable
class TaskCategory {
  const TaskCategory({
    required this.id,
    required this.name,
    this.description,
    this.iconName,
    this.isDefault = false,
  });

  factory TaskCategory.fromJson(Map<String, dynamic> json) => TaskCategory(
    id: json['id'] as String,
    name: json['name'] as String,
    description: json['description'] as String?,
    iconName: json['icon_name'] as String?,
    isDefault: json['is_default'] as bool? ?? false,
  );

  final String id;
  final String name;
  final String? description;
  final String? iconName;
  final bool isDefault;

  @override
  bool operator ==(Object other) =>
      other is TaskCategory && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

/// `TaskPublic`, called a "mission" in the UI.
@immutable
class Mission {
  const Mission({
    required this.id,
    required this.familyId,
    required this.createdBy,
    required this.title,
    required this.starReward,
    required this.xpReward,
    required this.isActive,
    required this.createdAt,
    this.categoryId,
    this.assignedChildId,
    this.description,
    this.dueAt,
    this.requiredVideoSeconds,
    this.rewardVideoSeconds,
    this.isCustom,
  });

  factory Mission.fromJson(Map<String, dynamic> json) => Mission(
    id: json['id'] as String,
    familyId: json['family_id'] as String,
    categoryId: json['category_id'] as String?,
    createdBy: json['created_by'] as String,
    assignedChildId: json['assigned_child_id'] as String?,
    title: json['title'] as String,
    description: json['description'] as String?,
    starReward: json['star_reward'] as int? ?? 0,
    xpReward: json['xp_reward'] as int? ?? 0,
    dueAt: _parseDate(json['due_at']),
    requiredVideoSeconds: (json['required_video_seconds'] as num?)?.toInt(),
    rewardVideoSeconds: (json['reward_video_seconds'] as num?)?.toInt(),
    isCustom: json['is_custom'] as bool?,
    isActive: json['is_active'] as bool? ?? true,
    createdAt: DateTime.parse(json['created_at'] as String),
  );

  final String id;
  final String familyId;
  final String? categoryId;
  final String createdBy;
  final String? assignedChildId;
  final String title;

  /// The title as a child reads it (no age range). [title] stays as stored.
  String get childTitle => childFacingMissionTitle(title);
  final String? description;
  final int starReward;
  final int xpReward;
  final DateTime? dueAt;
  final int? requiredVideoSeconds;

  /// Video seconds the parent set for this mission (granted on approval,
  /// within the daily limit). `null` for a daily mission, a legacy mission or
  /// an older server: those earn the standard amount.
  final int? rewardVideoSeconds;

  /// `false` for a daily mission the child chose (its reward is fixed);
  /// `null` from an older server.
  final bool? isCustom;
  final bool isActive;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is Mission &&
      other.id == id &&
      other.title == title &&
      other.description == description &&
      other.starReward == starReward &&
      other.xpReward == xpReward &&
      other.categoryId == categoryId &&
      other.assignedChildId == assignedChildId &&
      other.dueAt == dueAt &&
      other.requiredVideoSeconds == requiredVideoSeconds &&
      other.rewardVideoSeconds == rewardVideoSeconds &&
      other.isCustom == isCustom;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    description,
    starReward,
    xpReward,
    categoryId,
    assignedChildId,
    dueAt,
    requiredVideoSeconds,
    rewardVideoSeconds,
    isCustom,
  );
}

/// Video seconds an approved standard mission earns (the server's rule,
/// shown as the default for a new mission).
const kStandardMissionVideoSeconds = 900;

/// Default mission rewards; parents may configure per-mission values.
const kMissionStarReward = 10;
const kMissionXpReward = 15;

/// Input for `POST /api/v1/tasks` and `PATCH /api/v1/tasks/{id}`.
@immutable
class NewMission {
  const NewMission({
    required this.familyId,
    required this.title,
    this.starReward = kMissionStarReward,
    this.xpReward = kMissionXpReward,
    this.description,
    this.categoryId,
    this.assignedChildId,
    this.dueAt,
    this.requiredVideoSeconds,
    this.rewardVideoSeconds,
  });

  final String familyId;
  final String title;
  final int starReward;
  final int xpReward;
  final int? requiredVideoSeconds;

  /// Parent-configured video seconds; left out of the request when `null`
  /// (the server keeps or defaults its stored value).
  final int? rewardVideoSeconds;
  final String? description;
  final String? categoryId;
  final String? assignedChildId;

  /// Sent as UTC with an offset; the API rejects a naive timestamp.
  final DateTime? dueAt;

  String? get _trimmedDescription {
    final trimmed = description?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  /// Body for `POST /tasks`. Unset optional fields are left out.
  Map<String, dynamic> toJson() => {
    'family_id': familyId,
    'title': title.trim(),
    'star_reward': starReward,
    'xp_reward': xpReward,
    'required_video_seconds': ?requiredVideoSeconds,
    'reward_video_seconds': ?rewardVideoSeconds,
    'description': ?_trimmedDescription,
    'category_id': ?categoryId,
    'assigned_child_id': ?assignedChildId,
    'due_at': ?dueAt?.toUtc().toIso8601String(),
  };

  /// Body for `PATCH /tasks/{id}`. The server applies only the keys that are
  /// present, so every editable field is sent, with an explicit `null` to
  /// clear a description, category, assignee or due date.
  Map<String, dynamic> toPatchJson() => {
    'title': title.trim(),
    'star_reward': starReward,
    'xp_reward': xpReward,
    'required_video_seconds': requiredVideoSeconds,
    'reward_video_seconds': ?rewardVideoSeconds,
    'description': _trimmedDescription,
    'category_id': categoryId,
    'assigned_child_id': assignedChildId,
    'due_at': dueAt?.toUtc().toIso8601String(),
  };
}

/// `TaskSubmissionPublic`.
@immutable
class TaskSubmission {
  const TaskSubmission({
    required this.id,
    required this.taskId,
    required this.childId,
    required this.submissionNumber,
    required this.proofType,
    required this.status,
    required this.submittedAt,
    this.proofUrl,
    this.proofNote,
    this.reviewedAt,
    this.taskTitle,
    this.reviewNote,
    this.familyId,
    this.childName,
    this.starReward,
    this.xpReward,
    this.categoryName,
    this.starsAwarded,
    this.xpAwarded,
    this.videoMinutesReward,
    this.videoSecondsReward,
    this.videoSecondsGranted,
    this.requiredVideoSeconds,
    this.verifiedVideoSeconds = 0,
  });

  factory TaskSubmission.fromJson(Map<String, dynamic> json) => TaskSubmission(
    id: json['id'] as String,
    taskId: json['task_id'] as String,
    childId: json['child_id'] as String,
    submissionNumber: json['submission_number'] as int,
    proofType: json['proof_type'] as String,
    proofUrl: json['proof_url'] as String?,
    proofNote: json['proof_note'] as String?,
    status: json['status'] as String,
    submittedAt: DateTime.parse(json['submitted_at'] as String),
    reviewedAt: _parseDate(json['reviewed_at']),
    taskTitle: json['task_title'] as String?,
    reviewNote: json['review_note'] as String?,
    familyId: json['family_id'] as String?,
    childName: json['child_name'] as String?,
    starReward: json['star_reward'] as int?,
    xpReward: json['xp_reward'] as int?,
    categoryName: json['category_name'] as String?,
    starsAwarded: json['stars_awarded'] as int?,
    xpAwarded: json['xp_awarded'] as int?,
    videoMinutesReward: json['video_minutes_reward'] as int?,
    videoSecondsReward: (json['video_seconds_reward'] as num?)?.toInt(),
    videoSecondsGranted: (json['video_seconds_granted'] as num?)?.toInt(),
    requiredVideoSeconds: (json['required_video_seconds'] as num?)?.toInt(),
    verifiedVideoSeconds:
        (json['verified_video_seconds'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String taskId;
  final String childId;

  /// Present on `GET /tasks/submissions/mine`.
  final String? taskTitle;

  /// The parent's note on the decision (`GET /tasks/submissions/mine`).
  final String? reviewNote;

  /// Review-queue fields (`GET /reviews/submissions`): the task and child the
  /// submission belongs to, even when the task has since been deactivated.
  final String? familyId;
  final String? childName;
  final int? starReward;
  final int? xpReward;
  final String? categoryName;

  /// What this attempt actually earned, from the server's ledgers
  /// (`GET /tasks/submissions/mine`). `null` from a server that predates it.
  final int? starsAwarded;
  final int? xpAwarded;

  /// Review queue only: minutes of video time an approval unlocks, as the
  /// server states it. `null` from a server that predates it (nothing shown).
  final int? videoMinutesReward;

  /// The same in exact seconds (review queue and review result). `null` from
  /// a server that predates it.
  final int? videoSecondsReward;

  /// Review result only: the video seconds this approval actually granted,
  /// read from the server's ledger (less than [videoSecondsReward] when the
  /// daily limit reduced it). `null` from a server that predates it.
  final int? videoSecondsGranted;
  final int? requiredVideoSeconds;
  final int verifiedVideoSeconds;
  final int submissionNumber;
  final String proofType;
  final String? proofUrl;
  final String? proofNote;

  /// `pending`, `approved`, `rejected` or `resubmission_requested`.
  final String status;
  final DateTime submittedAt;
  final DateTime? reviewedAt;

  /// True when the proof is a photo stored on the server (needs the signed-in
  /// user's token to load).
  bool get hasPhoto => proofType == 'image' && proofUrl != null;
}

/// `NotificationPublic`.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.message,
    required this.isRead,
    required this.createdAt,
    this.familyId,
    this.childId,
    this.childName,
    this.childAvatarUrl,
    this.category,
    this.relatedTaskId,
    this.relatedSubmissionId,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        type: json['notification_type'] as String,
        title: json['title'] as String,
        message: json['message'] as String,
        familyId: json['family_id'] as String?,
        childId: json['child_id'] as String?,
        childName: json['child_name'] as String?,
        childAvatarUrl: json['child_avatar_url'] as String?,
        category: json['category'] as String?,
        relatedTaskId: json['related_task_id'] as String?,
        relatedSubmissionId: json['related_submission_id'] as String?,
        isRead: json['is_read'] as bool? ?? false,
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  final String id;
  final String type;
  final String title;
  final String message;
  final String? familyId;
  final String? childId;
  final String? childName;
  final String? childAvatarUrl;
  final String? category;
  final String? relatedTaskId;
  final String? relatedSubmissionId;
  final bool isRead;
  final DateTime createdAt;
}

class ChildActivityItem {
  const ChildActivityItem({
    required this.id,
    required this.childId,
    required this.childName,
    required this.category,
    required this.eventType,
    required this.title,
    required this.description,
    required this.occurredAt,
    this.childAvatarUrl,
  });

  factory ChildActivityItem.fromJson(Map<String, dynamic> json) =>
      ChildActivityItem(
        id: json['id'] as String,
        childId: json['child_id'] as String,
        childName: json['child_name'] as String,
        childAvatarUrl: json['child_avatar_url'] as String?,
        category: json['category'] as String,
        eventType: json['event_type'] as String,
        title: json['title'] as String,
        description: json['description'] as String,
        occurredAt: DateTime.parse(json['occurred_at'] as String),
      );

  final String id;
  final String childId;
  final String childName;
  final String? childAvatarUrl;
  final String category;
  final String eventType;
  final String title;
  final String description;
  final DateTime occurredAt;
}

/// A ready-made mission idea from the administrator's library
/// (`GET /tasks/presets`). The reward values are suggestions the parent can
/// change; nothing is awarded from a preset itself.
@immutable
class MissionPreset {
  const MissionPreset({
    required this.id,
    required this.title,
    required this.suggestedStars,
    required this.suggestedXp,
    this.description,
    this.categoryId,
    this.categoryName,
  });

  factory MissionPreset.fromJson(Map<String, dynamic> json) => MissionPreset(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String?,
    categoryId: json['category_id'] as String?,
    categoryName: json['category_name'] as String?,
    suggestedStars: json['suggested_star_reward'] as int? ?? 0,
    suggestedXp: json['suggested_xp_reward'] as int? ?? 0,
  );

  final String id;
  final String title;
  final String? description;
  final String? categoryId;
  final String? categoryName;
  final int suggestedStars;
  final int suggestedXp;
}
