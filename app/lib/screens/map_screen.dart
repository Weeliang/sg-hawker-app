import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../config.dart';
import '../models/centre.dart';
import '../theme/app_colors.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import 'centre_detail_screen.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _Cluster {
  final LatLng point;
  final List<Centre> centres;
  _Cluster(this.point, this.centres);
}

class _MapScreenState extends State<MapScreen> {
  final _mapController = MapController();
  Position? _position;
  List<Centre> _all = [];
  bool _loading = true;
  Centre? _selectedCentre;
  double _currentZoom = 12.0;

  bool _showRenovationOnly = false;
  String? _cuisineFilter;
  bool _loadingCuisine = false;
  List<_Cluster> _clusters = [];

  // Cuisine options shown in map filter
  static const _cuisineOptions = [
    ('CHINESE', '🍜 Chinese'),
    ('MALAY', '🍛 Malay'),
    ('INDIAN', '🫓 Indian'),
    ('WESTERN', '🍔 Western'),
    ('DRINKS', '🧃 Drinks'),
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _position = await LocationService.getCurrentPosition();
    await _fetchCentres();
  }

  Future<void> _fetchCentres() async {
    setState(() => _loading = true);
    try {
      final centres = await ApiService().getCentres(
        lat: _position?.latitude ?? Config.defaultLat,
        lng: _position?.longitude ?? Config.defaultLng,
        radiusKm: 15.0,
        limit: 100,
      );
      _all = centres;
      setState(() => _loading = false);
      _rebuildClusters();
      if (_position != null) {
        _mapController.move(
            LatLng(_position!.latitude, _position!.longitude), _currentZoom);
      }
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _applyCuisineFilter(String? cuisine) async {
    if (cuisine == _cuisineFilter) {
      setState(() => _cuisineFilter = null);
      _rebuildClusters();
      return;
    }
    setState(() { _cuisineFilter = cuisine; _loadingCuisine = true; });
    try {
      if (cuisine != null) {
        final filtered = await ApiService().getCentresByCuisine(cuisine);
        final ids = filtered.map((c) => c.id).toSet();
        _all = _all.map((c) => c).where((c) => ids.contains(c.id)).toList();
        // Re-fetch unfiltered base if needed on next clear
      }
    } catch (_) {
      setState(() => _cuisineFilter = null);
    } finally {
      setState(() => _loadingCuisine = false);
      _rebuildClusters();
    }
  }

  List<Centre> get _filtered {
    var list = _all;
    if (_showRenovationOnly) list = list.where((c) => c.isUnderRenovation).toList();
    return list;
  }

  void _rebuildClusters() {
    final list = _filtered.where((c) => c.lat != null && c.lng != null).toList();

    if (_currentZoom >= 14) {
      _clusters = list.map((c) => _Cluster(LatLng(c.lat!, c.lng!), [c])).toList();
      setState(() {});
      return;
    }

    final cellSize = _currentZoom >= 12 ? 0.012 : 0.035;
    final Map<String, List<Centre>> grid = {};
    for (final c in list) {
      final key =
          '${(c.lat! / cellSize).floor()}:${(c.lng! / cellSize).floor()}';
      grid.putIfAbsent(key, () => []).add(c);
    }

    _clusters = grid.values.map((members) {
      final lat =
          members.map((c) => c.lat!).reduce((a, b) => a + b) / members.length;
      final lng =
          members.map((c) => c.lng!).reduce((a, b) => a + b) / members.length;
      return _Cluster(LatLng(lat, lng), members);
    }).toList();

    setState(() {});
  }

  void _onMapEvent(MapEvent event) {
    if (event is MapEventMoveEnd || event is MapEventDoubleTapZoom) {
      final z = _mapController.camera.zoom;
      if ((z - _currentZoom).abs() > 0.5) {
        _currentZoom = z;
        _rebuildClusters();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _position != null
                  ? LatLng(_position!.latitude, _position!.longitude)
                  : const LatLng(Config.defaultLat, Config.defaultLng),
              initialZoom: _currentZoom,
              onTap: (_, __) => setState(() => _selectedCentre = null),
              onMapEvent: _onMapEvent,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.sgfood.hawker',
              ),
              if (_position != null)
                MarkerLayer(markers: [
                  Marker(
                    point:
                        LatLng(_position!.latitude, _position!.longitude),
                    width: 24,
                    height: 24,
                    child: Container(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [
                          BoxShadow(blurRadius: 4, color: Colors.black26)
                        ],
                      ),
                    ),
                  ),
                ]),
              MarkerLayer(
                markers: _clusters.map((cluster) {
                  final isSingle = cluster.centres.length == 1;
                  final centre = cluster.centres.first;
                  final isSelected =
                      isSingle && _selectedCentre?.id == centre.id;
                  final hasRenovation =
                      cluster.centres.any((c) => c.isUnderRenovation);
                  return Marker(
                    point: cluster.point,
                    width: isSingle ? 40 : 48,
                    height: isSingle ? 40 : 48,
                    child: GestureDetector(
                      onTap: () {
                        if (!isSingle) {
                          _showClusterSheet(context, cluster.centres);
                        } else {
                          setState(() => _selectedCentre = centre);
                        }
                      },
                      child: isSingle
                          ? _centrePin(theme, centre, isSelected)
                          : _clusterBubble(
                              theme, cluster.centres.length, hasRenovation),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          // Top overlay
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                            color: AppColors.onSurface.withValues(alpha: 0.10),
                            blurRadius: 8,
                            offset: const Offset(0, 2)),
                      ],
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.map,
                            size: 18, color: theme.colorScheme.primary),
                        const SizedBox(width: 8),
                        Text('Hawker Map',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700)),
                        const Spacer(),
                        if (_loading || _loadingCuisine)
                          SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: theme.colorScheme.primary),
                          )
                        else
                          Text(
                            '${_filtered.length} centres',
                            style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildFilterRow(theme),
                ],
              ),
            ),
          ),
          if (_selectedCentre != null)
            Positioned(
              bottom: 24,
              left: 16,
              right: 16,
              child: _buildCentrePopup(theme, _selectedCentre!),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.small(
        heroTag: 'map_my_location',
        onPressed: () {
          if (_position != null) {
            _mapController.move(
                LatLng(_position!.latitude, _position!.longitude), 14.0);
          }
        },
        tooltip: 'My location',
        child: const Icon(Icons.my_location),
      ),
    );
  }

  Widget _buildFilterRow(ThemeData theme) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _chip(
            label: '🚧 Renovation',
            selected: _showRenovationOnly,
            selectedColor: AppColors.warning,
            theme: theme,
            onTap: () {
              setState(() => _showRenovationOnly = !_showRenovationOnly);
              _rebuildClusters();
            },
          ),
          const SizedBox(width: 6),
          _chip(
            label: 'All',
            selected: !_showRenovationOnly && _cuisineFilter == null,
            selectedColor: theme.colorScheme.primary,
            theme: theme,
            onTap: () {
              if (_cuisineFilter != null || _showRenovationOnly) {
                setState(() {
                  _showRenovationOnly = false;
                  _cuisineFilter = null;
                });
                _fetchCentres(); // reload unfiltered
              }
            },
          ),
          const SizedBox(width: 6),
          // Cuisine filter chips
          for (final (key, label) in _cuisineOptions) ...[
            _chip(
              label: label,
              selected: _cuisineFilter == key,
              selectedColor: theme.colorScheme.tertiary,
              theme: theme,
              onTap: () => _applyCuisineFilter(key),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required Color selectedColor,
    required VoidCallback onTap,
    required ThemeData theme,
  }) {
    final cs = theme.colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? selectedColor : cs.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? selectedColor : cs.outline),
          boxShadow: [
            BoxShadow(
                color: AppColors.onSurface.withValues(alpha: 0.08),
                blurRadius: 4,
                offset: const Offset(0, 1)),
          ],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : cs.onSurface,
          ),
        ),
      ),
    );
  }

  void _showClusterSheet(BuildContext context, List<Centre> centres) {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.85,
        builder: (_, scrollCtrl) => Column(
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  Icon(Icons.storefront,
                      size: 18, color: theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Text('${centres.length} centres in this area',
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                controller: scrollCtrl,
                itemCount: centres.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, indent: 16),
                itemBuilder: (_, i) {
                  final c = centres[i];
                  return ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: c.isUnderRenovation
                            ? AppColors.warningContainer
                            : theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: c.isUnderRenovation
                            ? const Text('🚧',
                                style: TextStyle(fontSize: 18))
                            : Icon(Icons.storefront,
                                size: 20,
                                color: theme.colorScheme.primary),
                      ),
                    ),
                    title: Text(c.name,
                        style:
                            const TextStyle(fontWeight: FontWeight.w600),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis),
                    subtitle: c.totalStalls != null
                        ? Text('${c.totalStalls} stalls',
                            style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontSize: 12))
                        : null,
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(ctx);
                      setState(() => _selectedCentre = c);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _clusterBubble(ThemeData theme, int count, bool hasRenovation) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: hasRenovation ? AppColors.warning : theme.colorScheme.primary,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [
          BoxShadow(
              color: AppColors.onSurface.withValues(alpha: 0.25),
              blurRadius: 6,
              offset: const Offset(0, 2))
        ],
      ),
      child: Center(
        child: Text(
          count > 99 ? '99+' : '$count',
          style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 14),
        ),
      ),
    );
  }

  Widget _centrePin(ThemeData theme, Centre centre, bool isSelected) {
    final isRenovation = centre.isUnderRenovation;
    final bg = isRenovation
        ? AppColors.warning
        : isSelected
            ? theme.colorScheme.primary
            : theme.colorScheme.primaryContainer;
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
              color: AppColors.onSurface.withValues(alpha: 0.20),
              blurRadius: 5,
              offset: const Offset(0, 2))
        ],
      ),
      child: Center(
        child: isRenovation
            ? const Text('🚧', style: TextStyle(fontSize: 16))
            : Icon(Icons.storefront,
                size: 18,
                color: isSelected
                    ? Colors.white
                    : theme.colorScheme.primary),
      ),
    );
  }

  Widget _buildCentrePopup(ThemeData theme, Centre centre) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: centre.isUnderRenovation
                  ? const Center(
                      child: Text('🚧', style: TextStyle(fontSize: 22)))
                  : Icon(Icons.storefront,
                      color: theme.colorScheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    centre.name,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (centre.totalStalls != null)
                        Text(
                          '${centre.totalStalls} stalls',
                          style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary),
                        ),
                      if (centre.isUnderRenovation) ...[
                        if (centre.totalStalls != null)
                          const Text(' · ',
                              style: TextStyle(fontSize: 11)),
                        Text(
                          centre.renovationExpectedReopen != null
                              ? 'Reopens ${centre.renovationExpectedReopen}'
                              : 'Under Renovation',
                          style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFFE65100),
                              fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) =>
                        CentreDetailScreen(centreId: centre.id)),
              ),
              child: const Text('View'),
            ),
          ],
        ),
      ),
    );
  }
}
