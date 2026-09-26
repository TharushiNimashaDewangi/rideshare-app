// Screen 3 — Publish a Ride (Driver view)
// Driver fills in route details → saved to Firestore
// Trust score refreshed from FastAPI after publishing

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/firebase_service.dart';
import '../services/api_service.dart';
import '../widgets/trust_badge.dart';
import '../utils/sri_lanka_locations.dart';

class PublishRideScreen extends StatefulWidget {
  final Map<String, dynamic> userData;
  const PublishRideScreen({super.key, required this.userData});

  @override
  State<PublishRideScreen> createState() => _PublishRideScreenState();
}

class _PublishRideScreenState extends State<PublishRideScreen> {
  final _formKey       = GlobalKey<FormState>();
  final _fromCtrl      = TextEditingController();
  final _toCtrl        = TextEditingController();
  final _costCtrl      = TextEditingController();

  DateTime _departureTime = DateTime.now().add(const Duration(hours: 1));
  int      _seats         = 1;
  bool     _isLoading     = false;
  String   _error         = '';

  // Nationwide list of pickup/drop-off locations, shared with
  // find_rides_screen.dart so drivers and passengers always pick
  // from the same set (see lib/utils/sri_lanka_locations.dart).
  final Map<String, Map<String, double>> _locations = sriLankanLocations;

  String _fromSelected = 'Colombo Fort';
  String _toSelected   = 'Kelaniya';

  @override
  void dispose() {
    _fromCtrl.dispose();
    _toCtrl.dispose();
    _costCtrl.dispose();
    super.dispose();
  }

