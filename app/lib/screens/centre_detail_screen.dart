import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import '../widgets/hawker_filter_chip.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config.dart';
import '../models/centre.dart';
import '../models/stall.dart';
import '../services/api_service.dart';
import '../services/favourites_service.dart';
import '../widgets/stall_card.dart';
import 'stall_detail_screen.dart';

class CentreDetailScreen extends StatefulWidget {
  final int centreId;
  const CentreDetailScreen({super.key, required this.centreId});

  @override
  State<CentreDetailScreen> createState() => _CentreDetailScreenState();
}

class _CentreDetailScreenState extends State<CentreDetailScreen> {
  Centre? _centre;
  List<Stall>? _stalls;
  bool _loading = true;
  String? _error;
  String? _cuisineFilter;
  String? _gradeFilter;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final centre = await ApiService().getCentreDetail(widget.centreId);
      final stalls = await ApiService().getCentreStalls(widget.centreId);
      final saved = await FavouritesService.instance.isCentreSaved(widget.centreId);
      setState(() {
        _centre = centre;
        _stalls = stalls;
        _saved = saved;
        _loading = false;
      });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _applyFilter() async {
    if (_centre == null) return;
    setState(() => _loading = true);
    try {
      final stalls = await ApiService().getCentreStalls(
        widget.centreId,
        cuisine: _cuisineFilter,
        grade: _gradeFilter,
      );
      setState(() { _stalls = stalls; _loading = false; });
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _toggleSave() async {
    await FavouritesService.instance.toggleCentre(widget.centreId);
    final saved = await FavouritesService.instance.isCentreSaved(widget.centreId);
    setState(() => _saved = saved);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved ? 'Centre saved to bookmarks' : 'Removed from bookmarks'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  void _shareCentre() {
    final c = _centre;
    if (c == null) return;
    final buf = StringBuffer();
    buf.writeln(c.name);
    if (c.address != null) {
      buf.write(c.address!);
      if (c.postalCode != null) buf.write(' S${c.postalCode}');
      buf.writeln();
    }
    if (c.totalStalls != null) buf.writeln('${c.totalStalls} stalls');
    buf.writeln('https://sghawker.app/s/centre/${c.id}');
    Share.share(buf.toString().trim(), subject: c.name);
  }

  Future<void> _openMaps() async {
    final c = _centre;
    if (c == null) return;
    final query = c.postalCode != null ? 'Singapore+${c.postalCode}' : c.address ?? c.name;
    final uri = Uri.parse('https://maps.google.com/?q=${Uri.encodeComponent(query)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Error: $_error'),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              : CustomScrollView(
                  slivers: [
                    _buildAppBar(theme),
                    SliverToBoxAdapter(child: _buildInfo(theme)),
                    SliverToBoxAdapter(child: _buildFilterRow(theme)),
                    _buildStallList(),
                  ],
                ),
    );
  }

  Widget _buildAppBar(ThemeData theme) {
    return SliverAppBar(
      expandedHeight: 160,
      pinned: true,
      actions: [
        if (_centre != null) ...[
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: 'Share centre',
            onPressed: _shareCentre,
          ),
          IconButton(
            icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_outline),
            tooltip: _saved ? 'Remove bookmark' : 'Save centre',
            onPressed: _toggleSave,
          ),
          if (_centre!.address != null || _centre!.postalCode != null)
            IconButton(
              icon: const Icon(Icons.map_outlined),
              tooltip: 'Open in Maps',
              onPressed: _openMaps,
            ),
        ],
      ],
      flexibleSpace: FlexibleSpaceBar(
        title: Text(
          _centre?.name ?? '',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [theme.colorScheme.primary, theme.colorScheme.secondary],
            ),
          ),
          child: const Center(
            child: Icon(Icons.storefront, size: 72, color: Colors.white30),
          ),
        ),
      ),
    );
  }

  Widget _buildInfo(ThemeData theme) {
    if (_centre == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_centre!.address != null)
            InkWell(
              onTap: _openMaps,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.location_on, size: 16, color: theme.colorScheme.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _centre!.address! +
                            (_centre!.postalCode != null ? ' S${_centre!.postalCode}' : ''),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    Icon(Icons.open_in_new, size: 14, color: theme.colorScheme.primary),
                  ],
                ),
              ),
            ),
          if (_centre!.type != null) ...[
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.info_outline, size: 16, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(_centre!.type!, style: theme.textTheme.bodySmall),
            ]),
          ],
          if (_centre!.totalStalls != null) ...[
            const SizedBox(height: 12),
            Text(
              '${_stalls?.length ?? _centre!.totalStalls} stalls',
              style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
            ),
          ],
          if (_stalls != null && _stalls!.isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildCuisineStats(theme),
          ],
        ],
      ),
    );
  }

  Widget _buildCuisineStats(ThemeData theme) {
    // Count by cuisine, sort descending, show top 5
    final counts = <String, int>{};
    for (final s in _stalls!) {
      final label = s.cuisineType != null
          ? Config.cuisineLabels[s.cuisineType] ?? s.cuisineType!
          : 'Other';
      counts[label] = (counts[label] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top = sorted.take(5).toList();

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: top.map((e) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          '${e.value} ${e.key}',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
      )).toList(),
    );
  }

  Widget _buildFilterRow(ThemeData theme) {
    final hasFilter = _cuisineFilter != null || _gradeFilter != null;
    return Container(
      height: 48,
      color: theme.colorScheme.surfaceContainerLowest,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          // Clear all — neutral pill
          if (hasFilter) ...[
            _ClearChip(
              onPressed: () {
                setState(() { _cuisineFilter = null; _gradeFilter = null; });
                _applyFilter();
              },
            ),
            const SizedBox(width: 6),
          ],
          // SAFE grade toggle chips
          for (final g in ['A', 'B', 'C', 'SB']) ...[
            HawkerFilterChip(
              label: 'SAFE $g',
              selected: _gradeFilter == g,
              onSelected: (v) {
                setState(() => _gradeFilter = v ? g : null);
                _applyFilter();
              },
            ),
            const SizedBox(width: 6),
          ],
          // Cuisine dropdown trigger chip
          HawkerDropChip(
            label: _cuisineFilter != null
                ? Config.cuisineLabels[_cuisineFilter] ?? _cuisineFilter!
                : 'Cuisine',
            active: _cuisineFilter != null,
            onTap: _showCuisineSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildStallList() {
    if (_stalls == null) return const SliverToBoxAdapter(child: SizedBox.shrink());
    if (_stalls!.isEmpty) {
      return const SliverToBoxAdapter(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: Text('No stalls match the current filter.')),
        ),
      );
    }
    return SliverList(
      delegate: SliverChildBuilderDelegate(
        (context, i) => StallCard(
          stall: _stalls![i],
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => StallDetailScreen(stallId: _stalls![i].id)),
          ),
        ),
        childCount: _stalls!.length,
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
                    trailing: _cuisineFilter == null ? const Icon(Icons.check) : null,
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _cuisineFilter = null);
                      _applyFilter();
                    },
                  ),
                  const Divider(height: 1),
                  for (final entry in Config.cuisineLabels.entries)
                    ListTile(
                      title: Text(entry.value),
                      trailing: _cuisineFilter == entry.key
                          ? const Icon(Icons.check)
                          : null,
                      onTap: () {
                        Navigator.pop(ctx);
                        setState(() => _cuisineFilter = entry.key);
                        _applyFilter();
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

/// Neutral "Clear filters" pill — uses colorScheme so light/dark is automatic.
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
              Text(
                'Clear',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
