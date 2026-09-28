// Reusable trust badge widget shown on every user card and profile

import 'package:flutter/material.dart';

class TrustBadge extends StatelessWidget {
  final String tier;      // "high", "medium", "low"
  final double score;     // 0.0 – 1.0
  final bool showScore;   // show numeric score or just badge
  final bool large;       // larger version for profile screen

  const TrustBadge({
    super.key,
    required this.tier,
    required this.score,
    this.showScore = true,
    this.large = false,
  });

  Color get _color {
    switch (tier.toLowerCase()) {
      case 'high':   return const Color(0xFF1D9E75);
      case 'medium': return const Color(0xFFE8A020);
      default:       return const Color(0xFFE24B4A);
    }
  }

  String get _emoji {
    switch (tier.toLowerCase()) {
      case 'high':   return '🟢';
      case 'medium': return '🟡';
      default:       return '🔴';
    }
  }

  String get _label {
    switch (tier.toLowerCase()) {
      case 'high':   return 'High Trust';
      case 'medium': return 'Medium Trust';
      default:       return 'Low Trust';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (large) return _buildLarge();
    return _buildSmall();
  }

  Widget _buildSmall() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_emoji, style: const TextStyle(fontSize: 11)),
          const SizedBox(width: 4),
          Text(
            showScore
                ? '$_label (${(score * 100).toStringAsFixed(0)}%)'
                : _label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLarge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _color.withValues(alpha: 0.4), width: 1.5),
      ),
      child: Column(
        children: [
          Text(_emoji, style: const TextStyle(fontSize: 28)),
          const SizedBox(height: 4),
          Text(
            _label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: _color,
            ),
          ),
          if (showScore) ...[
            const SizedBox(height: 2),
            Text(
              'Score: ${(score * 100).toStringAsFixed(1)}%',
              style: TextStyle(
                fontSize: 12,
                color: _color.withValues(alpha: 0.8),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Match score badge ─────────────────────────────────────────
class MatchBadge extends StatelessWidget {
  final double matchScore;
  final String confidence;

  const MatchBadge({
    super.key,
    required this.matchScore,
    required this.confidence,
  });

  Color get _color {
    if (matchScore >= 0.75) return const Color(0xFF1D9E75);
    if (matchScore >= 0.50) return const Color(0xFFE8A020);
    return const Color(0xFFE24B4A);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.route, size: 12, color: _color),
          const SizedBox(width: 4),
          Text(
            '${(matchScore * 100).toStringAsFixed(0)}% Match',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: _color,
            ),
          ),
        ],
      ),
    );
  }
}
