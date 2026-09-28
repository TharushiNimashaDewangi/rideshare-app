// lib/screens/find_rides_screen.dart
// ─────────────────────────────────────────────────────────────
// Find a Ride — Passenger view
//
// Flow:
//   1. Passenger picks their pickup + dropoff
//   2. All open rides fetched from Firestore
//   3. FastAPI /match/predict called per ride
//   4. Only is_match:true rides shown — ML decides
//   5. List card shows minimal info only
//   6. Full details revealed on tap
//
// Privacy: driver full name, address, coordinates
//          never visible on the list card
// Reference: Pigalle & Aguiléra [2] BlaBlaCar model
// ─────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../services/firebase_service.dart';
import '../services/api_service.dart';
import '../widgets/trust_badge.dart';
import '../utils/constants.dart';
import '../utils/sri_lanka_locations.dart';
import 'ride_detail_screen.dart';

class FindRidesScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  const FindRidesScreen({super.key, required this.userData});

  @override
  State<FindRidesScreen> createState() => _FindRidesScreenState();
}

class _FindRidesScreenState extends State<FindRidesScreen> {

  // ── Search state ──────────────────────────────────────────
  bool _hasSearched   = false;
  bool _isSearching   = false;
  String _searchError = '';

  // ── Results: only is_match:true rides ────────────────────
  List<Map<String, dynamic>> _matchedRides = [];

  // ── Location options ──────────────────────────────────────
  // Nationwide list, shared with publish_ride_screen.dart so
  // drivers and passengers always pick from the same set
  // (see lib/utils/sri_lanka_locations.dart).
  final Map<String, Map<String, double>> _locations = sriLankanLocations;

  String _fromSelected = 'Colombo Fort';
  String _toSelected   = 'Kelaniya';

  // ── Search rides ──────────────────────────────────────────
  Future<void> _searchRides() async {
    if (_fromSelected == _toSelected) {
      setState(() =>
          _searchError = 'Pickup and drop-off cannot be the same location');
      return;
    }

    setState(() {
      _isSearching  = true;
      _hasSearched  = true;
      _searchError  = '';
      _matchedRides = [];
    });

    try {
      final passengerOrigin = _locations[_fromSelected]!;
      final passengerDest   = _locations[_toSelected]!;
      final passengerTrust  =
          (widget.userData['trust_score'] ?? 0.5).toDouble();
      final passengerGender = widget.userData['gender'] ?? 'Any';

      // Step 1 — fetch all open rides (not own rides)
      final snap = await FirebaseFirestore.instance
          .collection(AppConstants.ridesCollection)
          .where('status', isEqualTo: 'open')
          .where('driver_id', isNotEqualTo: FirebaseService.currentUid)
          .get();

      if (snap.docs.isEmpty) {
        if (mounted) setState(() => _isSearching = false);
        return;
      }

      final List<Map<String, dynamic>> matched = [];

      // Step 2 — for each ride, compute overlap + call ML model
      for (final doc in snap.docs) {
        final rideData = doc.data();

        try {
          final driverTrust  =
              (rideData['driver_trust_score'] ?? 0.5).toDouble();
          final driverGender = rideData['driver_gender'] ?? 'Any';
          final seats        = (rideData['available_seats'] ?? 1) as int;

          // Gender preference
          final genderMatch = (passengerGender == 'Any' ||
                  driverGender == 'Any' ||
                  passengerGender == driverGender)
              ? 1
              : 0;

          // Haversine route overlap
          double overlapPct  = 0.5;
          double detourKm    = 5.0;
          double timeDiffMin = 15.0;

          try {
            final overlap = await ApiService.computeRouteOverlap(
              driverOriginLat:    (rideData['origin_lat'] ?? 6.9344).toDouble(),
              driverOriginLon:    (rideData['origin_lon'] ?? 79.8428).toDouble(),
              driverDestLat:      (rideData['dest_lat']   ?? 7.0010).toDouble(),
              driverDestLon:      (rideData['dest_lon']   ?? 79.9210).toDouble(),
              passengerOriginLat: passengerOrigin['lat']!,
              passengerOriginLon: passengerOrigin['lon']!,
              passengerDestLat:   passengerDest['lat']!,
              passengerDestLon:   passengerDest['lon']!,
            );
            overlapPct = overlap['route_overlap_pct']!;
            detourKm   = overlap['detour_distance_km']!;
          } catch (_) {}

          // Time diff
          if (rideData['departure_time'] != null) {
            final dept =
                (rideData['departure_time'] as Timestamp).toDate();
            timeDiffMin =
                dept.difference(DateTime.now()).inMinutes.abs().toDouble();
            if (timeDiffMin > 120) timeDiffMin = 120;
          }

          // Step 3 — call FastAPI Model 2
          final matchResult = await ApiService.predictMatch(
            routeOverlapPct:       overlapPct,
            detourDistanceKm:      detourKm,
            timeDiffMinutes:       timeDiffMin,
            availableSeats:        seats,
            driverTrustScore:      driverTrust,
            passengerTrustScore:   passengerTrust,
            genderPreferenceMatch: genderMatch,
          );

          // Step 4 — only keep is_match:true
          if (!(matchResult['is_match'] as bool? ?? false)) continue;

          matched.add({
            'id':   doc.id,
            'ride': rideData,
            'match': {
              ...matchResult,
              'route_overlap_pct':  overlapPct,
              'detour_distance_km': detourKm,
              'time_diff_minutes':  timeDiffMin,
              'gender_match':       genderMatch,
            },
          });
        } catch (_) {
          continue; // skip individual errors silently
        }
      }

      // Step 5 — sort by match score descending
      matched.sort((a, b) {
        final sa = (a['match']['match_score'] as double?) ?? 0.0;
        final sb = (b['match']['match_score'] as double?) ?? 0.0;
        return sb.compareTo(sa);
      });

      if (mounted) setState(() => _matchedRides = matched);
    } catch (e) {
      if (mounted) setState(() => _searchError = 'Search failed: $e');
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F3EE),
      appBar: AppBar(
        title: const Text('Find a Ride'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TrustBadge(
              tier:      widget.userData['trust_tier'] ?? 'medium',
              score:     (widget.userData['trust_score'] ?? 0.5).toDouble(),
              showScore: false,
            ),
          ),
        ],
      ),
      body: Column(
        children: [

          // ── Search panel ─────────────────────────────────
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [

                // Pickup
                _locationDropdown(
                  label: 'Your pickup location',
                  icon: Icons.radio_button_checked,
                  iconColor: const Color(0xFF1e4035),
                  value: _fromSelected,
                  onChanged: (v) =>
                      setState(() { _fromSelected = v!; _hasSearched = false; }),
                ),
                const SizedBox(height: 8),

                // Swap button
                Center(
                  child: GestureDetector(
                    onTap: () => setState(() {
                      final tmp   = _fromSelected;
                      _fromSelected = _toSelected;
                      _toSelected   = tmp;
                      _hasSearched  = false;
                    }),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1e4035).withValues(alpha: 0.07),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF1e4035).withValues(alpha: 0.2)),
                      ),
                      child: const Icon(Icons.swap_vert,
                          color: Color(0xFF1e4035), size: 18),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Drop-off
                _locationDropdown(
                  label: 'Your drop-off location',
                  icon: Icons.location_on,
                  iconColor: Colors.redAccent,
                  value: _toSelected,
                  onChanged: (v) =>
                      setState(() { _toSelected = v!; _hasSearched = false; }),
                ),
                const SizedBox(height: 12),

                if (_searchError.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_searchError,
                        style: const TextStyle(
                            color: Colors.red, fontSize: 12)),
                  ),

