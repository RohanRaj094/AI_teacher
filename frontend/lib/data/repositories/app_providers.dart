import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../core/constants/api_constants.dart';
import '../../core/services/api_client.dart';
import '../models/core_models.dart';
import '../models/domain_models.dart';
import '../models/lesson_models.dart';

const _uuid = Uuid();

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(baseUrl: ApiConstants.defaultBaseUrl);
});

class ThemeModeNotifier extends Notifier<ThemeMode> {
  static const _themeKey = 'ai_teacher_theme_mode';

  @override
  ThemeMode build() {
    Future.microtask(_restore);
    return ThemeMode.system;
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_themeKey);
    if (saved == 'light') state = ThemeMode.light;
    if (saved == 'dark') state = ThemeMode.dark;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, mode.name);
  }
}

final themeModeProvider =
    NotifierProvider<ThemeModeNotifier, ThemeMode>(ThemeModeNotifier.new);

class AuthState {
  final bool initialized;
  final bool loading;
  final UserModel? user;
  final String? error;
  final bool isDemoUser;

  const AuthState({
    this.initialized = false,
    this.loading = false,
    this.user,
    this.error,
    this.isDemoUser = false,
  });

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    bool? initialized,
    bool? loading,
    UserModel? user,
    String? error,
    bool? isDemoUser,
    bool clearUser = false,
  }) {
    return AuthState(
      initialized: initialized ?? this.initialized,
      loading: loading ?? this.loading,
      user: clearUser ? null : (user ?? this.user),
      error: error,
      isDemoUser: isDemoUser ?? this.isDemoUser,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  static const _tokenKey = 'ai_teacher_token';
  static const _baseUrlKey = 'ai_teacher_base_url';

  @override
  AuthState build() {
    Future.microtask(_restoreSession);
    return const AuthState();
  }

  Future<void> _restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final savedUrl = prefs.getString(_baseUrlKey);
    final api = ref.read(apiClientProvider);
    if (savedUrl != null && savedUrl.isNotEmpty) {
      api.baseUrl = savedUrl;
    }
    final token = prefs.getString(_tokenKey);
    if (token == null || token.isEmpty) {
      state = state.copyWith(initialized: true);
      return;
    }
    api.setToken(token);
    try {
      final data = await api.get(ApiConstants.authMe);
      final user = UserModel.fromJson(data as Map<String, dynamic>);
      state = state.copyWith(
        initialized: true,
        user: user,
        isDemoUser: user.email == 'student@aiteacher.edu',
      );
    } catch (_) {
      await prefs.remove(_tokenKey);
      api.setToken(null);
      state = state.copyWith(initialized: true, clearUser: true);
    }
  }

  Future<void> demoLogin() async {
    state = state.copyWith(loading: true, error: null);
    try {
      final api = ref.read(apiClientProvider);
      final data = await api.post(ApiConstants.authDemoLogin);
      await _applyAuthResponse(data as Map<String, dynamic>, isDemo: true);
    } catch (e) {
      state = state.copyWith(loading: false, error: _readableError(e));
    }
  }

  Future<void> login(String email, String password) async {
    state = state.copyWith(loading: true, error: null);
    try {
      final api = ref.read(apiClientProvider);
      final data = await api.post(
        ApiConstants.authLogin,
        body: {'email': email, 'password': password},
      );
      await _applyAuthResponse(data as Map<String, dynamic>);
    } catch (e) {
      state = state.copyWith(loading: false, error: _readableError(e));
    }
  }

  Future<void> register({
    required String email,
    required String fullName,
    required String password,
    required String preferredLevel,
  }) async {
    state = state.copyWith(loading: true, error: null);
    try {
      final api = ref.read(apiClientProvider);
      final data = await api.post(
        ApiConstants.authRegister,
        body: {
          'email': email,
          'full_name': fullName,
          'password': password,
          'preferred_level': preferredLevel,
        },
      );
      await _applyAuthResponse(data as Map<String, dynamic>);
    } catch (e) {
      state = state.copyWith(loading: false, error: _readableError(e));
    }
  }

  Future<void> updateProfile({String? fullName, String? preferredLevel}) async {
    final api = ref.read(apiClientProvider);
    final data = await api.patch(
      ApiConstants.authMe,
      body: {
        'full_name': ?fullName,
        'preferred_level': ?preferredLevel,
      },
    );
    state = state.copyWith(user: UserModel.fromJson(data as Map<String, dynamic>));
  }

  Future<void> updateBackendUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(_baseUrlKey);
      ref.read(apiClientProvider).baseUrl = ApiConstants.defaultBaseUrl;
    } else {
      await prefs.setString(_baseUrlKey, trimmed);
      ref.read(apiClientProvider).baseUrl = trimmed;
    }
    ref.invalidate(backendHealthProvider);
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    ref.read(apiClientProvider).setToken(null);
    state = const AuthState(initialized: true);
  }

  Future<void> _applyAuthResponse(Map<String, dynamic> data, {bool isDemo = false}) async {
    final token = data['access_token'] as String;
    final user = UserModel.fromJson(data['user'] as Map<String, dynamic>);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_tokenKey, token);
    ref.read(apiClientProvider).setToken(token);
    state = state.copyWith(
      initialized: true,
      loading: false,
      user: user,
      isDemoUser: isDemo || user.email == 'student@aiteacher.edu',
      error: null,
    );
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);

final backendHealthProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  final api = ref.read(apiClientProvider);
  final res = await api.get(ApiConstants.health);
  return Map<String, dynamic>.from(res as Map);
});

final subjectsProvider = FutureProvider<List<SubjectModel>>((ref) async {
  final api = ref.read(apiClientProvider);
  final list = await api.get(ApiConstants.subjects) as List<dynamic>;
  return list.map((e) => SubjectModel.fromJson(e as Map<String, dynamic>)).toList();
});

final subjectTopicsProvider =
    FutureProvider.family<List<TopicModel>, int>((ref, subjectId) async {
  final api = ref.read(apiClientProvider);
  final list = await api.get('${ApiConstants.subjects}/$subjectId/topics') as List<dynamic>;
  return list.map((e) => TopicModel.fromJson(e as Map<String, dynamic>)).toList();
});

final dashboardProvider = FutureProvider<DashboardModel>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isAuthenticated) {
    throw Exception('Not authenticated');
  }
  final api = ref.read(apiClientProvider);
  final data = await api.get('${ApiConstants.progress}/dashboard');
  return DashboardModel.fromJson(data as Map<String, dynamic>);
});

final lessonsListProvider = FutureProvider<List<LessonSummaryModel>>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isAuthenticated) return [];
  final api = ref.read(apiClientProvider);
  final list = await api.get(ApiConstants.lessons) as List<dynamic>;
  return list.map((e) => LessonSummaryModel.fromJson(e as Map<String, dynamic>)).toList();
});

class ActiveLessonState {
  final bool loading;
  final bool sending;
  final LessonDetailModel? lesson;
  final List<AIWhiteboardCommand> whiteboardCommands;
  final List<StudentStroke> studentStrokes;
  final String? streamingText;
  final String wsStatus; // connected | reconnecting | disconnected
  final Map<String, dynamic>? lastCheckResult;
  final String? error;
  final String? statusBanner;
  final bool canRetry;

  const ActiveLessonState({
    this.loading = false,
    this.sending = false,
    this.lesson,
    this.whiteboardCommands = const [],
    this.studentStrokes = const [],
    this.streamingText,
    this.wsStatus = 'disconnected',
    this.lastCheckResult,
    this.error,
    this.statusBanner,
    this.canRetry = false,
  });

  ActiveLessonState copyWith({
    bool? loading,
    bool? sending,
    LessonDetailModel? lesson,
    List<AIWhiteboardCommand>? whiteboardCommands,
    List<StudentStroke>? studentStrokes,
    String? streamingText,
    bool clearStreamingText = false,
    String? wsStatus,
    Map<String, dynamic>? lastCheckResult,
    bool clearCheckResult = false,
    String? error,
    String? statusBanner,
    bool clearError = false,
    bool clearBanner = false,
    bool? canRetry,
  }) {
    return ActiveLessonState(
      loading: loading ?? this.loading,
      sending: sending ?? this.sending,
      lesson: lesson ?? this.lesson,
      whiteboardCommands: whiteboardCommands ?? this.whiteboardCommands,
      studentStrokes: studentStrokes ?? this.studentStrokes,
      streamingText: clearStreamingText ? null : (streamingText ?? this.streamingText),
      wsStatus: wsStatus ?? this.wsStatus,
      lastCheckResult:
          clearCheckResult ? null : (lastCheckResult ?? this.lastCheckResult),
      error: clearError ? null : (error ?? this.error),
      statusBanner: clearBanner ? null : (statusBanner ?? this.statusBanner),
      canRetry: canRetry ?? this.canRetry,
    );
  }
}

