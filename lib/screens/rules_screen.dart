import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_drawer.dart';

class RulesScreen extends StatefulWidget {
  const RulesScreen({super.key});

  @override
  State<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends State<RulesScreen> {
  final ApiService _api = ApiService();
  bool _isLoading = true;
  List<Map<String, dynamic>> _commissionComments = [];
  List<Map<String, dynamic>> _adminBonuses = [];

  @override
  void initState() {
    super.initState();
    _loadDynamicRulesData();
  }

  Future<void> _loadDynamicRulesData() async {
    setState(() => _isLoading = true);
    final auth = Provider.of<AuthService>(context, listen: false);

    final comments =
        await _api.getCommissionComments(profileId: auth.activeProfileId);
    final bonuses = await _api.getAdminBonuses(profileId: auth.activeProfileId);

    if (mounted) {
      setState(() {
        _commissionComments = comments;
        _adminBonuses = bonuses;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rules & League Notes'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadDynamicRulesData,
          ),
        ],
      ),
      drawer: const AppDrawer(),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primaryNeon))
          : RefreshIndicator(
              onRefresh: _loadDynamicRulesData,
              color: AppTheme.primaryNeon,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Dynamic Commissioner Announcements if available
                  if (_commissionComments.isNotEmpty) ...[
                    _dynamicSectionHeader(
                        'COMMISSIONER ANNOUNCEMENTS', AppTheme.accentGold),
                    ..._commissionComments.map((c) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c['title']?.toString() ?? 'Official Notice',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.accentGold),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                c['comment']?.toString() ??
                                    c['content']?.toString() ??
                                    '',
                                style: const TextStyle(
                                    color: AppTheme.textPrimary, fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                  ],

                  // Dynamic Admin Bonuses if configured in database
                  if (_adminBonuses.isNotEmpty) ...[
                    _dynamicSectionHeader(
                        'LEAGUE SPECIAL BONUSES', AppTheme.accentPurple),
                    ..._adminBonuses.map((b) {
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text(
                              b['reason']?.toString() ?? 'Bonus Point Rule',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          trailing: Text(
                            '+${b['points'] ?? 0} pts',
                            style: const TextStyle(
                                color: AppTheme.accentGreen,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),
                  ],

                  _ruleSection('BATTING POINTS', [
                    _ruleRow('Run scored', '+1'),
                    _ruleRow('Highest run milestone: 30 / 50 / 75 / 100',
                        '+5 / +15 / +20 / +30'),
                    _ruleRow('Duck (dismissed after facing a ball)', '−5'),
                    _ruleRow(
                        'Strike rate (10+ balls): below 100 / 100–149.99 / 150–169.99 / 170–199.99 / 200–249.99 / 250+',
                        '−10 / 0 / +5 / +10 / +20 / +25'),
                  ]),
                  const SizedBox(height: 16),
                  _ruleSection('BOWLING POINTS', [
                    _ruleRow('Bowler-credited wicket', '+20'),
                    _ruleRow('Maiden over', '+10'),
                    _ruleRow('Highest wicket milestone: 2 / 3 / 4 / 5+',
                        '+5 / +10 / +15 / +25'),
                    _ruleRow(
                        'Economy (7+ legal balls): up to 4 / 6 / 8 / 12 / above 12',
                        '+30 / +25 / +15 / 0 / −10'),
                  ]),
                  const SizedBox(height: 16),
                  _ruleSection('FIELDING & BONUSES', [
                    _ruleRow('Catch or stumping', '+10'),
                    _ruleRow('Run-out: direct / shared', '+10 / +5 each'),
                    _ruleRow('Player of the match', '+20'),
                    _ruleRow('Hat-trick / six sixes', '+100 / +200'),
                    _ruleRow('Franchise win / tie', '+50 / +25'),
                    _ruleRow('Negative points', 'League setting'),
                  ]),
                  const SizedBox(height: 16),
                  _ruleSection('CAPTAINS & CHIPS', [
                    _ruleRow('Captain (C)', '2×'),
                    _ruleRow('Vice-captain (VC)', '1.5×'),
                    _ruleRow('Triple Captain', '3× captain'),
                    _ruleRow('Heavy 11', 'Best 11, with C and VC included'),
                    _ruleRow('MMC', 'Mirror an eligible opponent player'),
                    _ruleRow('Straddle', 'League-recorded points transfer'),
                  ]),
                ],
              ),
            ),
    );
  }

  Widget _dynamicSectionHeader(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 1),
      ),
    );
  }

  Widget _ruleSection(String title, List<Widget> rows) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                  color: AppTheme.primaryNeon,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1),
            ),
            const SizedBox(height: 12),
            const Divider(color: AppTheme.border, height: 1),
            const SizedBox(height: 8),
            ...rows,
          ],
        ),
      ),
    );
  }

  Widget _ruleRow(String rule, String points) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
              child: Text(rule,
                  style: const TextStyle(
                      color: AppTheme.textPrimary, fontSize: 13))),
          const SizedBox(width: 12),
          Flexible(
              child: Text(points,
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                      color: AppTheme.accentGreen,
                      fontSize: 13,
                      fontWeight: FontWeight.bold))),
        ],
      ),
    );
  }
}
