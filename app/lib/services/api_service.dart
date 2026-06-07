import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config.dart';
import '../models/centre.dart';
import '../models/stall.dart';

class ApiService {
  static final ApiService _instance = ApiService._();
  factory ApiService() => _instance;
  ApiService._();

  final _client = http.Client();

  Future<Map<String, dynamic>> _get(String path, [Map<String, String>? params]) async {
    final uri = Uri.parse('${Config.baseUrl}$path').replace(queryParameters: params);
    final response = await _client.get(uri).timeout(const Duration(seconds: 15));
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw ApiException(response.statusCode, path);
  }

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    final uri = Uri.parse('${Config.baseUrl}$path');
    final response = await _client
        .post(uri, headers: {'Content-Type': 'application/json'}, body: json.encode(body))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode == 200) {
      return json.decode(response.body) as Map<String, dynamic>;
    }
    throw ApiException(response.statusCode, path);
  }

  Future<List<Centre>> getCentres({
    double? lat,
    double? lng,
    double radiusKm = Config.defaultRadiusKm,
    String? type,
    int page = 1,
    int limit = 30,
  }) async {
    final params = <String, String>{'page': '$page', 'limit': '$limit'};
    if (lat != null) params['lat'] = '$lat';
    if (lng != null) params['lng'] = '$lng';
    if (radiusKm != Config.defaultRadiusKm) params['radius_km'] = '$radiusKm';
    if (type != null) params['type'] = type;
    final body = await _get('/centres', params);
    final list = body['data'] as List<dynamic>;
    return list.map((e) => Centre.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<Centre>> getAllCentres() async {
    final body = await _get('/centres', {'limit': '200'});
    final list = body['data'] as List<dynamic>;
    return list.map((e) => Centre.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Centre> getCentreDetail(int id) async {
    final body = await _get('/centres/$id');
    return Centre.fromJson(body['data'] as Map<String, dynamic>);
  }

  Future<List<Stall>> getCentreStalls(int centreId, {String? cuisine, String? grade}) async {
    final params = <String, String>{};
    if (cuisine != null) params['cuisine'] = cuisine;
    if (grade != null) params['safe_grade'] = grade;
    final body = await _get('/centres/$centreId/stalls', params);
    final list = body['data'] as List<dynamic>;
    return list.map((e) => Stall.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<({List<Stall> stalls, int total})> searchStalls({
    String? q,
    String? cuisine,
    String? grade,
    String? dietary,
    bool? openNow,
    double? lat,
    double? lng,
    double radiusKm = Config.defaultRadiusKm,
    int page = 1,
    int limit = 30,
  }) async {
    final params = <String, String>{'page': '$page', 'limit': '$limit'};
    if (q != null && q.isNotEmpty) params['q'] = q;
    if (cuisine != null) params['cuisine'] = cuisine;
    if (grade != null) params['safe_grade'] = grade;
    if (dietary != null) params['dietary'] = dietary;
    if (openNow != null) params['open_now'] = '$openNow';
    if (lat != null) params['lat'] = '$lat';
    if (lng != null) params['lng'] = '$lng';
    params['radius_km'] = '$radiusKm';

    final body = await _get('/stalls', params);
    final list = body['data'] as List<dynamic>;
    final meta = body['meta'] as Map<String, dynamic>;
    return (
      stalls: list.map((e) => Stall.fromJson(e as Map<String, dynamic>)).toList(),
      total: meta['total'] as int,
    );
  }

  Future<Stall> getStall(int id) async {
    final body = await _get('/stalls/$id');
    return Stall.fromJson(body['data'] as Map<String, dynamic>);
  }

  Future<({double avgRating, int count})> getStallRatings(int stallId) async {
    final body = await _get('/stalls/$stallId/ratings');
    final data = body['data'] as Map<String, dynamic>;
    return (
      avgRating: (data['avg_rating'] as num).toDouble(),
      count: data['count'] as int,
    );
  }

  Future<({double avgRating, int count})> submitRating(
    int stallId, {
    required String deviceId,
    required int rating,
    List<String> reactions = const [],
  }) async {
    final body = await _post('/stalls/$stallId/ratings', {
      'device_id': deviceId,
      'rating': rating,
      'reactions': reactions,
    });
    final data = body['data'] as Map<String, dynamic>;
    return (
      avgRating: (data['avg_rating'] as num).toDouble(),
      count: data['count'] as int,
    );
  }

  Future<List<Map<String, dynamic>>> getStallPhotos(int stallId) async {
    final body = await _get('/stalls/$stallId/photos');
    return (body['data'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<void> submitPhoto(
    int stallId, {
    required String deviceId,
    required String photoUrl,
    String? caption,
  }) async {
    await _post('/stalls/$stallId/photos', {
      'device_id': deviceId,
      'photo_url': photoUrl,
      if (caption != null && caption.isNotEmpty) 'caption': caption,
    });
  }

  Future<List<Map<String, dynamic>>> getStallDishes(int stallId) async {
    final body = await _get('/stalls/$stallId/dishes');
    return (body['data'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<void> submitDish(
    int stallId, {
    required String deviceId,
    required String dishName,
    required double priceSgd,
  }) async {
    await _post('/stalls/$stallId/dishes', {
      'device_id': deviceId,
      'dish_name': dishName,
      'price_sgd': priceSgd,
    });
  }

  Future<void> upvoteDish(int stallId, int dishId) async {
    await _post('/stalls/$stallId/dishes/$dishId/upvote', {});
  }

  Future<List<Centre>> getCentresByCuisine(String cuisine) async {
    final body = await _get('/centres', {'cuisine': cuisine, 'limit': '200'});
    final list = body['data'] as List<dynamic>;
    return list.map((e) => Centre.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<Map<String, dynamic>>> getCuisines() async {
    final body = await _get('/cuisines');
    return (body['data'] as List<dynamic>).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getHealth() async => _get('/health');

  Future<String> submitCorrection(
    int stallId, {
    required String field,
    required String value,
    String? sourceNote,
    required String apiKey,
  }) async {
    final uri = Uri.parse('${Config.baseUrl}/stalls/$stallId/corrections');
    final response = await _client.post(
      uri,
      headers: {'Content-Type': 'application/json', 'X-API-Key': apiKey},
      body: json.encode({
        'field': field,
        'value': value,
        if (sourceNote != null && sourceNote.isNotEmpty) 'source_note': sourceNote,
      }),
    ).timeout(const Duration(seconds: 15));
    final body = json.decode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      return (body['data'] as Map<String, dynamic>)['message'] as String;
    }
    throw ApiException(response.statusCode, body['detail']?.toString() ?? 'Submission failed');
  }

  Future<({String message, int reportsCount})> reportClosed(
    int stallId, {
    String? apiKey,
  }) async {
    final uri = Uri.parse('${Config.baseUrl}/stalls/$stallId/report_closed');
    final response = await _client.post(
      uri,
      headers: {
        'Content-Type': 'application/json',
        if (apiKey != null) 'X-API-Key': apiKey,
      },
    ).timeout(const Duration(seconds: 15));
    final body = json.decode(response.body) as Map<String, dynamic>;
    if (response.statusCode == 200) {
      final data = body['data'] as Map<String, dynamic>;
      return (
        message: data['message'] as String,
        reportsCount: data['reports_in_30_days'] as int,
      );
    }
    throw ApiException(response.statusCode, body['detail']?.toString() ?? 'Report failed');
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String path;
  ApiException(this.statusCode, this.path);

  @override
  String toString() => 'API error $statusCode on $path';
}
