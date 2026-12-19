import 'dart:async';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../models/google_calendar_event.dart';

class GoogleCalendarService extends ChangeNotifier {
  GoogleCalendarService._();

  static final GoogleCalendarService instance = GoogleCalendarService._();

  static const String _webClientId =
      '313182357348-pq7ffspk3tgfhbdpv3nifshsvcbjb22a.apps.googleusercontent.com';

  static const List<String> _scopes = [CalendarApi.calendarEventsReadonlyScope];

  static const String _eventsBoxName = 'google_calendar_events';

  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  Box<Map>? _eventsBox;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _authSubscription;

  GoogleSignInAccount? _currentUser;
  List<GoogleCalendarEvent> _events = [];

  bool _initialized = false;
  bool _initializing = false;
  bool _isSyncing = false;
  bool _hasCalendarAccess = false;

  String? _errorMessage;
  DateTime? _lastSyncAt;

  bool get isInitialized => _initialized;
  bool get isInitializing => _initializing;
  bool get isSyncing => _isSyncing;
  bool get isSignedIn => _currentUser != null;
  bool get hasCalendarAccess => _hasCalendarAccess;
  bool get isConnected => isSignedIn && hasCalendarAccess;

  String? get accountEmail => _currentUser?.email;
  String? get errorMessage => _errorMessage;
  DateTime? get lastSyncAt => _lastSyncAt;

  List<GoogleCalendarEvent> get events => List.unmodifiable(_events);

  List<GoogleCalendarEvent> eventsForDate(DateTime date) {
    return _events.where((event) => event.overlapsDate(date)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  Future<void> _restoreExistingAuthorization(GoogleSignInAccount user) async {
    try {
      final authorization = await user.authorizationClient
          .authorizationForScopes(_scopes);

      if (_currentUser?.id != user.id) return;

      _hasCalendarAccess = authorization != null;
      notifyListeners();
    } catch (_) {
      // Keep the account signed in; authorization can be requested again.
    }
  }

  Future<void> initialize() async {
    if (_initialized || _initializing) return;

    _initializing = true;
    notifyListeners();

    try {
      _eventsBox = await Hive.openBox<Map>(_eventsBoxName);
      _loadCachedEvents();

      await _googleSignIn.initialize(
        clientId: kIsWeb ? _webClientId : null,
        serverClientId: kIsWeb ? null : _webClientId,
      );

      await _authSubscription?.cancel();

      _authSubscription = _googleSignIn.authenticationEvents.listen(
        _handleAuthenticationEvent,
        onError: (Object error) {
          _errorMessage = error.toString();
          notifyListeners();
        },
      );

      _initialized = true;

      // Restore a previously signed-in account when the platform allows it.
      unawaited(_googleSignIn.attemptLightweightAuthentication());
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _initializing = false;
      notifyListeners();
    }
  }

  void _handleAuthenticationEvent(GoogleSignInAuthenticationEvent event) {
    if (event is GoogleSignInAuthenticationEventSignIn) {
      _currentUser = event.user;
      _hasCalendarAccess = false;
      _errorMessage = null;

      unawaited(_restoreExistingAuthorization(event.user));
    } else if (event is GoogleSignInAuthenticationEventSignOut) {
      _currentUser = null;
      _hasCalendarAccess = false;
    }

    notifyListeners();
  }

  void _loadCachedEvents() {
    final box = _eventsBox;
    if (box == null) return;

    _events = box.values.map(GoogleCalendarEvent.fromMap).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  Future<void> connectAndSync() async {
    await _runSync(() async {
      var user = _currentUser;

      // Android supports an application-initiated authentication button.
      // Web must first use the Google-rendered sign-in button.
      if (user == null) {
        if (!_googleSignIn.supportsAuthenticate()) {
          throw StateError('Please sign in with the Google button first.');
        }

        user = await _googleSignIn.authenticate();
        _currentUser = user;
        notifyListeners();
      }

      final authorization =
          await user.authorizationClient.authorizationForScopes(_scopes) ??
          await user.authorizationClient.authorizeScopes(_scopes);

      _hasCalendarAccess = true;

      await _fetchAndCacheEvents(authorization);
    });
  }

  Future<void> syncEvents() async {
    await _runSync(() async {
      final user = _currentUser;

      if (user == null) {
        throw StateError('Please sign in to Google first.');
      }

      final authorization = await user.authorizationClient
          .authorizationForScopes(_scopes);

      if (authorization == null) {
        _hasCalendarAccess = false;
        throw StateError(
          'Calendar authorization expired. Please reconnect Google Calendar.',
        );
      }

      _hasCalendarAccess = true;

      await _fetchAndCacheEvents(authorization);
    });
  }

  Future<void> _runSync(Future<void> Function() operation) async {
    if (_isSyncing) return;

    _isSyncing = true;
    _errorMessage = null;
    notifyListeners();

    try {
      if (!_initialized) {
        await initialize();
      }

      if (!_initialized) {
        throw StateError(
          _errorMessage ?? 'Google Calendar could not initialize.',
        );
      }

      await operation();
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> _fetchAndCacheEvents(
    GoogleSignInClientAuthorization authorization,
  ) async {
    final client = authorization.authClient(scopes: _scopes);

    try {
      final calendarApi = CalendarApi(client);

      final now = DateTime.now();

      final timeMin = now.subtract(const Duration(days: 30));
      final timeMax = now.add(const Duration(days: 365));

      final fetchedEvents = <GoogleCalendarEvent>[];

      String? pageToken;

      do {
        final response = await calendarApi.events.list(
          'primary',
          timeMin: timeMin.toUtc(),
          timeMax: timeMax.toUtc(),
          singleEvents: true,
          orderBy: 'startTime',
          showDeleted: true,
          maxResults: 2500,
          pageToken: pageToken,
        );

        for (final event in response.items ?? <Event>[]) {
          if (event.id == null || event.status == 'cancelled') {
            continue;
          }

          final start = _eventDateTime(event.start);
          final end = _eventDateTime(event.end);

          if (start == null || end == null || !end.isAfter(start)) {
            continue;
          }

          fetchedEvents.add(
            GoogleCalendarEvent(
              id: event.id!,
              title: event.summary ?? '(No title)',
              start: start,
              end: end,
              isAllDay: event.start?.date != null,
              description: event.description ?? '',
              location: event.location ?? '',
              htmlLink: event.htmlLink ?? '',
            ),
          );
        }

        pageToken = response.nextPageToken;
      } while (pageToken != null);

      // Replace the cache only after a successful complete fetch.
      final box = _eventsBox;

      if (box == null) {
        throw StateError('Google Calendar cache is unavailable.');
      }

      await box.clear();

      for (final event in fetchedEvents) {
        await box.put(event.id, event.toMap());
      }

      _events = fetchedEvents..sort((a, b) => a.start.compareTo(b.start));

      _lastSyncAt = DateTime.now();
    } finally {
      client.close();
    }
  }

  DateTime? _eventDateTime(EventDateTime? value) {
    if (value == null) return null;

    if (value.dateTime != null) {
      return value.dateTime!.toLocal();
    }

    if (value.date != null) {
      final date = value.date!;

      return DateTime(date.year, date.month, date.day);
    }

    return null;
  }

  Future<void> disconnect() async {
    try {
      await _googleSignIn.disconnect();

      _currentUser = null;
      _hasCalendarAccess = false;
      _errorMessage = null;
    } catch (error) {
      _errorMessage = error.toString();
    }

    // Deliberately retain the local event cache for offline viewing.
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }
}
