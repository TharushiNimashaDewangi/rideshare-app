// lib/utils/constants.dart
// ─────────────────────────────────────────────────────────────
// All app-wide constants in one place
// Change API_BASE_URL if you redeploy to a different Cloud Run URL
// ─────────────────────────────────────────────────────────────

class AppConstants {
  // ── Backend switch ──────────────────────────────────────────
  // Flip to true ONLY when demoing locally: Ganache + `uvicorn main:app`
  // running on this same Mac. The deployed Cloud Run backend has no live
  // blockchain connection (contracts were only ever migrated to local
  // Ganache, never to a public testnet) — blockchain features only work
  // against a local backend. Flip back to false afterwards for normal
  // dev/testing against the deployed backend.
  static const bool useLocalBackend = true;   // TEMP: flipped for local demo testing

  static const String _cloudApiBaseUrl =
      'https://rideshare-api-811865714245.us-central1.run.app';

  // Android emulator reaches the host machine's localhost via 10.0.2.2.
  // On a physical device instead, replace with this Mac's LAN IP, e.g.
  // 'http://192.168.1.23:8000' (find it with `ipconfig getifaddr en0`).
  static const String _localApiBaseUrl = 'http://10.0.2.2:8000';

  static const String apiBaseUrl =
      useLocalBackend ? _localApiBaseUrl : _cloudApiBaseUrl;

  // ── API Endpoints ──────────────────────────────────────────
  static const String trustEndpoint     = '$apiBaseUrl/trust/predict';
  static const String matchEndpoint     = '$apiBaseUrl/match/predict';
  static const String shapleyEndpoint   = '$apiBaseUrl/shapley/calculate';
  static const String haversineEndpoint = '$apiBaseUrl/haversine';
  static const String sentimentEndpoint = '$apiBaseUrl/sentiment/analyse';

  // Base for the continuous-retraining-pipeline capture endpoint --
  // user_id is appended per-call (see ApiService.submitTrainingCandidate).
  static const String trainingCandidateBaseUrl = '$apiBaseUrl/users';

  // ── Trust tier colours ─────────────────────────────────────
  static const trustHigh   = 0xFF1D9E75;   // green
  static const trustMedium = 0xFFE8A020;   // amber
  static const trustLow    = 0xFFE24B4A;   // red

  // ── App theme colour ───────────────────────────────────────
  static const primaryGreen = 0xFF1e4035;

  // ── Firestore collection names ─────────────────────────────
  static const String usersCollection    = 'users';
  static const String ridesCollection    = 'rides';
  static const String requestsCollection = 'requests';
  static const String ratingsCollection  = 'ratings';
}
