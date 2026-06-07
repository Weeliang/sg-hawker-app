class Stall {
  final int id;
  final String name;
  final String? licenseeName;
  final String? unitNo;
  final String? cuisineType;
  final String? safeGrade;
  final double? lat;
  final double? lng;
  final String? centreAddress;
  final String? postalCode;
  final int? hawkerCentreId;
  final String? centreName;
  final int completenessScore;
  final dynamic openingHours;
  final bool? isOpenNow;
  final List<String> dietaryTags;
  final double? avgRating;
  final int ratingCount;
  final Map<String, int> reactions;

  const Stall({
    required this.id,
    required this.name,
    this.licenseeName,
    this.unitNo,
    this.cuisineType,
    this.safeGrade,
    this.lat,
    this.lng,
    this.centreAddress,
    this.postalCode,
    this.hawkerCentreId,
    this.centreName,
    this.completenessScore = 0,
    this.openingHours,
    this.isOpenNow,
    this.dietaryTags = const [],
    this.avgRating,
    this.ratingCount = 0,
    this.reactions = const {},
  });

  factory Stall.fromJson(Map<String, dynamic> j) {
    final rawTags = j['dietary_tags'] as String? ?? '';
    final tags = rawTags.isEmpty
        ? <String>[]
        : rawTags.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();

    final rawReactions = j['reactions'] as Map<String, dynamic>? ?? {};
    final reactions = rawReactions.map((k, v) => MapEntry(k, (v as num).toInt()));

    return Stall(
      id: j['id'] as int,
      name: j['name'] as String,
      licenseeName: j['licensee_name'] as String?,
      unitNo: j['unit_no'] as String?,
      cuisineType: j['cuisine_type'] as String?,
      safeGrade: j['safe_grade'] as String?,
      lat: (j['lat'] as num?)?.toDouble(),
      lng: (j['lng'] as num?)?.toDouble(),
      centreAddress: j['centre_address'] as String?,
      postalCode: j['postal_code'] as String?,
      hawkerCentreId: j['hawker_centre_id'] as int?,
      centreName: j['centre_name'] as String?,
      completenessScore: j['completeness_score'] as int? ?? 0,
      openingHours: j['opening_hours'],
      isOpenNow: j['is_open_now'] as bool?,
      dietaryTags: tags,
      avgRating: (j['avg_rating'] as num?)?.toDouble(),
      ratingCount: j['rating_count'] as int? ?? 0,
      reactions: reactions,
    );
  }

  bool get hasGrade =>
      safeGrade != null &&
      safeGrade!.isNotEmpty &&
      safeGrade != 'NA' &&
      safeGrade != 'Not Under SAFE';

  bool get isHalal => dietaryTags.contains('halal');
  bool get isVegetarian => dietaryTags.contains('vegetarian');
  bool get isVegan => dietaryTags.contains('vegan');
  bool get isNoPork => dietaryTags.contains('no_pork');
}
