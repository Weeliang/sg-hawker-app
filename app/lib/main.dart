import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'screens/search_screen.dart';
import 'screens/map_screen.dart';
import 'screens/saved_screen.dart';
import 'services/favourites_service.dart';
import 'services/sync_service.dart';
import 'theme/app_colors.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));
  await FavouritesService.instance.preload();
  await SyncService.instance.init();
  runApp(const SgHawkerApp());
}

class SgHawkerApp extends StatelessWidget {
  const SgHawkerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SG Hawker',
      debugShowCheckedModeBanner: false,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: const _Shell(),
    );
  }

  ThemeData _buildTheme(Brightness brightness) {
    final scheme = brightness == Brightness.light
        ? AppColors.lightScheme
        : AppColors.darkScheme;

    // Resolved surface for appbar/nav — avoids deprecated `.background`
    final canvasBg = brightness == Brightness.light
        ? AppColors.background
        : AppColors.darkBackground;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,

      // 60% neutral canvas — scaffold base
      scaffoldBackgroundColor: canvasBg,

      // ── Typography ─────────────────────────────────────────────
      textTheme: TextTheme(
        // Display / hero text
        displaySmall: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5),
        // Section headers
        headlineMedium: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3),
        headlineSmall: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700),
        // Card titles
        titleLarge: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2),
        titleMedium: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600),
        titleSmall: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600),
        // Body — relaxed line-height for readability
        bodyLarge: TextStyle(color: scheme.onSurface, height: 1.5),
        bodyMedium: TextStyle(color: scheme.onSurface, height: 1.4),
        bodySmall: TextStyle(color: scheme.onSurfaceVariant, height: 1.4),
        // Labels / chips / badges
        labelLarge: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.1),
        labelMedium: TextStyle(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w500),
        labelSmall: TextStyle(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w500),
      ),

      // ── Cards (60% neutral surface) ────────────────────────────
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        color: brightness == Brightness.light ? AppColors.surface : AppColors.darkSurface,
      ),

      // ── AppBar (30% structural — surface-colored) ───────────────
      appBarTheme: AppBarTheme(
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: scheme.onSurface),
      ),

      // ── Chips ──────────────────────────────────────────────────
      // Global defaults for chips not using HawkerFilterChip.
      // HawkerFilterChip overrides these directly via widget props.
      chipTheme: ChipThemeData(
        backgroundColor: brightness == Brightness.light
            ? Colors.white
            : AppColors.darkSurfaceContainer,
        selectedColor: AppColors.chipAccent,
        checkmarkColor: Colors.white,
        side: BorderSide(
          color: brightness == Brightness.light
              ? const Color(0xFFE0E0E0)
              : AppColors.darkOutline,
          width: 1.5,
        ),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: brightness == Brightness.light
              ? const Color(0xFF333333)
              : AppColors.darkOnSurface,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        elevation: 0,
        pressElevation: 0,
      ),

      // ── Input fields ────────────────────────────────────────────
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: brightness == Brightness.light
            ? AppColors.surfaceContainer
            : AppColors.darkSurfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: TextStyle(color: scheme.onSurfaceVariant),
      ),

      // ── Bottom navigation (10% accent for selected state) ───────
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        backgroundColor: scheme.surface,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        indicatorColor: scheme.primaryContainer,
        indicatorShape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final active = states.contains(WidgetState.selected);
          return IconThemeData(
            color: active ? scheme.primary : scheme.onSurfaceVariant,
            size: 22,
          );
        }),
      ),

      // ── Divider (30% structural) ────────────────────────────────
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),

      // ── Elevated/Filled buttons (10% accent) ────────────────────
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: scheme.primary,
          side: BorderSide(color: scheme.outline),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),

      // ── FAB (10% accent) ────────────────────────────────────────
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),

      // ── List tiles ──────────────────────────────────────────────
      listTileTheme: ListTileThemeData(
        iconColor: scheme.primary,
        titleTextStyle: TextStyle(
            color: scheme.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.w500),
      ),
    );
  }
}

class _Shell extends StatefulWidget {
  const _Shell();

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  int _index = 0;

  static const _screens = [
    HomeScreen(),
    SearchScreen(),
    MapScreen(),
    SavedScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.near_me_outlined),
            selectedIcon: Icon(Icons.near_me),
            label: 'Nearby',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search),
            label: 'Search',
          ),
          NavigationDestination(
            icon: Icon(Icons.map_outlined),
            selectedIcon: Icon(Icons.map),
            label: 'Map',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_outline),
            selectedIcon: Icon(Icons.bookmark),
            label: 'Saved',
          ),
        ],
      ),
    );
  }
}
