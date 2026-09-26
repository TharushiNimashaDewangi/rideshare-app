// All calls to FastAPI Cloud Run backend

import 'dart:convert';
import 'package:http/http.dart' as http;
import '../utils/constants.dart';

class ApiService {
  static const Duration _timeout = Duration(seconds: 30);

  // ── Headers ───────────────────────────────────────────────
  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };

  // ══════════════════════════════════════════════════════════
  // MODEL 1 — TRUST PREDICTION
  // Input:  7 user behavioural features
  // Output: trust_score [0-1], trust_tier, message
  // ══════════════════════════════════════════════════════════
  static Future<Map<String, dynamic>> predictTrust({
    required double avgRating,
    required int completedTrips,
    required double cancellationRate,
    required double sentimentScore,
    required int complaintCount,
    required int accountAgeDays,
    required double acceptanceRate,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse(AppConstants.trustEndpoint),
            headers: _headers,
            body: jsonEncode({
              'avg_rating':        avgRating,
              'completed_trips':   completedTrips,
              'cancellation_rate': cancellationRate,
              'sentiment_score':   sentimentScore,
              'complaint_count':   complaintCount,
              'account_age_days':  accountAgeDays,
              'acceptance_rate':   acceptanceRate,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Trust API error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Trust prediction failed: $e');
    }
  }

  // ══════════════════════════════════════════════════════════
  // MODEL 2 — RIDE MATCHING
  // Input:  route data + trust scores from Model 1
  // Output: match_score, match_percentage, is_match, confidence
  // ══════════════════════════════════════════════════════════
  static Future<Map<String, dynamic>> predictMatch({
    required double routeOverlapPct,
    required double detourDistanceKm,
    required double timeDiffMinutes,
    required int availableSeats,
    required double driverTrustScore,
    required double passengerTrustScore,
    required int genderPreferenceMatch,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse(AppConstants.matchEndpoint),
            headers: _headers,
            body: jsonEncode({
              'route_overlap_pct':       routeOverlapPct,
              'detour_distance_km':      detourDistanceKm,
              'time_diff_minutes':       timeDiffMinutes,
              'available_seats':         availableSeats,
              'driver_trust_score':      driverTrustScore,
              'passenger_trust_score':   passengerTrustScore,
              'gender_preference_match': genderPreferenceMatch,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Match API error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Match prediction failed: $e');
    }
  }

  // ══════════════════════════════════════════════════════════
  // SHAPLEY COST SHARING
  // Input:  total trip cost + list of passengers with solo costs
  // Output: fair allocation per passenger
  // ══════════════════════════════════════════════════════════
  static Future<Map<String, dynamic>> calculateShapley({
    required double totalTripCostLkr,
    required List<Map<String, dynamic>> passengers,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse(AppConstants.shapleyEndpoint),
            headers: _headers,
            body: jsonEncode({
              'total_trip_cost_lkr': totalTripCostLkr,
              'passengers': passengers,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else {
        throw Exception('Shapley API error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Shapley calculation failed: $e');
    }
  }

  // ══════════════════════════════════════════════════════════
  // HAVERSINE DISTANCE
  // Input:  two GPS coordinates
  // Output: distance in km
  // ══════════════════════════════════════════════════════════
  static Future<double> getHaversineDistance({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) async {
    try {
      final uri = Uri.parse(AppConstants.haversineEndpoint).replace(
        queryParameters: {
          'lat1': lat1.toString(),
          'lon1': lon1.toString(),
          'lat2': lat2.toString(),
          'lon2': lon2.toString(),
        },
      );
      final response = await http.post(uri, headers: _headers).timeout(_timeout);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['distance_km'].toDouble();
      } else {
        throw Exception('Haversine API error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Distance calculation failed: $e');
    }
  }

  // ══════════════════════════════════════════════════════════
  // SENTIMENT ANALYSIS (VADER)
  // Input:  free-text feedback
  // Output: VADER compound score [-1, +1] — feed this directly
  //         into sentimentScore for /trust/predict so training
  //         and inference use the same scoring method.
  // ══════════════════════════════════════════════════════════
  static Future<double> analyseSentiment(String text) async {
    try {
      final response = await http
          .post(
            Uri.parse(AppConstants.sentimentEndpoint),
            headers: _headers,
            body: jsonEncode({'text': text}),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['compound'] as num).toDouble();
      } else {
        throw Exception('Sentiment API error: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Sentiment analysis failed: $e');
    }
  }

  // ══════════════════════════════════════════════════════════
  // TRAINING CANDIDATE CAPTURE
  // Input:  the rated user's raw behavioural fields, right after a
  //         rating is submitted.
  // Output: {captured: bool, doc_id, message} -- feeds the continuous
  //         retraining pipeline's "Capture" stage
  //         (retraining_pipeline/retrain_trust_model.py). Never
  //         throws to the caller on a non-200 response the way the
  //         other methods do -- capture is best-effort background
  //         bookkeeping, not something that should ever fail a
  //         rating submission the user is waiting on.
  // ══════════════════════════════════════════════════════════
  static Future<Map<String, dynamic>> submitTrainingCandidate({
    required String userId,
    required String rideId,
    required double avgRating,
    required int completedTrips,
    required double cancellationRate,
    required double sentimentScore,
    required int complaintCount,
    required int accountAgeDays,
    required double acceptanceRate,
  }) async {
    try {
      final response = await http
          .post(
            Uri.parse('${AppConstants.trainingCandidateBaseUrl}/$userId/training-candidate'),
            headers: _headers,
            body: jsonEncode({
              'ride_id':           rideId,
              'avg_rating':        avgRating,
              'completed_trips':   completedTrips,
              'cancellation_rate': cancellationRate,
              'sentiment_score':   sentimentScore,
              'complaint_count':   complaintCount,
              'account_age_days':  accountAgeDays,
              'acceptance_rate':   acceptanceRate,
            }),
          )
          .timeout(_timeout);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {'captured': false, 'doc_id': null, 'message': 'HTTP ${response.statusCode}'};
    } catch (e) {
      return {'captured': false, 'doc_id': null, 'message': e.toString()};
    }
  }

  // ══════════════════════════════════════════════════════════
  // ROUTE OVERLAP HELPER
  // Computes overlap % and detour km using Haversine
  // Called before /match/predict
  // ══════════════════════════════════════════════════════════
  static Future<Map<String, double>> computeRouteOverlap({
    required double driverOriginLat,
    required double driverOriginLon,
    required double driverDestLat,
    required double driverDestLon,
    required double passengerOriginLat,
    required double passengerOriginLon,
    required double passengerDestLat,
    required double passengerDestLon,
  }) async {
    // Driver's direct route length
    final driverRouteKm = await getHaversineDistance(
      lat1: driverOriginLat, lon1: driverOriginLon,
      lat2: driverDestLat,   lon2: driverDestLon,
    );

    // Distance from driver origin to passenger origin (pickup detour)
    final pickupDetourKm = await getHaversineDistance(
      lat1: driverOriginLat, lon1: driverOriginLon,
      lat2: passengerOriginLat, lon2: passengerOriginLon,
    );

    // Distance from passenger dest to driver dest (dropoff detour)
    final dropoffDetourKm = await getHaversineDistance(
      lat1: passengerDestLat, lon1: passengerDestLon,
      lat2: driverDestLat,    lon2: driverDestLon,
    );

    final totalDetour  = pickupDetourKm + dropoffDetourKm;
    final overlapPct   = (1 - (totalDetour / (driverRouteKm + 0.0001)))
        .clamp(0.0, 1.0);

    return {
      'route_overlap_pct':  overlapPct,
      'detour_distance_km': totalDetour,
    };
  }
}
