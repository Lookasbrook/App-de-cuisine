import 'package:app_cuisine/core/firebase/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const full = {
    'APP_ENV': 'dev',
    'FIREBASE_PROJECT_ID': 'p',
    'FIREBASE_MESSAGING_SENDER_ID': '1',
    'FIREBASE_STORAGE_BUCKET': 'b',
    'FIREBASE_API_KEY_IOS': 'k',
    'FIREBASE_APP_ID_IOS': 'a',
  };

  test('sans configuration, vise un projet demo- que Firebase ne peut pas joindre', () {
    final config = AppConfig.parse(const {}, platform: 'IOS', isRelease: false);
    expect(config.isEmulator, isTrue);
    expect(config.options.projectId, startsWith('demo-'));
  });

  test('l’identifiant de démo porte la bonne plateforme : iOS plante sur un identifiant Android', () {
    expect(AppConfig.parse(const {}, platform: 'IOS', isRelease: false).options.appId, contains(':ios:'));
    expect(AppConfig.parse(const {}, platform: 'ANDROID', isRelease: false).options.appId, contains(':android:'));
  });

  test('une version release sans configuration est refusée', () {
    expect(() => AppConfig.parse(const {}, platform: 'IOS', isRelease: true), throwsStateError);
  });

  test('lit la configuration de la plateforme', () {
    final config = AppConfig.parse(full, platform: 'IOS', isRelease: true);
    expect(config.env, AppEnv.dev);
    expect(config.options.projectId, 'p');
  });

  test('le jeton de test App Check est refusé en production', () {
    const token = {'APP_CHECK_DEBUG_TOKEN': 't'};
    expect(AppConfig.parse({...full, ...token}, platform: 'IOS', isRelease: false).appCheckDebugToken, 't');
    expect(
      () => AppConfig.parse({...full, ...token, 'APP_ENV': 'prod'}, platform: 'IOS', isRelease: true),
      throwsStateError,
    );
  });

  test('clés RevenueCat : facultatives, et jamais une clé secrète', () {
    expect(AppConfig.parse(full, platform: 'IOS', isRelease: true).revenueCatIosKey, isNull);
    expect(
      AppConfig.parse({...full, 'REVENUECAT_IOS_KEY': 'appl_x'}, platform: 'IOS', isRelease: true).revenueCatIosKey,
      'appl_x',
    );
    expect(
      () => AppConfig.parse({...full, 'REVENUECAT_ANDROID_KEY': 'sk_x'}, platform: 'IOS', isRelease: false),
      throwsStateError,
    );
  });

  test('nomme la clé manquante', () {
    expect(
      () => AppConfig.parse(full, platform: 'ANDROID', isRelease: false),
      throwsA(isA<StateError>().having((e) => e.message, 'message', contains('FIREBASE_API_KEY_ANDROID'))),
    );
  });

  test('refuse un environnement inconnu', () {
    expect(() => AppConfig.parse(const {'APP_ENV': 'x'}, platform: 'IOS', isRelease: false), throwsStateError);
  });
}
