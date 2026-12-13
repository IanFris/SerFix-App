import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:serfix/models/service_area.dart';
import 'package:serfix/screens/serfix/requests/booking/booking_schedule.dart';

void main() {
  // Senin, 14 Desember 2026.
  final monday = DateTime(2026, 12, 14);
  final dayBefore = DateTime(2026, 12, 13, 12);

  List<String> times(List<BookingSlot> slots, {bool enabledOnly = false}) => [
        for (final slot in slots)
          if (!enabledOnly || slot.$2) formatSlotTime(slot.$1),
      ];

  group('parseAreaTime', () {
    const fallback = TimeOfDay(hour: 7, minute: 0);

    test('reads server times with or without seconds', () {
      expect(parseAreaTime('08:30:00', fallback),
          const TimeOfDay(hour: 8, minute: 30));
      expect(parseAreaTime('9', fallback), const TimeOfDay(hour: 9, minute: 0));
    });

    test('falls back on empty or invalid values', () {
      expect(parseAreaTime(null, fallback), fallback);
      expect(parseAreaTime('', fallback), fallback);
      expect(parseAreaTime('pagi', fallback), fallback);
    });
  });

  group('isAreaOperatingDay', () {
    test('no area or no day list means open every day', () {
      expect(isAreaOperatingDay(null, monday), isTrue);
      expect(isAreaOperatingDay(const ServiceArea(id: 1, name: 'A'), monday),
          isTrue);
    });

    test('matches day names case-insensitively, ignoring spaces', () {
      const area =
          ServiceArea(id: 1, name: 'A', operatingDays: 'senin, Selasa ,RABU');
      expect(isAreaOperatingDay(area, monday), isTrue);
      expect(isAreaOperatingDay(area, monday.add(const Duration(days: 2))),
          isTrue);
      expect(isAreaOperatingDay(area, monday.subtract(const Duration(days: 1))),
          isFalse,
          reason: 'Minggu');
    });
  });

  group('bookingSlots', () {
    test('default hours leave room for the service before closing', () {
      final slots = bookingSlots(
          area: null, date: monday, durationMinutes: 120, now: dayBefore);
      expect(times(slots), [
        '08.00', '09.00', '10.00', '11.00', //
        '12.00', '13.00', '14.00', '15.00',
      ]);
      expect(slots.every((slot) => slot.$2), isTrue);
    });

    test('uses the area opening hours', () {
      const area = ServiceArea(
          id: 1, name: 'A', openingTime: '09:00:00', closingTime: '12:00:00');
      final slots = bookingSlots(
          area: area, date: monday, durationMinutes: 90, now: dayBefore);
      expect(times(slots), ['09.00', '10.00']);
    });

    test('very long services are clamped to eight hours', () {
      final slots = bookingSlots(
          area: null, date: monday, durationMinutes: 600, now: dayBefore);
      expect(times(slots), ['08.00', '09.00']);
    });

    test('slots less than an hour away are disabled', () {
      final slots = bookingSlots(
          area: null,
          date: monday,
          durationMinutes: 60,
          now: DateTime(2026, 12, 14, 10, 30));
      expect(times(slots, enabledOnly: true).first, '12.00');
      expect(times(slots).first, '08.00', reason: 'tetap tampil, nonaktif');
    });
  });

  group('applyAvailability', () {
    final slots = <BookingSlot>[
      (const TimeOfDay(hour: 9, minute: 0), true),
      (const TimeOfDay(hour: 10, minute: 0), true),
      (const TimeOfDay(hour: 11, minute: 0), true),
      (const TimeOfDay(hour: 12, minute: 0), false),
    ];

    test('no availability data keeps slots as they are', () {
      expect(applyAvailability(slots, null), slots);
    });

    test('full or unknown slots become unavailable', () {
      final result = applyAvailability(slots, {'09:00': 2, '10:00': 0});
      expect([for (final slot in result) slot.$2], [true, false, false, false]);
    });

    test('a past slot stays disabled even with technicians free', () {
      final result = applyAvailability(slots, {'12:00': 3});
      expect(result.last.$2, isFalse);
    });
  });

  group('opening days', () {
    const everyDay = {1, 2, 3, 4, 5, 6, 7};

    test('ranges, also the ones that pass the weekend', () {
      expect(operatingWeekdays('Senin-Jumat'), {1, 2, 3, 4, 5});
      expect(operatingWeekdays('Sabtu - Senin'), {6, 7, 1});
      expect(operatingWeekdays('Senin,Rabu-Jumat'), {1, 3, 4, 5});
    });

    test('unknown or missing days count as open every day', () {
      expect(operatingWeekdays(''), everyDay);
      expect(operatingWeekdays('libur nasional'), everyDay);
    });

    test('are written the way people say them', () {
      expect(operatingDaysLabel(''), 'Setiap hari');
      expect(
          operatingDaysLabel('Senin,Selasa,Rabu,Kamis,Jumat'), 'Senin–Jumat');
      expect(operatingDaysLabel('Senin,Rabu'), 'Sen, Rab');
      expect(operatingDaysLabel('Sabtu,Minggu'), 'Sab, Min');
    });
  });

  test('formatting helpers', () {
    const time = TimeOfDay(hour: 9, minute: 5);
    expect(bookingSlotKey(time), '09:05');
    expect(formatSlotTime(time), '09.05');
    expect(formatServiceDuration(45), '45 menit');
    expect(formatServiceDuration(120), '2 jam');
    expect(formatServiceDuration(90), '1 jam 30 menit');
  });
}
