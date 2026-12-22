import 'package:app_cuisine/app/l10n/lang.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());

  test('la langue choisie est retrouvée au lancement suivant', () async {
    final first = await DeviceLanguageStore.open();
    expect(first.load(), isNull);
    await first.save(Lang.en);

    final nextLaunch = await DeviceLanguageStore.open();
    expect(nextLaunch.load(), Lang.en);
  });

  test('une valeur inconnue compte comme pas encore choisie', () async {
    await SharedPreferencesAsync().setString('langue', 'de');
    expect((await DeviceLanguageStore.open()).load(), isNull);
  });
}
