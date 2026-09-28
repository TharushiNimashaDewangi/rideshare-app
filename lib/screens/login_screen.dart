import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/firebase_service.dart';
import '../services/api_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // ── State ──────────────────────────────────────────────────
  bool _isLogin = true;
  bool _isLoading = false;
  String _error = '';

  // ── Controllers ────────────────────────────────────────────
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  String _selectedGender = 'Any';

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  // ── Login ──────────────────────────────────────────────────
  Future<void> _login() async {
    if (_emailCtrl.text.trim().isEmpty || _passwordCtrl.text.isEmpty) {
      setState(() => _error = 'Please enter email and password');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = '';
    });
    try {
      await FirebaseService.login(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
      );
      // After login — refresh trust score from FastAPI
      await _refreshTrustScore();
      // Navigation handled by StreamBuilder in main.dart
    } catch (e) {
      setState(() => _error = _friendlyError(e.toString()));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Register ───────────────────────────────────────────────
  Future<void> _register() async {
    if (_nameCtrl.text.trim().isEmpty ||
        _emailCtrl.text.trim().isEmpty ||
        _passwordCtrl.text.isEmpty) {
      setState(() => _error = 'Please fill in all fields');
      return;
    }
    if (_passwordCtrl.text.length < 6) {
      setState(() => _error = 'Password must be at least 6 characters');
      return;
    }
    setState(() {
      _isLoading = true;
      _error = '';
    });
    try {
      await FirebaseService.register(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
        name: _nameCtrl.text.trim(),
        gender: _selectedGender,
      );
      // Call trust model for new user — gets initial score
      await _refreshTrustScore();
    } on FirebaseAuthException catch (e) {
      debugPrint('FirebaseAuthException: ${e.code} — ${e.message}');
      setState(() => _error = _friendlyError(e.code));
    } catch (e) {
      debugPrint('Unknown error: $e');
      setState(() => _error = _friendlyError(e.toString()));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Refresh trust score from FastAPI ──────────────────────
  Future<void> _refreshTrustScore() async {
    try {
      final userData = await FirebaseService.getCurrentUser();
      if (userData == null) return;

      final result = await ApiService.predictTrust(
        avgRating: (userData['avg_rating'] ?? 4.0).toDouble(),
        completedTrips: (userData['completed_trips'] ?? 0) as int,
        cancellationRate: (userData['cancellation_rate'] ?? 0.0).toDouble(),
        sentimentScore: (userData['sentiment_score'] ?? 0.0).toDouble(),
        complaintCount: (userData['complaint_count'] ?? 0) as int,
        accountAgeDays: (userData['account_age_days'] ?? 1) as int,
        acceptanceRate: (userData['acceptance_rate'] ?? 1.0).toDouble(),
      );

      await FirebaseService.updateTrustScore(
        uid: FirebaseService.currentUid,
        trustScore: result['trust_score'].toDouble(),
        trustTier: result['trust_tier'],
      );
    } catch (e) {
      // Trust refresh is non-critical — silently fail
      debugPrint('Trust refresh error: $e');
    }
  }

  // ── Friendly error messages ────────────────────────────────
  String _friendlyError(String raw) {
    if (raw.contains('user-not-found')) {
      return 'No account found with this email';
    }
    if (raw.contains('wrong-password')) return 'Incorrect password';
    if (raw.contains('email-already')) {
      return 'An account already exists with this email';
    }
    if (raw.contains('invalid-email')) {
      return 'Please enter a valid email address';
    }
    if (raw.contains('weak-password')) return 'Password is too weak';
    return 'Something went wrong. Please try again.';
  }

  // ── Build ──────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F3EE),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 40),

              // ── Logo and title ───────────────────────────
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1e4035),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.directions_car,
                    color: Color(0xFFe8d9b5),
                    size: 38,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Center(
                child: Text(
                  'RideShare',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1e4035),
                  ),
                ),
              ),
              const Center(
                child: Text(
                  'Community-based P2P ride sharing',
                  style: TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ),
              const SizedBox(height: 40),

              // ── Toggle Login / Register ──────────────────
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFe4e1da)),
                ),
                child: Row(
                  children: [
                    _toggleButton('Login', _isLogin),
                    _toggleButton('Register', !_isLogin),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ── Form card ───────────────────────────────
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFe4e1da)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Name field (register only)
                    if (!_isLogin) ...[
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Full Name',
                          prefixIcon: Icon(Icons.person_outline),
                        ),
                        textCapitalization: TextCapitalization.words,
                      ),
                      const SizedBox(height: 14),

                      // Gender preference
                      DropdownButtonFormField<String>(
                        initialValue: _selectedGender,
                        decoration: const InputDecoration(
                          labelText: 'Gender Preference for Rides',
                          prefixIcon: Icon(Icons.people_outline),
                        ),
                        items: ['Any', 'Male only', 'Female only']
                            .map(
                              (g) => DropdownMenuItem(value: g, child: Text(g)),
                            )
                            .toList(),
                        onChanged: (v) => setState(() => _selectedGender = v!),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Email
                    TextField(
                      controller: _emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Password
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.lock_outline),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Error message
                    if (_error.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.all(10),
                        margin: const EdgeInsets.only(bottom: 14),
                        decoration: BoxDecoration(
                          color: Colors.red.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.red.shade200),
                        ),
                        child: Text(
                          _error,
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontSize: 13,
                          ),
                        ),
                      ),

                    // Submit button
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isLoading
                            ? null
                            : (_isLogin ? _login : _register),
                        child: _isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                _isLogin ? 'Login' : 'Create Account',
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Switch mode
              TextButton(
                onPressed: () => setState(() {
                  _isLogin = !_isLogin;
                  _error = '';
                }),
                child: Text(
                  _isLogin
                      ? "Don't have an account? Register"
                      : 'Already have an account? Login',
                  style: const TextStyle(color: Color(0xFF1e4035)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toggleButton(String label, bool isActive) {
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() {
          _isLogin = label == 'Login';
          _error = '';
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? const Color(0xFF1e4035) : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isActive ? const Color(0xFFe8d9b5) : Colors.grey,
            ),
          ),
        ),
      ),
    );
  }
}
