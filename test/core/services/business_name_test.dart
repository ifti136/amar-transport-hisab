import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:transport_hisab/core/services/business_name_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('BusinessNameProvider & OnboardingState', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('defaults when shared preferences are empty', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(businessNameProvider), '');
      expect(container.read(onboardingCompletedStateProvider), false);
    });

    test('loads initial values when overridden in ProviderScope / container', () {
      final container = ProviderContainer(
        overrides: [
          businessNameProvider.overrideWith((ref) => BusinessNameNotifier(ref, 'আল-মদিনা পরিবহন')),
          onboardingCompletedStateProvider.overrideWith((ref) => OnboardingCompletedNotifier(true)),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(businessNameProvider), 'আল-মদিনা পরিবহন');
      expect(container.read(onboardingCompletedStateProvider), true);
    });

    test('updating business name updates provider state and shared preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(businessNameProvider.notifier);
      await notifier.setBusinessName('Karim Covered Van Services');

      expect(container.read(businessNameProvider), 'Karim Covered Van Services');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('business_name'), 'Karim Covered Van Services');
    });

    test('updating onboarding state updates provider and shared preferences', () async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(onboardingCompletedStateProvider.notifier);
      await notifier.setCompleted(true);

      expect(container.read(onboardingCompletedStateProvider), true);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('onboarding_completed'), true);
    });
  });
}
