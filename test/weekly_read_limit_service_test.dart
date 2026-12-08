import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:merakitales/services/weekly_read_limit_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('can read and record up to the limit of unique tales in a week', () async {
    final service = WeeklyReadLimitService();
    
    // Fill the weekly limit
    for (int i = 1; i <= WeeklyReadLimitService.maxReadsPerWeek; i++) {
      expect(await service.canRead(i), isTrue);
      await service.recordRead(i);
    }

    // One more unique tale should fail
    expect(await service.canRead(99), isFalse);
  });

  test('rereading the same tale does not count against the limit', () async {
    final service = WeeklyReadLimitService();
    
    // Read tale 1 multiple times
    for (int i = 0; i < 10; i++) {
      expect(await service.canRead(1), isTrue);
      await service.recordRead(1);
    }
    
    // The rest of the limit is still free
    for (int i = 2; i <= WeeklyReadLimitService.maxReadsPerWeek; i++) {
      expect(await service.canRead(i), isTrue);
      await service.recordRead(i);
    }

    // One more unique tale should fail
    expect(await service.canRead(99), isFalse);
  });

  test('limit resets on Monday', () async {
    final service = WeeklyReadLimitService();
    
    // Fill the weekly limit
    for (int i = 1; i <= WeeklyReadLimitService.maxReadsPerWeek; i++) {
      await service.recordRead(i);
    }

    // Should fail
    expect(await service.canRead(99), isFalse);

    // Simulate time passing to next Monday
    final now = DateTime.now();
    final nextMonday = now.add(Duration(days: 8 - now.weekday));
    service.setMockTime(nextMonday);

    // Should be able to read again
    expect(await service.canRead(99), isTrue);
  });

  group('registerOpenAndCheckAllowed', () {
    late WeeklyReadLimitService service;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      service = WeeklyReadLimitService();
    });

    test('usuario premium: siempre permitido y no registra lectura', () async {
      final allowed = await service.registerOpenAndCheckAllowed(
          taleId: 1, userIsPremium: true, taleIsPremium: false);
      expect(allowed, true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('weekly_read_tales') ?? [], isEmpty);
    });

    test('teaser premium (usuario no premium): permitido y no registra',
        () async {
      final allowed = await service.registerOpenAndCheckAllowed(
          taleId: 2, userIsPremium: false, taleIsPremium: true);
      expect(allowed, true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('weekly_read_tales') ?? [], isEmpty);
    });

    test('cuento gratis bajo el limite: permitido y registra', () async {
      final allowed = await service.registerOpenAndCheckAllowed(
          taleId: 3, userIsPremium: false, taleIsPremium: false);
      expect(allowed, true);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('weekly_read_tales'), ['3']);
    });

    test('cuento gratis con limite alcanzado: bloqueado', () async {
      for (var i = 1; i <= WeeklyReadLimitService.maxReadsPerWeek; i++) {
        await service.registerOpenAndCheckAllowed(
            taleId: i, userIsPremium: false, taleIsPremium: false);
      }
      final allowed = await service.registerOpenAndCheckAllowed(
          taleId: 99, userIsPremium: false, taleIsPremium: false);
      expect(allowed, false);
    });

    test('releer un cuento ya leido esta semana con limite lleno: permitido',
        () async {
      for (var i = 1; i <= WeeklyReadLimitService.maxReadsPerWeek; i++) {
        await service.registerOpenAndCheckAllowed(
            taleId: i, userIsPremium: false, taleIsPremium: false);
      }
      final allowed = await service.registerOpenAndCheckAllowed(
          taleId: 1, userIsPremium: false, taleIsPremium: false);
      expect(allowed, true);
    });

    test('teaser premium con limite lleno: sigue permitido', () async {
      for (var i = 1; i <= WeeklyReadLimitService.maxReadsPerWeek; i++) {
        await service.registerOpenAndCheckAllowed(
            taleId: i, userIsPremium: false, taleIsPremium: false);
      }
      final allowed = await service.registerOpenAndCheckAllowed(
          taleId: 100, userIsPremium: false, taleIsPremium: true);
      expect(allowed, true);
    });
  });
}
