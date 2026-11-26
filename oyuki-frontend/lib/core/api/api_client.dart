import 'dart:async';

import 'package:dio/dio.dart';

import '../config.dart';
import '../storage/token_storage.dart';
import 'json.dart';

/// An error the UI can show directly to the user.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

/// Talks to the Oyuki Django API.
///
/// * Adds the `Authorization: Bearer <token>` header.
/// * Unwraps the backend envelope `{status, message, data}` and returns `data`.
/// * When the access token expires (401), refreshes it once with
///   `accounts/refresh/` and retries the request.
/// * Turns every failure into an [ApiException] with a readable message.
class ApiClient {
  ApiClient(this._tokens) {
    final options = BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Accept': 'application/json'},
    );
    _dio = Dio(options);
    _plain = Dio(options);
    _dio.interceptors.add(
      InterceptorsWrapper(onRequest: _onRequest, onError: _onError),
    );
  }

  final TokenStorage _tokens;
  late final Dio _dio;

  /// No interceptors: used for refreshing tokens and retrying requests.
  late final Dio _plain;

  Future<String?>? _refreshing;

  /// Called when the session can't be renewed (refresh token expired).
  void Function()? onSessionExpired;

  static const _publicPaths = [
    'accounts/login/',
    'accounts/register/',
    'accounts/verify-otp/',
    'accounts/resend-otp/',
    'accounts/forgot-password/',
    'accounts/reset-password/',
    'accounts/refresh/',
  ];

  bool _isPublic(String path) => _publicPaths.any((p) => path.contains(p));

  // ---------------------------------------------------------------- public

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get<dynamic>(path, queryParameters: query));

  Future<dynamic> post(String path, {Object? data}) =>
      _send(() => _dio.post<dynamic>(path, data: data));

  Future<dynamic> put(String path, {Object? data}) =>
      _send(() => _dio.put<dynamic>(path, data: data));

  Future<dynamic> patch(String path, {Object? data}) =>
      _send(() => _dio.patch<dynamic>(path, data: data));

  Future<dynamic> delete(String path) =>
      _send(() => _dio.delete<dynamic>(path));

  /// Paginated lists come back as `{count, next, previous, results}`.
  static List<Map<String, dynamic>> results(dynamic data) {
    final list = data is Map ? data['results'] : data;
    return asMapList(list);
  }

  // -------------------------------------------------------------- internals

  Future<dynamic> _send(Future<Response<dynamic>> Function() request) async {
    try {
      final response = await request();
      return _unwrap(response.data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  static dynamic _unwrap(dynamic body) {
    if (body is Map && body.containsKey('status') && body.containsKey('message')) {
      return body['data'];
    }
    return body;
  }

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (!_isPublic(options.path)) {
      final token = await _tokens.accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  Future<void> _onError(
    DioException error,
    ErrorInterceptorHandler handler,
  ) async {
    final options = error.requestOptions;
    final alreadyRetried = options.extra['retried'] == true;

    if (error.response?.statusCode == 401 &&
        !_isPublic(options.path) &&
        !alreadyRetried) {
      final newAccess = await _refreshAccessToken();
      if (newAccess != null) {
        try {
          options.extra['retried'] = true;
          options.headers['Authorization'] = 'Bearer $newAccess';
          final data = options.data;
          if (data is FormData) options.data = data.clone();
          final response = await _plain.fetch<dynamic>(options);
          handler.resolve(response);
          return;
        } on DioException catch (retryError) {
          handler.next(retryError);
          return;
        }
      }
      onSessionExpired?.call();
    }
    handler.next(error);
  }

  /// Makes sure only one refresh runs even if several requests fail at once.
  Future<String?> _refreshAccessToken() {
    return _refreshing ??=
        _doRefresh().whenComplete(() => _refreshing = null);
  }

  Future<String?> _doRefresh() async {
    final refresh = await _tokens.refreshToken;
    if (refresh == null) return null;
    try {
      final response = await _plain.post<dynamic>(
        'accounts/refresh/',
        data: {'refresh': refresh},
      );
      final data = _unwrap(response.data);
      if (data is Map && data['access'] is String) {
        final access = data['access'] as String;
        final newRefresh = data['refresh'];
        await _tokens.save(
          access: access,
          refresh: newRefresh is String ? newRefresh : null,
        );
        return access;
      }
    } on DioException {
      // Refresh token expired or blacklisted: the user must log in again.
    }
    return null;
  }

  ApiException _toApiException(DioException e) {
    final response = e.response;
    if (response == null) {
      switch (e.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
          return ApiException(
            'The server took too long to respond. Please try again.',
          );
        default:
          return ApiException(
            "Can't reach the Oyuki server. Check your internet connection "
            'and try again.',
          );
      }
    }

    final status = response.statusCode;
    final body = response.data;
    String? message;
    if (body is Map) {
      final topMessage = body['message'];
      if (topMessage is String &&
          topMessage.isNotEmpty &&
          topMessage != 'Request failed' &&
          topMessage != 'Success') {
        message = topMessage;
      }
      message ??= _firstError(body['errors']) ?? _firstError(body['data']);
    }
    return ApiException(message ?? _fallbackMessage(status), statusCode: status);
  }

  static String? _firstError(dynamic errors) {
    if (errors is String) return errors.isEmpty ? null : errors;
    if (errors is List && errors.isNotEmpty) return _firstError(errors.first);
    if (errors is Map && errors.isNotEmpty) {
      final key = errors.keys.first.toString();
      final value = _firstError(errors.values.first);
      if (value == null) return null;
      if (key == 'detail' || key == 'non_field_errors') return value;
      return '${_humanize(key)}: $value';
    }
    return null;
  }

  static String _humanize(String key) {
    final text = key.replaceAll('_', ' ');
    return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
  }

  static String _fallbackMessage(int? status) {
    if (status == 401) return 'Your session has expired. Please log in again.';
    if (status == 403) return "You don't have permission to do that.";
    if (status == 404) return 'We could not find what you were looking for.';
    if (status == 429) {
      return 'Too many attempts. Please wait a minute and try again.';
    }
    if (status != null && status >= 500) {
      return 'Something went wrong on the server. Please try again later.';
    }
    return 'Something went wrong. Please try again.';
  }
}
