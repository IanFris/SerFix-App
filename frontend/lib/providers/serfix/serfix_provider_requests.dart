part of '../serfix_provider.dart';

/// Alur pengajuan servis: pembuatan, penugasan, pengerjaan, pembayaran, garansi, serta data detail pengajuan (chat, lacak, lampiran, jadwal ulang, ulasan, invoice).
extension SerfixRequestActions on SerfixProvider {
  Future<int?> createRequest({
    required int categoryId,
    required String deviceName,
    required String issue,
    required String address,
    required String area,
    required DateTime scheduledAt,
    int? assetId,
    String? voucherCode,
  }) async {
    final id = await ApiService.createServiceRequest(
      categoryId: categoryId,
      deviceName: deviceName,
      issue: issue,
      address: address,
      area: area,
      scheduledAt: scheduledAt,
      assetId: assetId,
      voucherCode: voucherCode,
    );
    await refresh();
    return id;
  }

  Future<void> assignRequest({
    required int requestId,
    required int technicianId,
    required DateTime scheduledAt,
  }) async {
    await ApiService.assignServiceRequest(
      requestId: requestId,
      technicianId: technicianId,
      scheduledAt: scheduledAt,
    );
    await refresh();
  }

  Future<List<SerfixTechnician>> findAvailableTechnicians(
    SerfixRequest request,
    DateTime scheduledAt,
  ) =>
      ApiService.getTechnicians(
        area: request.area,
        categoryId: request.categoryId,
        requestedAt: scheduledAt,
        durationMinutes: request.durationMinutes,
      );

  Future<void> approveEstimate(int requestId) async {
    await ApiService.updateServiceRequest(requestId, 'approve_estimate');
    await refresh();
  }

  Future<void> cancelRequest(int requestId) async {
    await ApiService.updateServiceRequest(requestId, 'cancel');
    await refresh();
  }

  Future<void> startWork(int requestId) async {
    await ApiService.updateWorkOrder(requestId, 'start');
    await refresh();
  }

  Future<void> saveWorkOrder({
    required int requestId,
    required String diagnosis,
    required String description,
    required String notes,
    required List<Map<String, int>> parts,
  }) async {
    await ApiService.updateWorkOrder(
      requestId,
      'save',
      diagnosis: diagnosis,
      description: description,
      notes: notes,
      parts: parts,
    );
    await refresh();
  }

  Future<void> completeWork(int requestId) async {
    await ApiService.updateWorkOrder(requestId, 'complete');
    await refresh();
  }

  Future<void> createPayment(
    int requestId,
    String method,
    String reference,
  ) async {
    await ApiService.createPayment(requestId, method, reference);
    await refresh();
  }

  Future<void> verifyPayment(int paymentId, String decision) async {
    await ApiService.verifyPayment(paymentId, decision);
    await refresh();
  }

  Future<void> claimWarranty(int warrantyId, String description) async {
    await ApiService.claimWarranty(warrantyId, description);
    await refresh();
  }

  Future<void> decideWarrantyClaim(
    int claimId,
    String decision,
    String notes,
  ) async {
    await ApiService.decideWarrantyClaim(claimId, decision, notes);
    await refresh();
  }

  Future<List<ChatMessage>> getMessages(int requestId) =>
      ApiService.getMessages(requestId);

  Future<void> sendMessage(int requestId, String message) =>
      ApiService.sendMessage(requestId, message);

  Future<RequestTracking?> getTracking(int requestId) =>
      ApiService.getTracking(requestId);

  Future<void> updateTracking({
    required int requestId,
    required String status,
    double? latitude,
    double? longitude,
    int? etaMinutes,
    String note = '',
  }) =>
      ApiService.updateTracking(
        requestId: requestId,
        status: status,
        latitude: latitude,
        longitude: longitude,
        etaMinutes: etaMinutes,
        note: note,
      );

  Future<List<RequestAttachment>> getAttachments(int requestId) =>
      ApiService.getAttachments(requestId);

  Future<void> uploadAttachment({
    required int requestId,
    required String kind,
    required String fileName,
    required String base64,
  }) =>
      ApiService.uploadAttachment(
        requestId: requestId,
        kind: kind,
        fileName: fileName,
        base64: base64,
      );

  Future<void> rescheduleRequest(int requestId, DateTime scheduledAt) async {
    await ApiService.rescheduleRequest(requestId, scheduledAt);
    await refresh();
  }

  Future<ServiceReview?> getReview(int requestId) =>
      ApiService.getReview(requestId);

  Future<void> saveReview(int requestId, int rating, String review) async {
    await ApiService.saveReview(requestId, rating, review);
    await refresh();
  }

  Future<GatewayTransaction> createGatewayPayment(
          int requestId, String provider) =>
      ApiService.createGatewayPayment(requestId, provider);

  Future<Invoice?> getInvoice(int requestId) =>
      ApiService.getInvoice(requestId);

  Future<List<RescheduleProposal>> getReschedules(int requestId) =>
      ApiService.getReschedules(requestId);

  Future<void> proposeReschedule({
    required int requestId,
    required DateTime scheduledAt,
    String reason = '',
  }) =>
      ApiService.proposeReschedule(
          requestId: requestId, scheduledAt: scheduledAt, reason: reason);

  Future<void> respondReschedule({
    required int requestId,
    required int proposalId,
    required String decision,
  }) =>
      ApiService.respondReschedule(
          requestId: requestId, proposalId: proposalId, decision: decision);

  Future<void> syncOfflineMutations(
      List<Map<String, dynamic>> mutations) async {
    final result = await ApiService.syncOfflineMutations(mutations);
    final syncedIds =
        (result['synced_ids'] as List? ?? []).map((id) => id.toString());
    await SessionService.removeSerfixMutations(syncedIds);
    final failed = result['failed'] as List? ?? [];
    if (failed.isNotEmpty) {
      throw ApiException(
        '${failed.length} perubahan belum terkirim. Coba lagi saat internet '
        'stabil.',
      );
    }
  }

  Future<List<SlotAvailability>> getSlotAvailability({
    required String area,
    required int categoryId,
    required DateTime date,
  }) =>
      ApiService.getSlotAvailability(
          area: area, categoryId: categoryId, date: date);

  Future<TechnicianProfile> getTechnicianProfile(int id) =>
      ApiService.getTechnicianProfile(id);

  Future<List<SerfixRequest>> searchRequests({
    String? status,
    int? categoryId,
    String? area,
    String? search,
    DateTime? dateFrom,
    DateTime? dateTo,
    int? limit,
    int? offset,
  }) =>
      ApiService.getServiceRequests(
        status: status,
        categoryId: categoryId,
        area: area,
        search: search,
        dateFrom: dateFrom,
        dateTo: dateTo,
        limit: limit,
        offset: offset,
      );

  Future<SerfixRequest> getRequestDetail(int requestId) =>
      ApiService.getServiceRequestDetail(requestId);

  Future<void> requestCancellation(int requestId, String reason) =>
      ApiService.requestCancellation(requestId, reason);
}
