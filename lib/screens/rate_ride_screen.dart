// Screen 6 — Rate a Ride
// Submit star rating + comment → updates trust score via FastAPI
// Closes the complete ML feedback loop

import 'package:flutter/material.dart';
import 'package:flutter_rating_bar/flutter_rating_bar.dart';
import '../services/firebase_service.dart';
import '../services/api_service.dart';
import '../widgets/trust_badge.dart';

class RateRideScreen extends StatefulWidget {
  final String rideId;
  final String toUserId;
  final String toName;
  final Map<String, dynamic> userData;

  const RateRideScreen({
    super.key,
    required this.rideId,
    required this.toUserId,
    required this.toName,
    required this.userData,
  });

  @override
  State<RateRideScreen> createState() => _RateRideScreenState();
}

class _RateRideScreenState extends State<RateRideScreen> {
  double  _starRating    = 4.0;
  final   _commentCtrl   = TextEditingController();
  bool    _isSubmitting  = false;
  bool    _submitted     = false;
  String  _error         = '';

  // Updated trust score after rating
  double? _newTrustScore;
  String? _newTrustTier;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitRating() async {
    setState(() { _isSubmitting = true; _error = ''; });

    try {
      // 1. Save rating to Firestore (simulates blockchain write-once)
      await FirebaseService.submitRating(
        rideId:     widget.rideId,
        toUserId:   widget.toUserId,
        starRating: _starRating,
        comment:    _commentCtrl.text.trim(),
      );

      // 2. Get updated user data for the rated person
      final ratedUserData = await FirebaseService.getUser(widget.toUserId);
      if (ratedUserData == null) throw Exception('User not found');

      // 3. Call FastAPI Trust Model to recalculate trust score
      //    This is the ML feedback loop completing.
      //    Sentiment is resolved via the real VADER backend endpoint so
      //    it matches how the trust model was trained (falls back to the
      //    local keyword heuristic only if that call fails).
      final sentimentScore = await _resolveSentiment(_commentCtrl.text.trim());
      final trustResult = await ApiService.predictTrust(
        avgRating:        (ratedUserData['avg_rating'] ?? _starRating).toDouble(),
        completedTrips:   (ratedUserData['completed_trips'] ?? 0) as int,
        cancellationRate: (ratedUserData['cancellation_rate'] ?? 0.0).toDouble(),
        sentimentScore:   sentimentScore,
        complaintCount:   (ratedUserData['complaint_count'] ?? 0) as int,
        accountAgeDays:   (ratedUserData['account_age_days'] ?? 1) as int,
        acceptanceRate:   (ratedUserData['acceptance_rate'] ?? 1.0).toDouble(),
      );

      // 4. Update trust score in Firebase
      await FirebaseService.updateTrustScore(
        uid:        widget.toUserId,
        trustScore: trustResult['trust_score'].toDouble(),
        trustTier:  trustResult['trust_tier'],
      );

      // 5. Increment completed trips for rated user
      await FirebaseService.incrementCompletedTrips(widget.toUserId);

      // 6. Capture a training candidate snapshot for the continuous
      //    retraining pipeline (retraining_pipeline/retrain_trust_model.py).
      //    Uses the same behavioural fields just sent to /trust/predict
      //    above, so this snapshot matches exactly what this rating
      //    event's trust prediction was based on. Fire-and-forget: never
      //    awaited into the main flow's error handling, and never shown
      //    to the user -- capture is best-effort background bookkeeping,
      //    not something that should ever block or fail a rating
      //    submission the user is waiting on.
      ApiService.submitTrainingCandidate(
        userId:            widget.toUserId,
        rideId:            widget.rideId,
        avgRating:         (ratedUserData['avg_rating'] ?? _starRating).toDouble(),
        completedTrips:    (ratedUserData['completed_trips'] ?? 0) as int,
        cancellationRate:  (ratedUserData['cancellation_rate'] ?? 0.0).toDouble(),
        sentimentScore:    sentimentScore,
        complaintCount:    (ratedUserData['complaint_count'] ?? 0) as int,
        accountAgeDays:    (ratedUserData['account_age_days'] ?? 1) as int,
        acceptanceRate:    (ratedUserData['acceptance_rate'] ?? 1.0).toDouble(),
      );

      if (mounted) {
        setState(() {
          _submitted     = true;
          _newTrustScore = trustResult['trust_score'].toDouble();
          _newTrustTier  = trustResult['trust_tier'];
          _isSubmitting  = false;
        });
      }
    } catch (e) {
      setState(() {
        _error        = 'Failed to submit rating: $e';
        _isSubmitting = false;
      });
    }
  }

  // ── Resolves sentiment via the real VADER backend (matches how the
  //    trust model was trained). Falls back to the local keyword
  //    heuristic below only if the API call fails, so rating
  //    submission never blocks on network trouble.
  Future<double> _resolveSentiment(String text) async {
    if (text.isEmpty) return 0.0;
    try {
      return await ApiService.analyseSentiment(text);
    } catch (e) {
      return _computeSentiment(text);
    }
  }

