import 'package:flutter/material.dart';
import '../models/centre.dart';
import '../models/stall.dart';
import '../services/api_service.dart';
import '../services/favourites_service.dart';
import '../services/visit_log_service.dart';
import '../widgets/centre_card.dart';
import '../widgets/stall_card.dart';
import 'centre_detail_screen.dart';
import 'stall_detail_screen.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  List<Centre> _centres = [];
  List<Stall> _stalls = [];
  List<VisitEntry> _visits = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    FavouritesService.instance.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    FavouritesService.instance.removeListener(_reload);
    _tabs.dispose();
    super.dispose();
  }

  void _reload() {
    if (mounted) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final centreIds = await FavouritesService.instance.getSavedCentreIds();
    final stallIds = await FavouritesService.instance.getSavedStallIds();
    final visits = await VisitLogService.instance.getAll();

    final centres = await Future.wait(
      centreIds.map((id) =>
          ApiService().getCentreDetail(id).catchError((_) => _deadCentre(id))),
    );
    final stalls = await Future.wait(
      stallIds.map((id) =>
          ApiService().getStall(id).catchError((_) => _deadStall(id))),
    );

    if (mounted) {
      setState(() {
        _centres = centres;
        _stalls = stalls;
        _visits = visits;
        _loading = false;
      });
    }
  }

  Centre _deadCentre(int id) => Centre(id: id, name: 'Unknown centre');
  Stall _deadStall(int id) => Stall(id: id, name: 'Unknown stall');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: const Text('Saved'),
        actions: [
          if (_centres.isNotEmpty || _stalls.isNotEmpty)
            TextButton(onPressed: _confirmClearAll, child: const Text('Clear all')),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: 'Bookmarks (${_centres.length + _stalls.length})'),
            Tab(text: 'Visits (${_visits.length})'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                _buildBookmarks(theme),
                _buildVisitLog(theme),
              ],
            ),
    );
  }

  Widget _buildBookmarks(ThemeData theme) {
    if (_centres.isEmpty && _stalls.isEmpty) return _buildEmpty(theme);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 32),
        children: [
          if (_centres.isNotEmpty) ...[
            _sectionHeader(theme, 'Hawker Centres', _centres.length),
            for (final c in _centres)
              CentreCard(
                centre: c,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => CentreDetailScreen(centreId: c.id)),
                ),
              ),
            const SizedBox(height: 16),
          ],
          if (_stalls.isNotEmpty) ...[
            _sectionHeader(theme, 'Stalls', _stalls.length),
            for (final s in _stalls)
              StallCard(
                stall: s,
                showCentre: true,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => StallDetailScreen(stallId: s.id)),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildVisitLog(ThemeData theme) {
    if (_visits.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.restaurant_outlined,
                size: 72, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 16),
            Text('No visits yet',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              'Tap "Check In" on any stall detail\nto log your visit here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 8, bottom: 32),
        itemCount: _visits.length + 1,
        itemBuilder: (_, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Text('${_visits.length} check-ins',
                      style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
                  const Spacer(),
                  TextButton(
                    onPressed: () async {
                      await VisitLogService.instance.clearAll();
                      _reload();
                    },
                    child: const Text('Clear history'),
                  ),
                ],
              ),
            );
          }
          final v = _visits[i - 1];
          return Dismissible(
            key: ValueKey('${v.stallId}_${v.visitedAt.millisecondsSinceEpoch}'),
            direction: DismissDirection.endToStart,
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              color: theme.colorScheme.errorContainer,
              child: Icon(Icons.delete_outline, color: theme.colorScheme.error),
            ),
            onDismissed: (_) async {
              await VisitLogService.instance.remove(v);
              setState(() => _visits.remove(v));
            },
            child: ListTile(
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Icon(Icons.restaurant,
                      size: 22, color: theme.colorScheme.primary),
                ),
              ),
              title: Text(v.stallName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
              subtitle: Text(
                [
                  if (v.centreName != null) v.centreName!,
                  VisitLogService.instance.formatAgo(v.visitedAt),
                ].join(' · '),
                style: TextStyle(
                    fontSize: 12, color: theme.colorScheme.onSurfaceVariant),
              ),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => StallDetailScreen(stallId: v.stallId)),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _sectionHeader(ThemeData theme, String title, int count) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
        child: Text(
          '$title ($count)',
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Widget _buildEmpty(ThemeData theme) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.bookmark_outline,
                size: 72, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 16),
            Text('No saved items yet',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              'Tap the bookmark icon on any\nstall or centre to save it here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      );

  void _confirmClearAll() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all saved?'),
        content: const Text('This will remove all saved centres and stalls.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final centreIds =
                  await FavouritesService.instance.getSavedCentreIds();
              for (final id in List.from(centreIds)) {
                await FavouritesService.instance.toggleCentre(id);
              }
              final stallIds =
                  await FavouritesService.instance.getSavedStallIds();
              for (final id in List.from(stallIds)) {
                await FavouritesService.instance.toggleStall(id);
              }
            },
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
  }
}
