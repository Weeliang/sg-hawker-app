import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../config.dart';
import '../models/stall.dart';
import '../services/api_service.dart';
import '../services/api_key_service.dart';
import '../services/favourites_service.dart';
import '../services/visit_log_service.dart';
import '../theme/app_colors.dart';
import '../widgets/grade_badge.dart';
import '../widgets/correction_sheet.dart';
import 'centre_detail_screen.dart';

class StallDetailScreen extends StatefulWidget {
  final int stallId;
  const StallDetailScreen({super.key, required this.stallId});

  @override
  State<StallDetailScreen> createState() => _StallDetailScreenState();
}

class _StallDetailScreenState extends State<StallDetailScreen> {
  Stall? _stall;
  bool _loading = true;
  String? _error;
  bool _saved = false;

  double? _localRating;
  Set<String> _localReactions = {};
  bool _submittingRating = false;
  bool _checkedIn = false;

  List<Map<String, dynamic>> _photos = [];
  List<Map<String, dynamic>> _dishes = [];
  bool _loadingPhotos = false;
  bool _loadingDishes = false;

  static const _reactionDefs = [
    ('queue_worth_it', '🙌', 'Worth the queue'),
    ('cheap_good',     '💰', 'Cheap & good'),
    ('clean_stall',    '✨', 'Clean stall'),
    ('long_wait',      '⏰', 'Long wait'),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final results = await Future.wait([
        ApiService().getStall(widget.stallId),
        FavouritesService.instance.isStallSaved(widget.stallId),
        ApiService().getStallPhotos(widget.stallId),
        ApiService().getStallDishes(widget.stallId),
      ]);
      if (mounted) {
        setState(() {
          _stall = results[0] as Stall;
          _saved = results[1] as bool;
          _photos = (results[2] as List).cast<Map<String, dynamic>>();
          _dishes = (results[3] as List).cast<Map<String, dynamic>>();
          _loading = false;
        });
      }
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _checkIn() async {
    final stall = _stall;
    if (stall == null) return;
    await VisitLogService.instance.checkIn(
      stallId: stall.id,
      stallName: stall.name,
      centreName: stall.centreName,
    );
    setState(() => _checkedIn = true);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('✅ Visit logged!'),
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  Future<void> _toggleSave() async {
    await FavouritesService.instance.toggleStall(widget.stallId);
    final saved = await FavouritesService.instance.isStallSaved(widget.stallId);
    setState(() => _saved = saved);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(saved ? 'Saved to bookmarks' : 'Removed from bookmarks'),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  void _shareStall() {
    final stall = _stall;
    if (stall == null) return;
    final buf = StringBuffer();
    buf.writeln(stall.name);
    if (stall.unitNo != null) buf.writeln(stall.unitNo);
    if (stall.centreName != null) buf.writeln('at ${stall.centreName}');
    if (stall.centreAddress != null) {
      buf.write(stall.centreAddress);
      if (stall.postalCode != null) buf.write(' S${stall.postalCode}');
      buf.writeln();
    }
    if (stall.hasGrade) buf.writeln('SFA SAFE Grade: ${stall.safeGrade}');
    buf.writeln('https://sghawker.app/s/stall/${stall.id}');
    Share.share(buf.toString().trim(), subject: stall.name);
  }

  Future<String> _getDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString('device_id');
    if (id == null) {
      final r = math.Random.secure();
      id = List.generate(16, (_) => r.nextInt(256))
          .map((v) => v.toRadixString(16).padLeft(2, '0'))
          .join();
      await prefs.setString('device_id', id);
    }
    return id;
  }

  Future<void> _submitRating() async {
    final rating = _localRating;
    if (rating == null) return;
    setState(() => _submittingRating = true);
    try {
      final deviceId = await _getDeviceId();
      final result = await ApiService().submitRating(
        widget.stallId,
        deviceId: deviceId,
        rating: rating.round(),
        reactions: _localReactions.toList(),
      );
      if (!mounted) return;
      await _load();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
            'Thanks! Community avg: ${result.avgRating.toStringAsFixed(1)}⭐ (${result.count} ratings)'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Could not submit rating: $e'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    } finally {
      if (mounted) setState(() => _submittingRating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(_stall?.name ?? 'Stall Details'),
        actions: [
          if (_stall != null) ...[
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: 'Share stall',
              onPressed: _shareStall,
            ),
            IconButton(
              icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_outline),
              tooltip: _saved ? 'Remove bookmark' : 'Save',
              onPressed: _toggleSave,
            ),
          ],
          if (_stall?.centreAddress != null || _stall?.postalCode != null)
            IconButton(
              icon: const Icon(Icons.map_outlined),
              tooltip: 'Open in Maps',
              onPressed: _openMaps,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text('Error: $_error'))
              : _buildBody(theme),
    );
  }

  Widget _buildBody(ThemeData theme) {
    final stall = _stall!;
    final cuisineLabel = stall.cuisineType != null
        ? Config.cuisineLabels[stall.cuisineType] ?? stall.cuisineType!
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ── Header card ───────────────────────────────────────────
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(stall.name,
                          style: theme.textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.bold)),
                    ),
                    if (stall.isOpenNow != null) ...[
                      const SizedBox(width: 8),
                      _OpenPill(isOpen: stall.isOpenNow!),
                    ],
                  ],
                ),
                if (stall.unitNo != null) ...[
                  const SizedBox(height: 4),
                  Text(stall.unitNo!,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                ],
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    GradeBadge(grade: stall.safeGrade, fontSize: 14),
                    if (cuisineLabel != null)
                      Chip(
                        label: Text(cuisineLabel),
                        avatar: const Icon(Icons.restaurant_menu, size: 16),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (stall.isHalal) _dietaryBadge('☪️ Halal', const Color(0xFF006A4E)),
                    if (stall.isVegetarian) _dietaryBadge('🌿 Vegetarian', const Color(0xFF2E7D32)),
                    if (stall.isVegan) _dietaryBadge('🌱 Vegan', const Color(0xFF388E3C)),
                    if (stall.isNoPork) _dietaryBadge('🚫 No Pork', const Color(0xFF616161)),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // ── Info tiles ────────────────────────────────────────────
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              children: [
                if (stall.licenseeName != null)
                  _infoTile(context,
                      icon: Icons.badge_outlined,
                      label: 'Licensee',
                      value: stall.licenseeName!),
                if (stall.centreName != null)
                  _infoTile(context,
                      icon: Icons.storefront_outlined,
                      label: 'Hawker Centre',
                      value: stall.centreName!,
                      onTap: stall.hawkerCentreId != null
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CentreDetailScreen(
                                      centreId: stall.hawkerCentreId!),
                                ),
                              )
                          : null),
                if (stall.centreAddress != null)
                  _infoTile(context,
                      icon: Icons.location_on_outlined,
                      label: 'Address',
                      value: stall.centreAddress! +
                          (stall.postalCode != null ? ' S${stall.postalCode}' : ''),
                      onTap: _openMaps),
                if (stall.safeGrade != null && stall.safeGrade!.isNotEmpty)
                  _infoTile(context,
                      icon: Icons.verified_user_outlined,
                      label: 'SFA SAFE Grade',
                      value: _gradeDescription(stall.safeGrade!)),
              ],
            ),
          ),
        ),

        // ── Opening hours ─────────────────────────────────────────
        if (stall.openingHours != null) ...[
          const SizedBox(height: 12),
          _buildHoursCard(theme, stall.openingHours),
        ],

        // ── Community photos ──────────────────────────────────────
        if (_photos.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildPhotosCard(theme),
        ],

        // ── Dish prices ───────────────────────────────────────────
        const SizedBox(height: 12),
        _buildDishesCard(theme),

        // ── Community rating ──────────────────────────────────────
        const SizedBox(height: 12),
        _buildRatingCard(theme, stall),

        // ── Data completeness ─────────────────────────────────────
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Data completeness', style: theme.textTheme.labelMedium),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: stall.completenessScore / 100,
                  backgroundColor: AppColors.surfaceContainer,
                  borderRadius: BorderRadius.circular(4),
                  minHeight: 8,
                ),
                const SizedBox(height: 6),
                Text('${stall.completenessScore}%',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // ── Community actions ─────────────────────────────────────
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: Icon(
                  _checkedIn ? Icons.check_circle : Icons.restaurant,
                  size: 18,
                  color: _checkedIn ? const Color(0xFF006A4E) : null,
                ),
                label: Text(_checkedIn ? 'Visited!' : 'Check In'),
                style: _checkedIn
                    ? OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF006A4E),
                        side: const BorderSide(color: Color(0xFF006A4E)),
                      )
                    : null,
                onPressed: _checkedIn ? null : _checkIn,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.edit_note, size: 18),
                label: const Text('Suggest Edit'),
                onPressed: () => CorrectionSheet.show(context, stall),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.store_mall_directory_outlined, size: 18),
                label: const Text('Closed'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  side: const BorderSide(color: AppColors.errorContainer),
                ),
                onPressed: _reportClosed,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          'Data: NEA Hawker Centres · SFA SAFE Grades\nLicence: Singapore Open Data Licence v1.0',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }

  Widget _buildPhotosCard(ThemeData theme) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.photo_library_outlined,
                    color: theme.colorScheme.primary, size: 18),
                const SizedBox(width: 6),
                Text('Community Photos', style: theme.textTheme.labelMedium),
                const Spacer(),
                TextButton(
                  onPressed: _showAddPhotoSheet,
                  child: const Text('Add photo'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 120,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _photos.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final p = _photos[i];
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.network(
                      p['photo_url'] as String,
                      width: 160,
                      height: 120,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 160,
                        height: 120,
                        color: theme.colorScheme.surfaceContainerHigh,
                        child: Icon(Icons.broken_image_outlined,
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDishesCard(ThemeData theme) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.price_change_outlined,
                    color: theme.colorScheme.primary, size: 18),
                const SizedBox(width: 6),
                Text('Dish Prices', style: theme.textTheme.labelMedium),
                const Spacer(),
                TextButton(
                  onPressed: _showAddDishSheet,
                  child: const Text('Add price'),
                ),
              ],
            ),
            if (_dishes.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'No prices yet — be the first to add one!',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              )
            else
              for (final d in _dishes) ...[
                const Divider(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(d['dish_name'] as String,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                    Text(
                      '\$${(d['price_sgd'] as num).toStringAsFixed(2)}',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () async {
                        await ApiService().upvoteDish(
                            widget.stallId, d['id'] as int);
                        final dishes = await ApiService()
                            .getStallDishes(widget.stallId);
                        if (mounted) setState(() => _dishes = dishes);
                      },
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.thumb_up_outlined,
                              size: 14,
                              color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 3),
                          Text('${d['upvotes']}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: theme.colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
          ],
        ),
      ),
    );
  }

  void _showAddPhotoSheet() {
    final urlCtrl = TextEditingController();
    final captionCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add a photo',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'Photo URL (https://…)',
                border: OutlineInputBorder(),
                hintText: 'Paste a direct image link',
              ),
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: captionCtrl,
              decoration: const InputDecoration(
                labelText: 'Caption (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final url = urlCtrl.text.trim();
                  if (url.isEmpty) return;
                  Navigator.pop(ctx);
                  try {
                    final deviceId = await _getDeviceId();
                    await ApiService().submitPhoto(
                      widget.stallId,
                      deviceId: deviceId,
                      photoUrl: url,
                      caption: captionCtrl.text.trim().isEmpty
                          ? null
                          : captionCtrl.text.trim(),
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Photo submitted for review!'),
                      behavior: SnackBarBehavior.floating,
                    ));
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('Failed: $e'),
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                },
                child: const Text('Submit photo'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddDishSheet() {
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Add a dish price',
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Dish name',
                border: OutlineInputBorder(),
                hintText: 'e.g. Char Kway Teow',
              ),
              textCapitalization: TextCapitalization.words,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: priceCtrl,
              decoration: const InputDecoration(
                labelText: 'Price (SGD)',
                border: OutlineInputBorder(),
                prefixText: '\$ ',
                hintText: '3.50',
              ),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  final price = double.tryParse(priceCtrl.text.trim());
                  if (name.isEmpty || price == null) return;
                  Navigator.pop(ctx);
                  try {
                    final deviceId = await _getDeviceId();
                    await ApiService().submitDish(
                      widget.stallId,
                      deviceId: deviceId,
                      dishName: name,
                      priceSgd: price,
                    );
                    final dishes =
                        await ApiService().getStallDishes(widget.stallId);
                    if (!mounted) return;
                    setState(() => _dishes = dishes);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Dish price added!'),
                      behavior: SnackBarBehavior.floating,
                    ));
                  } catch (e) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('Failed: $e'),
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                },
                child: const Text('Add dish'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRatingCard(ThemeData theme, Stall stall) {
    final hasRatings = stall.ratingCount > 0;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.star_rounded, color: theme.colorScheme.primary, size: 18),
                const SizedBox(width: 6),
                Text('Community Rating', style: theme.textTheme.labelMedium),
              ],
            ),
            const SizedBox(height: 12),
            if (hasRatings) ...[
              Row(
                children: [
                  Text(
                    stall.avgRating!.toStringAsFixed(1),
                    style: theme.textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildStarRow(stall.avgRating!),
                      Text('${stall.ratingCount} rating${stall.ratingCount != 1 ? 's' : ''}',
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ],
              ),
              if (stall.reactions.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: _reactionDefs
                      .where((r) => (stall.reactions[r.$1] ?? 0) > 0)
                      .map((r) => _reactionChip(r.$2, r.$3, stall.reactions[r.$1]!, theme))
                      .toList(),
                ),
              ],
              const SizedBox(height: 16),
            ] else ...[
              Text('No ratings yet — be the first!',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 12),
            ],
            // Rate it
            Text('Rate this stall', style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            RatingBar.builder(
              initialRating: _localRating ?? 0,
              minRating: 1,
              itemSize: 36,
              itemBuilder: (_, __) =>
                  const Icon(Icons.star_rounded, color: Color(0xFFFFA000)),
              unratedColor:
                  theme.colorScheme.surfaceContainerHigh,
              onRatingUpdate: (r) => setState(() => _localRating = r),
            ),
            if (_localRating != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: _reactionDefs
                    .map((r) => _reactionToggle(r.$1, r.$2, r.$3, theme))
                    .toList(),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _submittingRating ? null : _submitRating,
                  icon: _submittingRating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send, size: 18),
                  label: const Text('Submit rating'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStarRow(double avg) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (i) {
        final filled = i < avg.floor();
        final half = !filled && (i < avg);
        return Icon(
          filled
              ? Icons.star_rounded
              : half
                  ? Icons.star_half_rounded
                  : Icons.star_outline_rounded,
          color: const Color(0xFFFFA000),
          size: 18,
        );
      }),
    );
  }

  Widget _reactionChip(String emoji, String label, int count, ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(emoji, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 4),
          Text('$label · $count',
              style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _reactionToggle(String key, String emoji, String label, ThemeData theme) {
    final selected = _localReactions.contains(key);
    const accent = Color(0xFFFF6B35);
    return GestureDetector(
      onTap: () => setState(() {
        if (selected) {
          _localReactions.remove(key);
        } else {
          _localReactions.add(key);
        }
      }),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.12) : theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? accent : theme.colorScheme.outline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    color: selected ? accent : theme.colorScheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildHoursCard(ThemeData theme, dynamic hours) {
    final today = DateTime.now().weekday; // Mon=1 … Sun=7
    final todayKey = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][today - 1];

    Widget content;
    if (hours is Map) {
      final entries = hours.entries.toList();
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: entries.map((e) {
          final isToday = e.key.toString().toLowerCase().startsWith(todayKey.toLowerCase()) ||
              e.key.toString().toLowerCase().contains('daily') ||
              e.key.toString().toLowerCase().contains('everyday');
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                SizedBox(
                  width: 80,
                  child: Text(
                    e.key.toString(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
                      color: isToday ? theme.colorScheme.primary : null,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    e.value.toString(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
                      color: isToday ? theme.colorScheme.primary : null,
                    ),
                  ),
                ),
                if (isToday)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Today',
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary),
                    ),
                  ),
              ],
            ),
          );
        }).toList(),
      );
    } else {
      content = Text(hours.toString(), style: theme.textTheme.bodySmall);
    }

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.schedule, color: theme.colorScheme.primary, size: 18),
                const SizedBox(width: 6),
                Text('Opening Hours', style: theme.textTheme.labelMedium),
              ],
            ),
            const SizedBox(height: 10),
            content,
          ],
        ),
      ),
    );
  }

  Widget _dietaryBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(label,
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }

  Widget _infoTile(BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onTap,
  }) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: theme.colorScheme.primary),
      title: Text(label,
          style: theme.textTheme.labelSmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      subtitle: Text(value, style: theme.textTheme.bodyMedium),
      onTap: onTap,
      trailing: onTap != null ? const Icon(Icons.chevron_right, size: 18) : null,
    );
  }

  String _gradeDescription(String grade) => switch (grade.toUpperCase()) {
        'A' => 'Grade A — Excellent',
        'B' => 'Grade B — Good',
        'C' => 'Grade C — Adequate',
        'SB' => 'Grade B* (Specialised)',
        'NA' => 'Not Applicable',
        'Not Under SAFE' => 'Not enrolled in SAFE programme',
        _ => grade,
      };

  Future<void> _reportClosed() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report stall as closed?'),
        content: const Text(
          'Report this stall if it is permanently closed or no longer operating. '
          'After 3 reports it will be flagged for admin review.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            child: const Text('Report'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      final apiKey = await ApiKeyService.instance.getStoredKey();
      final result = await ApiService().reportClosed(_stall!.id, apiKey: apiKey);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.message),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Failed to report: $e'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: Theme.of(context).colorScheme.error,
      ));
    }
  }

  Future<void> _openMaps() async {
    final stall = _stall;
    if (stall == null) return;
    final query = stall.postalCode != null
        ? 'Singapore+${stall.postalCode}'
        : stall.centreAddress ?? stall.name;
    final uri = Uri.parse('https://maps.google.com/?q=${Uri.encodeComponent(query)}');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

class _OpenPill extends StatelessWidget {
  final bool isOpen;
  const _OpenPill({required this.isOpen});

  @override
  Widget build(BuildContext context) {
    final bg = isOpen ? const Color(0xFF006A4E) : Theme.of(context).colorScheme.surfaceContainerHigh;
    final fg = isOpen ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: isOpen ? const Color(0xFF69F0AE) : fg.withValues(alpha: 0.5),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            isOpen ? 'Open' : 'Closed',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
          ),
        ],
      ),
    );
  }
}
