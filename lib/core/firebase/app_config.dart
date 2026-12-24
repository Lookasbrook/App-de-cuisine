import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppEnv { emulator, dev, prod }

/// Build-time configuration, passed with `--dart-define-from-file`.
/// Without it the app only ever talks to the local emulators.
class AppConfig {
  const AppConfig({
    required this.env,
    required this.options,
    this.googleClientIdIos,
    this.googleClientIdWeb,
    this.appCheckDebugToken,
    this.revenueCatIosKey,
    this.revenueCatAndroidKey,
    this.termsUrl,
    this.privacyUrl,
  });

  final AppEnv env;
  final FirebaseOptions options;
  final String? googleClientIdIos;
  final String? googleClientIdWeb;

  /// Proves a hand-installed dev build to App Check, which otherwise only trusts builds from the stores.
  final String? appCheckDebugToken;

  /// RevenueCat's public app keys (docs/PAYMENTS_SETUP.md). Without them nothing can be bought and the paywall says so.
  final String? revenueCatIosKey;
  final String? revenueCatAndroidKey;

  /// Shown under the subscription offers: both stores require them there.
  final String? termsUrl;
  final String? privacyUrl;

  /// The key of this phone's store. None on the web: Ribo+ is sold in the mobile apps only.
  String? get revenueCatKey => kIsWeb
      ? null
      : switch (defaultTargetPlatform) {
          TargetPlatform.iOS => revenueCatIosKey,
          TargetPlatform.android => revenueCatAndroidKey,
          _ => null,
        };

  bool get isEmulator => env == AppEnv.emulator;

  /// Google needs its OAuth client ids, which exist once the provider is turned on in the Firebase console.
  /// The emulator fakes every provider.
  bool get googleSignIn =>
      isEmulator ||
      (googleClientIdWeb != null &&
          (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS || googleClientIdIos != null));

  /// Sign in with Apple is native on iPhone only; Android and the web would need an Apple Services ID.
  bool get appleSignIn => isEmulator || (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS);

  bool get quickSignIn => googleSignIn || appleSignIn;

  static const _values = {
    'APP_ENV': String.fromEnvironment('APP_ENV'),
    'FIREBASE_PROJECT_ID': String.fromEnvironment('FIREBASE_PROJECT_ID'),
    'FIREBASE_MESSAGING_SENDER_ID': String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    'FIREBASE_STORAGE_BUCKET': String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
    'FIREBASE_AUTH_DOMAIN': String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
    'FIREBASE_API_KEY_ANDROID': String.fromEnvironment('FIREBASE_API_KEY_ANDROID'),
    'FIREBASE_API_KEY_IOS': String.fromEnvironment('FIREBASE_API_KEY_IOS'),
    'FIREBASE_API_KEY_WEB': String.fromEnvironment('FIREBASE_API_KEY_WEB'),
    'FIREBASE_APP_ID_ANDROID': String.fromEnvironment('FIREBASE_APP_ID_ANDROID'),
    'FIREBASE_APP_ID_IOS': String.fromEnvironment('FIREBASE_APP_ID_IOS'),
    'FIREBASE_APP_ID_WEB': String.fromEnvironment('FIREBASE_APP_ID_WEB'),
    'GOOGLE_CLIENT_ID_IOS': String.fromEnvironment('GOOGLE_CLIENT_ID_IOS'),
    'GOOGLE_CLIENT_ID_WEB': String.fromEnvironment('GOOGLE_CLIENT_ID_WEB'),
    'APP_CHECK_DEBUG_TOKEN': String.fromEnvironment('APP_CHECK_DEBUG_TOKEN'),
    'REVENUECAT_IOS_KEY': String.fromEnvironment('REVENUECAT_IOS_KEY'),
    'REVENUECAT_ANDROID_KEY': String.fromEnvironment('REVENUECAT_ANDROID_KEY'),
    'TERMS_URL': String.fromEnvironment('TERMS_URL'),
    'PRIVACY_URL': String.fromEnvironment('PRIVACY_URL'),
  };

  factory AppConfig.fromEnvironment() => AppConfig.parse(
    _values,
    platform: kIsWeb ? 'WEB' : (defaultTargetPlatform == TargetPlatform.iOS ? 'IOS' : 'ANDROID'),
    isRelease: kReleaseMode,
  );

  @visibleForTesting
  factory AppConfig.parse(Map<String, String> values, {required String platform, required bool isRelease}) {
    String read(String key) => values[key] ?? '';
    final name = read('APP_ENV');
    if (name.isEmpty || name == 'emulator') {
      if (isRelease) {
        throw StateError('Version release sans configuration : ajoute --dart-define-from-file=config/prod.json');
      }
      return AppConfig(
        env: AppEnv.emulator,
        options: FirebaseOptions(
          // Not a real key. Android refuses to call functions unless it looks like one ("A" + 38 characters).
          apiKey: 'A-fake-key-for-local-emulators-only----',
          // The native SDKs check the shape of the id, including the platform: iOS crashes on an "android" one.
          appId:
              '1:1234567890:${platform == 'IOS'
                  ? 'ios'
                  : platform == 'WEB'
                  ? 'web'
                  : 'android'}:0000000000000000000000',
          messagingSenderId: '1234567890',
          projectId: 'demo-app-cuisine',
          storageBucket: 'demo-app-cuisine.appspot.com',
        ),
      );
    }
    final env = switch (name) {
      'dev' => AppEnv.dev,
      'prod' => AppEnv.prod,
      _ => throw StateError('APP_ENV inconnu : $name'),
    };
    String required(String key) {
      final value = read(key);
      if (value.isEmpty) throw StateError('Configuration $name incomplète : $key manque.');
      return value;
    }

    String? optional(String key) => read(key).isEmpty ? null : read(key);

    // Anyone can read a value out of a published app: this one would open the door App Check closes.
    if (env == AppEnv.prod && read('APP_CHECK_DEBUG_TOKEN').isNotEmpty) {
      throw StateError('APP_CHECK_DEBUG_TOKEN est réservé au développement : retire-le de la configuration prod.');
    }

    // The secret key would let anyone who opens the app file manage every subscriber.
    for (final key in ['REVENUECAT_IOS_KEY', 'REVENUECAT_ANDROID_KEY']) {
      if (read(key).startsWith('sk_')) {
        throw StateError(
          '$key contient une clé secrète RevenueCat : mets la clé publique de l’app (appl_… ou goog_…).',
        );
      }
    }

    return AppConfig(
      env: env,
      options: FirebaseOptions(
        apiKey: required('FIREBASE_API_KEY_$platform'),
        appId: required('FIREBASE_APP_ID_$platform'),
        messagingSenderId: required('FIREBASE_MESSAGING_SENDER_ID'),
        projectId: required('FIREBASE_PROJECT_ID'),
        storageBucket: required('FIREBASE_STORAGE_BUCKET'),
        authDomain: optional('FIREBASE_AUTH_DOMAIN'),
        iosClientId: optional('GOOGLE_CLIENT_ID_IOS'),
      ),
      googleClientIdIos: optional('GOOGLE_CLIENT_ID_IOS'),
      googleClientIdWeb: optional('GOOGLE_CLIENT_ID_WEB'),
      appCheckDebugToken: optional('APP_CHECK_DEBUG_TOKEN'),
      revenueCatIosKey: optional('REVENUECAT_IOS_KEY'),
      revenueCatAndroidKey: optional('REVENUECAT_ANDROID_KEY'),
      termsUrl: optional('TERMS_URL'),
      privacyUrl: optional('PRIVACY_URL'),
    );
  }
}

final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
