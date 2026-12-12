part of '../serfix_provider.dart';

/// Operasional staf: akun staf, katalog, area, stok, voucher, pembatalan/refund, absensi, shift, rute, audit, backup, dan laporan.
extension SerfixOperations on SerfixProvider {
  Future<void> createStaff({
    required String name,
    required String email,
    required String password,
    required String role,
    String area = '',
    String phone = '',
    List<int> skills = const [],
  }) async {
    await ApiService.createStaff(
      name: name,
      email: email,
      password: password,
      role: role,
      area: area,
      phone: phone,
      skills: skills,
    );
    await refresh();
  }

  Future<void> updateTechnician({
    required int id,
    required String area,
    required String phone,
    required bool isAvailable,
    required List<int> skills,
  }) async {
    await ApiService.updateTechnician(
      id: id,
      area: area,
      phone: phone,
      isAvailable: isAvailable,
      skills: skills,
    );
    await refresh();
  }

  Future<void> savePart({
    int? id,
    required String sku,
    required String name,
    required int stock,
    required double unitPrice,
    String description = '',
    int minimumStock = 3,
  }) async {
    await ApiService.savePart(
      id: id,
      sku: sku,
      name: name,
      stock: stock,
      unitPrice: unitPrice,
      description: description,
      minimumStock: minimumStock,
    );
    await refresh();
  }

  Future<List<ServiceCategory>> getAdminCatalog() =>
      ApiService.getServiceCatalog(includeInactive: true);

  Future<void> saveServiceCategory({
    int? id,
    required String name,
    required String description,
    required double baseFee,
    required int durationMinutes,
    required int warrantyMonths,
    bool isActive = true,
  }) async {
    await ApiService.saveServiceCategory(
      id: id,
      name: name,
      description: description,
      baseFee: baseFee,
      durationMinutes: durationMinutes,
      warrantyMonths: warrantyMonths,
      isActive: isActive,
    );
    await refresh();
  }

  Future<List<ServiceArea>> getServiceAreas() => ApiService.getServiceAreas();

  Future<void> saveServiceArea({
    int? id,
    required String name,
    required int radiusKm,
    required double travelFee,
    required String openingTime,
    required String closingTime,
    required String operatingDays,
  }) =>
      ApiService.saveServiceArea(
        id: id,
        name: name,
        radiusKm: radiusKm,
        travelFee: travelFee,
        openingTime: openingTime,
        closingTime: closingTime,
        operatingDays: operatingDays,
      );

  Future<List<StockTransaction>> getStockTransactions() =>
      ApiService.getStockTransactions();

  Future<void> adjustStock({
    required int partId,
    required String type,
    required int quantity,
    required double unitCost,
    String reference = '',
    String notes = '',
  }) async {
    await ApiService.adjustStock(
      partId: partId,
      type: type,
      quantity: quantity,
      unitCost: unitCost,
      reference: reference,
      notes: notes,
    );
    await refresh();
  }

  Future<void> saveVoucher(Map<String, dynamic> voucher) =>
      ApiService.saveVoucher(voucher);

  Future<List<CancellationRequest>> getCancellations() =>
      ApiService.getCancellations();

  Future<void> decideCancellation(int cancellationId, String decision,
          double refundAmount, String notes) =>
      ApiService.decideCancellation(
          cancellationId, decision, refundAmount, notes);

  Future<List<Refund>> getRefunds() => ApiService.getRefunds();

  Future<void> processRefund(int refundId, String status, String reference) =>
      ApiService.processRefund(refundId, status, reference);

  Future<List<AttendanceRecord>> getAttendance() => ApiService.getAttendance();

  Future<void> attendanceCheckin({double? latitude, double? longitude}) =>
      ApiService.attendanceCheckin(latitude: latitude, longitude: longitude);

  Future<void> attendanceCheckout({double? latitude, double? longitude}) =>
      ApiService.attendanceCheckout(latitude: latitude, longitude: longitude);

  Future<List<ShiftAssignment>> getShifts() => ApiService.getShifts();

  Future<void> saveShift({
    required String name,
    required String startsAt,
    required String endsAt,
    required List<String> days,
    required int technicianId,
    required String workDate,
  }) =>
      ApiService.saveShift(
        name: name,
        startsAt: startsAt,
        endsAt: endsAt,
        days: days,
        technicianId: technicianId,
        workDate: workDate,
      );

  Future<TechnicianRoute?> getRoute({String date = '', int? technicianId}) =>
      ApiService.getRoute(date: date, technicianId: technicianId);

  Future<void> saveRoute({
    required int technicianId,
    required String routeDate,
    required List<dynamic> sequence,
    double? distanceKm,
  }) =>
      ApiService.saveRoute(
        technicianId: technicianId,
        routeDate: routeDate,
        sequence: sequence,
        distanceKm: distanceKm,
      );

  Future<List<AuditLogEntry>> getAuditLogs() => ApiService.getAuditLogs();

  Future<List<BackupJob>> getBackups() => ApiService.getBackups();

  Future<Map<String, dynamic>> triggerBackup() => ApiService.triggerBackup();

  Future<List<Map<String, dynamic>>> getReports(
          {String from = '', String to = ''}) =>
      ApiService.getReports(from: from, to: to);

  Future<Map<String, dynamic>> exportReportsCsv(
          {required String from, required String to}) =>
      ApiService.exportReportsCsv(from: from, to: to);
}