                // Search button
                SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: _isSearching ? null : _searchRides,
                    icon: _isSearching
                        ? const SizedBox(
                            width: 16, height: 16,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.search, size: 18),
                    label: Text(
                      _isSearching ? 'Finding matches...' : 'Find Rides',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Results ──────────────────────────────────────
          Expanded(
            child: _isSearching
                ? _buildSearchingState()
                : !_hasSearched
                    ? _buildInitialState()
                    : _matchedRides.isEmpty
                        ? _buildNoResultsState()
                        : _buildResultsList(),
          ),
        ],
      ),
    );
  }

  // ── Empty states ──────────────────────────────────────────

  Widget _buildInitialState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_rounded,
                size: 72, color: Colors.grey.withValues(alpha: 0.35)),
            const SizedBox(height: 16),
            const Text('Where are you going?',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            const Text(
              'Enter your pickup and drop-off location above.\nAI will find rides that match your route.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 13, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(color: Color(0xFF1e4035)),
          const SizedBox(height: 20),
          const Text('Analysing with AI...',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          Text('$_fromSelected  →  $_toSelected',
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 4),
          const Text('Checking route overlap and trust scores',
              style: TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildNoResultsState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.directions_car_outlined,
                size: 72, color: Colors.grey.withValues(alpha: 0.35)),
            const SizedBox(height: 16),
            const Text('No compatible rides found',
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w500)),
            const SizedBox(height: 8),
            Text(
              'No rides match your route from $_fromSelected to $_toSelected with sufficient trust and route compatibility.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.grey, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(14),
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
                      'The AI only shows rides where route overlap and mutual trust are sufficient for a safe, fair match.',
                      style: TextStyle(
                          fontSize: 12, color: Color(0xFF26215C)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultsList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Results count header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Row(
            children: [
              const Icon(Icons.check_circle_outline,
                  color: Color(0xFF1D9E75), size: 16),
              const SizedBox(width: 6),
              Text(
                '${_matchedRides.length} compatible ride'
                '${_matchedRides.length != 1 ? "s" : ""} found',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1D9E75),
                ),
              ),
              const Spacer(),
              Text(
                '$_fromSelected → $_toSelected',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
        ),

        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            itemCount: _matchedRides.length,
            itemBuilder: (ctx, i) => _RideCard(
              result:        _matchedRides[i],
              passengerData: widget.userData,
            ),
          ),
        ),
      ],
    );
  }

  // Searchable dropdown: type to filter Sri Lanka's 48 towns/cities
  // instead of scrolling a long plain list (DropdownMenu, Material 3).
  Widget _locationDropdown({
    required String label,
    required IconData icon,
    required Color iconColor,
    required String value,
    required void Function(String?) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F7F4),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFe4e1da)),
      ),
      child: DropdownMenu<String>(
        key: ValueKey(value),
        initialSelection: value,
        enableFilter: true,
        enableSearch: true,
        requestFocusOnTap: true,
        expandedInsets: EdgeInsets.zero,
        leadingIcon: Icon(icon, color: iconColor, size: 18),
        label: Text(label),
        textStyle: const TextStyle(
            fontSize: 14,
            color: Color(0xFF1a1a18),
            fontWeight: FontWeight.w500),
        inputDecorationTheme: const InputDecorationTheme(
          border: InputBorder.none,
          filled: false,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        ),
        dropdownMenuEntries: _locations.keys
            .map((loc) => DropdownMenuEntry(value: loc, label: loc))
            .toList(),
        onSelected: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}

