import 'dart:async';

import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../models/google_calendar_event.dart';
import 'google_calendar_cache.dart';

class GoogleCalendarService extends ChangeNotifier {
  GoogleCalendarService._();

  @visibleForTesting
  GoogleCalendarService.forTesting({required GoogleCalendarCache cache})
    : _calendarCache = cache,
      _initialized = true {
    _loadCachedEvents();
  }

  static final GoogleCalendarService instance = GoogleCalendarService._();

  static const String _webClientId =
      '313182357348-pq7ffspk3tgfhbdpv3nifshsvcbjb22a.apps.googleusercontent.com';

  static const List<String> _scopes = [CalendarApi.calendarEventsReadonlyScope];

  static const String _eventsBoxName = 'google_calendar_events';

  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;

  GoogleCalendarCache? _calendarCache;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _authSubscription;
  Completer<void>? _initializationCompleter;
  Future<void> _syncQueue = Future<void>.value();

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

  Future<void> initialize() async {
    if (_initialized) return;

    // If initialization is already running, wait for that same operation.
    final existingInitialization = _initializationCompleter;

    if (existingInitialization != null) {
      await existingInitialization.future;
      return;
    }

    final completer = Completer<void>();
    _initializationCompleter = completer;

    _initializing = true;
    notifyListeners();

    try {
      final eventsBox = await Hive.openBox<Map>(_eventsBoxName);
      _calendarCache = GoogleCalendarCache(eventsBox);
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

      // Restore a previously signed-in account when supported.
      unawaited(_googleSignIn.attemptLightweightAuthentication());
    } catch (error) {
      _errorMessage = error.toString();
    } finally {
      _initializing = false;

      if (!completer.isCompleted) {
        completer.complete();
      }

      _initializationCompleter = null;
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

  Future<void> _restoreExistingAuthorization(GoogleSignInAccount user) async {
    try {
      final authorization = await user.authorizationClient
          .authorizationForScopes(_scopes);

      if (_currentUser?.id != user.id) return;

      _hasCalendarAccess = authorization != null;
      notifyListeners();
    } catch (_) {
      // Keep the account signed in. Authorization can be requested again.
    }
  }

  void _loadCachedEvents() {
    final cache = _calendarCache;
    if (cache == null) return;

    final snapshot = cache.load();

    _events = snapshot.events;
    _lastSyncAt = snapshot.lastSyncAt;
  }

  Future<void> connectAndSync() async {
    await _runSync(() async {
      var user = _currentUser;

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

  @visibleForTesting
  Future<void> refreshWith(
    Future<List<GoogleCalendarEvent>> Function() fetchEvents,
  ) async {
    await _runSync(() async {
      final fetchedEvents = await fetchEvents();
      await _saveCacheSnapshot(fetchedEvents);
    });
  }

  Future<void> _runSync(Future<void> Function() operation) async {
    // Queue this request behind any previously requested sync.
    final previousSync = _syncQueue;
    final completer = Completer<void>();

    _syncQueue = completer.future;

    await previousSync;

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

      if (!completer.isCompleted) {
        completer.complete();
      }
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

      await _saveCacheSnapshot(fetchedEvents);
    } finally {
      client.close();
    }
  }

  Future<void> _saveCacheSnapshot(
    List<GoogleCalendarEvent> fetchedEvents,
  ) async {
    final cache = _calendarCache;

    if (cache == null) {
      throw StateError('Google Calendar cache is unavailable.');
    }

    final snapshot = await cache.saveSnapshot(fetchedEvents);

    // Update in-memory state only after the cache snapshot is committed.
    _events = snapshot.events;
    _lastSyncAt = snapshot.lastSyncAt;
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

    // Deliberately retain cached events and last successful sync time.
    notifyListeners();
  }

  @override
  void dispose() {
    unawaited(_authSubscription?.cancel());
    super.dispose();
  }
}
