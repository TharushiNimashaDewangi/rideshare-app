import 'package:flutter/material.dart';
import '../services/firebase_service.dart';
import '../services/api_service.dart';
import '../widgets/trust_badge.dart';
import 'publish_ride_screen.dart';
import 'find_rides_screen.dart';
import 'my_requests_screen.dart';
import 'driver_requests_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _userData;
  bool _isLoading = true;
  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    setState(() => _isLoading = true);
    try {
      final data = await FirebaseService.getCurrentUser();
      if (mounted) {
        setState(() {
          _userData = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('_loadUser error: $e'); // <-- add this
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Refresh trust score from FastAPI ──────────────────────
  Future<void> _refreshTrust() async {
    if (_userData == null) return;
    setState(() => _isRefreshing = true);
    try {
      final result = await ApiService.predictTrust(
        avgRating: (_userData!['avg_rating'] ?? 4.0).toDouble(),
        completedTrips: (_userData!['completed_trips'] ?? 0) as int,
        cancellationRate: (_userData!['cancellation_rate'] ?? 0.0).toDouble(),
        sentimentScore: (_userData!['sentiment_score'] ?? 0.0).toDouble(),
        complaintCount: (_userData!['complaint_count'] ?? 0) as int,
        accountAgeDays: (_userData!['account_age_days'] ?? 1) as int,
        acceptanceRate: (_userData!['acceptance_rate'] ?? 1.0).toDouble(),
      );

      await FirebaseService.updateTrustScore(
        uid: FirebaseService.currentUid,
        trustScore: result['trust_score'].toDouble(),
        trustTier: result['trust_tier'],
      );

      // Reload user data
      await _loadUser();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Trust score updated: ${(result['trust_score'] * 100).toStringAsFixed(1)}% (${result['trust_tier'].toUpperCase()})',
            ),
            backgroundColor: const Color(0xFF1D9E75),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  Future<void> _logout() async {
    await FirebaseService.logout();
    // StreamBuilder in main.dart handles navigation back to login
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF1e4035)),
        ),
      );
    }
    // ← Add this block
    if (_userData == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Failed to load user data.'),
              const SizedBox(height: 12),
              ElevatedButton(onPressed: _loadUser, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    // Rest of build — now _userData is guaranteed non-null

    final name = _userData?['name'] ?? 'User';
    final trustScore = (_userData?['trust_score'] ?? 0.5).toDouble();
    final trustTier = _userData?['trust_tier'] ?? 'medium';
    final trips = _userData?['completed_trips'] ?? 0;
    final rating = (_userData?['avg_rating'] ?? 4.0).toDouble();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F3EE),
      appBar: AppBar(
        title: const Text('RideShare'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: _logout,
            tooltip: 'Logout',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadUser,
        color: const Color(0xFF1e4035),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Welcome card ───────────────────────────
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF1e4035),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Welcome, $name',
                      style: const TextStyle(
                        color: Color(0xFFe8d9b5),
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Non-commercial community ride sharing',
                      style: TextStyle(color: Color(0xFF9FD4BE), fontSize: 13),
                    ),
                    const SizedBox(height: 16),

                    // Trust badge (large version)
                    TrustBadge(
                      tier: trustTier,
                      score: trustScore,
                      large: true,
                      showScore: true,
                    ),
                    const SizedBox(height: 12),

                    // Refresh trust button
                    OutlinedButton.icon(
                      onPressed: _isRefreshing ? null : _refreshTrust,
                      icon: _isRefreshing
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Color(0xFFe8d9b5),
                              ),
                            )
                          : const Icon(Icons.refresh, size: 16),
                      label: Text(
                        _isRefreshing ? 'Updating...' : 'Refresh Trust Score',
                        style: const TextStyle(fontSize: 13),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFe8d9b5),
                        side: const BorderSide(color: Color(0xFF9FD4BE)),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // ── Stats row ──────────────────────────────
              Row(
                children: [
                  _statCard(
                    'Trips',
                    trips.toString(),
                    Icons.check_circle_outline,
                  ),
                  const SizedBox(width: 10),
                  _statCard(
                    'Rating',
                    '${rating.toStringAsFixed(1)} ★',
                    Icons.star_outline,
                  ),
                  const SizedBox(width: 10),
                  _statCard(
                    'Trust',
                    '${(trustScore * 100).toStringAsFixed(0)}%',
                    Icons.shield_outlined,
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // ── Section label ──────────────────────────
              const Text(
                'WHAT DO YOU WANT TO DO?',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 12),

              // ── Action cards ───────────────────────────
              _actionCard(
                icon: Icons.add_circle_outline,
                title: 'Publish a Ride',
                subtitle: 'Share your planned trip and offer seats',
                color: const Color(0xFF1e4035),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        PublishRideScreen(userData: _userData ?? {}),
                  ),
                ).then((_) => _loadUser()),
              ),
              const SizedBox(height: 10),

              _actionCard(
                icon: Icons.search,
                title: 'Find a Ride',
                subtitle: 'Browse rides with AI-powered match scores',
                color: const Color(0xFF185FA5),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => FindRidesScreen(userData: _userData!),
                  ),
                ),
              ),
              const SizedBox(height: 10),

              _actionCard(
                icon: Icons.list_alt,
                title: 'My Requests',
                subtitle: 'View your sent ride join requests',
                color: const Color(0xFF854F0B),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const MyRequestsScreen()),
                ),
              ),
              const SizedBox(height: 10),

              // ── Driver: incoming requests for rides I published ──
              // Live Firestore stream = the "notification" that was
              // previously missing entirely on the driver's side; the
              // badge count updates the moment a passenger requests to
              // join, no app restart needed.
              StreamBuilder<int>(
                stream: FirebaseService.getPendingRequestCount(),
                builder: (context, snap) {
                  final pending = snap.data ?? 0;
                  return _actionCard(
                    icon: Icons.inbox_outlined,
                    title: pending > 0
                        ? 'My Rides & Requests ($pending new)'
                        : 'My Rides & Requests',
                    subtitle: 'Accept or reject passengers, mark rides complete',
                    color: const Color(0xFF1D9E75),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const DriverRequestsScreen()),
                    ),
                  );
                },
              ),

              const SizedBox(height: 24),

              // ── Info box ───────────────────────────────
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEEDFE),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFAFA9EC)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline,
                      color: Color(0xFF3C3489),
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Trust scores are powered by AI and updated after each ride. Higher trust = better match priority.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF26215C),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statCard(String label, String value, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFe4e1da)),
        ),
        child: Column(
          children: [
            Icon(icon, color: const Color(0xFF1e4035), size: 20),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1e4035),
              ),
            ),
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFe4e1da)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.grey),
          ],
        ),
      ),
    );
  }
}
