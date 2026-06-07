class Centre {
  final int id;
  final String name;
  final String? address;
  final String? postalCode;
  final double? lat;
  final double? lng;
  final String? type;
  final int? totalStalls;
  final double? distanceKm;
  final String? renovationStatus;
  final String? renovationExpectedReopen;

  const Centre({
    required this.id,
    required this.name,
    this.address,
    this.postalCode,
    this.lat,
    this.lng,
    this.type,
    this.totalStalls,
    this.distanceKm,
    this.renovationStatus,
    this.renovationExpectedReopen,
  });

  bool get isUnderRenovation =>
      renovationStatus != null &&
      renovationStatus != 'REOPENED' &&
      renovationStatus != 'OPEN';

  factory Centre.fromJson(Map<String, dynamic> j) => Centre(
        id: j['id'] as int,
        name: j['name'] as String,
        address: j['address'] as String?,
        postalCode: j['postal_code'] as String?,
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
        type: j['type_of_centre'] as String? ?? j['type'] as String?,
        totalStalls: j['total_stalls'] as int?,
        distanceKm: (j['distance_km'] as num?)?.toDouble(),
        renovationStatus: j['renovation_status'] as String?,
        renovationExpectedReopen: j['renovation_expected_reopen'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'postal_code': postalCode,
        'lat': lat,
        'lng': lng,
        'type_of_centre': type,
        'total_stalls': totalStalls,
        'distance_km': distanceKm,
        'renovation_status': renovationStatus,
        'renovation_expected_reopen': renovationExpectedReopen,
      };
}
