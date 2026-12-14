import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/app_drawer.dart';
import 'squad_builder_screen.dart';

class MarketplaceScreen extends StatefulWidget {
  const MarketplaceScreen({super.key});

  @override
  State<MarketplaceScreen> createState() => _MarketplaceScreenState();
}

class _MarketplaceScreenState extends State<MarketplaceScreen> {
  final _api = ApiService();
  final _clock = Stopwatch()..start();
  late final Timer _timer;
  Map<String, dynamic>? _state;
  String? _role;
  String? _franchise;
  String? _team;
  String? _error;
  bool _retry = false;
  bool _requestInProgress = false;
  bool _animating = false;
  int _clockOffset = 0;
  int _nextPoll = 0;
  int _spinNumber = 0;
  List<String> _wheelNames = [];
  int _wheelWinner = 0;

  String? _lastResultKey;
  Map<String, dynamic>? _outcomePopup;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_clock.elapsedMilliseconds >= _nextPoll) _refresh();
      if (_state?['lot'] != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _refresh([Map<String, dynamic>? action]) async {
    if (_requestInProgress) return;
    final profileId = context.read<AuthService>().activeProfileId;
    if (profileId.isEmpty) {
      setState(() => _error = 'Select a league first.');
      _nextPoll = _clock.elapsedMilliseconds + 2000;
      return;
    }
    setState(() => _requestInProgress = true);
    try {
      final data = await _api.auction(profileId, action: action);
      if (!mounted) return;
      final spin = data['spin'] as Map<String, dynamic>?;
      final last = data['last_result'] as Map<String, dynamic>?;
      final resultKey = last == null
          ? null
          : '${last['player_name']}_${last['status']}_${last['bid']}_${last['team_id']}';

      setState(() {
        _state = data;
        _error = null;
        _clockOffset =
            (data['server_time'] as int) * 1000 - _clock.elapsedMilliseconds;
        if (spin != null) {
          _wheelNames = (spin['names'] as List).cast<String>();
          _wheelWinner = spin['winner'] as int;
          _spinNumber++;
          _animating = true;
          _outcomePopup = null;
        }
        if (resultKey != null &&
            resultKey != _lastResultKey &&
            data['lot'] == null &&
            (last?['status'] == 'sold' || last?['status'] == 'unsold')) {
          _lastResultKey = resultKey;
          _outcomePopup = Map<String, dynamic>.from(last!);
        } else if (resultKey != null && _lastResultKey == null) {
          _lastResultKey = resultKey;
        }
      });
    } catch (error) {
      if (!mounted) return;
      final message = error.toString().replaceFirst('Exception: ', '');
      setState(() => _error = message);
      if (action != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      _nextPoll = _clock.elapsedMilliseconds + 1800;
      if (mounted) setState(() => _requestInProgress = false);
    }
  }

  int _timeLeft(Map<String, dynamic> lot) => math.max(
        0,
        (((lot['deadline'] as int) * 1000 -
                    _clockOffset -
                    _clock.elapsedMilliseconds) /
                1000)
            .ceil(),
      );

  bool _countdownRunning(Map<String, dynamic> lot) =>
      (lot['deadline'] as int) > 0;

  Widget _countdownOverlay(int seconds) {
    final urgent = seconds <= 3;
    final accent = urgent ? AppTheme.accentRed : AppTheme.primaryNeon;
    final progress = (seconds / 10).clamp(0.0, 1.0);

    return IgnorePointer(
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Semantics(
            label: '$seconds seconds remaining',
            excludeSemantics: true,
            child: TweenAnimationBuilder<double>(
              key: ValueKey(seconds),
              tween: Tween(begin: urgent ? 1.14 : 1.05, end: 1.0),
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutBack,
              builder: (_, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: accent, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.25),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 3.5,
                        backgroundColor: AppTheme.border,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${seconds}s',
                      style: TextStyle(
                        color: accent,
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      urgent ? 'CLOSING!' : 'LEFT',
                      style: TextStyle(
                        color: accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _state;
    final lot = data?['lot'] as Map<String, dynamic>?;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Auction & Marketplace'),
        actions: [
          IconButton(
            tooltip: 'Refresh auction',
            onPressed: _requestInProgress ? null : () => _refresh(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      drawer: const AppDrawer(),
      body: data == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator(color: AppTheme.primaryNeon)
                  : CleanCard(
                      margin: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.gavel_rounded, size: 42, color: AppTheme.textMuted),
                          const SizedBox(height: 12),
                          Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.textPrimary)),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: () => _refresh(),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                _room(data),
                if (lot != null && _countdownRunning(lot))
                  _countdownOverlay(_timeLeft(lot)),
              ],
            ),
    );
  }

  Widget _room(Map<String, dynamic> data) {
    final teams = (data['teams'] as List).cast<Map<String, dynamic>>();
    final franchises = (data['franchises'] as List).cast<Map<String, dynamic>>();
    final teamIds = teams.where((team) => team['can_bid'] == true).toList();
    final myTeam = teamIds.any((team) => team['id'] == _team)
        ? _team
        : teamIds.firstOrNull?['id'] as String?;
    final myTeamObj = teams.where((t) => t['id'] == myTeam).firstOrNull;
    final myBudget = int.tryParse((myTeamObj?['budget'] ?? 0).toString()) ?? 0;

    final lot = data['lot'] as Map<String, dynamic>?;
    final last = data['last_result'] as Map<String, dynamic>?;
    final unsold = (data['unsold'] as List).cast<Map<String, dynamic>>();
    final activeBid = lot == null
        ? 0
        : (lot['bid'] as int? ?? lot['opening_price'] as int? ?? 0);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        if (_error != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.accentRed.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.accentRed.withValues(alpha: 0.35)),
            ),
            child: Text(_error!, style: const TextStyle(color: AppTheme.accentRed, fontWeight: FontWeight.w600)),
          ),

        // Live Auction Counters Strip
        FadeSlideIn(
          index: 0,
          child: Row(
            children: [
              _statTile('TEAMS', teams.length, '', AppTheme.primaryNeon),
              const SizedBox(width: 8),
              _statTile('UNSOLD', unsold.length, '', AppTheme.accentRed),
              const SizedBox(width: 8),
              _statTile('BUDGET', myBudget, 'L', AppTheme.accentGreen, prefix: '₹'),
              const SizedBox(width: 8),
              _statTile('CUR BID', activeBid, activeBid > 0 ? 'L' : '', AppTheme.accentGold, prefix: activeBid > 0 ? '₹' : ''),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Catalog Source & Pool Button
        CleanCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.groups_rounded, color: AppTheme.primaryNeon, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Auction Player Pool',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.textPrimary),
                    ),
                    Text(
                      data['catalog_source'] == 'cricketdata'
                          ? 'CricketData IPL squad pool'
                          : 'Saved IPL player catalog',
                      style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                onPressed: _openCatalog,
                child: const Text('View Pool'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Animated Outcome Stamp (SOLD! / UNSOLD!) when a lot finishes
        if (_outcomePopup != null && !_animating && lot == null)
          _AnimatedOutcomeStamp(
            key: ValueKey(_lastResultKey),
            result: _outcomePopup!,
            onDismiss: () => setState(() => _outcomePopup = null),
          ),

        // Wheel / Active Lot / Waiting Card
        if (_animating)
          CleanCard(
            child: Column(
              children: [
                const Text(
                  'SPINNING NEXT LOT...',
                  style: TextStyle(
                    color: AppTheme.primaryNeon,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 250,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      TweenAnimationBuilder<double>(
                        key: ValueKey(_spinNumber),
                        tween: Tween(
                            begin: 0,
                            end: math.pi * 6 -
                                2 * math.pi * _wheelWinner / _wheelNames.length),
                        duration: const Duration(milliseconds: 1900),
                        curve: Curves.easeOutCubic,
                        onEnd: () => setState(() => _animating = false),
                        builder: (_, angle, child) =>
                            Transform.rotate(angle: angle, child: child),
                        child: CustomPaint(
                            size: const Size.square(240),
                            painter: _AuctionWheel(_wheelNames)),
                      ),
                      const Icon(Icons.arrow_drop_down_rounded,
                          size: 46, color: AppTheme.textPrimary),
                    ],
                  ),
                ),
              ],
            ),
          )
        else if (lot != null)
          _lotCard(lot, myTeam, canStartCountdown: data['can_spin'] == true)
        else ...[
          CleanCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGold.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.hourglass_top_rounded, color: AppTheme.accentGold, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Waiting for Next Lot',
                            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: AppTheme.textPrimary),
                          ),
                          Text(
                            'League lead can spin the wheel to draw the next player.',
                            style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (last != null) ...[
                  const Divider(height: 22),
                  _resultCard(last),
                ],
              ],
            ),
          ),
        ],

        if (teamIds.length > 1) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: myTeam,
            decoration: const InputDecoration(labelText: 'Bid as'),
            items: teamIds
                .map((team) => DropdownMenuItem(
                    value: team['id'] as String,
                    child: Text(team['name'] as String)))
                .toList(),
            onChanged: (team) => setState(() => _team = team),
          ),
        ],

        if (data['can_spin'] == true) _spinControls(franchises, lot != null),

        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'FANTASY TEAMS & PURSES',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8),
            ),
            Text(
              '${teams.length} Teams',
              style: const TextStyle(color: AppTheme.primaryNeon, fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (teams.isEmpty)
          const CleanCard(child: Text('Create fantasy teams before starting the auction.'))
        else
          ...teams.asMap().entries.map((entry) {
            final team = entry.value;
            final isMine = team['can_bid'] == true;
            final budget = int.tryParse((team['budget'] ?? 0).toString()) ?? 0;
            return FadeSlideIn(
              index: entry.key,
              child: CleanCard(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                borderColor: isMine ? AppTheme.primaryNeon.withValues(alpha: 0.5) : null,
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: isMine ? AppTheme.primarySoft : AppTheme.surfaceAlt,
                      child: Icon(
                        isMine ? Icons.verified_user_rounded : Icons.shield_outlined,
                        size: 16,
                        color: isMine ? AppTheme.primaryNeon : AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            team['name'] as String,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textPrimary),
                          ),
                          if (isMine)
                            const Text(
                              'Your Team',
                              style: TextStyle(color: AppTheme.primaryNeon, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppTheme.accentGreen.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '₹${budget}L',
                        style: const TextStyle(color: AppTheme.accentGreen, fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'UNSOLD PLAYERS & ASSETS',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8),
            ),
            Text(
              '${unsold.length} Unsold',
              style: const TextStyle(color: AppTheme.accentRed, fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (unsold.isEmpty)
          const CleanCard(
            child: Text('No unsold lots yet.', style: TextStyle(color: AppTheme.textMuted)),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: unsold.map((item) {
              final fId = (item['franchise_id'] as String).toUpperCase();
              final fColor = Color(AppConfig.iplColors[fId.toLowerCase()] ?? 0xFF64748B);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.border),
                  boxShadow: AppTheme.cardShadow,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: fColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      item['player_name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppTheme.textPrimary),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      fId,
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 10, color: fColor),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),

        const SizedBox(height: 18),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SquadBuilderScreen(initialTeamId: myTeam),
            ),
          ),
          icon: const Icon(Icons.sports_cricket_outlined),
          label: const Text('Open Squad Builder'),
        ),
      ],
    );
  }

  Widget _statTile(String label, int value, String suffix, Color color, {String prefix = ''}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.28)),
          boxShadow: AppTheme.cardShadow,
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: 0.6),
            ),
            const SizedBox(height: 4),
            AnimatedCounter(
              value: value,
              prefix: prefix,
              suffix: suffix,
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 16, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }

  void _openCatalog() {
    final profileId = context.read<AuthService>().activeProfileId;
    final future = _api.auction(profileId, catalog: true);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Available Players & Assets'),
        content: SizedBox(
          width: 440,
          height: 440,
          child: FutureBuilder<Map<String, dynamic>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Center(child: Text('Unable to load the player pool.'));
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator(color: AppTheme.primaryNeon));
              }
              final players = (snapshot.data!['players'] as List).cast<Map<String, dynamic>>();
              if (players.isEmpty) {
                return const Center(child: Text('No available players in this pool.'));
              }
              return _PoolBrowser(players: players);
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _lotCard(Map<String, dynamic> lot, String? myTeam,
      {required bool canStartCountdown}) {
    final time = _timeLeft(lot);
    final countdownRunning = _countdownRunning(lot);
    final bid = lot['bid'] as int?;
    final opening = lot['opening_price'] as int;
    final bids = bid == null ? [opening] : [bid + 10, bid + 20];
    final canBid = !_requestInProgress &&
        (!countdownRunning || time > 0) &&
        myTeam != null &&
        myTeam != lot['team_id'];
    final phase = !countdownRunning
        ? 'WAITING FOR COUNTDOWN'
        : time == 0
            ? 'CLOSING...'
            : time <= 5
                ? 'GOING TWICE!'
                : 'GOING ONCE!';
    final franchiseId = (lot['franchise_id'] as String).toLowerCase();
    final franchiseColor = Color(AppConfig.iplColors[franchiseId] ?? 0xFF0284C7);

    return CleanCard(
      margin: const EdgeInsets.only(bottom: 14),
      borderColor: franchiseColor.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: (time <= 5 && countdownRunning ? AppTheme.accentRed : AppTheme.accentGold)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  phase,
                  style: TextStyle(
                    color: time <= 5 && countdownRunning ? AppTheme.accentRed : AppTheme.accentGold,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: franchiseColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${lot['role']} • ${franchiseId.toUpperCase()}',
                  style: TextStyle(color: franchiseColor, fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            lot['player_name'] as String,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.border),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bid == null ? 'OPENING BID' : 'CURRENT HIGHEST BID',
                      style: const TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      bid == null ? 'No bids placed yet' : '${lot['team_name']}',
                      style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                AnimatedCounter(
                  value: bid ?? opening,
                  prefix: '₹',
                  suffix: 'L',
                  style: const TextStyle(color: AppTheme.accentGreen, fontSize: 24, fontWeight: FontWeight.w900),
                ),
              ],
            ),
          ),
          if (myTeam == null) ...[
            const SizedBox(height: 10),
            const Text(
              'A fantasy team assignment is required to place a bid.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 14),
          if (canStartCountdown && !countdownRunning) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _requestInProgress || _animating
                    ? null
                    : () => _refresh({
                          'action': 'start_countdown',
                          'lot_id': lot['id'],
                          'expected_bid': bid,
                        }),
                icon: const Icon(Icons.timer_outlined),
                label: const Text('Start 10-second countdown'),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (myTeam != null)
            Row(
              children: [
                for (var i = 0; i < bids.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: canBid
                          ? () => _refresh({
                                'action': 'bid',
                                'lot_id': lot['id'],
                                'team_id': myTeam,
                                'amount': bids[i],
                              })
                          : null,
                      icon: const Icon(Icons.gavel_rounded, size: 17),
                      label: Text('Bid ₹${bids[i]}L'),
                    ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _resultCard(Map<String, dynamic> last) {
    final isSold = last['status'] == 'sold';
    final isUnsold = last['status'] == 'unsold';
    final color = isSold
        ? AppTheme.accentGreen
        : isUnsold
            ? AppTheme.accentRed
            : AppTheme.accentGold;
    final message = switch (last['status']) {
      'sold' => "Sold to ${last['team_name']} for ₹${last['bid']}L",
      'unsold' => 'Went Unsold — moved to unsold pool',
      _ => last['failure']?.toString() ?? 'Sale could not be completed.',
    };

    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color),
          ),
          child: Text(
            isSold ? 'SOLD' : (isUnsold ? 'UNSOLD' : 'NOTICE'),
            style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 11),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                last['player_name'] as String,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: AppTheme.textPrimary),
              ),
              Text(message, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _spinControls(List<Map<String, dynamic>> franchises, bool active) {
    return CleanCard(
      margin: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SPIN FOR NEXT LOT',
            style: TextStyle(color: AppTheme.primaryNeon, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _role ?? '',
            decoration: const InputDecoration(labelText: 'Asset type'),
            items: const [
              DropdownMenuItem(value: '', child: Text('All assets')),
              DropdownMenuItem(value: 'BAT', child: Text('Batters')),
              DropdownMenuItem(value: 'BOWL', child: Text('Bowlers')),
              DropdownMenuItem(value: 'WK', child: Text('Wicketkeepers')),
              DropdownMenuItem(value: 'AR', child: Text('All-rounders')),
              DropdownMenuItem(value: 'TEAM', child: Text('IPL franchises')),
            ],
            onChanged: (role) => setState(() => _role = role),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _franchise ?? '',
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'IPL franchise'),
            items: [
              const DropdownMenuItem(value: '', child: Text('All IPL franchises')),
              for (final franchise in franchises)
                DropdownMenuItem(
                    value: franchise['id'] as String,
                    child: Text(franchise['name'] as String)),
            ],
            onChanged: (id) => setState(() => _franchise = id),
          ),
          const SizedBox(height: 6),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Spin from the unsold list', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            value: _retry,
            onChanged: (value) => setState(() => _retry = value),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: active || _requestInProgress
                  ? null
                  : () => _refresh({
                        'action': 'spin',
                        if (_role?.isNotEmpty == true) 'role': _role,
                        if (_franchise?.isNotEmpty == true) 'franchise': _franchise,
                        'retry': _retry,
                      }),
              icon: const Icon(Icons.casino_outlined),
              label: const Text('Spin Wheel'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dramatic SOLD! / UNSOLD! Stamp Animation Banner
class _AnimatedOutcomeStamp extends StatefulWidget {
  final Map<String, dynamic> result;
  final VoidCallback onDismiss;

  const _AnimatedOutcomeStamp({
    super.key,
    required this.result,
    required this.onDismiss,
  });

  @override
  State<_AnimatedOutcomeStamp> createState() => _AnimatedOutcomeStampState();
}

class _AnimatedOutcomeStampState extends State<_AnimatedOutcomeStamp>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _stampScale;
  late final Animation<double> _shake;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _stampScale = Tween<double>(begin: 2.2, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.elasticOut),
    );
    _shake = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0, end: -8), weight: 1),
      TweenSequenceItem(tween: Tween(begin: -8, end: 8), weight: 2),
      TweenSequenceItem(tween: Tween(begin: 8, end: -4), weight: 2),
      TweenSequenceItem(tween: Tween(begin: -4, end: 0), weight: 1),
    ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isSold = widget.result['status'] == 'sold';
    final color = isSold ? AppTheme.accentGreen : AppTheme.accentRed;
    final playerName = widget.result['player_name']?.toString() ?? 'Player';
    final subtitle = isSold
        ? "Sold to ${widget.result['team_name']} for ₹${widget.result['bid']}L"
        : 'Moved to Unsold Pool';

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.translate(
          offset: isSold ? Offset.zero : Offset(_shake.value, 0),
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isSold
                    ? [const Color(0xFFECFDF5), const Color(0xFFD1FAE5)]
                    : [const Color(0xFFFEF2F2), const Color(0xFFFEE2E2)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: color, width: 1.8),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.22),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              children: [
                Transform.scale(
                  scale: _stampScale.value,
                  child: Transform.rotate(
                    angle: -0.14,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isSold ? Icons.gavel_rounded : Icons.close_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            isSold ? 'SOLD!' : 'UNSOLD',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: 13,
                              letterSpacing: 1,
                            ),
                          ),
                        ],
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
                        playerName,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: color,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: widget.onDismiss,
                  icon: Icon(Icons.close, size: 18, color: color),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Interactive Pool Browser inside the Catalog Dialog with live count & search
class _PoolBrowser extends StatefulWidget {
  final List<Map<String, dynamic>> players;
  const _PoolBrowser({required this.players});

  @override
  State<_PoolBrowser> createState() => _PoolBrowserState();
}

class _PoolBrowserState extends State<_PoolBrowser> {
  String _query = '';
  String _role = 'ALL';

  @override
  Widget build(BuildContext context) {
    final roles = <String>{
      'ALL',
      ...widget.players.map((p) => (p['role'] ?? '').toString().toUpperCase()).where((r) => r.isNotEmpty),
    }.toList();

    final filtered = widget.players.where((p) {
      final name = (p['name'] ?? '').toString().toLowerCase();
      final fId = (p['franchise_id'] ?? '').toString().toLowerCase();
      final r = (p['role'] ?? '').toString().toUpperCase();
      final matchesQ = _query.isEmpty || name.contains(_query) || fId.contains(_query);
      final matchesR = _role == 'ALL' || r == _role;
      return matchesQ && matchesR;
    }).toList();

    return Column(
      children: [
        TextField(
          decoration: const InputDecoration(
            hintText: 'Search player or IPL team...',
            prefixIcon: Icon(Icons.search),
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Showing ${filtered.length} of ${widget.players.length}',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppTheme.primaryNeon),
            ),
            DropdownButton<String>(
              value: _role,
              isDense: true,
              underline: const SizedBox.shrink(),
              items: roles.map((r) => DropdownMenuItem(value: r, child: Text(r, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)))).toList(),
              onChanged: (v) {
                if (v != null) setState(() => _role = v);
              },
            ),
          ],
        ),
        const Divider(),
        Expanded(
          child: ListView.builder(
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final player = filtered[index];
              return ListTile(
                dense: true,
                title: Text(player['name'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text("${player['role']} · ${player['franchise_id']}"),
                trailing: Text(
                  "₹${player['base_price']}L",
                  style: const TextStyle(color: AppTheme.accentGreen, fontWeight: FontWeight.w800),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AuctionWheel extends CustomPainter {
  const _AuctionWheel(this.names);

  final List<String> names;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final slice = 2 * math.pi / names.length;
    final rect = Rect.fromCircle(center: center, radius: radius);
    const colors = [
      Color(0xFF0284C7),
      Color(0xFF059669),
      Color(0xFF7C3AED),
      Color(0xFFD97706),
    ];
    for (var i = 0; i < names.length; i++) {
      final angle = -math.pi / 2 + i * slice;
      canvas.drawArc(rect, angle - slice / 2, slice, true,
          Paint()..color = colors[i % colors.length]);
      canvas.drawArc(
        rect,
        angle - slice / 2,
        slice,
        true,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      final label = TextPainter(
        text: TextSpan(
            text: names[i],
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: radius * .67);
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle);
      label.paint(canvas, Offset(radius * .22, -label.height / 2));
      canvas.restore();
      label.dispose();
    }
    // Center hub cap
    canvas.drawCircle(center, 18, Paint()..color = Colors.white);
    canvas.drawCircle(center, 12, Paint()..color = AppTheme.textPrimary);
  }

  @override
  bool shouldRepaint(_AuctionWheel oldDelegate) => oldDelegate.names != names;
}
