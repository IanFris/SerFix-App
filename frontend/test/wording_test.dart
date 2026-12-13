import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:serfix/core/field_checks.dart';
import 'package:serfix/models/serfix_models.dart';
import 'package:serfix/screens/serfix/requests/request_invoice.dart';
import 'package:serfix/screens/serfix/status_labels.dart';
import 'package:serfix/services/api_service.dart';
import 'package:serfix/services/friendly_error.dart';

import 'support/fake_serfix_server.dart';

/// Teks yang dibaca pengguna: tanpa kode status, nama exception, atau istilah
/// teknis lain.
void main() {
  group('friendlyError', () {
    test('a message from the server is shown as it is', () {
      expect(friendlyError(const ApiException('Stok freon tidak cukup.')),
          'Stok freon tidak cukup.');
    });

    test('technical errors become a sentence with a next step', () {
      final errors = <Object>[
        TimeoutException('habis waktu'),
        http.ClientException('Connection refused'),
        const FormatException('Unexpected character'),
        TypeError(),
        StateError('Bad state'),
        PlatformException(code: 'camera_access_denied'),
        PlatformException(code: 'photo_access_denied'),
        PlatformException(code: 'no_available_camera'),
        PlatformException(code: 'lainnya', message: 'java.lang.Exception'),
      ];
      for (final error in errors) {
        final message = friendlyError(error);
        expect(message, endsWith('.'), reason: '$error');
        expect(message.toLowerCase(), isNot(contains('exception')));
        expect(message, isNot(contains('Connection')));
        expect(message, isNot(contains('_')));
      }
      expect(
          friendlyError(http.ClientException('x')), ApiService.offlineMessage);
      expect(
          friendlyError(TimeoutException('x')), ApiService.slowServerMessage);
    });
  });

  test('a status code from the server is never shown as is', () {
    const labels = <String Function(String), List<String>>{
      paymentMethodLabel: ['cash', 'bank_transfer', 'qr'],
      paymentStatusLabel: ['unpaid', 'pending', 'paid', 'rejected', 'refunded'],
      decisionStatusLabel: ['pending', 'approved', 'rejected'],
      rescheduleStatusLabel: ['pending', 'approved', 'rejected', 'cancelled'],
      refundStatusLabel: ['pending', 'processed', 'rejected'],
      warrantyStatusLabel: ['active', 'expired', 'claimed', 'void'],
      warrantyClaimLabel: ['pending', 'approved', 'rejected', 'resolved'],
      shiftStatusLabel: ['scheduled', 'leave', 'cancelled', 'completed'],
      backupStatusLabel: ['pending', 'completed', 'failed'],
      stockMovementLabel: ['in', 'out', 'adjustment', 'return'],
      planLabel: ['monthly', 'quarterly', 'yearly'],
      planStatusLabel: ['active', 'paused', 'cancelled'],
    };
    for (final MapEntry(key: label, value: codes) in labels.entries) {
      final unknown = label('kode_baru');
      expect(unknown, isNot(contains('kode_baru')));
      final known = codes.map(label).toList();
      expect(known.toSet(), hasLength(codes.length),
          reason: 'setiap status punya istilah sendiri: $known');
      expect(known, isNot(contains(unknown)),
          reason: 'status yang dikenal tidak memakai istilah umum: $known');
    }
  });

  group('field checks', () {
    test('email', () {
      expect(checkEmail(''), 'Email belum diisi');
      expect(checkEmail(null), 'Email belum diisi');
      for (final incomplete in ['rina', 'rina@', 'rina@contoh', '@a.id']) {
        expect(checkEmail(incomplete),
            'Tulis email lengkap, misalnya nama@email.com');
      }
      expect(checkEmail('  rina@contoh.id '), isNull);
    });

    test('new password follows the limits of the server', () {
      expect(checkNewPassword(''), 'Password belum diisi');
      expect(checkNewPassword('12345'), 'Password minimal 6 karakter');
      expect(checkNewPassword('123456'), isNull);
      expect(checkNewPassword('1234567', minLength: 8),
          'Password minimal 8 karakter');
      expect(checkNewPassword('a' * 72), isNull);
      // bcrypt menghitung byte: satu huruf "é" memakan dua.
      expect(checkNewPassword('é' * 37), 'Password maksimal 72 karakter');
    });
  });

  test('a receipt can be made with parts and a voucher', () async {
    final request = SerfixRequest.fromJson(orderJson(5, 'completed', {
      'final_amount': '375000',
      'voucher_code': 'HEMAT25',
      'discount_amount': '25000',
    }));
    final invoice = Invoice.fromJson({
      'id': 5,
      'customer_name': 'Budi Santoso',
      'device_name': 'AC kamar depan',
      'service_name': 'Servis AC',
      'final_amount': '375000',
      'parts': [
        {'name': 'Kapasitor', 'quantity': 2, 'unit_price': '50000'},
      ],
    });

    final bytes = await buildInvoicePdf(request, invoice);

    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
  });
}