  // ── Local fallback / live-typing preview only — positive words → +score,
  //    negative → -score. NOT used for the score sent to /trust/predict
  //    unless the VADER API call above fails.
  double _computeSentiment(String text) {
    if (text.isEmpty) return 0.0;

    final positive = ['great', 'excellent', 'wonderful', 'safe', 'friendly',
      'good', 'nice', 'perfect', 'amazing', 'comfortable', 'punctual',
      'reliable', 'helpful', 'clean', 'pleasant'];

    final negative = ['bad', 'terrible', 'unsafe', 'rude', 'late', 'dirty',
      'dangerous', 'uncomfortable', 'awful', 'horrible', 'slow', 'poor',
      'unpleasant', 'careless', 'worst'];

    final lower = text.toLowerCase();
    int posCount = 0, negCount = 0;

    for (final w in positive) { if (lower.contains(w)) posCount++; }
    for (final w in negative) { if (lower.contains(w)) negCount++; }

    if (posCount == 0 && negCount == 0) return 0.0;
    return ((posCount - negCount) / (posCount + negCount)).clamp(-1.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F3EE),
      appBar: AppBar(title: const Text('Rate Your Ride')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: _submitted ? _buildSuccess() : _buildForm(),
      ),
    );
  }

  // ── Success screen ─────────────────────────────────────────
  Widget _buildSuccess() {
    return Column(
      children: [
        const SizedBox(height: 40),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFe4e1da)),
          ),
          child: Column(
            children: [
              const Icon(Icons.check_circle,
                  color: Color(0xFF1D9E75), size: 64),
              const SizedBox(height: 16),
              const Text('Rating Submitted!',
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('You rated ${widget.toName} $_starRating stars',
                  style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 24),

              // Trust score updated
              if (_newTrustScore != null) ...[
                const Text('Trust Score Updated',
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey)),
                const SizedBox(height: 8),
                TrustBadge(
                  tier:  _newTrustTier ?? 'medium',
                  score: _newTrustScore!,
                  large: true,
                ),
                const SizedBox(height: 8),
                const Text(
                  'AI trust model recalculated using your feedback',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
              const SizedBox(height: 24),

              // Blockchain note
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1F5EE),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF9FE1CB)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.link, color: Color(0xFF085041), size: 16),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Rating recorded securely — cannot be modified',
                        style: TextStyle(
                            fontSize: 11, color: Color(0xFF085041)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.pop(context);
                  },
                  child: const Text('Back to Rides'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Rating form ────────────────────────────────────────────
  Widget _buildForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [

        // Who you are rating
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFe4e1da)),
          ),
          child: Row(
            children: [
              Container(
                width: 44, height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF1e4035).withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.person, color: Color(0xFF1e4035)),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Rating',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                  Text(widget.toName,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Star rating
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFe4e1da)),
          ),
          child: Column(
            children: [
              const Text('How was your experience?',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
              const SizedBox(height: 16),
              RatingBar.builder(
                initialRating: _starRating,
                minRating: 1,
                direction: Axis.horizontal,
                allowHalfRating: false,
                itemCount: 5,
                itemSize: 44,
                itemPadding: const EdgeInsets.symmetric(horizontal: 4),
                itemBuilder: (context, _) => const Icon(
                  Icons.star_rounded,
                  color: Color(0xFFE8A020),
                ),
                onRatingUpdate: (rating) =>
                    setState(() => _starRating = rating),
              ),
              const SizedBox(height: 8),
              Text(
                _starRating >= 4
                    ? 'Great ride!'
                    : _starRating >= 3
                        ? 'Decent ride'
                        : 'Could be better',
                style: TextStyle(
                  fontSize: 13,
                  color: _starRating >= 4
                      ? const Color(0xFF1D9E75)
                      : _starRating >= 3
                          ? Colors.orange
                          : Colors.red,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Comment
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFe4e1da)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Comments (optional)',
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey)),
              const SizedBox(height: 4),
              const Text(
                'Your written feedback helps improve trust scores',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _commentCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  hintText: 'e.g. Safe driver, very punctual and friendly...',
                  border: OutlineInputBorder(),
                ),
                onChanged: (_) => setState(() {}),
              ),
              if (_commentCtrl.text.isNotEmpty) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.auto_awesome,
                        size: 13, color: Colors.grey),
                    const SizedBox(width: 4),
                    Text(
                      'Sentiment: ${_computeSentiment(_commentCtrl.text) > 0 ? "Positive 😊" : _computeSentiment(_commentCtrl.text) < 0 ? "Negative 😞" : "Neutral 😐"}',
                      style: const TextStyle(
                          fontSize: 11, color: Colors.grey),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),

        // NLP info
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFEEEDFE),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFAFA9EC)),
          ),
          child: const Row(
            children: [
              Icon(Icons.smart_toy_outlined,
                  color: Color(0xFF3C3489), size: 16),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Your written feedback is analysed by NLP to extract sentiment, which feeds into the trust model — improving future matches.',
                  style: TextStyle(
                      fontSize: 11, color: Color(0xFF26215C)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Error
        if (_error.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 14),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.red.shade200),
            ),
            child: Text(_error,
                style: TextStyle(
                    color: Colors.red.shade700, fontSize: 13)),
          ),

        // Submit button
        SizedBox(
          height: 50,
          child: ElevatedButton.icon(
            onPressed: _isSubmitting ? null : _submitRating,
            icon: _isSubmitting
                ? const SizedBox(
                    width: 18, height: 18,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.star),
            label: Text(
              _isSubmitting ? 'Submitting...' : 'Submit Rating',
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
