import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shimmer/shimmer.dart';
import '../config.dart';
import '../widgets/hawker_filter_chip.dart';
import '../widgets/compare_sheet.dart';
import '../models/stall.dart';
import '../services/api_service.dart';
import '../services/search_history_service.dart';
import '../widgets/stall_card.dart';
import 'stall_detail_screen.dart';

class SearchScreen extends StatefulWidget {
  final String? initialCuisine;
  const SearchScreen({super.key, this.initialCuisine});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;

  String? _selectedCuisine;
  String? _selectedGrade;
  String? _selectedDietary;
  bool _openNow = false;

  List<Stall> _stalls = [];
  int _total = 0;
  int _page = 1;
  bool _hasMore = false;
  bool _loading = false;
  bool _loadingMore = false;
  bool _hasSearched = false;
  String? _error;
  List<String> _recentSearches = [];

  // Comparison mode
  bool _compareMode = false;
  final Set<int> _selectedIds = {};

  static const _grades = ['A', 'B', 'C', 'SB'];
  static const _prefKeyPrefix = 'search_filter_';

  static const _dietaryOptions = [
    ('halal', 'Halal ☪️'),
    ('vegetarian', 'Vegetarian 🌿'),
    ('vegan', 'Vegan 🌱'),
    ('no_pork', 'No Pork 🚫'),
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _restoreFilters();
    _controller.addListener(() => setState(() {}));
    if (widget.initialCuisine != null) {
      _selectedCuisine = widget.initialCuisine;
      WidgetsBinding.instance.addPostFrameCallback((_) => _search());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _restoreFilters() async {
    if (widget.initialCuisine != null) return;
    final prefs = await SharedPreferences.getInstance();
    final cuisine = prefs.getString('${_prefKeyPrefix}cuisine');
    final grade = prefs.getString('${_prefKeyPrefix}grade');
    final dietary = prefs.getString('${_prefKeyPrefix}dietary');
    final openNow = prefs.getBool('${_prefKeyPrefix}open_now') ?? false;
    if (mounted) {
      setState(() {
        _selectedCuisine = cuisine;
        _selectedGrade = grade;
        _selectedDietary = dietary;
        _openNow = openNow;
      });
    }
  }

  Future<void> _saveFilters() async {
    final prefs = await SharedPreferences.getInstance();
    if (_selectedCuisine != null) {
      await prefs.setString('${_prefKeyPrefix}cuisine', _selectedCuisine!);
    } else {
      await prefs.remove('${_prefKeyPrefix}cuisine');
    }
    if (_selectedGrade != null) {
      await prefs.setString('${_prefKeyPrefix}grade', _selectedGrade!);
    } else {
      await prefs.remove('${_prefKeyPrefix}grade');
    }
    if (_selectedDietary != null) {
      await prefs.setString('${_prefKeyPrefix}dietary', _selectedDietary!);
    } else {
      await prefs.remove('${_prefKeyPrefix}dietary');
    }
    await prefs.setBool('${_prefKeyPrefix}open_now', _openNow);
  }

  Future<void> _loadHistory() async {
    final recent = await SearchHistoryService.instance.getRecent();
    if (mounted) setState(() => _recentSearches = recent);
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _search);
  }

  Future<void> _search({String? overrideQuery}) async {
    final q = overrideQuery ?? _controller.text.trim();
    final hasFilters = _selectedCuisine != null || _selectedGrade != null ||
        _selectedDietary != null || _openNow;
    if (q.isEmpty && !hasFilters) {
      setState(() { _stalls = []; _hasSearched = false; _page = 1; _hasMore = false; });
      return;
    }
    if (q.isNotEmpty) {
      if (overrideQuery != null) _controller.text = overrideQuery;
      await SearchHistoryService.instance.add(q);
      await _loadHistory();
    }
    setState(() { _loading = true; _error = null; _hasSearched = true; _page = 1; });
    try {
      final result = await ApiService().searchStalls(
        q: q.isEmpty ? null : q,
        cuisine: _selectedCuisine,
        grade: _selectedGrade,
        dietary: _selectedDietary,
        openNow: _openNow ? true : null,
        limit: 30,
        page: 1,
      );
      setState(() {
        _stalls = result.stalls;
        _total = result.total;
        _hasMore = result.stalls.length < result.total;
        _loading = false;
      });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    final q = _controller.text.trim();
    final nextPage = _page + 1;
    setState(() => _loadingMore = true);
    try {
      final result = await ApiService().searchStalls(
        q: q.isEmpty ? null : q,
        cuisine: _selectedCuisine,
        grade: _selectedGrade,
        dietary: _selectedDietary,
        openNow: _openNow ? true : null,
        limit: 30,
        page: nextPage,
      );
      setState(() {
        _stalls = [..._stalls, ...result.stalls];
        _page = nextPage;
        _hasMore = _stalls.length < result.total;
        _loadingMore = false;
      });
    } catch (_) {
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _refresh() async {
    await _search(overrideQuery: _controller.text.trim().isEmpty ? null : _controller.text.trim());
  }

  void _clearFilters() {
    setState(() {
      _selectedCuisine = null;
      _selectedGrade = null;
      _selectedDietary = null;
      _openNow = false;
    });
    _saveFilters();
    _search();
  }

  bool get _hasFilters =>
      _selectedCuisine != null || _selectedGrade != null ||
      _selectedDietary != null || _openNow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: _compareMode
            ? Text('${_selectedIds.length} selected')
            : const Text('Search Stalls'),
        actions: [
          if (_compareMode) ...[
            TextButton(
              onPressed: () => setState(() {
                _compareMode = false;
                _selectedIds.clear();
              }),
              child: const Text('Cancel'),
            ),
          ],
        ],
      ),
      bottomNavigationBar: _compareMode && _selectedIds.length >= 2
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: FilledButton.icon(
                  onPressed: () {
                    final selected = _stalls
                        .where((s) => _selectedIds.contains(s.id))
                        .toList();
                    CompareSheet.show(context, selected);
                  },
                  icon: const Icon(Icons.compare_arrows),
                  label: Text('Compare ${_selectedIds.length} stalls'),
                ),
              ),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: SearchBar(
              controller: _controller,
              focusNode: _focusNode,
              hintText: 'Search stall name…',
              leading: const Icon(Icons.search),
              trailing: [
                if (_controller.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () { _controller.clear(); _search(); },
                  ),
              ],
              onChanged: _onChanged,
              onSubmitted: (q) => _search(overrideQuery: q.trim()),
            ),
          ),
          // ── Filter bar ──────────────────────────────────────────
          Container(
            height: 48,
            color: theme.colorScheme.surfaceContainerLowest,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                if (_hasFilters) ...[
                  _ClearChip(onPressed: _clearFilters),
                  const SizedBox(width: 6),
                ],
                // Open Now toggle
                HawkerFilterChip(
                  label: 'Open Now',
                  selected: _openNow,
                  onSelected: (v) {
                    setState(() => _openNow = v);
                    _saveFilters();
                    _search();
                  },
                ),
                const SizedBox(width: 6),
                // Dietary picker
                HawkerDropChip(
                  label: _selectedDietary != null
                      ? _dietaryOptions
                          .firstWhere((o) => o.$1 == _selectedDietary,
                              orElse: () => (_selectedDietary!, _selectedDietary!))
                          .$2
                      : 'Dietary',
                  active: _selectedDietary != null,
                  onTap: _showDietarySheet,
                ),
                const SizedBox(width: 6),
                // SAFE grades
                for (final g in _grades) ...[
                  HawkerFilterChip(
                    label: 'SAFE $g',
                    selected: _selectedGrade == g,
                    onSelected: (v) {
                      setState(() => _selectedGrade = v ? g : null);
                      _saveFilters();
                      _search();
                    },
                  ),
                  const SizedBox(width: 6),
                ],
                HawkerDropChip(
                  label: _selectedCuisine != null
                      ? Config.cuisineLabels[_selectedCuisine] ?? _selectedCuisine!
                      : 'Cuisine',
                  active: _selectedCuisine != null,
                  onTap: _showCuisineSheet,
                ),
              ],
            ),
          ),
          Expanded(child: _buildResults(theme)),
        ],
      ),
    );
  }

  Widget _buildResults(ThemeData theme) {
    if (!_hasSearched) return _buildIdleState(theme);
    if (_loading) return _buildShimmer(theme);
    if (_error != null) return _buildError(theme);
    if (_stalls.isEmpty) return _buildEmptyState(theme);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _stalls.length + 2,
        itemBuilder: (context, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                '$_total result${_total != 1 ? 's' : ''}',
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            );
          }
          if (i == _stalls.length + 1) return _buildLoadMoreFooter(theme);
          final stall = _stalls[i - 1];
          final isSelected = _selectedIds.contains(stall.id);
          return GestureDetector(
            onLongPress: () {
              HapticFeedback.mediumImpact();
              setState(() {
                _compareMode = true;
                _selectedIds.add(stall.id);
              });
            },
            child: Stack(
              children: [
                StallCard(
                  stall: stall,
                  showCentre: true,
                  onTap: _compareMode
                      ? () => setState(() {
                            if (isSelected) {
                              _selectedIds.remove(stall.id);
                              if (_selectedIds.isEmpty) _compareMode = false;
                            } else if (_selectedIds.length < 3) {
                              _selectedIds.add(stall.id);
                            }
                          })
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) =>
                                    StallDetailScreen(stallId: stall.id)),
                          ),
                ),
                if (_compareMode)
                  Positioned(
                    top: 10,
                    right: 20,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFFFF6B35)
                            : theme.colorScheme.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFFFF6B35)
                              : theme.colorScheme.outline,
                          width: 2,
                        ),
                      ),
                      child: isSelected
                          ? const Icon(Icons.check,
                              size: 14, color: Colors.white)
                          : null,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildLoadMoreFooter(ThemeData theme) {
    if (!_hasMore) {
      if (_stalls.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: Text(
            'All $_total results shown',
            style: theme.textTheme.labelSmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: _loadingMore
            ? const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : OutlinedButton(
                onPressed: _loadMore,
                child: Text('Load more · ${_total - _stalls.length} remaining'),
              ),
      ),
    );
  }

  Widget _buildShimmer(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final base = isDark ? const Color(0xFF2A2830) : const Color(0xFFE0E0E0);
    final highlight = isDark ? const Color(0xFF3A3848) : const Color(0xFFF5F5F5);
    return ListView.builder(
      itemCount: 6,
      itemBuilder: (_, __) => Shimmer.fromColors(
        baseColor: base,
        highlightColor: highlight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          child: Container(
            height: 88,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIdleState(ThemeData theme) {
    return Column(
      children: [
        if (_recentSearches.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Row(
              children: [
                Text('Recent',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                const Spacer(),
                TextButton(
                  onPressed: () async {
                    await SearchHistoryService.instance.clear();
                    await _loadHistory();
                  },
                  child: const Text('Clear'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: _recentSearches
                  .map((q) => InputChip(
                        label: Text(q),
                        avatar: const Icon(Icons.history, size: 16),
                        onPressed: () => _search(overrideQuery: q),
                        onDeleted: () async {
                          await SearchHistoryService.instance.remove(q);
                          await _loadHistory();
                        },
                      ))
                  .toList(),
            ),
          ),
          const SizedBox(height: 24),
        ],
        Expanded(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.ramen_dining_outlined,
                    size: 72, color: theme.colorScheme.outlineVariant),
                const SizedBox(height: 16),
                Text('Find your favourite stall',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  'Search by name, use filters,\nor browse by cuisine on the home tab',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_outlined,
                size: 72, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 16),
            Text('No stalls found',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              'Try a different keyword, or remove a filter',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            if (_hasFilters) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                onPressed: _clearFilters,
                icon: const Icon(Icons.filter_alt_off, size: 16),
                label: const Text('Clear filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildError(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off, size: 64, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 16),
            Text('Could not load results',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(_error!,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _search,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDietarySheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text('Dietary preferences',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            ListTile(
              title: const Text('All stalls'),
              trailing: _selectedDietary == null ? const Icon(Icons.check) : null,
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _selectedDietary = null);
                _saveFilters();
                _search();
              },
            ),
            const Divider(height: 1),
            for (final (key, label) in _dietaryOptions)
              ListTile(
                title: Text(label),
                trailing: _selectedDietary == key ? const Icon(Icons.check) : null,
                onTap: () {
                  Navigator.pop(ctx);
                  setState(() => _selectedDietary = key);
                  _saveFilters();
                  _search();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showCuisineSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Filter by cuisine',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                children: [
                  ListTile(
                    title: const Text('All cuisines'),
                    trailing:
                        _selectedCuisine == null ? const Icon(Icons.check) : null,
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _selectedCuisine = null);
                      _saveFilters();
                      _search();
                    },
                  ),
                  const Divider(height: 1),
                  for (final entry in Config.cuisineLabels.entries)
                    ListTile(
                      title: Text(entry.value),
                      trailing: _selectedCuisine == entry.key
                          ? const Icon(Icons.check)
                          : null,
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() => _selectedCuisine = entry.key);
                        _saveFilters();
                        _search();
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClearChip extends StatelessWidget {
  final VoidCallback onPressed;
  const _ClearChip({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outline, width: 1.5),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(20),
        splashColor: Colors.grey.withValues(alpha: 0.15),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.close, size: 13, color: cs.onSurface),
              const SizedBox(width: 5),
              Text('Clear',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w500, color: cs.onSurface)),
            ],
          ),
        ),
      ),
    );
  }
}
