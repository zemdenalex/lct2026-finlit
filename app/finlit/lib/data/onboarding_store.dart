import '../domain/world/contract.dart';
import 'storage.dart';

/// Прогресс онбординга нового мира в [Storage] (карточка A14).
///
/// Домен сохраняет через [OnboardingSave] и не знает про файлы; здесь —
/// адаптер. Как собрать мир, который продолжит онбординг после перезапуска:
///
/// ```dart
/// final World w = FakeWorld(
///   onboarding: await loadOnboarding(storage),
///   saveOnboarding: saveOnboardingTo(storage),
/// );
/// ```
///
/// Сброс (демо-панель, раздел взрослого) — [clearOnboarding].
const String onboardingStorageKey = 'world_onboarding';

/// Сохранённый прогресс или пустой, если его нет.
Future<OnboardingProgress> loadOnboarding(Storage storage) async =>
    OnboardingProgress.fromJson(await storage.read(onboardingStorageKey));

/// Хук сохранения для `FakeWorld` / `WorldGame`.
OnboardingSave saveOnboardingTo(Storage storage) =>
    (Map<String, Object?> json) => storage.write(onboardingStorageKey, json);

/// Забыть прогресс онбординга.
Future<void> clearOnboarding(Storage storage) async {
  await storage.delete(onboardingStorageKey);
  await storage.delete(brokenKey(onboardingStorageKey));
}
