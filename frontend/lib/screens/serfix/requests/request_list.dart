import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../../../widgets/serfix_components.dart';
import '../serfix_helpers.dart';
import '../widgets/not_loaded.dart';
import 'request_actions.dart';
import 'request_card.dart';
import 'request_filters.dart';

class RequestList extends StatefulWidget {
  const RequestList({super.key});

  @override
  State<RequestList> createState() => _RequestListState();
}

class _RequestListState extends State<RequestList> {
  static const _pageSize = 20;

  final _searchController = TextEditingController();
  String _search = '';
  String? _status;
  int? _categoryId;
  DateTimeRange? _dateRange;
  Timer? _searchDebounce;
  List<SerfixRequest>? _serverResults;
  bool _loadingServer = false;
  bool _hasMoreServer = false;

  /// Nomor permintaan terakhir: jawaban yang datang terlambat, setelah filter
  /// diganti atau dihapus, tidak boleh menimpa daftar yang sedang tampil.
  int _fetchTicket = 0;

  Future<void> _fetchFiltered({bool append = false}) async {
    final provider = context.read<SerfixProvider>();
    final ticket = ++_fetchTicket;
    setState(() => _loadingServer = true);
    try {
      final offset = append ? (_serverResults?.length ?? 0) : 0;
      final fetched = await provider.searchRequests(
        categoryId: _categoryId,
        search: _search.trim().isEmpty ? null : _search.trim(),
        dateFrom: _dateRange?.start,
        dateTo: _dateRange?.end,
        limit: _pageSize,
        offset: offset,
      );
      if (!mounted || ticket != _fetchTicket) return;
      setState(() {
        _serverResults = append ? [...?_serverResults, ...fetched] : fetched;
        _hasMoreServer = fetched.length >= _pageSize;
      });
    } catch (error) {
      if (!mounted || ticket != _fetchTicket) return;
      // Saringan tetap berlaku untuk pesanan yang sudah ada di HP.
      if (!append) setState(() => _serverResults = null);
      showSerfixError(context, error);
    } finally {
      if (mounted && ticket == _fetchTicket) {
        setState(() => _loadingServer = false);
      }
    }
  }

  /// Filter layanan/tanggal selalu dari server. Pencarian teks cukup lokal
  /// bila semua pesanan sudah termuat; bila belum, server yang mencari.
  bool get _needsServer =>
      _categoryId != null ||
      _dateRange != null ||
      (_search.trim().isNotEmpty &&
          context.read<SerfixProvider>().hasMoreRequests);

  void _applyFilters() {
    if (_needsServer) {
      unawaited(_fetchFiltered());
    } else {
      setState(_dropServerResults);
    }
  }

  void _dropServerResults() {
    _fetchTicket++;
    _serverResults = null;
    _hasMoreServer = false;
    _loadingServer = false;
  }

