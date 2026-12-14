import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/trade.dart';
import '../models/fpl_team.dart';
import '../models/player.dart';
import '../models/gameweek.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/app_drawer.dart';

class TradesScreen extends StatefulWidget {
  const TradesScreen({super.key});

  @override
  State<TradesScreen> createState() => _TradesScreenState();
}

class _TradesScreenState extends State<TradesScreen> {
  final ApiService _api = ApiService();
  bool _isLoading = true;
  List<Trade> _trades = [];
  Map<String, FplTeam> _teamMap = {};
  Map<String, Player> _playerMap = {};
  List<Map<String, dynamic>> _playerAssignments = [];
  List<Gameweek> _gameweeks = [];
  Set<String> _myTeamIds = {};
  bool _creatingTrade = false;
  final Set<String> _acceptingTrades = {};

  String? get _tradeBlockReason {
    final auth = context.read<AuthService>();
    if (auth.isAppAdmin && !auth.isApproved) {
      return 'Your App Admin account needs approval before you can create a trade.';
    }
    if (!auth.isAppAdmin && _myTeamIds.isEmpty) {
      return 'Ask your league admin to check your fantasy team assignment in this league.';
    }
    if (_teamMap.length < 2) {
      return 'Another fantasy team needs to join this league before you can trade.';
    }
    return null;
  }

  bool _isOpenWeek(Gameweek week) {
    final deadline = DateTime.tryParse(week.lockTime ?? '');
    return !week.isLocked &&
        !week.isComplete &&
        (deadline == null || deadline.isAfter(DateTime.now()));
  }

  @override
  void initState() {
    super.initState();
    _loadTrades();
  }

  Future<void> _loadTrades() async {
    setState(() => _isLoading = true);
    final auth = Provider.of<AuthService>(context, listen: false);

    final trades = await _api.getTrades(profileId: auth.activeProfileId);
    final teams = await _api.getFplTeams(profileId: auth.activeProfileId);
    final players = await _api.getPlayers();
    final myTeams = await _api.queryTable('user_team_assignments', filters: {
      'user_id': auth.currentUser?['id']?.toString() ?? '',
      'profile_id': auth.activeProfileId,
    });
    final assignments = await _api.queryTable('player_assignments',
        filters: {'profile_id': auth.activeProfileId});
    final gameweeks = await _api.getGameweeks();

    if (mounted) {
      setState(() {
        _trades = trades;
        _teamMap = {for (var t in teams) t.id: t};
        _playerMap = {for (var p in players) p.id: p};
        _myTeamIds = {
          for (final row in myTeams)
            if (row['user_id']?.toString() ==
                    auth.currentUser?['id']?.toString() &&
                _teamMap.containsKey(row['team_id']?.toString()))
              row['team_id'].toString(),
        };
        _playerAssignments = assignments.cast<Map<String, dynamic>>();
        _gameweeks = gameweeks;
        _isLoading = false;
      });
    }
  }

  Future<void> _executeTrade(String tradeId) async {
    if (_acceptingTrades.contains(tradeId)) return;
    setState(() => _acceptingTrades.add(tradeId));
    final error = await _api.executeTrade(tradeId);
    if (mounted) {
      setState(() => _acceptingTrades.remove(tradeId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(error ?? 'Trade accepted. The players have been exchanged.'),
          backgroundColor:
              error == null ? AppTheme.accentGreen : AppTheme.accentRed,
        ),
      );
      if (error == null) _loadTrades();
    }
  }