// ════════════════════════════════════════════════════════════
// Ride Card — minimal privacy-respecting design
// Full details only shown after user taps
// ════════════════════════════════════════════════════════════
class _RideCard extends StatelessWidget {
  final Map<String, dynamic> result;
  final Map<String, dynamic> passengerData;

  const _RideCard({required this.result, required this.passengerData});

  @override
  Widget build(BuildContext context) {
    final rideData  = result['ride']  as Map<String, dynamic>;
    final matchData = result['match'] as Map<String, dynamic>;

    final matchScore = (matchData['match_score'] as double?) ?? 0.5;
    final matchPct   = matchData['match_percentage'] as String? ?? '—';
    final confidence = matchData['confidence'] as String? ?? 'medium';

    // ── Show first name only — privacy ──────────────────────
    final fullName        = rideData['driver_name'] as String? ?? 'Driver';
    final driverFirstName = fullName.split(' ').first;

    final driverTrust = (rideData['driver_trust_score'] ?? 0.5).toDouble();
    final driverTier  = rideData['driver_trust_tier'] ?? 'medium';
    final seats       = rideData['available_seats'] ?? 1;

    DateTime? deptTime;
    if (rideData['departure_time'] != null) {
      deptTime = (rideData['departure_time'] as Timestamp).toDate();
    }

    final matchColor = matchScore >= 0.75
        ? const Color(0xFF1D9E75)
        : const Color(0xFFE8A020);

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RideDetailScreen(
            rideId:        result['id'],
            rideData:      rideData,
            matchData:     matchData,
            passengerData: passengerData,
          ),
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: matchColor.withValues(alpha: 0.3), width: 1.5),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [

            // Match score stripe
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: matchColor.withValues(alpha: 0.08),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(13)),
              ),
              child: Row(
                children: [
                  Icon(Icons.smart_toy_outlined,
                      color: matchColor, size: 14),
                  const SizedBox(width: 5),
                  Text('$matchPct Match',
                      style: TextStyle(
                          color: matchColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(width: 5),
                  Text('· $confidence',
                      style: TextStyle(
                          color: matchColor.withValues(alpha: 0.65),
                          fontSize: 11)),
                  const Spacer(),
                  Text('Tap for details →',
                      style: TextStyle(
                          fontSize: 10,
                          color: Colors.grey.withValues(alpha: 0.6))),
                ],
              ),
            ),

            // Card body
            Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [

                  // Avatar with first letter
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1e4035).withValues(alpha: 0.09),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        driverFirstName.isNotEmpty
                            ? driverFirstName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1e4035),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        // First name + trust badge only
                        Row(
                          children: [
                            Text(driverFirstName,
                                style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700)),
                            const SizedBox(width: 8),
                            TrustBadge(
                              tier:      driverTier,
                              score:     driverTrust,
                              showScore: false, // score hidden on list
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),

                        // Departure time
                        if (deptTime != null)
                          Row(
                            children: [
                              const Icon(Icons.schedule,
                                  size: 13, color: Colors.grey),
                              const SizedBox(width: 4),
                              Text(
                                DateFormat('EEE dd MMM · hh:mm a')
                                    .format(deptTime),
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey),
                              ),
                            ],
                          ),
                        const SizedBox(height: 4),

                        // Seats
                        Row(
                          children: [
                            const Icon(
                                Icons.airline_seat_recline_normal,
                                size: 13,
                                color: Colors.grey),
                            const SizedBox(width: 4),
                            Text(
                              '$seats seat${seats != 1 ? "s" : ""} available',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.grey),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const Icon(Icons.chevron_right,
                      color: Colors.grey, size: 22),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
