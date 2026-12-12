import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../providers/serfix_provider.dart';
import '../../../widgets/order_status.dart';
import '../../../widgets/serfix_components.dart';
import '../serfix_helpers.dart';
import 'request_actions.dart';
import 'request_card.dart';

class RequestList extends StatefulWidget {
  const RequestList({super.key});

  @override
  State<RequestList> createState() => _RequestListState();
}

class _RequestListState extends State<RequestList> {
  static const _pageSize = 20;

  String _search = '';
  String _status = '';
  int? _categoryId;
  DateTimeRange? _dateRange;
  Timer? _searchDebounce;
  List<SerfixRequest>? _serverResults;
  bool _loadingServer = false;
  bool _hasMoreServer = false;

  Future<void> _fetchFiltered({bool append = false}) async {
    final provider = context.read<SerfixProvider>();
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
      if (!mounted) return;
      setState(() {
        _serverResults = append ? [...?_serverResults, ...fetched] : fetched;
        _hasMoreServer = fetched.length >= _pageSize;
      });
    } catch (error) {
      if (mounted) showSerfixMessage(context, error.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loadingServer = false);
    }
  }

  /// Filter kategori/tanggal selalu dari server. Pencarian teks cukup lokal
  /// bila semua pengajuan sudah termuat; bila belum, server yang mencari.
  bool get _needsServer =>
      _categoryId != null ||
      _dateRange != null ||
      (_search.trim().isNotEmpty &&
          context.read<SerfixProvider>().hasMoreRequests);

  void _applyFilters() {
    if (_needsServer) {
      unawaited(_fetchFiltered());
    } else {
      setState(() {
        _serverResults = null;
        _hasMoreServer = false;
      });
    }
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
      if (mounted) showSerfixMessage(context, error.toString(), error: true);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 2),
      initialDateRange: _dateRange,
    );
    if (picked != null && mounted) {
      setState(() => _dateRange = picked);
      _applyFilters();
    }
  }

  void _clearFilters() {
    _searchDebounce?.cancel();
    setState(() {
      _search = '';
      _status = '';
      _categoryId = null;
      _dateRange = null;
      _serverResults = null;
      _hasMoreServer = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SerfixProvider>();
    final fromServer = _serverResults != null;
    final source = _serverResults ?? provider.requests;
    final displayed = source.where((request) {
      final query = _search.toLowerCase();
      // Hasil server sudah difilter pencarian (termasuk deskripsi kerusakan).
      final matchesSearch = fromServer ||
          query.isEmpty ||
          request.service.toLowerCase().contains(query) ||
          request.device.toLowerCase().contains(query) ||
          request.customerName.toLowerCase().contains(query) ||
          request.id.toString().contains(query);
      final matchesStatus =
          _status.isEmpty || orderStatusFilterKey(request) == _status;
      final matchesCategory =
          _categoryId == null || request.categoryId == _categoryId;
      return matchesSearch && matchesStatus && matchesCategory;
    }).toList();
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
        // tombol "Ajukan servis" (FAB).
        padding: EdgeInsets.fromLTRB(
            18, 16, 18, provider.role == SerfixRole.customer ? 104 : 24),
        children: [
          Text(
              provider.role == SerfixRole.customer
                  ? 'Pesanan Saya'
                  : 'Pengajuan servis',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(provider.role == SerfixRole.customer
              ? 'Pantau status, jadwal, dan biaya servis Anda.'
              : 'Jadwal, penugasan teknisi, biaya, dan progres servis.'),
          const SizedBox(height: 14),
          TextField(
            decoration: InputDecoration(
              labelText: provider.role == SerfixRole.customer
                  ? 'Cari layanan atau nomor pesanan'
                  : 'Cari layanan atau pelanggan',
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: _onSearchChanged,
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _status.isEmpty ? null : _status,
            decoration: const InputDecoration(labelText: 'Filter status'),
            items: [
              const DropdownMenuItem(value: '', child: Text('Semua status')),
              for (final entry in orderStatusFilters.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) => setState(() => _status = value ?? ''),
          ),
          const SizedBox(height: 10),
          if (provider.categories.isNotEmpty)
            DropdownButtonFormField<int?>(
              isExpanded: true,
              initialValue: _categoryId,
              decoration: const InputDecoration(labelText: 'Filter kategori'),
              items: [
                const DropdownMenuItem<int?>(
                    value: null, child: Text('Semua kategori')),
                for (final cat in provider.categories)
                  DropdownMenuItem<int?>(value: cat.id, child: Text(cat.name)),
              ],
              onChanged: (value) {
                setState(() => _categoryId = value);
                _applyFilters();
              },
            ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _pickDateRange,
                icon: const Icon(Icons.date_range_outlined, size: 18),
                label: Text(_dateRange == null
                    ? 'Rentang tanggal'
                    : '${formatDate(_dateRange!.start)} – ${formatDate(_dateRange!.end)}'),
              ),
              if (_dateRange != null ||
                  _categoryId != null ||
                  _status.isNotEmpty ||
                  _search.isNotEmpty)
                TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.clear, size: 18),
                  label: const Text('Reset filter'),
                ),
            ],
          ),
          if (_loadingServer) const LinearProgressIndicator(),
          const SizedBox(height: 14),
          if (displayed.isEmpty && !canLoadMore)
            SerfixEmptyState(
              title: source.isEmpty
                  ? 'Belum ada pengajuan'
                  : 'Tidak ada yang cocok',
              message: source.isEmpty
                  ? (provider.role == SerfixRole.customer
                      ? 'Pilih layanan, lihat estimasi biaya, lalu atur jadwal '
                          'kedatangan teknisi.'
                      : 'Pengajuan servis akan tampil di sini setelah dibuat.')
                  : 'Ubah pencarian atau filter untuk melihat pengajuan lain.',
              actionLabel: source.isEmpty
                  ? (provider.role == SerfixRole.customer
                      ? 'Pesan layanan'
                      : null)
                  : 'Hapus filter',
              onAction: source.isEmpty
                  ? (provider.role == SerfixRole.customer
                      ? () => showRequestForm(context)
                      : null)
                  : _clearFilters,
            )
          else ...[
            ...displayed.map((request) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: RequestCard(request: request, detailed: true),
                )),
            if (displayed.isEmpty)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Belum ada yang cocok di data yang sudah dimuat.',
                    textAlign: TextAlign.center),
              ),
            if (canLoadMore)
              Center(
                child: OutlinedButton.icon(
                  onPressed: loadingMore ? null : _loadMore,
                  icon: loadingMore
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.expand_more),
                  label: const Text('Muat lebih banyak'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
