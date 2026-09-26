import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../utils/constants.dart';

class FirebaseService {
  static final _db   = FirebaseFirestore.instance;
  static final _auth = FirebaseAuth.instance;

  // ── Current user ──────────────────────────────────────────
  static User? get currentUser => _auth.currentUser;
  static String get currentUid => _auth.currentUser!.uid;

  // ══════════════════════════════════════════════════════════
  // AUTH
  // ══════════════════════════════════════════════════════════

  static Future<UserCredential> register({
    required String email,
    required String password,
    required String name,
    required String gender,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    // Create user document in Firestore
    await _db.collection(AppConstants.usersCollection).doc(cred.user!.uid).set({
      'uid':              cred.user!.uid,
      'name':             name,
      'email':            email,
      'gender':           gender,
      'avg_rating':        4.0,
      'completed_trips':   0,
      'cancellation_rate': 0.0,
      'sentiment_score':   0.0,
      'complaint_count':   0,
      'account_age_days':  1,
      'acceptance_rate':   1.0,
      'trust_score':       0.5,
      'trust_tier':        'medium',
      'created_at':        FieldValue.serverTimestamp(),
    });

    return cred;
  }

  static Future<UserCredential> login({
    required String email,
    required String password,
  }) async {
    return await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );
  }

  static Future<void> logout() async => await _auth.signOut();

  // ══════════════════════════════════════════════════════════
  // USERS
  // ══════════════════════════════════════════════════════════

  static Future<Map<String, dynamic>?> getUser(String uid) async {
    final doc = await _db
        .collection(AppConstants.usersCollection)
        .doc(uid)
        .get();
    return doc.exists ? doc.data() : null;
  }

  static Future<Map<String, dynamic>?> getCurrentUser() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;

    final existing = await getUser(uid);
    if (existing != null) return existing;

