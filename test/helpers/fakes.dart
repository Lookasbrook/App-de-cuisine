import 'dart:async';

import 'package:app_cuisine/app/app.dart';
import 'package:app_cuisine/core/analytics/analytics.dart';
import 'package:app_cuisine/features/auth/auth_providers.dart';
import 'package:app_cuisine/features/auth/domain/auth_repository.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FakeAnalytics implements Analytics {
  final events = <String>[];
  final parameters = <String, Map<String, Object>>{};

  @override
  void log(String event, [Map<String, Object> parameters = const {}]) {
    events.add(event);
    this.parameters[event] = parameters;
  }
}

class FakeAuth implements AuthRepository {
  FakeAuth({this._uid, this._profile = const Profile()});

  String? _uid;
  Profile _profile;
  final _uids = StreamController<String?>.broadcast();
  final _profiles = StreamController<Profile>.broadcast();

  /// When set, the profile never arrives until completed.
  Completer<void>? profileGate;
  Object? nextError;
  final calls = <String>[];

  void setProfile(Profile profile) {
    _profile = profile;
    _profiles.add(profile);
  }

  @override
  Stream<String?> watchUid() async* {
    yield _uid;
    yield* _uids.stream;
  }

  @override
  Stream<Profile> watchProfile(String uid) async* {
    await profileGate?.future;
    yield _profile;
    yield* _profiles.stream;
  }

  Future<void> _enter(String call) async {
    calls.add(call);
    if (nextError case final error?) {
      nextError = null;
      throw error;
    }
    _uid = 'u1';
    _uids.add(_uid);
  }

  @override
  Future<void> signIn(String email, String password) => _enter('signIn $email');
  @override
  Future<void> signUp(String email, String password) => _enter('signUp $email');
  @override
  Future<void> signInWithGoogle() => _enter('google');
  @override
  Future<void> signInWithApple() => _enter('apple');
  @override
  Future<void> sendPasswordReset(String email) async => calls.add('reset $email');
  @override
  Future<void> updateName(String uid, String name) async => setProfile(Profile(nom: name, roles: _profile.roles));
  @override
  Future<void> signOut() async => _uids.add(_uid = null);
}

Widget testApp({required FakeAuth auth, FakeAnalytics? analytics, List<Override> overrides = const []}) =>
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        analyticsProvider.overrideWithValue(analytics ?? FakeAnalytics()),
        ...overrides,
      ],
      child: const App(),
    );
