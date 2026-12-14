import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../models/fpl_team.dart';
import '../models/player.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/player_card.dart';
import 'ipl_details_screen.dart';
import 'squad_builder_screen.dart';

class TeamDetailScreen extends StatefulWidget {
  final FplTeam team;
  const TeamDetailScreen({super.key, required this.team});

  @override
  State<TeamDetailScreen> createState() => _TeamDetailScreenState();
}

class _TeamDetailScreenState extends State<TeamDetailScreen> {
  final _api = ApiService();
  late FplTeam _team = widget.team;
  late Future<void> _roster = _loadRoster();
  Future<IplRow?>? _scores;
  Map<String, Player> _players = {};
  Map<String, int?> _prices = {};
  Set<String> _rosterIds = {};
  bool _canEdit = false;

  Future<void> _loadRoster() async {
    final auth = context.read<AuthService>();
    final profileId = widget.team.profileId;
    final userId = auth.currentUser?['id']?.toString();
    final teamRequest = _api.getFplTeamById(widget.team.id);
    final playerRequest = _api.getPlayers();
    final assignmentRequest = _api.queryTable('player_assignments', filters: {
      'profile_id': profileId,
      'fpl_team_id': widget.team.id,
    });
    final loansRequest = _api.queryTable('player_loans', filters: {
      'profile_id': profileId,
      'borrower_team_id': widget.team.id,
      'loan_returned': '0',
    });
    final managerRequest = userId == null
        ? Future<List<dynamic>>.value([])
        : _api.queryTable('user_team_assignments', filters: {
            'profile_id': profileId,
            'user_id': userId,
            'team_id': widget.team.id,
          });
    final team = await teamRequest;
    final players = await playerRequest;
    final assignments = await assignmentRequest;
    final loans = await loansRequest;
    final managers = await managerRequest;
    if (!mounted) return;
    _team = team ?? widget.team;
    _players = {for (final player in players) player.id: player};
    _prices = {
      for (final row in assignments)
        if (row['player_id'] != null)
          row['player_id'].toString(): int.tryParse(
              (row['purchase_price'] ?? row['original_purchase_price'] ?? '')
                  .toString()),
    };
    _rosterIds = {
      ..._prices.keys,
      for (final loan in loans)
        if (loan['player_id'] != null) loan['player_id'].toString(),
    }..removeWhere((id) => _players[id]?.role.toUpperCase() == 'TEAM');
    _canEdit = managers.any((row) =>
        row['user_id']?.toString() == userId &&
        row['team_id']?.toString() == widget.team.id);
  }

