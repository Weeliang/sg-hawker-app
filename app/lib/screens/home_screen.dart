import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import '../config.dart';
import '../theme/app_colors.dart';
import '../models/centre.dart';
import '../services/api_service.dart';
import '../services/cache_service.dart';
import '../services/favourites_service.dart';
import '../services/location_service.dart';
import '../services/sync_service.dart';
import '../widgets/centre_card.dart';
import '../widgets/offline_banner.dart';
import 'centre_detail_screen.dart';
import 'search_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Position? _position;
  bool _locating = false;
  List<Centre>? _centres;
  bool _loading = true;
  String? _error;
  double _radiusKm = Config.defaultRadiusKm;
  DateTime? _cachedAt;
  List<Centre> _renovationAlerts = [];
  bool _alertsDismissed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() => _locating = true);
    _position = await LocationService.getCurrentPosition();
    setState(() => _locating = false);
    await _fetchCentres();
    _checkRenovationAlerts();
  }

  Future<void> _checkRenovationAlerts() async {
    try {
      final savedIds = await FavouritesService.instance.getSavedCentreIds();
      if (savedIds.isEmpty) return;
      final details = await Future.wait(
        savedIds.map((id) => ApiService().getCentreDetail(id).catchError((_) => Centre(id: id, name: ''))),
      );
      final alerts = details.where((c) => c.isUnderRenovation && c.name.isNotEmpty).toList();
      if (mounted && alerts.isNotEmpty) {
        setState(() { _renovationAlerts = alerts; _alertsDismissed = false; });
      }
    } catch (_) {}
  }

  Future<void> _fetchCentres() async {
    setState(() { _loading = true; _error = null; _cachedAt = null; });
    try {
      final centres = await ApiService().getCentres(
        lat: _position?.latitude ?? Config.defaultLat,
        lng: _position?.longitude ?? Config.defaultLng,
        radiusKm: _radiusKm,
        limit: 50,
      );
      await CacheService.instance.save(
        CacheKeys.nearbyCentres,
        centres.map((c) => {
          'id': c.id, 'name': c.name, 'address': c.address,
          'postal_code': c.postalCode, 'lat': c.lat, 'lng': c.lng,
          'type': c.type, 'total_stalls': c.totalStalls,
          'distance_km': c.distanceKm,
        }).toList(),
      );
      setState(() { _centres = centres; _loading = false; });
    } catch (_) {
      // Try offline-first from SyncService full cache
      final offline = await SyncService.instance.getCentresOffline();
      if (offline.isNotEmpty) {
        final filtered = SyncService.instance.filterByRadius(
          offline,
          lat: _position?.latitude ?? Config.defaultLat,
          lng: _position?.longitude ?? Config.defaultLng,
          radiusKm: _radiusKm,
        );
        setState(() {
          _centres = filtered;
          _cachedAt = SyncService.instance.lastSync;
          _loading = false;
        });
        return;
      }
      // Fall back to nearby-centres cache
      final cached = await CacheService.instance.load(CacheKeys.nearbyCentres);
      if (cached != null) {
        final list = (cached.data as List<dynamic>)
            .map((e) => Centre.fromJson(e as Map<String, dynamic>))
            .toList();
        setState(() { _centres = list; _cachedAt = cached.cachedAt; _loading = false; });
      } else {
        setState(() { _error = 'No internet and no cached data.'; _loading = false; });
      }
    }
  }

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning 🌅';
    if (h < 17) return 'Good afternoon ☀️';
    return 'Good evening 🌆';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: RefreshIndicator(
        onRefresh: _fetchCentres,
        child: CustomScrollView(
          slivers: [
            // ── Hero header ──────────────────────────────────────
            SliverToBoxAdapter(child: _buildHero(theme)),

            // ── Offline banner ───────────────────────────────────
            if (_cachedAt != null)
              SliverToBoxAdapter(
                child: OfflineBanner(cachedAt: _cachedAt!, onRefresh: _fetchCentres),
              ),

            // ── Renovation alert banner ──────────────────────────
            if (_renovationAlerts.isNotEmpty && !_alertsDismissed)
              SliverToBoxAdapter(child: _buildRenovationAlert(theme)),

            // ── Browse by cuisine ────────────────────────────────
            SliverToBoxAdapter(child: _buildCuisineBrowse(theme)),

            // ── Section header ───────────────────────────────────
            SliverToBoxAdapter(child: _buildSectionHeader(theme)),

            // ── Centre list ──────────────────────────────────────
            if (_loading)
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (_, __) => _shimmerCard(),
                  childCount: 5,
                ),
              )
            else if (_error != null)
              SliverFillRemaining(child: _ErrorView(message: _error!, onRetry: _fetchCentres))
            else if (_centres == null || _centres!.isEmpty)
              const SliverFillRemaining(
                child: Center(child: Text('No hawker centres found nearby.')),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, i) => CentreCard(
                    centre: _centres![i],
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => CentreDetailScreen(centreId: _centres![i].id)),
                    ),
                  ),
                  childCount: _centres!.length,
                ),
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }

  Widget _buildHero(ThemeData theme) {
    // Hero uses brand primary with a deep secondary gradient (10% accent zone)
    return Container(
      padding: EdgeInsets.fromLTRB(
          20, MediaQuery.of(context).padding.top + 20, 20, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,   // brand red
            AppColors.secondary, // warm amber — depth + warmth
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _greeting,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.onPrimary.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Singapore Hawker Guide',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: AppColors.onPrimary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (_centres != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${_centres!.length} centres within ${_radiusKm.toInt()} km',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: AppColors.onPrimary.withValues(alpha: 0.75),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // GPS pill — frosted glass on brand bg
              GestureDetector(
                onTap: _init,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.onPrimary.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _locating
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: AppColors.onPrimary))
                          : Icon(
                              _position != null
                                  ? Icons.gps_fixed
                                  : Icons.gps_not_fixed,
                              size: 14,
                              color: AppColors.onPrimary,
                            ),
                      const SizedBox(width: 5),
                      Text(
                        _position != null ? 'GPS' : 'SG',
                        style: const TextStyle(
                          color: AppColors.onPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Tappable search bar — 60% neutral surface on brand bg
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SearchScreen()),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: AppColors.surface, // pure white
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.onSurface.withValues(alpha: 0.12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Row(
                children: [
                  Icon(Icons.search,
                      color: AppColors.onSurfaceVariant, size: 20),
                  SizedBox(width: 10),
                  Text(
                    'Search stalls, cuisine, hawker centre…',
                    style: TextStyle(
                      color: AppColors.onSurfaceVariant,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRenovationAlert(ThemeData theme) {
    final names = _renovationAlerts.map((c) => c.name).join(', ');
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: AppColors.warningContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Text('🚧', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saved centre${_renovationAlerts.length > 1 ? 's' : ''} under renovation',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF7B3A00),
                  ),
                ),
                Text(
                  names,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: const Color(0xFF7B3A00)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: Color(0xFF7B3A00)),
            onPressed: () => setState(() => _alertsDismissed = true),
          ),
        ],
      ),
    );
  }

  Widget _buildCuisineBrowse(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Text(
            'Browse by cuisine',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        SizedBox(
          height: 90,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: Config.featuredCuisines.length,
            itemBuilder: (context, i) {
              final type = Config.featuredCuisines[i];
              final color = Config.cuisineColor(type);
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => SearchScreen(initialCuisine: type)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: color.withValues(alpha: 0.25)),
                        ),
                        child: Center(
                          child: Text(
                            Config.cuisineEmoji(type),
                            style: const TextStyle(fontSize: 26),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        width: 60,
                        child: Text(
                          Config.cuisineLabel(type),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(ThemeData theme) {
    final radiusLabel = _radiusKm.toInt() == _radiusKm
        ? '${_radiusKm.toInt()} km'
        : '$_radiusKm km';
    final syncLabel = SyncService.instance.syncAgoLabel;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.near_me, size: 16, color: theme.colorScheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Near you · $radiusLabel radius',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: _showRadiusPicker,
                icon: const Icon(Icons.tune, size: 15),
                label: const Text('Change'),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
            ],
          ),
          if (syncLabel.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 22, top: 1),
              child: Text(
                syncLabel,
                style: theme.textTheme.labelSmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
    );
  }

  Widget _shimmerCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
      child: Container(
        height: 100,
        decoration: BoxDecoration(
          // 60% neutral — skeleton uses surfaceContainer token
          color: AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }

  void _showRadiusPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Search radius', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            RadioGroup<double>(
              groupValue: _radiusKm,
              onChanged: (v) {
                if (v == null) return;
                Navigator.pop(ctx);
                setState(() => _radiusKm = v);
                _fetchCentres();
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final km in [1.0, 2.0, 5.0, 10.0])
                    RadioListTile<double>(
                      title: Text('${km.toInt() == km ? km.toInt() : km} km'),
                      value: km,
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

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Semantic info — muted structural icon
            Icon(Icons.wifi_off, size: 64, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 16),
            Text('Could not reach the API',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(message,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
