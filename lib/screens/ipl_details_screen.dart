import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../models/gameweek.dart';
import '../models/player.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_widgets.dart';

typedef IplRow = Map<String, dynamic>;

String fixtureName(IplRow row) => "${row['home']} vs ${row['away']}";

String fixtureResult(IplRow row) {
  final winner = row['winner'];
  return switch (row['margin_type']) {
    'abandoned' => 'Abandoned',
    'super_over' => '$winner won the Super Over',
    final String unit when winner != null =>
      "$winner won by ${row['margin']} $unit${row['margin'] == 1 ? '' : 's'}",
    _ => 'Result unavailable',
  };
}

class GameweekFixturesScreen extends StatelessWidget {
  final Gameweek gameweek;
  final List<IplRow> fixtures;

  const GameweekFixturesScreen({
    super.key,
    required this.gameweek,
    required this.fixtures,
  });

  @override
  Widget build(BuildContext context) {
    final locked = gameweek.isLocked;
    final statusColor = locked ? AppTheme.accentGold : AppTheme.accentGreen;

    return Scaffold(
      appBar: AppBar(title: Text(gameweek.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          FadeSlideIn(
            index: 0,
            child: CleanCard(
              borderColor: statusColor.withValues(alpha: 0.35),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          locked ? 'LINEUPS LOCKED' : 'LINEUPS OPEN',
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ),
                      Text(
                        '${fixtures.length} Fixtures',
                        style: const TextStyle(
                          color: AppTheme.primaryNeon,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${gameweek.startDate ?? "Date unavailable"} to ${gameweek.endDate ?? "Date unavailable"}',
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  if (gameweek.lockTime case final String deadline)
                    if (deadline.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Deadline: $deadline',
                        style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
                      ),
                    ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'IPL FIXTURES',
            style: TextStyle(
              color: AppTheme.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          if (fixtures.isEmpty)
            const CleanCard(
              child: Text(
                'No fixtures available for this gameweek.',
                style: TextStyle(color: AppTheme.textMuted),
              ),
            )
          else
            ...fixtures.asMap().entries.map((entry) {
              final fixture = entry.value;
              return FadeSlideIn(
                index: entry.key,
                child: CleanCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FixtureDetailScreen(fixture: fixture),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.primarySoft,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.sports_cricket_rounded, color: AppTheme.primaryNeon, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              fixtureName(fixture),
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              "${fixture['label']} • ${fixture['date']}",
                              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              fixtureResult(fixture),
                              style: const TextStyle(
                                color: AppTheme.accentGreen,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class FixtureDetailScreen extends StatefulWidget {
  final IplRow fixture;
  const FixtureDetailScreen({super.key, required this.fixture});

  @override
  State<FixtureDetailScreen> createState() => _FixtureDetailScreenState();
}

class _FixtureDetailScreenState extends State<FixtureDetailScreen> {
  late Future<List<IplRow>> _facts;

  @override
  void initState() {
    super.initState();
    _facts = _load();
  }

  Future<List<IplRow>> _load() => ApiService().getIplMatchStats(
        context.read<AuthService>().activeProfileId,
        matchNumber: widget.fixture['number'] as int,
      );

  @override
  Widget build(BuildContext context) {
    final fixture = widget.fixture;
    return Scaffold(
      appBar: AppBar(title: Text(fixture['label'] as String)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          FadeSlideIn(
            index: 0,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0284C7), Color(0xFF1E3A8A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      "GAMEWEEK ${fixture['gameweek']} • ${fixture['date']} • ${fixture['time']} IST",
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    fixtureName(fixture),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(Icons.location_on_outlined, size: 14, color: Colors.white.withValues(alpha: 0.85)),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          fixture['venue'] as String,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.emoji_events_rounded, color: AppTheme.accentGold, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            fixtureResult(fixture),
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 13,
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
          const SizedBox(height: 20),
          const Text(
            'PLAYER SCORECARD',
            style: TextStyle(
              color: AppTheme.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          _MatchFacts(
            future: _facts,
            onRetry: () => setState(() => _facts = _load()),
            itemLabel: (row) => row['player_name'] as String,
          ),
        ],
      ),
    );
  }
}

class PlayerDetailScreen extends StatefulWidget {
  final Player player;
  final String profileId;
  final String fantasyTeam;
  final String lineupRole;
  final int? purchasePrice;

  const PlayerDetailScreen({
    super.key,
    required this.player,
    required this.profileId,
    required this.fantasyTeam,
    required this.lineupRole,
    this.purchasePrice,
  });

  @override
  State<PlayerDetailScreen> createState() => _PlayerDetailScreenState();
}

class _PlayerDetailScreenState extends State<PlayerDetailScreen> {
  final _api = ApiService();
  late Future<List<IplRow>> _facts;
  Map<int, IplRow> _fixtures = {};

  @override
  void initState() {
    super.initState();
    _facts = _load();
    _loadFixtures();
  }

  Future<void> _loadFixtures() async {
    try {
      final fixtures = await _api.getIplFixtures();
      if (mounted) {
        setState(() => _fixtures = {
              for (final fixture in fixtures) fixture['number'] as int: fixture,
            });
      }
    } catch (_) {
      // Match numbers remain available when fixture names cannot load.
    }
  }

  Future<List<IplRow>> _load() =>
      _api.getIplMatchStats(widget.profileId, playerId: widget.player.id);

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final player = widget.player;
    final teamColor = Color(AppConfig.iplColors[player.iplTeamId.toLowerCase()] ?? 0xFF0284C7);

    return Scaffold(
      appBar: AppBar(title: Text(player.name)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          // Animated Broadcast Player Hero Card
          FadeSlideIn(
            index: 0,
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [teamColor, teamColor.withValues(alpha: 0.78), const Color(0xFF0F172A)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: teamColor.withValues(alpha: 0.28),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        child: Center(
                          child: Text(
                            _initials(player.name),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 20,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              player.name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                _heroPill(player.iplTeamId.toUpperCase()),
                                _heroPill(player.role.toUpperCase()),
                                _heroPill(player.tier.toUpperCase()),
                                _heroPill('Base ₹${player.basePrice}L'),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppTheme.primarySoft,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(Icons.shield_rounded, color: AppTheme.primaryNeon, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.fantasyTeam,
                                style: const TextStyle(
                                  color: AppTheme.textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                widget.lineupRole,
                                style: const TextStyle(
                                  color: AppTheme.textMuted,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.purchasePrice != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTheme.accentGreen.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Bought ₹${widget.purchasePrice}L',
                              style: const TextStyle(
                                color: AppTheme.accentGreen,
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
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

          const SizedBox(height: 20),
          const Text(
            'IPL 2026 MATCH SCORECARD',
            style: TextStyle(
              color: AppTheme.textMuted,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          _MatchFacts(
            future: _facts,
            onRetry: () => setState(() => _facts = _load()),
            showTotal: true,
            itemLabel: (row) {
              final number = row['match_number'];
              final fixture = _fixtures[number];
              return fixture == null
                  ? 'Match $number'
                  : "${fixture['label']} • ${fixtureName(fixture)}";
            },
            onSelect: (row) {
              final fixture = _fixtures[row['match_number']];
              if (fixture != null) {
                Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FixtureDetailScreen(fixture: fixture),
                    ));
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _heroPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _MatchFacts extends StatelessWidget {
  final Future<List<IplRow>> future;
  final VoidCallback onRetry;
  final String Function(IplRow) itemLabel;
  final ValueChanged<IplRow>? onSelect;
  final bool showTotal;

  const _MatchFacts({
    required this.future,
    required this.onRetry,
    required this.itemLabel,
    this.onSelect,
    this.showTotal = false,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<IplRow>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(28),
            child: Center(child: CircularProgressIndicator(color: AppTheme.primaryNeon)),
          );
        }
        if (snapshot.hasError) {
          return CleanCard(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Could not load player stats.', style: TextStyle(color: AppTheme.textPrimary)),
                TextButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ),
          );
        }
        final matches =
            snapshot.data!.where((row) => row['played'] == true).toList();
        if (matches.isEmpty) {
          return const CleanCard(
            child: Center(
              child: Text(
                'No player performances recorded for this league.',
                style: TextStyle(color: AppTheme.textMuted),
              ),
            ),
          );
        }

        final totalPts = matches.fold<int>(0, (sum, row) => sum + ((row['points'] as num?)?.toInt() ?? 0));
        final totalRuns = matches.fold<int>(0, (sum, row) => sum + ((row['runs'] as num?)?.toInt() ?? 0));
        final totalWkts = matches.fold<int>(0, (sum, row) => sum + ((row['wickets'] as num?)?.toInt() ?? 0));

        return Column(
          children: [
            if (showTotal) ...[
              FadeSlideIn(
                index: 0,
                child: Row(
                  children: [
                    _summaryBox('MATCHES', matches.length, AppTheme.textPrimary),
                    const SizedBox(width: 8),
                    _summaryBox('RUNS', totalRuns, AppTheme.primaryNeon),
                    const SizedBox(width: 8),
                    _summaryBox('WICKETS', totalWkts, AppTheme.accentPurple),
                    const SizedBox(width: 8),
                    _summaryBox('TOTAL PTS', totalPts, AppTheme.accentGreen),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            ...matches.asMap().entries.map((entry) {
              final row = entry.value;
              final pts = (row['points'] as num?)?.toInt() ?? 0;
              final runs = row['runs'] ?? 0;
              final balls = row['balls'] ?? 0;
              final wkts = row['wickets'] ?? 0;
              final rc = row['runs_conceded'] ?? 0;
              final overs = row['overs'] ?? 0;
              final catches = row['catches'] ?? 0;
              final stumpings = row['stumpings'] ?? 0;
              final runOuts = row['run_outs'] ?? 0;

              return FadeSlideIn(
                index: entry.key,
                child: CleanCard(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  onTap: onSelect == null ? null : () => onSelect!(row),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              itemLabel(row),
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: (pts >= 0 ? AppTheme.accentGreen : AppTheme.accentRed)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: (pts >= 0 ? AppTheme.accentGreen : AppTheme.accentRed)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                            child: Text(
                              '$pts pts',
                              style: TextStyle(
                                color: pts >= 0 ? AppTheme.accentGreen : AppTheme.accentRed,
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _statPill('BATTING', '$runs ($balls)', AppTheme.primaryNeon),
                          const SizedBox(width: 8),
                          _statPill('BOWLING', '$wkts/$rc ($overs)', AppTheme.accentPurple),
                          const SizedBox(width: 8),
                          _statPill('FIELDING', '${catches}C · ${stumpings}S · ${runOuts}R', AppTheme.accentGold),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  Widget _summaryBox(String label, int value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.25)),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.5),
            ),
            const SizedBox(height: 3),
            AnimatedCounter(
              value: value,
              style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statPill(String title, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(color: color, fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: 0.5),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