  Future<void> _createTrade() async {
    if (_creatingTrade || _isLoading) return;
    final reason = _tradeBlockReason;
    if (reason != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(reason)));
      return;
    }
    final auth = context.read<AuthService>();
    final profileId = auth.activeProfileId;
    final offeringTeams = auth.isAppAdmin ? _teamMap.keys : _myTeamIds;
    String? myTeamId = auth.isAppAdmin ? null : _myTeamIds.first;
    String? targetTeamId;
    String? offeredPlayerId;
    String? requestedPlayerId;
    String? swapGameweekId;
    String? loanStartId;
    String? loanEndId;
    String moneyFrom = '0';
    String moneyTo = '0';
    bool permanent = true;

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) =>
          StatefulBuilder(builder: (context, setSheetState) {
        List<Player> roster(String? teamId) => _playerAssignments
            .where((row) =>
                teamId != null && row['fpl_team_id']?.toString() == teamId)
            .map((row) => _playerMap[row['player_id']?.toString()])
            .whereType<Player>()
            .where((player) => player.role.toUpperCase() != 'TEAM')
            .toSet()
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));

        Widget playerPicker(String label, String? teamId, String? value,
            ValueChanged<String?> onChanged) {
          final players = roster(teamId);
          return DropdownButtonFormField<String>(
            key: ValueKey((label, teamId)),
            initialValue: value ?? '',
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [
              const DropdownMenuItem(value: '', child: Text('None / Select a player')),
              for (final player in players)
                DropdownMenuItem(
                    value: player.id,
                    child: Text(
                      '${player.name} (${player.role.toUpperCase()})',
                      overflow: TextOverflow.ellipsis,
                    )),
            ],
            onChanged: players.isEmpty
                ? null
                : (id) => onChanged(id == '' ? null : id),
          );
        }

        final offeredCash =
            int.tryParse(moneyFrom.trim().isEmpty ? '0' : moneyFrom.trim());
        final requestedCash =
            int.tryParse(moneyTo.trim().isEmpty ? '0' : moneyTo.trim());
        final start = _gameweeks
            .where((week) => week.id == loanStartId)
            .firstOrNull
            ?.number;
        final end = _gameweeks
            .where((week) => week.id == loanEndId)
            .firstOrNull
            ?.number;
        final isSwap =
            permanent && offeredPlayerId != null && requestedPlayerId != null;
        final openWeeks = _gameweeks.where(_isOpenWeek).toList();
        final canSend = myTeamId != null &&
            targetTeamId != null &&
            offeredCash != null &&
            offeredCash >= 0 &&
            requestedCash != null &&
            requestedCash >= 0 &&
            (offeredPlayerId != null ||
                requestedPlayerId != null ||
                offeredCash > 0 ||
                requestedCash > 0) &&
            (!permanent || swapGameweekId == null || isSwap) &&
            (!isSwap || openWeeks.any((week) => week.id == swapGameweekId)) &&
            (permanent ||
                (start != null && end != null && start > 0 && start <= end));

        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.88,
            minChildSize: 0.55,
            maxChildSize: 0.95,
            builder: (_, scrollController) => Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.swap_horiz_rounded, color: AppTheme.primaryNeon),
                          SizedBox(width: 8),
                          Text(
                            'Create Trade Proposal',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.pop(sheetContext),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      // Section 1: Your Offer
                      CleanCard(
                        padding: const EdgeInsets.all(16),
                        borderColor: AppTheme.primaryNeon.withValues(alpha: 0.35),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '1. YOUR OFFER',
                              style: TextStyle(
                                color: AppTheme.primaryNeon,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 14),
                            if (auth.isAppAdmin || offeringTeams.length > 1) ...[
                              DropdownButtonFormField<String>(
                                initialValue: myTeamId,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  labelText: auth.isAppAdmin
                                      ? 'Offering team'
                                      : 'Your fantasy team',
                                ),
                                items: [
                                  for (final id in offeringTeams)
                                    DropdownMenuItem(
                                        value: id,
                                        child: Text(_teamMap[id]!.name)),
                                ],
                                onChanged: (id) {
                                  if (id == null) return;
                                  setSheetState(() {
                                    myTeamId = id;
                                    targetTeamId = offeredPlayerId =
                                        requestedPlayerId = null;
                                  });
                                },
                              ),
                              const SizedBox(height: 14),
                            ],
                            playerPicker(
                              'Player you offer',
                              myTeamId,
                              offeredPlayerId,
                              (id) => setSheetState(() => offeredPlayerId = id),
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Cash you offer (₹ Lakhs)',
                                prefixIcon: Icon(Icons.currency_rupee_rounded, size: 18),
                              ),
                              keyboardType: TextInputType.number,
                              onChanged: (v) => setSheetState(() => moneyFrom = v),
                            ),
                          ],
                        ),
                      ),

                      // Swap Icon Divider
                      Center(
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 10),
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppTheme.primarySoft,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppTheme.primaryNeon.withValues(alpha: 0.35)),
                          ),
                          child: const Icon(Icons.swap_vert_rounded, color: AppTheme.primaryNeon, size: 22),
                        ),
                      ),

                      // Section 2: Target Team Request
                      CleanCard(
                        padding: const EdgeInsets.all(16),
                        borderColor: AppTheme.accentPurple.withValues(alpha: 0.35),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '2. WHAT YOU REQUEST',
                              style: TextStyle(
                                color: AppTheme.accentPurple,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 14),
                            DropdownButtonFormField<String>(
                              key: ValueKey(myTeamId),
                              initialValue: targetTeamId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                  labelText: 'Other fantasy team'),
                              items: [
                                for (final team in _teamMap.values)
                                  if (team.id != myTeamId)
                                    DropdownMenuItem(
                                        value: team.id, child: Text(team.name)),
                              ],
                              onChanged: myTeamId == null
                                  ? null
                                  : (value) => setSheetState(() {
                                        targetTeamId = value;
                                        requestedPlayerId = null;
                                      }),
                            ),
                            const SizedBox(height: 14),
                            playerPicker(
                              'Player you request',
                              targetTeamId,
                              requestedPlayerId,
                              (v) => setSheetState(() => requestedPlayerId = v),
                            ),
                            if (targetTeamId != null && roster(targetTeamId).isEmpty) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'This team has no players available to select.',
                                style: TextStyle(color: AppTheme.accentGold, fontSize: 12),
                              ),
                            ],
                            const SizedBox(height: 14),
                            TextFormField(
                              decoration: const InputDecoration(
                                labelText: 'Cash you request (₹ Lakhs)',
                                prefixIcon: Icon(Icons.currency_rupee_rounded, size: 18),
                              ),
                              keyboardType: TextInputType.number,
                              onChanged: (v) => setSheetState(() => moneyTo = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Section 3: Transfer Terms
                      CleanCard(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '3. TRANSFER TERMS',
                              style: TextStyle(
                                color: AppTheme.textMuted,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: _tradeModeChip(
                                    label: 'Permanent',
                                    selected: permanent,
                                    onTap: () => setSheetState(() => permanent = true),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: _tradeModeChip(
                                    label: 'Player Loan',
                                    selected: !permanent,
                                    onTap: () => setSheetState(() => permanent = false),
                                  ),
                                ),
                              ],
                            ),
                            if (permanent) ...[
                              const SizedBox(height: 14),
                              DropdownButtonFormField<String>(
                                initialValue: swapGameweekId,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Trade gameweek (optional)',
                                  helperText: 'Players swap when the other team accepts.',
                                ),
                                items: [
                                  for (final week in openWeeks)
                                    DropdownMenuItem(
                                        value: week.id, child: Text(week.name)),
                                ],
                                onChanged: openWeeks.isEmpty
                                    ? null
                                    : (id) => setSheetState(() => swapGameweekId = id),
                              ),
                              if (openWeeks.isEmpty) ...[
                                const SizedBox(height: 6),
                                const Text(
                                  'No open gameweeks are available for a player swap.',
                                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                                ),
                              ],
                            ] else ...[
                              const SizedBox(height: 14),
                              DropdownButtonFormField<String>(
                                initialValue: loanStartId,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'Loan starts'),
                                items: _gameweeks
                                    .map((week) => DropdownMenuItem(
                                        value: week.id, child: Text(week.name)))
                                    .toList(),
                                onChanged: (v) => setSheetState(() => loanStartId = v),
                              ),
                              const SizedBox(height: 14),
                              DropdownButtonFormField<String>(
                                initialValue: loanEndId,
                                isExpanded: true,
                                decoration: const InputDecoration(labelText: 'Loan ends'),
                                items: _gameweeks
                                    .map((week) => DropdownMenuItem(
                                        value: week.id, child: Text(week.name)))
                                    .toList(),
                                onChanged: (v) => setSheetState(() => loanEndId = v),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),

                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.pop(sheetContext),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: !canSend
                                  ? null
                                  : () => Navigator.pop(sheetContext, {
                                        'source': myTeamId,
                                        'target': targetTeamId,
                                        'offered': offeredPlayerId,
                                        'requested': requestedPlayerId,
                                        'moneyFrom': moneyFrom,
                                        'moneyTo': moneyTo,
                                        'permanent': permanent,
                                        'gameweek': isSwap ? swapGameweekId : null,
                                        'start': loanStartId,
                                        'end': loanEndId,
                                      }),
                              icon: const Icon(Icons.send_rounded, size: 17),
                              label: const Text('Send Proposal'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );

    if (picked == null || !mounted) return;
    if (profileId != context.read<AuthService>().activeProfileId) return;
    setState(() => _creatingTrade = true);
    final error = await _api.createTrade(
      profileId: profileId,
      fromTeamId: picked['source'] as String,
      toTeamId: picked['target'] as String,
      playersFrom:
          picked['offered'] == null ? [] : [picked['offered'] as String],
      playersTo:
          picked['requested'] == null ? [] : [picked['requested'] as String],
      moneyFrom: int.tryParse((picked['moneyFrom'] as String).trim()) ?? 0,
      moneyTo: int.tryParse((picked['moneyTo'] as String).trim()) ?? 0,
      isPermanent: picked['permanent'] as bool,
      gameweek: picked['gameweek'] as String?,
      loanStartGameweek: picked['start'] as String?,
      loanEndGameweek: picked['end'] as String?,
    );
    if (!mounted) return;
    setState(() => _creatingTrade = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error ?? 'Trade proposal sent to the other team.')));
    if (error == null) _loadTrades();
  }

  Widget _tradeModeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primarySoft : AppTheme.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppTheme.primaryNeon : AppTheme.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              color: selected ? AppTheme.primaryNeon : AppTheme.textSecondary,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trades Hub'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadTrades,
          ),
        ],
      ),
      drawer: const AppDrawer(),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryNeon,
        foregroundColor: Colors.white,
        onPressed: _isLoading || _creatingTrade ? null : _createTrade,
        icon: const Icon(Icons.add_rounded),
        label: Text(_creatingTrade ? 'Sending...' : 'Create Trade'),
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primaryNeon))
          : _trades.isEmpty
              ? Center(
                  child: CleanCard(
                    margin: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.swap_horiz_rounded, size: 48, color: AppTheme.textMuted),
                        const SizedBox(height: 12),
                        Text(
                          _tradeBlockReason ??
                              'No trades yet. Tap Create Trade to send a proposal.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadTrades,
                  color: AppTheme.primaryNeon,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 92),
                    itemCount: _trades.length,
                    itemBuilder: (context, index) {
                      final trade = _trades[index];
                      final fromTeam =
                          _teamMap[trade.fromTeamId]?.name ?? 'Team A';
                      final toTeam = _teamMap[trade.toTeamId]?.name ?? 'Team B';
                      final incoming = _myTeamIds.contains(trade.toTeamId);
                      final tradeWeek = _gameweeks
                          .where((week) => week.id == trade.gameweek)
                          .firstOrNull;
                      final expired = trade.type == 'player_swap' &&
                          tradeWeek != null &&
                          !_isOpenWeek(tradeWeek);

                      Color statusColor = AppTheme.textMuted;
                      if (trade.status == 'accepted' ||
                          trade.status == 'completed') {
                        statusColor = AppTheme.accentGreen;
                      }
                      if (trade.status == 'pending') {
                        statusColor = AppTheme.accentGold;
                      }
                      if (trade.status == 'rejected' ||
                          trade.status == 'cancelled') {
                        statusColor = AppTheme.accentRed;
                      }

                      return FadeSlideIn(
                        index: index,
                        child: CleanCard(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color:
                                          statusColor.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                          color: statusColor.withValues(alpha: 0.5)),
                                    ),
                                    child: Text(
                                      trade.status.toUpperCase(),
                                      style: TextStyle(
                                          color: statusColor,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  Text(
                                    trade.isPermanent
                                        ? 'PERMANENT TRADE'
                                        : 'PLAYER LOAN',
                                    style: const TextStyle(
                                        color: AppTheme.textMuted,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                              if (tradeWeek != null || (trade.status == 'pending' && incoming)) ...[
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  children: [
                                    if (tradeWeek != null)
                                      Text(tradeWeek.name, style: const TextStyle(fontSize: 11, color: AppTheme.primaryNeon, fontWeight: FontWeight.w700)),
                                    if (trade.status == 'pending' && incoming)
                                      Text(
                                        expired ? 'Gameweek closed' : 'Incoming request',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: expired ? AppTheme.accentRed : AppTheme.accentGreen,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceAlt,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppTheme.border),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(fromTeam,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  color: AppTheme.textPrimary,
                                                  fontSize: 14)),
                                          const SizedBox(height: 4),
                                          ...trade.playersFrom.map((pid) => Text(
                                              '• ${_playerMap[pid]?.name ?? pid}',
                                              style: const TextStyle(
                                                  color: AppTheme.textSecondary,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600))),
                                          if (trade.moneyFrom > 0)
                                            Text('+ ₹${trade.moneyFrom}L',
                                                style: const TextStyle(
                                                    color: AppTheme.accentGreen,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 12)),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 8),
                                      padding: const EdgeInsets.all(7),
                                      decoration: const BoxDecoration(
                                        color: AppTheme.primarySoft,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.swap_horiz_rounded,
                                          color: AppTheme.primaryNeon, size: 20),
                                    ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Text(toTeam,
                                              style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  color: AppTheme.textPrimary,
                                                  fontSize: 14),
                                              textAlign: TextAlign.right),
                                          const SizedBox(height: 4),
                                          ...trade.playersTo.map((pid) => Text(
                                              '• ${_playerMap[pid]?.name ?? pid}',
                                              style: const TextStyle(
                                                  color: AppTheme.textSecondary,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600),
                                              textAlign: TextAlign.right)),
                                          if (trade.moneyTo > 0)
                                            Text('+ ₹${trade.moneyTo}L',
                                                style: const TextStyle(
                                                    color: AppTheme.accentGreen,
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 12),
                                                textAlign: TextAlign.right),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (trade.status == 'pending' &&
                                  incoming &&
                                  !expired) ...[
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed:
                                        _acceptingTrades.contains(trade.id)
                                            ? null
                                            : () => _executeTrade(trade.id),
                                    icon: const Icon(Icons.check_rounded, size: 18),
                                    label: const Text('Accept Trade'),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}