class _PendingRetry {
  final String? action;
  final Map<String, dynamic>? body;
  final String? checkAnswer;
  final String clientRequestId;

  const _PendingRetry({
    this.action,
    this.body,
    this.checkAnswer,
    required this.clientRequestId,
  });
}

class ActiveLessonNotifier extends Notifier<ActiveLessonState> {
  WebSocketChannel? _ws;
  StreamSubscription? _wsSub;
  StreamSubscription<Map<String, dynamic>>? _sseSub;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  int _reconnectAttempts = 0;
  int? _connectedLessonId;
  _PendingRetry? _pendingRetry;

  @override
  ActiveLessonState build() {
    ref.onDispose(_disposeSockets);
    return const ActiveLessonState();
  }

  void _disposeSockets() {
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _sseSub?.cancel();
    _wsSub?.cancel();
    _ws?.sink.close();
    _ws = null;
  }

  Future<int?> createAndOpenLesson({
    required int topicId,
    required String learningLevel,
  }) async {
    state = state.copyWith(loading: true, clearError: true);
    try {
      final api = ref.read(apiClientProvider);
      final data = await api.post(
        ApiConstants.lessons,
        body: {'topic_id': topicId, 'learning_level': learningLevel},
      );
      final detail = LessonDetailModel.fromJson(data as Map<String, dynamic>);
      state = ActiveLessonState(
        lesson: detail,
        whiteboardCommands: detail.latestAiCommands,
        studentStrokes: detail.latestStudentStrokes,
      );
      _connectWebSocket(detail.id);
      ref.invalidate(dashboardProvider);
      ref.invalidate(lessonsListProvider);
      return detail.id;
    } catch (e) {
      state = state.copyWith(loading: false, error: _readableError(e));
      return null;
    }
  }

  Future<void> loadLesson(int lessonId) async {
    if (state.lesson?.id == lessonId && !state.loading && state.error == null) {
      return;
    }
    state = state.copyWith(loading: true, clearError: true);
    try {
      final api = ref.read(apiClientProvider);
      final data = await api.get('${ApiConstants.lessons}/$lessonId');
      final detail = LessonDetailModel.fromJson(data as Map<String, dynamic>);
      state = ActiveLessonState(
        lesson: detail,
        whiteboardCommands: detail.latestAiCommands,
        studentStrokes: detail.latestStudentStrokes,
      );
      _connectWebSocket(detail.id);
    } catch (e) {
      state = state.copyWith(loading: false, error: _readableError(e));
    }
  }