  Future<IplRow?> _loadScores() async {
    final result = await _api.getSeasonScoreboard(widget.team.profileId);
    return (result['teams'] as List)
        .cast<IplRow>()
        .where((row) => row['id'] == widget.team.id)
        .firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final teamColor = Color(
      AppConfig.iplColors[_team.iplTeamId?.toLowerCase() ?? ''] ?? 0xFF0284C7,
    );

    return DefaultTabController(
      length: 3,
      child: FutureBuilder<void>(
        future: _roster,
        builder: (context, snapshot) {
          final starters = _team.startingXi.where(_rosterIds.contains).toList();
          final substitutes =
              _team.substitutes.where(_rosterIds.contains).toList();
          return Scaffold(
            appBar: AppBar(
              title: Text(_team.name),
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: 'Refresh squad',
                  onPressed: snapshot.connectionState != ConnectionState.done
                      ? null
                      : () => setState(() {
                            _roster = _loadRoster();
                            _scores = null;
                          }),
                ),
                if (_canEdit)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Edit squad',
                    onPressed: () async {
                      await Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                SquadBuilderScreen(initialTeamId: _team.id),
                          ));
                      if (!mounted) return;
                      setState(() {
                        _roster = _loadRoster();
                        _scores = null;
                      });
                    },
                  ),
              ],
              bottom: const TabBar(
                labelColor: AppTheme.primaryNeon,
                unselectedLabelColor: AppTheme.textMuted,
                indicatorColor: AppTheme.primaryNeon,
                indicatorWeight: 3,
                labelStyle: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                tabs: [
                  Tab(text: 'Full Squad'),
                  Tab(text: 'Lineup'),
                  Tab(text: 'Scorecard'),
                ],
              ),
            ),
            body: snapshot.connectionState != ConnectionState.done
                ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryNeon))
                : Column(
                    children: [
                      // Clean Team Header Card
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: teamColor.withValues(alpha: 0.35)),
                          boxShadow: AppTheme.cardShadow,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: teamColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Text(
                                  (_team.iplTeamId ?? 'IPL').toUpperCase(),
                                  style: TextStyle(
                                    color: teamColor,
                                    fontWeight: FontWeight.w900,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _team.owner ?? 'Owner unassigned',
                                    style: const TextStyle(
                                      color: AppTheme.textPrimary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${_rosterIds.length} Players • ${starters.length} Starting XI',
                                    style: const TextStyle(
                                      color: AppTheme.textMuted,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppTheme.accentGreen.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '₹${_team.budget}L',
                                style: const TextStyle(
                                  color: AppTheme.accentGreen,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TabBarView(children: [
                          _rosterList(_rosterIds.toList()),
                          ListView(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            children: [
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                child: Text(
                                  'STARTING XI',
                                  style: TextStyle(color: AppTheme.primaryNeon, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                                ),
                              ),
                              if (starters.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text('No starting players selected.', style: TextStyle(color: AppTheme.textMuted)),
                                ),
                              for (final id in starters) _playerCard(id),
                              const SizedBox(height: 12),
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                child: Text(
                                  'SUBSTITUTES',
                                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8),
                                ),
                              ),
                              if (substitutes.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text('No substitutes selected.', style: TextStyle(color: AppTheme.textMuted)),
                                ),
                              for (final id in substitutes) _playerCard(id),
                            ],
                          ),
                          Builder(builder: (_) => _teamScores()),
                        ]),
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }

  Widget _rosterList(List<String> ids) {
    if (ids.isEmpty) {
      return const Center(
        child: Text('No players in this squad yet.', style: TextStyle(color: AppTheme.textMuted)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: ids.length,
      itemBuilder: (_, index) => _playerCard(ids[index]),
    );
  }

  Widget _playerCard(String id) {
    final player = _players[id];
    if (player == null) return ListTile(title: Text('Player $id'));
    final isC = id == _team.captain;
    final isVC = id == _team.viceCaptain;
    final role = isC
        ? 'Captain'
        : isVC
            ? 'Vice-captain'
            : _team.startingXi.contains(id)
                ? 'Starting XI'
                : _team.substitutes.contains(id)
                    ? 'Substitute'
                    : 'Squad player';
    return PlayerCard(
      player: player,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isC || isVC)
            Container(
              margin: const EdgeInsets.only(right: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isC ? AppTheme.accentGold : AppTheme.primaryNeon,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                isC ? 'C' : 'VC',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11),
              ),
            ),
          const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
        ],
      ),
      onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => PlayerDetailScreen(
              player: player,
              profileId: _team.profileId,
              fantasyTeam: _team.name,
              lineupRole: role,
              purchasePrice: _prices[id],
            ),
          )),
    );
  }

  Widget _teamScores() {
    return FutureBuilder<IplRow?>(
      future: _scores ??= _loadScores(),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator(color: AppTheme.primaryNeon));
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton.icon(
              onPressed: () => setState(() => _scores = null),
              icon: const Icon(Icons.refresh),
              label: const Text('Could not load team scores. Retry'),
            ),
          );
        }
        final scores = snapshot.data;
        final weeks = (scores?['weekly_points'] as List? ?? []).cast<IplRow>();
        if (weeks.isEmpty) {
          return const Center(
            child: Text(
              'No gameweek points calculated for this team.',
              style: TextStyle(color: AppTheme.textMuted),
            ),
          );
        }
        final totalPts = int.tryParse((scores?['points'] ?? 0).toString()) ?? 0;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            CleanCard(
              borderColor: AppTheme.primaryNeon.withValues(alpha: 0.4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'IPL 2026 FANTASY TOTAL',
                        style: TextStyle(
                          color: AppTheme.primaryNeon,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Season Cumulative Score',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                      ),
                    ],
                  ),
                  AnimatedCounter(
                    value: totalPts,
                    suffix: ' pts',
                    style: const TextStyle(
                      color: AppTheme.primaryNeon,
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            ...weeks.asMap().entries.map((entry) {
              final week = entry.value;
              final pts = int.tryParse((week['points'] ?? 0).toString()) ?? 0;
              return FadeSlideIn(
                index: entry.key,
                child: CleanCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTheme.primarySoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'GW ${week['gameweek']}',
                              style: const TextStyle(
                                color: AppTheme.primaryNeon,
                                fontWeight: FontWeight.w800,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            'Gameweek ${week['gameweek']}',
                            style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                          ),
                        ],
                      ),
                      Text(
                        '$pts pts',
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                          color: pts >= 0 ? AppTheme.accentGreen : AppTheme.accentRed,
                        ),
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
}
