// Screen 7 — Driver: My Rides & Incoming Requests
//
// Closes the gap found while testing the training-candidate capture flow:
// a passenger's "Request to Join" had nowhere to surface on the driver's
// side. There was no push notification, no screen listing incoming
// requests, and nothing anywhere that ever moved a request's status away
// from 'pending' or a ride's status to 'completed'. This screen is the
// in-app equivalent of that notification -- it's a live Firestore stream,
// so a new request appears here as soon as it's sent, without needing an
// OS-level push notification (which would need FCM device tokens and a
// Cloud Function trigger -- a separate, larger addition, not part of this
// fix).

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import '../services/firebase_service.dart';

class DriverRequestsScreen extends StatelessWidget {
  const DriverRequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F3EE),
      appBar: AppBar(title: const Text('My Rides & Requests')),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseService.getMyPublishedRides(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          // Surface stream errors (e.g. a missing Firestore composite
          // index) instead of silently falling through to the empty
          // state -- same defensive pattern as MyRequestsScreen.
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load your rides: ${snapshot.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                ),
              ),
            );
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.directions_car_outlined, size: 64, color: Colors.grey),
                  SizedBox(height: 12),
                  Text("You haven't published any rides yet",
                      style: TextStyle(color: Colors.grey, fontSize: 16)),
                ],
              ),
            );
          }

          // Sorted client-side -- see the "no orderBy" note on
          // FirebaseService.getMyPublishedRides().
          final rides = [...snapshot.data!.docs];
          rides.sort((a, b) {
            final ta = (a.data() as Map<String, dynamic>)['departure_time'] as Timestamp?;
            final tb = (b.data() as Map<String, dynamic>)['departure_time'] as Timestamp?;
            if (ta == null || tb == null) return 0;
            return tb.compareTo(ta);
          });

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: rides.length,
            itemBuilder: (ctx, i) => _RideRequestsCard(
              rideId: rides[i].id,
              rideData: rides[i].data() as Map<String, dynamic>,
            ),
          );
        },
      ),
    );
  }
}

class _RideRequestsCard extends StatefulWidget {
  final String rideId;
  final Map<String, dynamic> rideData;

  const _RideRequestsCard({required this.rideId, required this.rideData});

  @override
  State<_RideRequestsCard> createState() => _RideRequestsCardState();
}

class _RideRequestsCardState extends State<_RideRequestsCard> {
  bool _isCompleting = false;
  final Set<String> _actingOn = {}; // request ids being accepted/rejected

  Future<void> _completeRide() async {
    setState(() => _isCompleting = true);
    try {
      await FirebaseService.completeRide(widget.rideId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ride marked as completed'),
            backgroundColor: Color(0xFF1D9E75),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to complete ride: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isCompleting = false);
    }
  }

  Future<void> _accept(String requestId) async {
    setState(() => _actingOn.add(requestId));
    try {
      await FirebaseService.acceptRequest(requestId: requestId, rideId: widget.rideId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to accept: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _actingOn.remove(requestId));
    }
  }

  Future<void> _reject(String requestId) async {
    setState(() => _actingOn.add(requestId));
    try {
      await FirebaseService.rejectRequest(requestId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to reject: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _actingOn.remove(requestId));
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'full':
        return const Color(0xFF854F0B);
      case 'completed':
        return const Color(0xFF1D9E75);
      default:
        return const Color(0xFF185FA5); // open
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.rideData['status'] ?? 'open';
    final fromLoc = widget.rideData['from_location'] ?? '—';
    final toLoc = widget.rideData['to_location'] ?? '—';
    final seats = widget.rideData['available_seats'] ?? 0;

    DateTime? deptTime;
    if (widget.rideData['departure_time'] != null) {
      deptTime = (widget.rideData['departure_time'] as Timestamp).toDate();
    }

    final canComplete = status != 'completed';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '$fromLoc → $toLoc',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _statusColor(status).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _statusColor(status).withValues(alpha: 0.4)),
                ),
                child: Text(
                  status.toString().toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: _statusColor(status),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            deptTime != null
                ? '${DateFormat('EEE dd MMM, hh:mm a').format(deptTime)} · $seats seat(s) left'
                : '$seats seat(s) left',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 12),

          // ── Incoming requests for this ride ────────────
          StreamBuilder<QuerySnapshot>(
            stream: FirebaseService.getRequestsForRide(widget.rideId),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Center(
                      child: SizedBox(
                          width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2))),
                );
              }
              if (snap.hasError) {
                return Text('Could not load requests: ${snap.error}',
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12));
              }

              final requests = [...(snap.data?.docs ?? [])];
              requests.sort((a, b) {
                final ta = (a.data() as Map<String, dynamic>)['created_at'] as Timestamp?;
                final tb = (b.data() as Map<String, dynamic>)['created_at'] as Timestamp?;
                if (ta == null || tb == null) return 0;
                return tb.compareTo(ta);
              });

              if (requests.isEmpty) {
                return const Text('No requests yet for this ride',
                    style: TextStyle(fontSize: 12, color: Colors.grey));
              }

              return Column(
                children: requests.map((doc) {
                  final r = doc.data() as Map<String, dynamic>;
                  final reqStatus = (r['status'] ?? 'pending').toString();
                  final passengerName = r['passenger_name'] ?? 'Passenger';
                  final payAmount = (r['pay_amount_lkr'] ?? 0.0).toDouble();
                  final matchScore = (r['match_score'] ?? 0.0).toDouble();
                  final isActing = _actingOn.contains(doc.id);

                  return Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F3EE),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(passengerName,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600, fontSize: 13)),
                              Text(
                                'Match ${(matchScore * 100).toStringAsFixed(0)}% · LKR ${payAmount.toStringAsFixed(0)}',
                                style: const TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        if (reqStatus == 'pending') ...[
                          if (isActing)
                            const SizedBox(
                                width: 18, height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2))
                          else ...[
                            IconButton(
                              icon: const Icon(Icons.check_circle, color: Color(0xFF1D9E75)),
                              tooltip: 'Accept',
                              onPressed: () => _accept(doc.id),
                            ),
                            IconButton(
                              icon: const Icon(Icons.cancel, color: Colors.redAccent),
                              tooltip: 'Reject',
                              onPressed: () => _reject(doc.id),
                            ),
                          ],
                        ] else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: (reqStatus == 'accepted' ? const Color(0xFF1D9E75) : Colors.red)
                                  .withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              reqStatus.toUpperCase(),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: reqStatus == 'accepted' ? const Color(0xFF1D9E75) : Colors.red,
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }).toList(),
              );
            },
          ),

          if (canComplete) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isCompleting ? null : _completeRide,
                icon: _isCompleting
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.flag_outlined, size: 16),
                label: Text(_isCompleting ? 'Completing...' : 'Mark Ride Completed'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF1e4035),
                  side: const BorderSide(color: Color(0xFF1e4035)),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
