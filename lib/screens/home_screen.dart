import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/app_drawer.dart';
import 'scoreboard_screen.dart';
import 'fpl_teams_screen.dart';
import 'squad_builder_screen.dart';
import 'marketplace_screen.dart';
import 'trades_screen.dart';
import 'gameweeks_screen.dart';
import 'league_requests_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _api = ApiService();
  bool _isLoading = true;
  int _teamsCount = 0;
  int _playersCount = 0;
  int _tradesCount = 0;
  bool _backendOnline = false;
  String? _lastProfileId;
  bool _settingUpLeadTeam = false;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currentPid = Provider.of<AuthService>(context).activeProfileId;
    if (_lastProfileId != null && _lastProfileId != currentPid) {
      _lastProfileId = currentPid;
      _loadDashboardData();
    } else {
      _lastProfileId = currentPid;
    }
  }

  Future<void> _loadDashboardData() async {
    setState(() => _isLoading = true);
    final auth = Provider.of<AuthService>(context, listen: false);

    final online = await _api.testBackendConnection();
    final teams = await _api.getFplTeams(profileId: auth.activeProfileId);
    final players = await _api.getPlayers();
    final trades = await _api.getTrades(profileId: auth.activeProfileId);

    if (mounted) {
      setState(() {
        _backendOnline = online;
        _teamsCount = teams.length;
        _playersCount = players.length;
        _tradesCount = trades.length;
        _isLoading = false;
      });
    }
  }

  Future<void> _setupLeadTeam(AuthService auth) async {
    if (_settingUpLeadTeam) return;
    final profileId = auth.activeProfileId;
    setState(() => _settingUpLeadTeam = true);
    try {
      var name = auth.currentUser?['requested_team_name']?.toString() ?? '';
      final formKey = GlobalKey<FormState>();
      final teamName = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Set up my team'),
          content: Form(
            key: formKey,
            child: TextFormField(
              initialValue: name,
              maxLength: 255,
              decoration: const InputDecoration(labelText: 'Team name'),
              onChanged: (value) => name = value,
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter your team name'
                  : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, name.trim());
                }
              },
              child: const Text('Create team'),
            ),
          ],
        ),
      );
      if (!mounted || teamName == null) return;
      await _api.setupLeadTeam(teamName, profileId: profileId);
      await auth.refreshSession();
      if (mounted) await _loadDashboardData();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
        );
      }
    } finally {
      if (mounted) setState(() => _settingUpLeadTeam = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthService>(context);
    final myTeamId = auth.activeTeamId;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.appName),
        actions: [
          if (auth.isAppAdmin)
            IconButton(
              tooltip: 'League requests',
              icon: const Icon(Icons.pending_actions_rounded),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const LeagueRequestsScreen(),
                ),
              ),
            ),
          Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: _backendOnline
                  ? AppTheme.accentGreen.withValues(alpha: 0.12)
                  : AppTheme.accentRed.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: _backendOnline ? AppTheme.accentGreen : AppTheme.accentRed,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _backendOnline ? AppTheme.accentGreen : AppTheme.accentRed,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  _backendOnline ? 'LIVE ONLINE' : 'OFFLINE',
                  style: TextStyle(
                    color: _backendOnline ? AppTheme.accentGreen : AppTheme.accentRed,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      drawer: const AppDrawer(),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryNeon))
          : RefreshIndicator(
              onRefresh: () async {
                if (auth.isLoggedIn) {
                  try {
                    await auth.refreshSession();
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Unable to refresh your account')),
                      );
                    }
                  }
                }
                if (mounted) await _loadDashboardData();
              },
              color: AppTheme.primaryNeon,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Vibrant Hero League Card
                    FadeSlideIn(
                      index: 0,
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF0284C7), Color(0xFF0369A1), Color(0xFF1E3A8A)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF0284C7).withValues(alpha: 0.28),
                              blurRadius: 18,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(alpha: 0.18),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: const Text(
                                          'ACTIVE LEAGUE',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 1,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        auth.activeProfileName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 23,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.3,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (auth.isProfileAdmin && auth.activeLeagueCode != null) ...[
                                        const SizedBox(height: 8),
                                        InkWell(
                                          onTap: () async {
                                            final code = auth.activeLeagueCode!;
                                            await Clipboard.setData(ClipboardData(text: code));
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                SnackBar(
                                                  content: Text('League ID "$code" copied! Share it so members can join.'),
                                                  backgroundColor: AppTheme.accentGreen,
                                                  duration: const Duration(seconds: 2),
                                                ),
                                              );
                                            }
                                          },
                                          borderRadius: BorderRadius.circular(10),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: Colors.white.withValues(alpha: 0.16),
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    'League ID: ${auth.activeLeagueCode}',
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                    overflow: TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                const Icon(Icons.copy_rounded, color: Colors.white, size: 14),
                                                const SizedBox(width: 3),
                                                const Text(
                                                  'COPY',
                                                  style: TextStyle(
                                                    color: Color(0xFFFDE047),
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.16),
                                    shape: BoxShape.circle,
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
                                  ),
                                  child: const Icon(Icons.emoji_events_rounded, color: Color(0xFFFDE047), size: 30),
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            Row(
                              children: [
                                _metricBadge('TEAMS', _teamsCount, AppTheme.primaryNeon),
                                const SizedBox(width: 10),
                                _metricBadge('PLAYERS', _playersCount, AppTheme.accentGreen),
                                const SizedBox(width: 10),
                                _metricBadge('TRADES', _tradesCount, AppTheme.accentPurple),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (myTeamId != null ||
                        (auth.isProfileAdmin &&
                            auth.isApproved &&
                            (auth.currentUser?['assigned_profile_id']?.toString() == auth.activeProfileId ||
                                (auth.currentUser?['assigned_profile_id'] == null &&
                                    auth.activeLeagueCode != null))) ||
                        (auth.isLoggedIn && !auth.isAdmin && auth.currentUser?['awaiting_team'] == true)) ...[
                      const SizedBox(height: 14),
                      FadeSlideIn(
                        index: 1,
                        child: CleanCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          borderColor: AppTheme.primaryNeon.withValues(alpha: 0.35),
                          onTap: myTeamId == null
                              ? null
                              : () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => SquadBuilderScreen(initialTeamId: myTeamId),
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
                                      myTeamId != null
                                          ? (auth.currentUser?['assigned_team_name']?.toString() ?? 'My Squad')
                                          : (auth.isProfileAdmin ? 'Team Setup Required' : 'Pending Assignment'),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                        color: AppTheme.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      myTeamId != null
                                          ? 'Tap to open interactive Pitch Squad Builder'
                                          : (auth.isProfileAdmin
                                              ? 'Create your fantasy team for this league'
                                              : 'Waiting for team assignment'),
                                      style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              if (myTeamId != null)
                                const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: AppTheme.primaryNeon)
                              else if (auth.isProfileAdmin && auth.isApproved)
                                FilledButton(
                                  onPressed: _settingUpLeadTeam ? null : () => _setupLeadTeam(auth),
                                  child: const Text('Set Up'),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],

                    const SizedBox(height: 22),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'FANTASY HUB',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.8,
                          ),
                        ),
                        Text(
                          'Tap to explore',
                          style: TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Vivid Split-Style Hub Cards with Staggered Entrance
                    GridView.count(
                      crossAxisCount: 2,
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 1.02,
                      children: [
                        FadeSlideIn(
                          index: 1,
                          child: _navCard(
                            title: 'Scoreboard',
                            subtitle: 'Podium & live points',
                            imageAsset: 'assets/images/card-scoreboard.jpg',
                            color: AppTheme.accentGold,
                            icon: Icons.leaderboard_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ScoreboardScreen())),
                          ),
                        ),
                        FadeSlideIn(
                          index: 2,
                          child: _navCard(
                            title: 'Marketplace',
                            subtitle: 'Live auction & bids',
                            imageAsset: 'assets/images/card-marketplace.jpg',
                            color: AppTheme.accentGreen,
                            icon: Icons.gavel_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MarketplaceScreen())),
                          ),
                        ),
                        FadeSlideIn(
                          index: 3,
                          child: _navCard(
                            title: 'Squad Builder',
                            subtitle: 'Cricket pitch XI & C/VC',
                            imageAsset: 'assets/images/card-starting11.jpg',
                            color: AppTheme.primaryNeon,
                            icon: Icons.stadium_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SquadBuilderScreen())),
                          ),
                        ),
                        FadeSlideIn(
                          index: 4,
                          child: _navCard(
                            title: 'Trades Hub',
                            subtitle: 'Swaps & player loans',
                            imageAsset: 'assets/images/card-trades.jpg',
                            color: AppTheme.accentPurple,
                            icon: Icons.swap_horiz_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TradesScreen())),
                          ),
                        ),
                        FadeSlideIn(
                          index: 5,
                          child: _navCard(
                            title: 'FPL Teams',
                            subtitle: 'Inspect all rosters',
                            imageAsset: 'assets/images/card-fpl-teams.jpg',
                            color: const Color(0xFF2563EB),
                            icon: Icons.groups_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FplTeamsScreen())),
                          ),
                        ),
                        FadeSlideIn(
                          index: 6,
                          child: _navCard(
                            title: 'Gameweeks',
                            subtitle: 'Schedule & scorecards',
                            imageAsset: 'assets/images/card-fixtures.jpg',
                            color: const Color(0xFFEA580C),
                            icon: Icons.calendar_month_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GameweeksScreen())),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _metricBadge(String label, int value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6),
            ),
            const SizedBox(height: 2),
            AnimatedCounter(
              value: value,
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 20, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }

  Widget _navCard({
    required String title,
    required String subtitle,
    required String imageAsset,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Vivid Artwork Header
              Expanded(
                flex: 5,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      imageAsset,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(color: color.withValues(alpha: 0.15)),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            color.withValues(alpha: 0.15),
                            Colors.black.withValues(alpha: 0.35),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                    ),
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(11),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.14),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: Icon(icon, color: color, size: 19),
                      ),
                    ),
                  ],
                ),
              ),
              // Clean White Footer
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: const TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Icon(Icons.arrow_forward_rounded, size: 15, color: color),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
