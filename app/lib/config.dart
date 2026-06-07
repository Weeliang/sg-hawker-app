import 'package:flutter/material.dart';

class Config {
  // 'http://localhost:8000/api/v1'        → Chrome / Windows desktop
  // 'http://10.0.2.2:8000/api/v1'        → Android emulator
  // 'http://192.168.x.x:8000/api/v1'     → physical device (PC LAN IP)
  static const String baseUrl = 'http://localhost:8000/api/v1';

  static const double defaultRadiusKm = 2.0;
  static const double defaultLat = 1.3521;
  static const double defaultLng = 103.8198;

  static const Map<String, String> cuisineLabels = {
    'CHINESE_HOKKIEN': 'Hokkien',
    'CHINESE_CANTONESE': 'Cantonese',
    'CHINESE_TEOCHEW': 'Teochew',
    'CHINESE_HAINANESE': 'Hainanese',
    'CHINESE_MIXED': 'Chinese',
    'MALAY': 'Malay',
    'INDIAN_NORTH': 'North Indian',
    'INDIAN_SOUTH': 'South Indian',
    'INDIAN_MIXED': 'Indian',
    'WESTERN': 'Western',
    'JAPANESE': 'Japanese',
    'KOREAN': 'Korean',
    'SEAFOOD': 'Seafood',
    'VEGETARIAN': 'Vegetarian',
    'DRINKS_AND_DESSERTS': 'Drinks & Desserts',
    'MIXED': 'Mixed',
  };

  static const Map<String, String> cuisineEmojis = {
    'CHINESE_HOKKIEN': '🍜',
    'CHINESE_CANTONESE': '🥟',
    'CHINESE_TEOCHEW': '🍲',
    'CHINESE_HAINANESE': '🍗',
    'CHINESE_MIXED': '🥢',
    'MALAY': '🍛',
    'INDIAN_NORTH': '🫓',
    'INDIAN_SOUTH': '🍛',
    'INDIAN_MIXED': '🫕',
    'WESTERN': '🍔',
    'JAPANESE': '🍱',
    'KOREAN': '🥘',
    'SEAFOOD': '🦞',
    'VEGETARIAN': '🥗',
    'DRINKS_AND_DESSERTS': '🧋',
    'MIXED': '🍽️',
  };

  static const Map<String, Color> cuisineColors = {
    'CHINESE_HOKKIEN': Color(0xFFE53935),
    'CHINESE_CANTONESE': Color(0xFFC62828),
    'CHINESE_TEOCHEW': Color(0xFFD32F2F),
    'CHINESE_HAINANESE': Color(0xFFEF5350),
    'CHINESE_MIXED': Color(0xFFE53935),
    'MALAY': Color(0xFF2E7D32),
    'INDIAN_NORTH': Color(0xFFE65100),
    'INDIAN_SOUTH': Color(0xFFBF360C),
    'INDIAN_MIXED': Color(0xFFFF8F00),
    'WESTERN': Color(0xFF1565C0),
    'JAPANESE': Color(0xFFC2185B),
    'KOREAN': Color(0xFF6A1B9A),
    'SEAFOOD': Color(0xFF00838F),
    'VEGETARIAN': Color(0xFF558B2F),
    'DRINKS_AND_DESSERTS': Color(0xFFE65100),
    'MIXED': Color(0xFF37474F),
  };

  static Color cuisineColor(String? type) =>
      type != null ? (cuisineColors[type] ?? const Color(0xFF37474F)) : const Color(0xFF37474F);

  static String cuisineEmoji(String? type) =>
      type != null ? (cuisineEmojis[type] ?? '🍽️') : '🍽️';

  static String cuisineLabel(String? type) =>
      type != null ? (cuisineLabels[type] ?? type) : 'Unknown';

  // Browse-by-cuisine shortlist shown on home screen
  static const List<String> featuredCuisines = [
    'CHINESE_MIXED',
    'MALAY',
    'INDIAN_MIXED',
    'WESTERN',
    'JAPANESE',
    'SEAFOOD',
    'VEGETARIAN',
    'DRINKS_AND_DESSERTS',
  ];
}
