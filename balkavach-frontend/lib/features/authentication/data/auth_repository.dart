import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/interceptors.dart';
import '../domain/session.dart';

/// What a confirmed `DELETE /api/v1/auth/account` achieved. Both values mean
/// the account is gone and every session revoked.
enum AccountDeletionOutcome {
  /// Account data and every stored photo deleted.
  completed,

  /// Account data deleted; some stored photos are still queued for the
  /// server's retry job (`503 deletion_incomplete`).
  cleanupPending,
}

/// Verified contracts: `app/api/v1/auth.py`, `app/schemas/auth.py`.
class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  static const _unauthenticated = {kAuthenticatedExtra: false};

  /// `POST /api/v1/auth/login`. 401 `invalid_credentials` on bad input.
  Future<Session> login({
    String? identifier,
    String? email,
    required String password,
  }) => guardApi(() async {
    final loginIdentifier = identifier ?? email ?? '';
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/login',
      data: {
        if (loginIdentifier.contains('@')) 'email': loginIdentifier.trim(),
        if (!loginIdentifier.contains('@')) 'username': loginIdentifier.trim(),
        'password': password,
      },
      options: Options(extra: _unauthenticated),
    );
    return Session.fromTokenResponse(response.data!);
  });

  /// `POST /api/v1/auth/login/pin`: email plus an existing 6-digit Parent PIN.
  Future<Session> signInWithPin({
    required String email,
    required String pin,
  }) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/login/pin',
      data: {'email': email.trim(), 'pin': pin},
      options: Options(extra: _unauthenticated),
    );
    return Session.fromTokenResponse(response.data!);
  });

  /// `GET /api/v1/auth/parent-pin`: whether the authenticated parent has a PIN.
  Future<bool> parentPinIsSet() => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>('/api/v1/auth/parent-pin');
    return response.data!['is_set'] == true;
  });

  /// `POST /api/v1/auth/parent-pin`: configure a first-time 6-digit Parent PIN.
  Future<void> setParentPin(String pin) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/auth/parent-pin',
      data: {'pin': pin},
    );
  });

  /// `POST /api/v1/auth/register` (parents only). 202 means the OTP was sent.
  Future<String> register({
    required String fullName,
    required String email,
    required String password,
  }) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/register',
      data: {
        'full_name': fullName.trim(),
        'email': email.trim(),
        'password': password,
      },
      options: Options(extra: _unauthenticated),
    );
    return response.data!['email'] as String;
  });

  /// `POST /api/v1/auth/verify-email` with the registration code. Returns the
  /// new parent's session (200 + tokens), issued by the server only after it
  /// checked and consumed the code. `null` from an older server that answers
  /// 204 without tokens: the parent then signs in as before.
  Future<Session?> verifyEmail({required String email, required String otp}) =>
      guardApi(() async {
        final response = await _dio.post<Map<String, dynamic>>(
          '/api/v1/auth/verify-email',
          data: {'email': email.trim(), 'otp': otp},
          options: Options(extra: _unauthenticated),
        );
        final body = response.data;
        return body != null && body['access_token'] is String
            ? Session.fromTokenResponse(body)
            : null;
      });

  /// `POST /api/v1/auth/login-code/request`: emails a sign-in code to an
  /// existing, verified parent account. Always 202 for a valid address
  /// (whether or not an account exists); 503 `email_unavailable` when the
  /// server cannot send email.
  Future<void> requestLoginCode(String email) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/auth/login-code/request',
      data: {'email': email.trim()},
      options: Options(extra: _unauthenticated),
    );
  });

  /// `POST /api/v1/auth/login-code/verify`: exchanges the emailed code for a
  /// normal parent session. 400 `invalid_login_code` for any wrong, expired
  /// or used code.
  Future<Session> verifyLoginCode({
    required String email,
    required String otp,
  }) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/login-code/verify',
      data: {'email': email.trim(), 'otp': otp},
      options: Options(extra: _unauthenticated),
    );
    return Session.fromTokenResponse(response.data!);
  });

  Future<void> resendVerification(String email) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/auth/resend-verification',
      data: {'email': email.trim()},
      options: Options(extra: _unauthenticated),
    );
  });

  /// `GET /api/v1/auth/me` with an explicit token (used while restoring).
  Future<AppUser> me({required String accessToken}) => guardApi(() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/api/v1/auth/me',
      options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
    );
    return AppUser.fromJson(response.data!);
  });

  /// `POST /api/v1/auth/refresh`. Rotates the refresh token; 401
  /// `invalid_refresh_token` / `refresh_token_reused` end the session.
  Future<Session> refresh(String refreshToken) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/refresh',
      data: {'refresh_token': refreshToken},
      options: Options(extra: _unauthenticated),
    );
    return Session.fromTokenResponse(response.data!);
  });

  /// `POST /api/v1/auth/logout`: ends the server-side session. Idempotent.
  Future<void> logout(String refreshToken) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/auth/logout',
      data: {'refresh_token': refreshToken},
      options: Options(extra: _unauthenticated),
    );
  });

  /// `DELETE /api/v1/auth/children/{child_id}/sessions` (parent): signs the
  /// child out on every device.
  Future<void> endChildSessions(String childId) => guardApi(() async {
    await _dio.delete<void>('/api/v1/auth/children/$childId/sessions');
  });

  /// `POST /api/v1/auth/children/{child_id}/session` (parent token).
  Future<Session> startChildSession(String childId) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/children/$childId/session',
    );
    return Session.fromTokenResponse(response.data!, childId: childId);
  });

  Future<void> requestPasswordReset(String email) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/auth/password/forgot',
      data: {'email': email.trim()},
      options: Options(extra: _unauthenticated),
    );
  });

  Future<void> resetPassword({
    required String token,
    required String password,
  }) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/auth/password/reset',
      data: {'token': token, 'password': password},
      options: Options(extra: _unauthenticated),
    );
  });

  /// `DELETE /api/v1/auth/account` (parent, password required): permanently
  /// deletes the parent account and revokes every session. A family with no
  /// other active parent is deleted with its child profiles, missions, rewards
  /// and task-proof photos; a family shared with another parent is kept.
  ///
  /// Returns how far the server got. `503 deletion_incomplete` means the
  /// account data is already deleted and the sessions revoked, but some stored
  /// photos are still queued for the server's retry job, so it is reported as
  /// [AccountDeletionOutcome.cleanupPending], never as a failure. Anything else
  /// (wrong password, rate limit, network loss) throws: for those the account
  /// either remains active or its state is unknown, see [sessionRevoked].
  Future<AccountDeletionOutcome> deleteAccount(String password) async {
    try {
      await guardApi(
        () => _dio.delete<void>(
          '/api/v1/auth/account',
          data: {'password': password},
        ),
      );
      return AccountDeletionOutcome.completed;
    } on ApiException catch (error) {
      if (error.code == 'deletion_incomplete') {
        return AccountDeletionOutcome.cleanupPending;
      }
      rethrow;
    }
  }

  /// Read-only check after a deletion request whose answer was lost:
  /// `true` when the server rejects this session (the account was deleted and
  /// its sessions revoked), `false` when the session still works (nothing was
  /// deleted), `null` when the server could not be reached or answered
  /// something else. Never re-sends the deletion.
  Future<bool?> sessionRevoked({required String accessToken}) async {
    try {
      await me(accessToken: accessToken);
      return false;
    } on UnauthorizedException {
      return true;
    } on ApiException {
      return null;
    }
  }

  /// `POST /api/v1/auth/child-link/redeem`: redeems a single-use linking code
  /// or QR payload (`balkavach://link?code=...`) for a child session (DEC-05).
  Future<Session> redeemChildLinkCode(String code) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/child-link/redeem',
      data: {'code': code.trim()},
      options: Options(extra: _unauthenticated),
    );
    return Session.fromTokenResponse(response.data!);
  });

  /// `POST /api/v1/auth/parent-mode/enter`: leave child mode. Sent **with the
  /// child session's bearer token** (the server binds the attempt to that
  /// device and to the child's family); the credentials are the same email and
  /// password as the normal parent sign-in.
  ///
  /// 403 `parent_authentication_failed` is one generic answer for every kind of
  /// failure; 423 `parent_mode_locked` carries the retry delay.
  Future<Session> enterParentMode({
    String? pin,
    String? password,
  }) => guardApi(() async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/api/v1/auth/parent-mode/enter',
      data: {
        if (pin != null) 'pin': pin,
        if (password != null) 'password': password,
      },
    );
    return Session.fromTokenResponse(response.data!);
  });

  Future<void> forgotParentPin() => guardApi(() async {
    await _dio.post<void>('/api/v1/auth/parent-pin/forgot');
  });

  Future<void> validateParentPinResetToken(String token) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/auth/parent-pin/reset/validate',
      data: {'token': token},
      options: Options(extra: _unauthenticated),
    );
  });

  Future<void> resetParentPin({
    required String token,
    required String pin,
  }) => guardApi(() async {
    await _dio.post<void>(
      '/api/v1/auth/parent-pin/reset',
      data: {'token': token, 'pin': pin},
      options: Options(extra: _unauthenticated),
    );
  });
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(apiDioProvider)),
);