    // Doc missing — create it from Auth profile so the user can proceed
    final authUser = _auth.currentUser!;
    final defaults = <String, dynamic>{
      'uid':               uid,
      'name':              authUser.displayName ?? authUser.email?.split('@').first ?? 'User',
      'email':             authUser.email ?? '',
      'gender':            'prefer_not_to_say',
      'avg_rating':        4.0,
      'completed_trips':   0,
      'cancellation_rate': 0.0,
      'sentiment_score':   0.0,
      'complaint_count':   0,
      'account_age_days':  1,
      'acceptance_rate':   1.0,
      'trust_score':       0.5,
      'trust_tier':        'medium',
      'created_at':        FieldValue.serverTimestamp(),
    };
    await _db.collection(AppConstants.usersCollection).doc(uid).set(defaults);
    return defaults;
  }

  static Future<void> updateTrustScore({
    required String uid,
    required double trustScore,
    required String trustTier,
  }) async {
    await _db.collection(AppConstants.usersCollection).doc(uid).update({
      'trust_score':      trustScore,
      'trust_tier':       trustTier,
      'trust_updated_at': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> incrementCompletedTrips(String uid) async {
    await _db.collection(AppConstants.usersCollection).doc(uid).update({
      'completed_trips': FieldValue.increment(1),
    });
  }

  // ══════════════════════════════════════════════════════════
  // RIDES
  // ══════════════════════════════════════════════════════════

  static Future<String> publishRide({
    required String driverName,
    required String fromLocation,
    required String toLocation,
    required double originLat,
    required double originLon,
    required double destLat,
    required double destLon,
    required DateTime departureTime,
    required int availableSeats,
    required double estimatedCostLkr,
    required double driverTrustScore,
    required String driverTrustTier,
    required String driverGender,
  }) async {
    final doc = await _db.collection(AppConstants.ridesCollection).add({
      'driver_id':           currentUid,
      'driver_name':         driverName,
      'driver_trust_score':  driverTrustScore,
      'driver_trust_tier':   driverTrustTier,
      'driver_gender':       driverGender,
      'from_location':       fromLocation,
      'to_location':         toLocation,
      'origin_lat':          originLat,
      'origin_lon':          originLon,
      'dest_lat':            destLat,
      'dest_lon':            destLon,
      'departure_time':      Timestamp.fromDate(departureTime),
      'available_seats':     availableSeats,
      'estimated_cost_lkr':  estimatedCostLkr,
      'status':              'open',
      'created_at':          FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  static Stream<QuerySnapshot> getOpenRides() {
    return _db
        .collection(AppConstants.ridesCollection)
        .where('status', isEqualTo: 'open')
        .where('driver_id', isNotEqualTo: currentUid)
        .orderBy('driver_id')
        .orderBy('departure_time')
        .snapshots();
  }

  static Future<Map<String, dynamic>?> getRide(String rideId) async {
    final doc = await _db
        .collection(AppConstants.ridesCollection)
        .doc(rideId)
        .get();
    return doc.exists ? {...doc.data()!, 'id': doc.id} : null;
  }

  static Future<void> updateRideStatus(String rideId, String status) async {
    await _db.collection(AppConstants.ridesCollection).doc(rideId).update({
      'status': status,
    });
  }

  // ══════════════════════════════════════════════════════════
  // RIDE REQUESTS
  // ══════════════════════════════════════════════════════════

  static Future<String> sendJoinRequest({
    required String rideId,
    required String driverId,
    required String passengerName,
    required double matchScore,
    required double passengerTrustScore,
    required double payAmountLkr,
    required double savingLkr,
  }) async {
    final doc = await _db.collection(AppConstants.requestsCollection).add({
      'ride_id':              rideId,
      'driver_id':            driverId,
      'passenger_id':         currentUid,
      'passenger_name':       passengerName,
      'match_score':          matchScore,
      'passenger_trust_score': passengerTrustScore,
      'pay_amount_lkr':       payAmountLkr,
      'saving_lkr':           savingLkr,
      'status':               'pending',
      'created_at':           FieldValue.serverTimestamp(),
    });
    return doc.id;
  }

  static Stream<QuerySnapshot> getMyRequests() {
    return _db
        .collection(AppConstants.requestsCollection)
        .where('passenger_id', isEqualTo: currentUid)
        .orderBy('created_at', descending: true)
        .snapshots();
  }

  // ══════════════════════════════════════════════════════════
  // RATINGS
  // ══════════════════════════════════════════════════════════

  static Future<void> submitRating({
    required String rideId,
    required String toUserId,
    required double starRating,
    required String comment,
  }) async {
    // Write to ratings collection (blockchain simulation — write-once)
    await _db.collection(AppConstants.ratingsCollection).add({
      'ride_id':      rideId,
      'from_user_id': currentUid,
      'to_user_id':   toUserId,
      'star_rating':  starRating,
      'comment':      comment,
      'created_at':   FieldValue.serverTimestamp(),
    });

    // Update rated user's avg_rating in their profile
    final ratingsSnap = await _db
        .collection(AppConstants.ratingsCollection)
        .where('to_user_id', isEqualTo: toUserId)
        .get();

    if (ratingsSnap.docs.isNotEmpty) {
      final avgRating = ratingsSnap.docs
              .map((d) => (d['star_rating'] as num).toDouble())
              .reduce((a, b) => a + b) /
          ratingsSnap.docs.length;

      await _db
          .collection(AppConstants.usersCollection)
          .doc(toUserId)
          .update({'avg_rating': avgRating});
    }
  }

  // Check if current user already rated someone for a ride
  static Future<bool> hasRated(String rideId, String toUserId) async {
    final snap = await _db
        .collection(AppConstants.ratingsCollection)
        .where('ride_id', isEqualTo: rideId)
        .where('from_user_id', isEqualTo: currentUid)
        .where('to_user_id', isEqualTo: toUserId)
        .get();
    return snap.docs.isNotEmpty;
  }
}
