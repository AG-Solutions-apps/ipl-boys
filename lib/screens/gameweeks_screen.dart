import 'package:flutter/material.dart';
import '../models/gameweek.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_drawer.dart';
import 'ipl_details_screen.dart';

class GameweeksScreen extends StatefulWidget {
  const GameweeksScreen({super.key});

  @override
  State<GameweeksScreen> createState() => _GameweeksScreenState();
}

class _GameweeksScreenState extends State<GameweeksScreen> {
  final ApiService _api = ApiService();
  bool _isLoading = true;
  List<Gameweek> _gameweeks = [];
  List<IplRow> _fixtures = [];
  bool _fixtureError = false;

  @override
  void initState() {
    super.initState();
    _loadGameweeks();
  }

  Future<void> _loadGameweeks() async {
    setState(() => _isLoading = true);
    final list = await _api.getGameweeks();
    List<IplRow> fixtures = [];
    var fixtureError = false;
    try {
      fixtures = await _api.getIplFixtures();
    } catch (_) {
      fixtureError = true;
    }
    if (mounted) {
      setState(() {
        _gameweeks = list;
        _fixtures = fixtures;
        _fixtureError = fixtureError;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gameweeks & Schedule'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadGameweeks,
          ),
        ],
      ),
      drawer: const AppDrawer(),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.primaryNeon))
          : _gameweeks.isEmpty
              ? const Center(child: Text('No gameweeks found.'))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  itemCount: _gameweeks.length,
                  itemBuilder: (context, index) {
                    final gw = _gameweeks[index];
                    final fixtures = _fixtures.where((fixture) {
                      final date = fixture['date'] as String;
                      return gw.startDate != null &&
                          gw.endDate != null &&
                          date.compareTo(gw.startDate!
                                  .split('T')
                                  .first
                                  .split(' ')
                                  .first) >=
                              0 &&
                          date.compareTo(gw.endDate!
                                  .split('T')
                                  .first
                                  .split(' ')
                                  .first) <=
                              0;
                    }).toList();

                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      child: ListTile(
                        onTap: _fixtureError
                            ? _loadGameweeks
                            : () => Navigator.push<void>(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => GameweekFixturesScreen(
                                          gameweek: gw, fixtures: fixtures)),
                                ),
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: gw.isActive
                                ? AppTheme.accentGreen.withValues(alpha: 0.15)
                                : AppTheme.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                                color: gw.isActive
                                    ? AppTheme.accentGreen
                                    : AppTheme.border),
                          ),
                          child: Center(
                            child: Icon(
                              gw.isLocked ? Icons.lock : Icons.lock_open,
                              color: gw.isLocked
                                  ? AppTheme.accentGold
                                  : AppTheme.accentGreen,
                              size: 20,
                            ),
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              gw.name,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            if (gw.isActive) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.accentGreen,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'ACTIVE',
                                  style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          _fixtureError
                              ? 'Fixtures unavailable · tap to retry'
                              : '${fixtures.length} fixtures · ${gw.isLocked ? "Locked" : "Open for lineups"}',
                          style: const TextStyle(
                              color: AppTheme.textMuted, fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                      ),
                    );
                  },
                ),
    );
  }
}