  Future<void> reloadCurrentLesson() async {
    final id = state.lesson?.id;
    if (id == null) return;
    try {
      final api = ref.read(apiClientProvider);
      final data = await api.get('${ApiConstants.lessons}/$id');
      final detail = LessonDetailModel.fromJson(data as Map<String, dynamic>);
      state = state.copyWith(
        lesson: detail,
        whiteboardCommands: detail.latestAiCommands.isNotEmpty
            ? detail.latestAiCommands
            : state.whiteboardCommands,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(error: _readableError(e));
    }
  }

  Future<Map<String, dynamic>?> askDiagnostic() => _performTeacherTurn('diagnostic');

  Future<Map<String, dynamic>?> startLesson({String? priorKnowledge}) {
    final trimmed = priorKnowledge?.trim();
    return _performTeacherTurn(
      'start',
      body: (trimmed != null && trimmed.isNotEmpty) ? {'prior_knowledge': trimmed} : null,
    );
  }

  Future<Map<String, dynamic>?> nextStep() => _performTeacherTurn('next');

  Future<Map<String, dynamic>?> resumeLesson({bool stayOnStep = false}) =>
      _performTeacherTurn('resume', body: stayOnStep ? {'stay_on_step': true} : null);

  Future<Map<String, dynamic>?> simplifyStep() => _performTeacherTurn('simplify');
  Future<Map<String, dynamic>?> repeatStep() => _performTeacherTurn('repeat');

  Future<Map<String, dynamic>?> interruptWithQuestion(String question) =>
      _performTeacherTurn('interrupt', body: {'question': question});

  Future<Map<String, dynamic>?> askFollowup(String question) =>
      _performTeacherTurn('followup', body: {'question': question});

  Future<void> retryLastAction() async {
    final pending = _pendingRetry;
    if (pending == null) {
      await reloadCurrentLesson();
      return;
    }
    _pendingRetry = null;
    if (pending.checkAnswer != null) {
      await submitCheckAnswer(pending.checkAnswer!, reuseRequestId: pending.clientRequestId);
    } else if (pending.action != null) {
      await _performTeacherTurn(
        pending.action!,
        body: pending.body,
        reuseRequestId: pending.clientRequestId,
      );
    } else {
      await reloadCurrentLesson();
    }
  }

  Future<Map<String, dynamic>?> submitCheckAnswer(
    String answer, {
    String? reuseRequestId,
  }) async {
    final lesson = state.lesson;
    if (lesson == null) return null;
    final reqId = reuseRequestId ?? _uuid.v4();
    state = state.copyWith(sending: true, clearError: true, canRetry: false);
    try {
      final api = ref.read(apiClientProvider);
      final res = await api.post(
        '${ApiConstants.teacher}/lessons/${lesson.id}/check-answer',
        body: {
          'answer': answer,
          'client_request_id': reqId,
        },
      ) as Map<String, dynamic>;
      final refreshed = await api.get('${ApiConstants.lessons}/${lesson.id}');
      final detail = LessonDetailModel.fromJson(refreshed as Map<String, dynamic>);
      final checkRes = res['check_result'] as Map<String, dynamic>?;
      _pendingRetry = null;
      state = state.copyWith(
        sending: false,
        lesson: detail,
        lastCheckResult: checkRes,
        canRetry: false,
      );
      return res;
    } catch (e) {
      _pendingRetry = _PendingRetry(checkAnswer: answer, clientRequestId: reqId);
      state = state.copyWith(sending: false, error: _readableError(e), canRetry: true);
      return null;
    }
  }

  void cancelStreamingDisplay() {
    _sseSub?.cancel();
    _sseSub = null;
    if (state.sending) {
      state = state.copyWith(sending: false, clearStreamingText: true);
      reloadCurrentLesson();
    }
  }

  Future<Map<String, dynamic>?> _performTeacherTurn(
    String action, {
    Map<String, dynamic>? body,
    String? reuseRequestId,
  }) async {
    final lesson = state.lesson;
    if (lesson == null) return null;

    state = state.copyWith(
      sending: true,
      clearError: true,
      clearBanner: true,
      clearCheckResult: true,
      canRetry: false,
      streamingText: '',
    );

    final reqId = reuseRequestId ?? _uuid.v4();
    final reqBody = <String, dynamic>{
      'client_request_id': reqId,
      ...?body,
    };

    try {
      final api = ref.read(apiClientProvider);
      Map<String, dynamic>? finalTurn;
      var buffer = '';

      try {
        await for (final event in api.postSse(
          '${ApiConstants.teacher}/lessons/${lesson.id}/stream/$action',
          body: reqBody,
        )) {
          final type = event['type'] as String?;
          if (type == 'chunk') {
            buffer += event['delta']?.toString() ?? '';
            state = state.copyWith(streamingText: buffer);
          } else if (type == 'done') {
            finalTurn = event['result'] as Map<String, dynamic>?;
          }
        }
      } catch (sseErr) {
        // If SSE fails due to HTTP status (e.g. 409), propagate; otherwise fallback to standard POST
        if (sseErr is ApiException && sseErr.statusCode >= 400 && sseErr.statusCode < 500) {
          rethrow;
        }
        finalTurn = await api.post(
          '${ApiConstants.teacher}/lessons/${lesson.id}/$action',
          body: reqBody,
        ) as Map<String, dynamic>;
      }

      finalTurn ??= await api.post(
        '${ApiConstants.teacher}/lessons/${lesson.id}/$action',
        body: reqBody,
      ) as Map<String, dynamic>;

      final refreshed = await api.get('${ApiConstants.lessons}/${lesson.id}');
      final detail = LessonDetailModel.fromJson(refreshed as Map<String, dynamic>);

      final payload = finalTurn['structured_payload'] as Map<String, dynamic>?;
      final wbRaw = payload?['whiteboard_commands'] as List<dynamic>? ?? [];
      final newCmds = wbRaw
          .map((c) => AIWhiteboardCommand.fromJson(c as Map<String, dynamic>))
          .toList();

      String? banner;
      if (action == 'interrupt') {
        banner =
            'Lesson paused safely at "${detail.state.currentSubtopic}". Ask follow-ups or click Continue Lesson.';
      } else if (action == 'resume') {
        banner = body?['stay_on_step'] == true
            ? 'Returned to "${detail.state.currentSubtopic}" from saved checkpoint!'
            : 'Resumed lesson cleanly from saved checkpoint!';
      } else if (action == 'diagnostic') {
        banner = 'Quick warm-up check before we begin!';
      }

      _pendingRetry = null;
      state = state.copyWith(
        sending: false,
        clearStreamingText: true,
        lesson: detail,
        whiteboardCommands: newCmds.isNotEmpty ? newCmds : state.whiteboardCommands,
        statusBanner: banner,
        canRetry: false,
      );
      ref.invalidate(dashboardProvider);
      ref.invalidate(lessonsListProvider);
      return finalTurn;
    } catch (e) {
      _pendingRetry = _PendingRetry(
        action: action,
        body: body,
        clientRequestId: reqId,
      );
      state = state.copyWith(
        sending: false,
        clearStreamingText: true,
        error: _readableError(e),
        canRetry: true,
      );
      return null;
    }
  }

  Future<void> saveWhiteboard(List<StudentStroke> strokes) async {
    final lesson = state.lesson;
    if (lesson == null) return;
    final api = ref.read(apiClientProvider);
    await api.post(
      '${ApiConstants.whiteboard}/lessons/${lesson.id}',
      body: {
        'step_index': lesson.state.currentStepIndex,
        'title': lesson.state.currentSubtopic,
        'student_strokes': strokes.map((s) => s.toJson()).toList(),
        'ai_commands': state.whiteboardCommands.map((c) => c.toJson()).toList(),
      },
    );
    state = state.copyWith(
      studentStrokes: strokes,
      statusBanner: 'Whiteboard snapshot saved to lesson.',
    );
  }

  Future<List<WhiteboardSnapshotModel>> loadWhiteboardSnapshots() async {
    final lesson = state.lesson;
    if (lesson == null) return [];
    final api = ref.read(apiClientProvider);
    final list =
        await api.get('${ApiConstants.whiteboard}/lessons/${lesson.id}/snapshots') as List<dynamic>;
    return list
        .map((e) => WhiteboardSnapshotModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  void applyWhiteboardSnapshot(WhiteboardSnapshotModel snap) {
    state = state.copyWith(
      whiteboardCommands: snap.aiCommands,
      studentStrokes: snap.studentStrokes,
      statusBanner: 'Loaded whiteboard snapshot: "${snap.title}".',
    );
  }

  void _connectWebSocket(int lessonId) {
    _connectedLessonId = lessonId;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    _wsSub?.cancel();
    _ws?.sink.close();

    try {
      final api = ref.read(apiClientProvider);
      final wsBase =
          api.baseUrl.replaceFirst('https://', 'wss://').replaceFirst('http://', 'ws://');
      final token = api.token;
      final uri = Uri.parse('$wsBase${ApiConstants.teacher}/ws/$lessonId').replace(
        queryParameters: token != null && token.isNotEmpty ? {'token': token} : null,
      );
      _ws = WebSocketChannel.connect(uri);
      state = state.copyWith(wsStatus: 'connected');
      _reconnectAttempts = 0;

      _wsSub = _ws!.stream.listen(
        (_) {},
        onError: (_) => _scheduleReconnect(),
        onDone: () => _scheduleReconnect(),
      );

      _pingTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        try {
          _ws?.sink.add('ping');
        } catch (_) {}
      });
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    final id = _connectedLessonId;
    if (id == null) return;
    _pingTimer?.cancel();
    _reconnectTimer?.cancel();
    state = state.copyWith(wsStatus: 'reconnecting');

    final delaySeconds = (2 << _reconnectAttempts.clamp(0, 4));
    _reconnectAttempts += 1;
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () {
      if (_connectedLessonId == id) {
        _connectWebSocket(id);
      }
    });
  }
}

final activeLessonProvider =
    NotifierProvider<ActiveLessonNotifier, ActiveLessonState>(ActiveLessonNotifier.new);

final documentsProvider = FutureProvider<List<DocumentModel>>((ref) async {
  final auth = ref.watch(authProvider);
  if (!auth.isAuthenticated) return [];
  final api = ref.read(apiClientProvider);
  final list = await api.get(ApiConstants.documents) as List<dynamic>;
  return list.map((e) => DocumentModel.fromJson(e as Map<String, dynamic>)).toList();
});

String _readableError(Object error) {
  if (error is ApiException) return error.message;
  return error.toString().replaceFirst('Exception: ', '');
}
