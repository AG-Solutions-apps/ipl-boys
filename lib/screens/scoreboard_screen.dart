import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../models/fpl_team.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/app_drawer.dart';
import 'team_detail_screen.dart';

class ScoreboardScreen extends StatefulWidget {
  const ScoreboardScreen({super.key});

  @override
  State<ScoreboardScreen> createState() => _ScoreboardScreenState();
}

class _ScoreboardScreenState extends State<ScoreboardScreen> {
  final ApiService _api = ApiService();
  bool _isLoading = true;
  List<FplTeam> _teams = [];
  Map<String, int> _teamScores = {};
  Map<String, int> _scoredWeeks = {};
  int _gameweeks = 0;
  bool _loadFailed = false;
  bool _leagueRequired = false;

  @override
  void initState() {
    super.initState();
    _loadScoreboard();
  }

  Future<void> _loadScoreboard() async {
    final profileId = context.read<AuthService>().activeProfileId;
    setState(() {
      _isLoading = true;
      _loadFailed = false;
      _leagueRequired = profileId.isEmpty;
    });

    try {
      if (profileId.isEmpty) return;
      final scoreboard = await _api.getSeasonScoreboard(profileId);
      final rows = (scoreboard['teams'] as List).cast<Map<String, dynamic>>();
      if (!mounted) return;
      setState(() {
        _teams = rows.map(FplTeam.fromJson).toList();
        _gameweeks = scoreboard['gameweeks'] as int;
        _teamScores = {
          for (final row in rows)
            if (row['points'] != null)
              row['id'] as String: row['points'] as int,
        };
        _scoredWeeks = {
          for (final row in rows)
            row['id'] as String: row['scored_gameweeks'] as int,
        };
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxPoints = _teamScores.values.isEmpty
        ? 1
        : _teamScores.values.reduce((a, b) => a > b ? a : b).clamp(1, 999999);

    return Scaffold(
      appBar: AppBar(
        title: const Text('IPL 2026 Scoreboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _isLoading ? null : _loadScoreboard,
          ),
        ],
      ),
      drawer: const AppDrawer(),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primaryNeon))
          : _loadFailed || _leagueRequired || _teams.isEmpty
              ? Center(
                  child: CleanCard(
                    margin: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.leaderboard_outlined,
                            size: 54, color: AppTheme.textMuted),
                        const SizedBox(height: 16),
                        Text(
                          _loadFailed
                              ? 'Unable to load scores'
                              : 'No leaderboard data',
                          style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _leagueRequired
                              ? 'Select a league to see its IPL 2026 standings.'
                              : _loadFailed
                                  ? 'Try refreshing the scoreboard.'
                                  : 'No fantasy teams are available for this league.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 12,
                              height: 1.4),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: _loadScoreboard,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Refresh'),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadScoreboard,
                  color: AppTheme.primaryNeon,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    children: [
                      // Championship Podium for Top 3
                      if (_teams.length >= 2) _buildPodium(),

                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'SEASON STANDINGS',
                            style: TextStyle(
                              color: AppTheme.textMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                          Text(
                            '${_teams.length} Teams • $_gameweeks GWs',
                            style: const TextStyle(
                              color: AppTheme.primaryNeon,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      ...List.generate(_teams.length, (index) {
                        final team = _teams[index];
                        final points = _teamScores[team.id];
                        final rank = points == null
                            ? null
                            : _teams.indexWhere(
                                    (entry) => _teamScores[entry.id] == points) +
                                1;
                        final scoredWeeks = _scoredWeeks[team.id] ?? 0;
                        final teamColor = Color(
                          AppConfig.iplColors[team.iplTeamId?.toLowerCase() ?? ''] ?? 0xFF0284C7,
                        );

                        Color rankColor = AppTheme.textMuted;
                        if (rank == 1) rankColor = AppTheme.accentGold;
                        if (rank == 2) rankColor = const Color(0xFF64748B);
                        if (rank == 3) rankColor = const Color(0xFFB45309);

                        final ratio = points == null || points <= 0
                            ? 0.0
                            : (points / maxPoints).clamp(0.0, 1.0);

                        return FadeSlideIn(
                          index: index,
                          child: CleanCard(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            borderColor: rank == 1 ? AppTheme.accentGold.withValues(alpha: 0.5) : null,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => TeamDetailScreen(team: team)),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: rankColor.withValues(alpha: 0.14),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: rankColor.withValues(alpha: 0.55), width: 1.5),
                                      ),
                                      child: Center(
                                        child: rank == 1
                                            ? Icon(Icons.emoji_events_rounded, color: rankColor, size: 19)
                                            : Text(
                                                rank?.toString() ?? '—',
                                                style: TextStyle(
                                                  color: rankColor,
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 14,
                                                ),
                                              ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  team.name,
                                                  style: const TextStyle(
                                                    color: AppTheme.textPrimary,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 15,
                                                  ),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              if (team.iplTeamId != null && team.iplTeamId!.isNotEmpty) ...[
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: teamColor.withValues(alpha: 0.12),
                                                    borderRadius: BorderRadius.circular(5),
                                                  ),
                                                  child: Text(
                                                    team.iplTeamId!.toUpperCase(),
                                                    style: TextStyle(
                                                      color: teamColor,
                                                      fontSize: 9,
                                                      fontWeight: FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            scoredWeeks == 0
                                                ? 'Awaiting match records & lineups'
                                                : '$scoredWeeks of $_gameweeks gameweeks scored',
                                            style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        if (points != null)
                                          AnimatedCounter(
                                            value: points,
                                            style: const TextStyle(
                                              color: AppTheme.primaryNeon,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          )
                                        else
                                          const Text(
                                            '—',
                                            style: TextStyle(
                                              color: AppTheme.textMuted,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w900,
                                            ),
                                          ),
                                        const Text(
                                          'TOTAL PTS',
                                          style: TextStyle(
                                            color: AppTheme.textMuted,
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.5,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 5,
                                    backgroundColor: AppTheme.surfaceAlt,
                                    color: rank == 1 ? AppTheme.accentGold : AppTheme.primaryNeon,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),
    );
  }

  Widget _buildPodium() {
    final first = _teams[0];
    final second = _teams.length > 1 ? _teams[1] : null;
    final third = _teams.length > 2 ? _teams[2] : null;

    Widget podiumSlot(FplTeam? team, int place, Color color, double height) {
      if (team == null) return const Expanded(child: SizedBox());
      final pts = _teamScores[team.id] ?? 0;
      return Expanded(
        child: GestureDetector(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => TeamDetailScreen(team: team)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  place == 1 ? Icons.emoji_events_rounded : Icons.workspace_premium_rounded,
                  color: color,
                  size: place == 1 ? 26 : 20,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                team.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
              ),
              const SizedBox(height: 2),
              AnimatedCounter(
                value: pts,
                suffix: ' pts',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: color),
              ),
              const SizedBox(height: 6),
              Container(
                height: height,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.withValues(alpha: 0.25), color.withValues(alpha: 0.08)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
                  border: Border.all(color: color.withValues(alpha: 0.45)),
                ),
                child: Center(
                  child: Text(
                    '#$place',
                    style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return FadeSlideIn(
      index: 0,
      child: CleanCard(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
        child: Column(
          children: [
            const Text(
              'CHAMPIONSHIP PODIUM',
              style: TextStyle(
                color: AppTheme.accentGold,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                podiumSlot(second, 2, const Color(0xFF64748B), 46),
                podiumSlot(first, 1, AppTheme.accentGold, 66),
                podiumSlot(third, 3, const Color(0xFFB45309), 36),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
