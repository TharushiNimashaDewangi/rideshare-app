// Screen 5 — Ride Detail + Shapley Cost Split
// Shows match explanation + fair cost split + Request to Join

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../services/firebase_service.dart';
import '../services/api_service.dart';
import '../widgets/trust_badge.dart';
import 'rate_ride_screen.dart';

class RideDetailScreen extends StatefulWidget {
  final String rideId;
  final Map<String, dynamic> rideData;
  final Map<String, dynamic> matchData;
  final Map<String, dynamic> passengerData;

  const RideDetailScreen({
    super.key,
    required this.rideId,
    required this.rideData,
    required this.matchData,
    required this.passengerData,
  });

  @override
  State<RideDetailScreen> createState() => _RideDetailScreenState();
}

class _RideDetailScreenState extends State<RideDetailScreen> {
  Map<String, dynamic>? _shapleyResult;
  bool _isLoadingShapley  = false;
  bool _isRequestSending  = false;
  bool _requestSent       = false;
  String _error           = '';

  @override
  void initState() {
    super.initState();
    _loadShapley();
  }

  // ── Calculate Shapley cost split ──────────────────────────
  Future<void> _loadShapley() async {
    setState(() => _isLoadingShapley = true);
    try {
      final totalCost = (widget.rideData['estimated_cost_lkr'] ?? 500.0).toDouble();
      final driverName    = widget.rideData['driver_name'] ?? 'Driver';
      final passengerName = widget.passengerData['name'] ?? 'Passenger';

      // Estimate solo costs based on distance/proportion
      // In production: use actual distance calculations
      final driverSolo    = totalCost;
      final passengerSolo = totalCost * 0.75; // passenger route is ~75% of driver route

      final result = await ApiService.calculateShapley(
        totalTripCostLkr: totalCost,
        passengers: [
          {
            'passenger_id':  'driver_${widget.rideData['driver_id']}',
            'solo_cost_lkr': driverSolo,
          },
          {
            'passenger_id':  'passenger_${FirebaseService.currentUid}',
            'solo_cost_lkr': passengerSolo,
          },
        ],
      );

      if (mounted) setState(() => _shapleyResult = result);
    } catch (e) {
      if (mounted) setState(() => _error = 'Cost calculation error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingShapley = false);
    }
  }

  // ── Send join request ─────────────────────────────────────
  Future<void> _sendJoinRequest() async {
    setState(() { _isRequestSending = true; _error = ''; });
    try {
      // Find passenger's allocation from Shapley result
      double payAmount  = 0;
      double savingLkr  = 0;

      if (_shapleyResult != null) {
        final allocations = _shapleyResult!['allocations'] as List;
        for (final alloc in allocations) {
          if ((alloc['passenger_id'] as String)
              .contains(FirebaseService.currentUid)) {
            payAmount = (alloc['pay_lkr'] as num).toDouble();
            savingLkr = (alloc['saving_lkr'] as num).toDouble();
          }
        }
      }

      await FirebaseService.sendJoinRequest(
        rideId:              widget.rideId,
        driverId:            widget.rideData['driver_id'],
        passengerName:       widget.passengerData['name'] ?? 'Passenger',
        matchScore:          (widget.matchData['match_score'] ?? 0.5).toDouble(),
        passengerTrustScore: (widget.passengerData['trust_score'] ?? 0.5).toDouble(),
        payAmountLkr:        payAmount,
        savingLkr:           savingLkr,
        // Denormalized so the driver's incoming-requests screen can show
        // the route/time without a second Firestore read per request.
        fromLocation:        widget.rideData['from_location'] ?? '',
        toLocation:          widget.rideData['to_location'] ?? '',
        departureTime:       widget.rideData['departure_time'] as Timestamp?,
      );

      if (mounted) {
        setState(() { _requestSent = true; _isRequestSending = false; });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Join request sent successfully!'),
            backgroundColor: Color(0xFF1D9E75),
          ),
        );
      }
    } catch (e) {
      setState(() {
        _error = 'Failed to send request: $e';
        _isRequestSending = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final matchScore = (widget.matchData['match_score'] ?? 0.5).toDouble();
    final matchPct   = widget.matchData['match_percentage'] ?? '50%';
    final confidence = widget.matchData['confidence'] ?? 'medium';
    final isMatch    = widget.matchData['is_match'] ?? true;

    final driverTrust = (widget.rideData['driver_trust_score'] ?? 0.5).toDouble();
    final driverTier  = widget.rideData['driver_trust_tier'] ?? 'medium';
    final driverName  = widget.rideData['driver_name'] ?? 'Driver';

    final totalCost  = (widget.rideData['estimated_cost_lkr'] ?? 500.0).toDouble();

    DateTime? deptTime;
    if (widget.rideData['departure_time'] != null) {
      deptTime = (widget.rideData['departure_time'] as Timestamp).toDate();
    }

    Color matchColor = matchScore >= 0.75
        ? const Color(0xFF1D9E75)
        : matchScore >= 0.50
            ? const Color(0xFFE8A020)
            : const Color(0xFFE24B4A);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F3EE),
      appBar: AppBar(title: const Text('Ride Details')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [

            // ── AI Match Score Card ──────────────────────
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: matchColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: matchColor.withOpacity(0.4),
                    width: 1.5),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.smart_toy_outlined, size: 18),
                      const SizedBox(width: 6),
                      const Text('AI Match Score',
                          style: TextStyle(fontSize: 13, color: Colors.grey)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    matchPct,
                    style: TextStyle(
                      fontSize: 48,
                      fontWeight: FontWeight.bold,
                      color: matchColor,
                    ),
                  ),
                  Text(
                    '$confidence confidence · ${isMatch ? "Good match ✓" : "Poor match ✗"}',
                    style: TextStyle(
                        fontSize: 13, color: matchColor.withOpacity(0.8)),
                  ),
                  const SizedBox(height: 12),

                  // Match breakdown
                  _matchBreakdownRow(
                    'Route Overlap',
                    '${((widget.matchData['route_overlap_pct'] ?? 0.5) * 100).toStringAsFixed(0)}%',
                    Icons.route,
                  ),
                  _matchBreakdownRow(
                    'Driver Trust',
                    '${(driverTrust * 100).toStringAsFixed(0)}%',
                    Icons.shield_outlined,
                  ),
                  _matchBreakdownRow(
                    'Your Trust',
                    '${((widget.passengerData['trust_score'] ?? 0.5) * 100).toStringAsFixed(0)}%',
                    Icons.person_outline,
                  ),
                  _matchBreakdownRow(
                    'Detour Added',
                    '${(widget.matchData['detour_distance_km'] ?? 0.0).toStringAsFixed(1)} km',
                    Icons.alt_route,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Driver Card ──────────────────────────────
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
                  const Text('DRIVER',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey,
                          letterSpacing: 0.8)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        width: 44, height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF1e4035).withOpacity(0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.person,
                            color: Color(0xFF1e4035)),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(driverName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 15)),
                          TrustBadge(
                              tier: driverTier,
                              score: driverTrust,
                              showScore: true),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _detailRow(Icons.location_on_outlined, 'From',
                      widget.rideData['from_location'] ?? '—'),
                  _detailRow(Icons.flag_outlined, 'To',
                      widget.rideData['to_location'] ?? '—'),
                  _detailRow(Icons.access_time, 'Departure',
                      deptTime != null
                          ? DateFormat('EEE dd MMM, hh:mm a').format(deptTime)
                          : '—'),
                  _detailRow(Icons.airline_seat_recline_normal,
                      'Available Seats',
                      '${widget.rideData['available_seats'] ?? 1}'),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Shapley Cost Split Card ──────────────────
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
                  Row(
                    children: [
                      const Text('FAIR COST SPLIT',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey,
                              letterSpacing: 0.8)),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE6F1FB),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('Shapley Value',
                            style: TextStyle(
                                fontSize: 9,
                                color: Color(0xFF0C447C),
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Each participant pays proportional to their marginal contribution',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  const SizedBox(height: 14),

                  if (_isLoadingShapley)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(
                            color: Color(0xFF1e4035)),
                      ),
                    )
                  else if (_shapleyResult != null) ...[
                    // Total cost
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF5F3EE),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total trip cost',
                              style: TextStyle(
                                  fontSize: 13, color: Colors.grey)),
                          Text('LKR ${totalCost.toStringAsFixed(0)}',
                              style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Each person's allocation
                    ...(_shapleyResult!['allocations'] as List).map((alloc) {
                      final pid       = alloc['passenger_id'] as String;
                      final payLkr    = (alloc['pay_lkr'] as num).toDouble();
                      final savingLkr = (alloc['saving_lkr'] as num).toDouble();
                      final savingPct = alloc['saving_pct'] as String;
                      final isMe      = pid.contains(FirebaseService.currentUid);
                      final label     = isMe ? 'You (Passenger)' : driverName;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isMe
                              ? const Color(0xFFE1F5EE)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isMe
                                ? const Color(0xFF9FE1CB)
                                : const Color(0xFFe4e1da),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isMe ? Icons.person : Icons.drive_eta,
                              color: const Color(0xFF1e4035),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(label,
                                      style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13,
                                          color: isMe
                                              ? const Color(0xFF085041)
                                              : null)),
                                  Text('Saves $savingPct vs alone',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: Color(0xFF1D9E75))),
                                ],
                              ),
                            ),
                            Text(
                              'LKR ${payLkr.toStringAsFixed(0)}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: isMe
                                    ? const Color(0xFF085041)
                                    : const Color(0xFF1e4035),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ── Error ────────────────────────────────────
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

            // ── Rate ride button (for completed rides) ────
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => RateRideScreen(
                    rideId:    widget.rideId,
                    toUserId:  widget.rideData['driver_id'],
                    toName:    driverName,
                    userData:  widget.passengerData,
                  ),
                ),
              ),
              icon: const Icon(Icons.star_outline, size: 18),
              label: const Text('Rate this Driver'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF1e4035),
                side: const BorderSide(color: Color(0xFF1e4035)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),

      // ── Pinned bottom action bar ──────────────────────
      // "Request to Join" lives outside the scroll view so
      // it's always reachable, regardless of screen height
      // or how tall the emulator panel is — no scrolling
      // needed to find it.
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xFFe4e1da))),
          ),
          child: _requestSent
              ? Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE1F5EE),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF9FE1CB)),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.check_circle,
                          color: Color(0xFF1D9E75), size: 20),
                      SizedBox(width: 8),
                      Text('Request sent! Waiting for driver confirmation.',
                          style: TextStyle(
                              color: Color(0xFF085041),
                              fontWeight: FontWeight.w500)),
                    ],
                  ),
                )
              : SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: (!isMatch || _isRequestSending)
                        ? null
                        : _sendJoinRequest,
                    icon: _isRequestSending
                        ? const SizedBox(
                            width: 18, height: 18,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.send),
                    label: Text(
                      _isRequestSending
                          ? 'Sending...'
                          : isMatch
                              ? 'Request to Join'
                              : 'Poor Match — Cannot Request',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _matchBreakdownRow(String label, String value, IconData icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(icon, size: 14, color: Colors.grey),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(fontSize: 12, color: Colors.grey)),
          const Spacer(),
          Text(value,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Icon(icon, size: 16, color: const Color(0xFF1e4035)),
          const SizedBox(width: 8),
          Text('$label: ',
              style: const TextStyle(fontSize: 13, color: Colors.grey)),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}