  // ── Pick departure date and time ──────────────────────────
  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _departureTime,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: Color(0xFF1e4035)),
        ),
        child: child!,
      ),
    );
    if (date == null || !mounted) return;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_departureTime),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.light(primary: Color(0xFF1e4035)),
        ),
        child: child!,
      ),
    );
    if (time == null || !mounted) return;

    setState(() {
      _departureTime = DateTime(
        date.year, date.month, date.day, time.hour, time.minute,
      );
    });
  }

  // ── Publish ride ──────────────────────────────────────────
  Future<void> _publishRide() async {
    if (_fromSelected == _toSelected) {
      setState(() => _error = 'Origin and destination cannot be the same');
      return;
    }
    if (_costCtrl.text.trim().isEmpty) {
      setState(() => _error = 'Please enter the estimated trip cost');
      return;
    }

    setState(() { _isLoading = true; _error = ''; });

    try {
      final fromCoords = _locations[_fromSelected]!;
      final toCoords   = _locations[_toSelected]!;
      final cost       = double.tryParse(_costCtrl.text.trim()) ?? 500.0;

      // Get current trust score from user data
      final trustScore = (widget.userData['trust_score'] ?? 0.5).toDouble();
      final trustTier  = widget.userData['trust_tier'] ?? 'medium';
      final driverName = widget.userData['name'] ?? 'Driver';
      final gender     = widget.userData['gender'] ?? 'Any';

      // Save ride to Firestore
      await FirebaseService.publishRide(
        driverName:       driverName,
        fromLocation:     _fromSelected,
        toLocation:       _toSelected,
        originLat:        fromCoords['lat']!,
        originLon:        fromCoords['lon']!,
        destLat:          toCoords['lat']!,
        destLon:          toCoords['lon']!,
        departureTime:    _departureTime,
        availableSeats:   _seats,
        estimatedCostLkr: cost,
        driverTrustScore: trustScore,
        driverTrustTier:  trustTier,
        driverGender:     gender,
      );

      // Refresh trust score after publishing
      final trustResult = await ApiService.predictTrust(
        avgRating:        (widget.userData['avg_rating'] ?? 4.0).toDouble(),
        completedTrips:   (widget.userData['completed_trips'] ?? 0) as int,
        cancellationRate: (widget.userData['cancellation_rate'] ?? 0.0).toDouble(),
        sentimentScore:   (widget.userData['sentiment_score'] ?? 0.0).toDouble(),
        complaintCount:   (widget.userData['complaint_count'] ?? 0) as int,
        accountAgeDays:   (widget.userData['account_age_days'] ?? 1) as int,
        acceptanceRate:   (widget.userData['acceptance_rate'] ?? 1.0).toDouble(),
      );

      await FirebaseService.updateTrustScore(
        uid:        FirebaseService.currentUid,
        trustScore: trustResult['trust_score'].toDouble(),
        trustTier:  trustResult['trust_tier'],
      );

      if (!mounted) return;

      // Success dialog
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Color(0xFF1D9E75)),
              SizedBox(width: 8),
              Text('Ride Published!'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$_fromSelected → $_toSelected'),
              const SizedBox(height: 4),
              Text(
                DateFormat('EEE dd MMM, hh:mm a').format(_departureTime),
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 8),
              Text(
                'Your trust score: ${(trustResult['trust_score'] * 100).toStringAsFixed(1)}%',
                style: const TextStyle(
                  color: Color(0xFF1D9E75),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () {
                Navigator.pop(context); // close dialog
                Navigator.pop(context); // go back to home
              },
              child: const Text('Done'),
            ),
          ],
        ),
      );
    } catch (e) {
      setState(() => _error = 'Failed to publish ride: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final trustScore = (widget.userData['trust_score'] ?? 0.5).toDouble();
    final trustTier  = widget.userData['trust_tier'] ?? 'medium';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F3EE),
      appBar: AppBar(title: const Text('Publish a Ride')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [

              // ── Driver trust info ───────────────────────
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFe4e1da)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.person_outline,
                        color: Color(0xFF1e4035), size: 20),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.userData['name'] ?? 'Driver',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        const Text('Publishing as driver',
                            style: TextStyle(fontSize: 11, color: Colors.grey)),
                      ],
                    ),
                    const Spacer(),
                    TrustBadge(tier: trustTier, score: trustScore,
                        showScore: true),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ── Route section ───────────────────────────
              _sectionLabel('ROUTE'),
              const SizedBox(height: 8),

              // From dropdown
              _dropdownField(
                label: 'From (Origin)',
                icon: Icons.location_on_outlined,
                value: _fromSelected,
                items: _locations.keys.toList(),
                onChanged: (v) => setState(() => _fromSelected = v!),
              ),
              const SizedBox(height: 12),

              // Arrow between
              const Center(
                child: Icon(Icons.arrow_downward,
                    color: Color(0xFF1e4035), size: 20),
              ),
              const SizedBox(height: 12),

              // To dropdown
              _dropdownField(
                label: 'To (Destination)',
                icon: Icons.flag_outlined,
                value: _toSelected,
                items: _locations.keys.toList(),
                onChanged: (v) => setState(() => _toSelected = v!),
              ),
              const SizedBox(height: 20),

              // ── Time section ────────────────────────────
              _sectionLabel('DEPARTURE TIME'),
              const SizedBox(height: 8),

              GestureDetector(
                onTap: _pickDateTime,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFe4e1da)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.access_time,
                          color: Color(0xFF1e4035), size: 20),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            DateFormat('EEEE, dd MMMM yyyy').format(_departureTime),
                            style: const TextStyle(
                                fontWeight: FontWeight.w500, fontSize: 14),
                          ),
                          Text(
                            DateFormat('hh:mm a').format(_departureTime),
                            style: const TextStyle(
                                color: Color(0xFF1e4035), fontSize: 13),
                          ),
                        ],
                      ),
                      const Spacer(),
                      const Icon(Icons.edit_outlined,
                          color: Colors.grey, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ── Seats and cost ──────────────────────────
              _sectionLabel('SEATS & COST'),
              const SizedBox(height: 8),

              Row(
                children: [
                  // Seats picker
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFe4e1da)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Available Seats',
                              style: TextStyle(fontSize: 12, color: Colors.grey)),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _circleBtn(Icons.remove, () {
                                if (_seats > 1) setState(() => _seats--);
                              }),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 16),
                                child: Text(
                                  '$_seats',
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              _circleBtn(Icons.add, () {
                                if (_seats < 6) setState(() => _seats++);
                              }),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Cost field
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFe4e1da)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Total Trip Cost (LKR)',
                              style: TextStyle(fontSize: 12, color: Colors.grey)),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _costCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              hintText: '800',
                              prefixText: 'LKR ',
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: EdgeInsets.zero,
                            ),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ── Shapley info box ────────────────────────
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1F5EE),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF9FE1CB)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline,
                        color: Color(0xFF085041), size: 16),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cost will be split fairly among passengers using Shapley value game theory. Each person pays proportional to their marginal contribution.',
                        style: TextStyle(
                            fontSize: 11, color: Color(0xFF085041)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // ── Error message ───────────────────────────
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

              // ── Publish button ──────────────────────────
              SizedBox(
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: _isLoading ? null : _publishRide,
                  icon: _isLoading
                      ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.publish),
                  label: Text(
                    _isLoading ? 'Publishing...' : 'Publish Ride',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String label) => Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: Colors.grey,
          letterSpacing: 0.8,
        ),
      );

  // Searchable dropdown: type to filter Sri Lanka's 48 towns/cities
  // instead of scrolling a long plain list (DropdownMenu, Material 3).
  Widget _dropdownField({
    required String label,
    required IconData icon,
    required String value,
    required List<String> items,
    required void Function(String?) onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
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
        leadingIcon: Icon(icon, color: const Color(0xFF1e4035), size: 20),
        label: Text(label),
        inputDecorationTheme: const InputDecorationTheme(
          border: InputBorder.none,
          filled: false,
          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        ),
        dropdownMenuEntries: items
            .map((loc) => DropdownMenuEntry(value: loc, label: loc))
            .toList(),
        onSelected: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }

  Widget _circleBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30, height: 30,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF1e4035)),
        ),
        child: Icon(icon, color: const Color(0xFF1e4035), size: 16),
      ),
    );
  }
}