  void _onSearchChanged(String value) {
    setState(() => _search = value);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _applyFilters();
    });
  }

  Future<void> _loadMore() async {
    if (_serverResults != null) return _fetchFiltered(append: true);
    try {
      await context.read<SerfixProvider>().loadMoreRequests();
    } catch (error) {
      if (mounted) showSerfixError(context, error);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(() {
      _search = '';
      _status = null;
      _categoryId = null;
      _dateRange = null;
      _dropServerResults();
    });
  }

  bool _matches(SerfixRequest request, {required bool searchedByServer}) {
    final query = _search.trim().toLowerCase();
    final range = _dateRange;
    final day = DateUtils.dateOnly(request.scheduledAt);
    return (searchedByServer ||
            query.isEmpty ||
            request.service.toLowerCase().contains(query) ||
            request.device.toLowerCase().contains(query) ||
            request.issue.toLowerCase().contains(query) ||
            request.customerName.toLowerCase().contains(query) ||
            request.id.toString().contains(query)) &&
        (_status == null || orderStatusFilterKey(request) == _status) &&
        (_categoryId == null || request.categoryId == _categoryId) &&
        (range == null ||
            (!day.isBefore(DateUtils.dateOnly(range.start)) &&
                !day.isAfter(DateUtils.dateOnly(range.end))));
  }

  /// Menyebut saringan yang sedang dipakai, mis. 'Tidak ada pesanan Servis AC
  /// berstatus selesai pada 1–14 Des.'
  String _noMatchMessage(List<ServiceCategory> categories) {
    final query = _search.trim();
    final range = _dateRange;
    final service = categories
        .where((category) => category.id == _categoryId)
        .map((category) => category.name);
    return '${[
      'Tidak ada pesanan',
      ...service,
      if (_status != null)
        'berstatus ${orderStatusFilters[_status]?.toLowerCase()}',
      if (range != null) 'pada ${formatDateRange(range)}',
      if (query.isNotEmpty) 'yang cocok dengan "$query"',
    ].join(' ')}.';
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final role = provider.role;
    final isCustomer = role == SerfixRole.customer;
    final fromServer = _serverResults != null;
    final source = _serverResults ?? provider.requests;
    final displayed = source
        .where((request) => _matches(request, searchedByServer: fromServer))
        .toList();
    final filtering = _search.trim().isNotEmpty ||
        _status != null ||
        _categoryId != null ||
        _dateRange != null;
    // Tanpa satu pun pesanan, tidak ada yang bisa dicari atau disaring.
    final searchable = filtering || provider.requests.isNotEmpty;
    final canLoadMore = fromServer ? _hasMoreServer : provider.hasMoreRequests;
    final loadingMore = _loadingServer || provider.isLoadingMoreRequests;
    return RefreshIndicator(
      onRefresh: () async {
        if (_serverResults != null) {
          await _fetchFiltered();
        } else {
          await provider.refresh();
        }
      },
      child: ListView(
        // Ruang bawah ekstra agar tombol pada kartu terakhir tidak tertutup
        // tombol "Pesan servis" (FAB).
        padding: EdgeInsets.fromLTRB(18, 16, 18, isCustomer ? 104 : 24),
        children: [
          Text(
            switch (role) {
              SerfixRole.customer => 'Pesanan saya',
              SerfixRole.technician => 'Tugas saya',
              _ => 'Semua pesanan',
            },
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (searchable)
            RequestFilterBar(
              searchController: _searchController,
              searchHint: isCustomer
                  ? 'Cari perangkat atau nomor pesanan'
                  : 'Cari pelanggan, perangkat, atau nomor',
              onSearchChanged: _onSearchChanged,
              status: _status,
              onStatusChanged: (value) => setState(() => _status = value),
              categories: provider.categories,
              categoryId: _categoryId,
              onCategoryChanged: (value) {
                setState(() => _categoryId = value);
                _applyFilters();
              },
              dateRange: _dateRange,
              onDateRangeChanged: (value) {
                setState(() => _dateRange = value);
                _applyFilters();
              },
              onClearAll: _clearFilters,
            ),
          const SizedBox(height: 8),
          if (_loadingServer)
            const LinearProgressIndicator(
                semanticsLabel: 'Mencari pesanan yang cocok'),
          const SizedBox(height: 8),
          if (displayed.isNotEmpty)
            for (final request in displayed)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: RequestCard(request: request, detailed: true),
              )
          else if (_loadingServer)
            // Hasilnya belum pasti kosong; jangan bilang "tidak ada" dulu.
            const SizedBox.shrink()
          else if (canLoadMore)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'Belum ada yang cocok di ${source.length} pesanan terbaru.',
                textAlign: TextAlign.center,
              ),
            )
          else if (filtering)
            SerfixEmptyState(
              title: 'Tidak ada yang cocok',
              message: _noMatchMessage(provider.categories),
              actionLabel: 'Tampilkan semua pesanan',
              onAction: _clearFilters,
            )
          else if (!provider.hasLoaded)
            const NotLoadedYet(what: 'Pesanan')
          else
            switch (role) {
              SerfixRole.customer => SerfixEmptyState(
                  title: 'Belum ada pesanan',
                  message: 'Pilih servisnya, lihat harga awalnya, lalu '
                      'tentukan kapan teknisi datang.',
                  actionLabel: 'Pesan servis',
                  onAction: () => showRequestForm(context),
                ),
              SerfixRole.technician => const SerfixEmptyState(
                  title: 'Belum ada tugas',
                  message: 'Tugas muncul di sini setelah admin menunjuk Anda '
                      'untuk sebuah pesanan.',
                ),
              _ => const SerfixEmptyState(
                  title: 'Belum ada pesanan',
                  message: 'Pesanan muncul di sini begitu ada pelanggan yang '
                      'memesan servis.',
                ),
            },
          if (canLoadMore && (displayed.isNotEmpty || !_loadingServer))
            Center(
              child: OutlinedButton.icon(
                onPressed: loadingMore ? null : _loadMore,
                icon: loadingMore
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.expand_more),
                label: const Text('Tampilkan pesanan lebih lama'),
              ),
            ),
        ],
      ),
    );
  }
}
