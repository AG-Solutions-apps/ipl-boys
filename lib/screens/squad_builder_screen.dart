import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../models/fpl_team.dart';
import '../models/player.dart';
import '../services/api_service.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/app_drawer.dart';

class SquadBuilderScreen extends StatefulWidget {
  final String? initialTeamId;

  const SquadBuilderScreen({super.key, this.initialTeamId});

  @override
  State<SquadBuilderScreen> createState() => _SquadBuilderScreenState();
}

class _SquadBuilderScreenState extends State<SquadBuilderScreen> {
  final ApiService _api = ApiService();
  bool _isLoading = true;
  bool _isSaving = false;
  bool _pitchView = true;

  List<FplTeam> _teams = [];
  FplTeam? _selectedTeam;
  Map<String, Player> _playerMap = {};

  List<String> _startingXi = [];
  List<String> _substitutes = [];
  String? _captain;
  String? _viceCaptain;
  String? _activeGameweekId;
  String? _selectedChip;
  String? _chipTargetPlayerId;
  String? _chipTargetTeamId;
  int _requiredXiSize = 11;
  List<String> _enabledChips = [];
  List<Map<String, dynamic>> _assignments = [];
  List<Map<String, dynamic>> _loans = [];
  List<String> _eligiblePlayerIds = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final auth = Provider.of<AuthService>(context, listen: false);

    final userId = auth.currentUser?['id']?.toString();
    final leagueId = auth.activeProfileId;
    final teamAssignments = userId == null
        ? const <dynamic>[]
        : await _api.queryTable('user_team_assignments', filters: {
            'user_id': userId,
            'profile_id': leagueId,
          });
    final teamIds = {
      for (final row in teamAssignments)
        if (row['user_id']?.toString() == userId && row['team_id'] != null)
          row['team_id'].toString(),
    };
    final teams = teamIds.isEmpty
        ? <FplTeam>[]
        : (await _api.getFplTeams(profileId: leagueId))
            .where((team) => teamIds.contains(team.id))
            .toList();
    final players = await _api.getPlayers();
    final gameweeks = await _api.getGameweeks();
    final profiles = await _api.queryTable('game_profiles', filters: {'id': auth.activeProfileId}, limit: 1);
    final assignments = await _api.queryTable('player_assignments', filters: {'profile_id': auth.activeProfileId});
    final loans = await _api.queryTable('player_loans', filters: {'profile_id': auth.activeProfileId});
    final config = profiles.isNotEmpty ? profiles.first as Map<String, dynamic> : <String, dynamic>{};
    dynamic rawChips = config['enabled_chips'];
    if (rawChips is String) {
      try { rawChips = jsonDecode(rawChips); } catch (_) { rawChips = []; }
    }
    final enabled = rawChips is List ? rawChips.map((chip) => chip.toString()).toList() : <String>[];
    final pMap = {for (var p in players) p.id: p};

    final preferredTeamId = widget.initialTeamId ?? auth.activeTeamId;
    final initialTeam = teams.where((team) => team.id == preferredTeamId).firstOrNull
        ?? teams.firstOrNull;

    if (mounted) {
      setState(() {
        _teams = teams;
        _playerMap = pMap;
        final activeWeeks = gameweeks.where((week) => week.isActive && !week.isLocked).toList();
        _activeGameweekId = activeWeeks.isEmpty ? null : activeWeeks.first.id;
        _requiredXiSize = activeWeeks.isNotEmpty && activeWeeks.first.number == 9 ? 5 : 11;
        _enabledChips = enabled;
        _assignments = assignments.cast<Map<String, dynamic>>();
        _loans = loans.cast<Map<String, dynamic>>();
        if (initialTeam != null) {
          _setTeam(initialTeam);
        } else {
          _selectedTeam = null;
        }
        _isLoading = false;
      });
    }
  }

  void _setTeam(FplTeam team) {
    setState(() {
      _selectedTeam = team;
      final owned = _assignments.where((row) => row['fpl_team_id']?.toString() == team.id).map((row) => row['player_id']?.toString()).whereType<String>();
      final borrowed = _loans.where((row) => row['borrower_team_id']?.toString() == team.id && !(row['loan_returned'] == true || row['loan_returned'] == 1 || row['loan_returned'] == '1')).map((row) => row['player_id']?.toString()).whereType<String>();
      _eligiblePlayerIds = {...owned, ...borrowed}
          .where((id) => _playerMap[id]?.role.toUpperCase() != 'TEAM')
          .toList();
      _startingXi = team.startingXi.where(_eligiblePlayerIds.contains).toList();
      _substitutes = team.substitutes.where(_eligiblePlayerIds.contains).toList();
      _captain = _startingXi.contains(team.captain) ? team.captain : null;
      _viceCaptain = _startingXi.contains(team.viceCaptain) ? team.viceCaptain : null;
      _selectedChip = null;
      _chipTargetPlayerId = null;
      _chipTargetTeamId = null;
      if (_activeGameweekId != null) {
        for (final entry in team.chips.entries) {
          final value = entry.value;
          if (value is Map && value['gameweek']?.toString() == _activeGameweekId && value['used'] == true) {
            _selectedChip = entry.key;
            _chipTargetPlayerId = value['targetPlayerId']?.toString();
            _chipTargetTeamId = value['targetTeamId']?.toString();
            break;
          }
        }
      }
    });
  }

  void _togglePlayer(String pid) {
    setState(() {
      if (_startingXi.contains(pid)) {
        if (_substitutes.length >= 18 - _requiredXiSize) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The substitute list has reached its roster limit.')));
          return;
        }
        _startingXi.remove(pid);
        _substitutes.add(pid);
        if (_captain == pid) _captain = null;
        if (_viceCaptain == pid) _viceCaptain = null;
      } else if (_substitutes.contains(pid)) {
        _substitutes.remove(pid);
        if (_startingXi.length < _requiredXiSize) {
          _startingXi.add(pid);
        } else {
          _substitutes.add(pid);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Starting XI can have at most $_requiredXiSize players.')));
        }
      } else if (_eligiblePlayerIds.contains(pid)) {
        if (_startingXi.length < _requiredXiSize) {
          _startingXi.add(pid);
        } else if (_substitutes.length < 18 - _requiredXiSize) {
          _substitutes.add(pid);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A squad can have at most 18 players.')));
        }
      }
    });
  }

  void _swapPlayers(String outPid, String inPid) {
    setState(() {
      final xiIndex = _startingXi.indexOf(outPid);
      if (xiIndex == -1) return;
      _startingXi[xiIndex] = inPid;
      final subIndex = _substitutes.indexOf(inPid);
      if (subIndex != -1) {
        _substitutes[subIndex] = outPid;
      } else {
        _substitutes.add(outPid);
      }
      if (_captain == outPid) _captain = inPid;
      if (_viceCaptain == outPid) _viceCaptain = inPid;
    });
  }

  Future<void> _saveLineup() async {
    if (_selectedTeam == null) return;
    setState(() => _isSaving = true);

    final chips = Map<String, dynamic>.from(_selectedTeam!.chips);
    for (final entry in chips.entries.toList()) {
      final value = entry.value;
      if (value is Map && value['gameweek']?.toString() == _activeGameweekId) {
        chips[entry.key] = {...Map<String, dynamic>.from(value), 'used': entry.key == _selectedChip};
      }
    }
    if (_selectedChip != null && _activeGameweekId != null) {
      chips[_selectedChip!] = {
        'gameweek': _activeGameweekId, 'used': true,
        if (_selectedChip == 'MMC') 'targetPlayerId': _chipTargetPlayerId,
        if (_selectedChip == 'STRADDLE') 'targetTeamId': _chipTargetTeamId,
      };
    }

    final success = await _api.saveSquadLineup(
      teamId: _selectedTeam!.id,
      startingXi: _startingXi,
      substitutes: _substitutes,
      captain: _captain,
      viceCaptain: _viceCaptain,
      chips: chips,
    );

    if (mounted) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(success ? 'Lineup successfully saved to backend!' : 'Failed to save lineup.'),
          backgroundColor: success ? AppTheme.accentGreen : AppTheme.accentRed,
        ),
      );
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String _shortName(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.length <= 1) return name;
    return '${parts.first[0]}. ${parts.last}';
  }

  void _openPlayerActionSheet(String pid) {
    final player = _playerMap[pid];
    final isCaptain = _captain == pid;
    final isViceCaptain = _viceCaptain == pid;
    final teamColor = Color(AppConfig.iplColors[player?.iplTeamId.toLowerCase() ?? ''] ?? 0xFF0284C7);
    final benchCandidates = _eligiblePlayerIds.where((id) => !_startingXi.contains(id)).toList();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: teamColor.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(color: teamColor, width: 2),
                      ),
                      child: Center(
                        child: Text(
                          _initials(player?.name ?? pid),
                          style: TextStyle(color: teamColor, fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            player?.name ?? 'Player $pid',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${player?.role ?? "N/A"} • ${(player?.iplTeamId ?? "").toUpperCase()} • ₹${player?.basePrice ?? 0}L',
                            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            if (_captain == pid) {
                              _captain = null;
                            } else {
                              _captain = pid;
                              if (_viceCaptain == pid) _viceCaptain = null;
                            }
                          });
                          Navigator.pop(sheetCtx);
                        },
                        style: OutlinedButton.styleFrom(
                          backgroundColor: isCaptain ? AppTheme.accentGold : AppTheme.surface,
                          foregroundColor: isCaptain ? Colors.white : AppTheme.accentGold,
                          side: const BorderSide(color: AppTheme.accentGold, width: 1.5),
                        ),
                        icon: const Icon(Icons.star_rounded, size: 18),
                        label: Text(isCaptain ? 'Captain (2x)' : 'Make Captain'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          setState(() {
                            if (_viceCaptain == pid) {
                              _viceCaptain = null;
                            } else {
                              _viceCaptain = pid;
                              if (_captain == pid) _captain = null;
                            }
                          });
                          Navigator.pop(sheetCtx);
                        },
                        style: OutlinedButton.styleFrom(
                          backgroundColor: isViceCaptain ? AppTheme.primaryNeon : AppTheme.surface,
                          foregroundColor: isViceCaptain ? Colors.white : AppTheme.primaryNeon,
                          side: const BorderSide(color: AppTheme.primaryNeon, width: 1.5),
                        ),
                        icon: const Icon(Icons.bolt_rounded, size: 18),
                        label: Text(isViceCaptain ? 'Vice-Capt (1.5x)' : 'Make VC'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      _togglePlayer(pid);
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.accentRed,
                      side: BorderSide(color: AppTheme.accentRed.withValues(alpha: 0.45)),
                    ),
                    icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                    label: const Text('Move to Bench'),
                  ),
                ),
                if (benchCandidates.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'SWAP WITH BENCH PLAYER',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppTheme.textMuted, letterSpacing: 0.8),
                  ),
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 190),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: benchCandidates.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, idx) {
                        final bId = benchCandidates[idx];
                        final bPlayer = _playerMap[bId];
                        final bColor = Color(AppConfig.iplColors[bPlayer?.iplTeamId.toLowerCase() ?? ''] ?? 0xFF0284C7);
                        return InkWell(
                          onTap: () {
                            Navigator.pop(sheetCtx);
                            _swapPlayers(pid, bId);
                          },
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceAlt,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.border),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: bColor.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    (bPlayer?.role ?? 'PL').toUpperCase(),
                                    style: TextStyle(color: bColor, fontSize: 10, fontWeight: FontWeight.w800),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    bPlayer?.name ?? bId,
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.textPrimary),
                                  ),
                                ),
                                const Icon(Icons.swap_horiz_rounded, color: AppTheme.accentGreen, size: 20),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final xiReady = _startingXi.length == _requiredXiSize;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Squad Builder'),
        actions: [
          if (!_isLoading && _selectedTeam != null) ...[
            IconButton(
              tooltip: _pitchView ? 'Switch to List View' : 'Switch to Pitch View',
              icon: Icon(_pitchView ? Icons.view_list_rounded : Icons.stadium_rounded),
              onPressed: () => setState(() => _pitchView = !_pitchView),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.icon(
                onPressed: _isSaving ? null : _saveLineup,
                icon: _isSaving
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_rounded, size: 17),
                label: const Text('SAVE'),
              ),
            ),
          ],
        ],
      ),
      drawer: const AppDrawer(),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primaryNeon))
          : _teams.isEmpty
              ? Center(
                  child: CleanCard(
                    margin: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sports_cricket_outlined, size: 48, color: AppTheme.textMuted),
                        const SizedBox(height: 12),
                        const Text(
                          'No team assigned in this league',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Ask your league lead or switch league profile in the drawer.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    // Top Team Selector + XI Status Bar
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                      decoration: const BoxDecoration(
                        color: AppTheme.surface,
                        border: Border(bottom: BorderSide(color: AppTheme.border)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12),
                                  decoration: BoxDecoration(
                                    color: AppTheme.surfaceAlt,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppTheme.border),
                                  ),
                                  child: DropdownButtonHideUnderline(
                                    child: DropdownButton<FplTeam>(
                                      isExpanded: true,
                                      value: _selectedTeam,
                                      dropdownColor: AppTheme.surface,
                                      items: _teams.map((t) {
                                        return DropdownMenuItem<FplTeam>(
                                          value: t,
                                          child: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
                                        );
                                      }).toList(),
                                      onChanged: (newTeam) {
                                        if (newTeam != null) _setTeam(newTeam);
                                      },
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 280),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: xiReady
                                      ? AppTheme.accentGreen.withValues(alpha: 0.12)
                                      : AppTheme.accentGold.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: xiReady ? AppTheme.accentGreen : AppTheme.accentGold,
                                  ),
                                ),
                                child: Text(
                                  'XI ${_startingXi.length}/$_requiredXiSize',
                                  style: TextStyle(
                                    color: xiReady ? AppTheme.accentGreen : AppTheme.accentGold,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _buildRoleCompositionBar(),
                        ],
                      ),
                    ),

                    if (_enabledChips.isNotEmpty && _activeGameweekId != null)
                      _buildChipSelector(),

                    Expanded(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        child: _pitchView ? _buildPitchAndBenchView() : _buildListView(),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildRoleCompositionBar() {
    int wk = 0, bat = 0, ar = 0, bowl = 0;
    for (final pid in _startingXi) {
      final r = (_playerMap[pid]?.role ?? '').toUpperCase();
      if (r.contains('WK')) {
        wk++;
      } else if (r.contains('AR') || r.contains('ALL')) {
        ar++;
      } else if (r.contains('BOWL')) {
        bowl++;
      } else {
        bat++;
      }
    }

    Widget pill(String label, int count, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Text(
            '$label $count',
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800),
          ),
        );

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        pill('WK', wk, AppTheme.accentPurple),
        pill('BAT', bat, AppTheme.primaryNeon),
        pill('AR', ar, AppTheme.accentGold),
        pill('BOWL', bowl, AppTheme.accentGreen),
      ],
    );
  }

  Widget _buildChipSelector() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      decoration: const BoxDecoration(
        color: AppTheme.surfaceAlt,
        border: Border(bottom: BorderSide(color: AppTheme.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'ACTIVE GAMEWEEK CHIP (OPTIONAL)',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.7),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('None'),
                    selected: _selectedChip == null,
                    onSelected: (_) => setState(() => _selectedChip = null),
                  ),
                ),
                ..._enabledChips.map((chip) {
                  final selected = _selectedChip == chip;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      avatar: Icon(
                        chip == 'TC'
                            ? Icons.star_rounded
                            : chip == 'H11'
                                ? Icons.shield_rounded
                                : Icons.auto_awesome_rounded,
                        size: 15,
                        color: selected ? Colors.white : AppTheme.primaryNeon,
                      ),
                      label: Text(chip),
                      selected: selected,
                      selectedColor: AppTheme.primaryNeon,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppTheme.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                      onSelected: (_) => setState(() => _selectedChip = selected ? null : chip),
                    ),
                  );
                }),
              ],
            ),
          ),
          if (_selectedChip == 'MMC') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _chipTargetPlayerId,
              decoration: const InputDecoration(labelText: 'Magic Mirror target player'),
              items: _assignments.where((row) => row['fpl_team_id']?.toString() != _selectedTeam?.id).map((row) {
                final id = row['player_id']?.toString() ?? '';
                return DropdownMenuItem(value: id, child: Text(_playerMap[id]?.name ?? id));
              }).toList(),
              onChanged: (value) => setState(() => _chipTargetPlayerId = value),
            ),
          ],
          if (_selectedChip == 'STRADDLE') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _chipTargetTeamId,
              decoration: const InputDecoration(labelText: 'Straddle target team'),
              items: _teams.where((team) => team.id != _selectedTeam?.id).map((team) => DropdownMenuItem(value: team.id, child: Text(team.name))).toList(),
              onChanged: (value) => setState(() => _chipTargetTeamId = value),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPitchAndBenchView() {
    final wkList = <String>[];
    final batList = <String>[];
    final arList = <String>[];
    final bowlList = <String>[];

    for (final pid in _startingXi) {
      final role = (_playerMap[pid]?.role ?? '').toUpperCase();
      if (role.contains('WK')) {
        wkList.add(pid);
      } else if (role.contains('AR') || role.contains('ALL')) {
        arList.add(pid);
      } else if (role.contains('BOWL')) {
        bowlList.add(pid);
      } else {
        batList.add(pid);
      }
    }

    final availablePool = _eligiblePlayerIds
        .where((pid) => !_startingXi.contains(pid) && !_substitutes.contains(pid))
        .toList();

    return ListView(
      key: const ValueKey('pitch_view'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        // Interactive Cricket Ground Pitch
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF14532D).withValues(alpha: 0.22),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: CustomPaint(
              painter: _CricketPitchPainter(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 18),
                child: Column(
                  children: [
                    _pitchRowHeader('WICKETKEEPERS'),
                    _buildPitchRoleRow(wkList, emptyHint: 'Tap a WK from bench'),
                    const SizedBox(height: 14),
                    _pitchRowHeader('BATTERS'),
                    _buildPitchRoleRow(batList, emptyHint: 'Add batters to XI'),
                    const SizedBox(height: 14),
                    _pitchRowHeader('ALL-ROUNDERS'),
                    _buildPitchRoleRow(arList, emptyHint: 'Add all-rounders to XI'),
                    const SizedBox(height: 14),
                    _pitchRowHeader('BOWLERS'),
                    _buildPitchRoleRow(bowlList, emptyHint: 'Add bowlers to XI'),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Center(
          child: Text(
            'Tap any player on the pitch to set Captain (C), Vice-Captain (VC) or swap',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(height: 18),

        // Substitutes Dugout
        _sectionTitle('SUBSTITUTES BENCH (${_substitutes.length})', AppTheme.textPrimary),
        const SizedBox(height: 8),
        if (_substitutes.isEmpty)
          CleanCard(
            child: const Center(
              child: Text('No substitutes selected yet.', style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
            ),
          )
        else
          ..._substitutes.map((pid) => _buildPlayerRow(pid, isStarting: false)),

        if (availablePool.isNotEmpty) ...[
          const SizedBox(height: 18),
          _sectionTitle('AVAILABLE SQUAD POOL (${availablePool.length})', AppTheme.textSecondary),
          const SizedBox(height: 8),
          ...availablePool.map((pid) => _buildPlayerRow(pid, isStarting: false, isSubstitute: false)),
        ],
      ],
    );
  }

  Widget _pitchRowHeader(String label) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  Widget _buildPitchRoleRow(List<String> pids, {required String emptyHint}) {
    if (pids.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          emptyHint,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 11, fontStyle: FontStyle.italic),
        ),
      );
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: pids.map((pid) => _buildPitchPlayerNode(pid)).toList(),
    );
  }

  Widget _buildPitchPlayerNode(String pid) {
    final player = _playerMap[pid];
    final name = player?.name ?? pid;
    final teamId = (player?.iplTeamId ?? '').toLowerCase();
    final teamColor = Color(AppConfig.iplColors[teamId] ?? 0xFF0284C7);
    final isCaptain = _captain == pid;
    final isViceCaptain = _viceCaptain == pid;

    return GestureDetector(
      onTap: () => _openPlayerActionSheet(pid),
      child: AnimatedScale(
        scale: isCaptain || isViceCaptain ? 1.05 : 1.0,
        duration: const Duration(milliseconds: 200),
        child: SizedBox(
          width: 74,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [teamColor, teamColor.withValues(alpha: 0.78)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isCaptain
                            ? AppTheme.accentGold
                            : isViceCaptain
                                ? const Color(0xFF38BDF8)
                                : Colors.white,
                        width: isCaptain || isViceCaptain ? 2.8 : 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.30),
                          blurRadius: 6,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        _initials(name),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  if (isCaptain || isViceCaptain)
                    Positioned(
                      right: -4,
                      top: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: isCaptain ? AppTheme.accentGold : AppTheme.primaryNeon,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                        child: Text(
                          isCaptain ? 'C' : 'V',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: Text(
                  _shortName(name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${teamId.toUpperCase()} • ₹${player?.basePrice ?? 0}L',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildListView() {
    return ListView(
      key: const ValueKey('list_view'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: _sectionTitle('STARTING ELEVEN (${_startingXi.length}/$_requiredXiSize)', AppTheme.primaryNeon),
        ),
        ..._startingXi.map((pid) => _buildPlayerRow(pid, isStarting: true)),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: _sectionTitle('SUBSTITUTES (${_substitutes.length})', AppTheme.textPrimary),
        ),
        ..._substitutes.map((pid) => _buildPlayerRow(pid, isStarting: false)),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: _sectionTitle('AVAILABLE SQUAD PLAYERS', AppTheme.textSecondary),
        ),
        ..._eligiblePlayerIds
            .where((pid) => !_startingXi.contains(pid) && !_substitutes.contains(pid))
            .map((pid) => _buildPlayerRow(pid, isStarting: false, isSubstitute: false)),
      ],
    );
  }

  Widget _sectionTitle(String text, Color color) {
    return Text(
      text,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.8),
    );
  }

  Widget _buildPlayerRow(String pid, {required bool isStarting, bool isSubstitute = true}) {
    final player = _playerMap[pid];
    final isCaptain = _captain == pid;
    final isViceCaptain = _viceCaptain == pid;
    final teamColor = Color(AppConfig.iplColors[player?.iplTeamId.toLowerCase() ?? ''] ?? 0xFF0284C7);

    return CleanCard(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        children: [
          IconButton(
            icon: Icon(
              isStarting
                  ? Icons.arrow_downward_rounded
                  : (isSubstitute ? Icons.arrow_upward_rounded : Icons.add_circle_outline_rounded),
              color: isStarting ? AppTheme.accentRed : AppTheme.accentGreen,
              size: 21,
            ),
            onPressed: () => _togglePlayer(pid),
            tooltip: isStarting ? 'Move to bench' : (isSubstitute ? 'Move to Starting XI' : 'Add to squad'),
          ),
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: teamColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Center(
              child: Text(
                (player?.role ?? 'PL').toUpperCase(),
                style: TextStyle(color: teamColor, fontSize: 10, fontWeight: FontWeight.w800),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  player?.name ?? 'Player $pid',
                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 14),
                ),
                Text(
                  '${(player?.iplTeamId ?? "").toUpperCase()} • ₹${player?.basePrice ?? 0}L',
                  style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (isStarting) ...[
            GestureDetector(
              onTap: () {
                setState(() {
                  if (_captain == pid) {
                    _captain = null;
                  } else {
                    _captain = pid;
                    if (_viceCaptain == pid) _viceCaptain = null;
                  }
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: isCaptain ? AppTheme.accentGold : AppTheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.accentGold),
                ),
                child: Text(
                  'C',
                  style: TextStyle(
                    color: isCaptain ? Colors.white : AppTheme.accentGold,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () {
                setState(() {
                  if (_viceCaptain == pid) {
                    _viceCaptain = null;
                  } else {
                    _viceCaptain = pid;
                    if (_captain == pid) _captain = null;
                  }
                });
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: isViceCaptain ? AppTheme.primaryNeon : AppTheme.surface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.primaryNeon),
                ),
                child: Text(
                  'VC',
                  style: TextStyle(
                    color: isViceCaptain ? Colors.white : AppTheme.primaryNeon,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// CustomPainter rendering a realistic stadium cricket pitch with outfield stripes,
/// boundary rope, 30-yard circle, central pitch strip, creases, and stumps.
class _CricketPitchPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Lush striped outfield
    final basePaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF15803D), Color(0xFF16A34A), Color(0xFF15803D)],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(rect);
    canvas.drawRect(rect, basePaint);

    // Subtle horizontal mowed grass stripes
    final stripePaint = Paint()..color = Colors.white.withValues(alpha: 0.05);
    const stripeCount = 10;
    final stripeH = size.height / stripeCount;
    for (int i = 0; i < stripeCount; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, i * stripeH, size.width, stripeH), stripePaint);
    }

    // Outer boundary oval
    final boundaryPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(10), const Radius.circular(20)),
      boundaryPaint,
    );

    // 30-yard inner circle
    final center = size.center(Offset.zero);
    final innerCirclePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawOval(
      Rect.fromCenter(center: center, width: size.width * 0.72, height: size.height * 0.68),
      innerCirclePaint,
    );

    // Central sandy cricket pitch strip
    final pitchRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 54, height: size.height * 0.42),
      const Radius.circular(6),
    );
    canvas.drawRRect(pitchRect, Paint()..color = const Color(0xFFE6C891).withValues(alpha: 0.32));
    canvas.drawRRect(
      pitchRect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Popping creases
    final creasePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 1.4;
    final topCreaseY = center.dy - size.height * 0.16;
    final botCreaseY = center.dy + size.height * 0.16;
    canvas.drawLine(Offset(center.dx - 24, topCreaseY), Offset(center.dx + 24, topCreaseY), creasePaint);
    canvas.drawLine(Offset(center.dx - 24, botCreaseY), Offset(center.dx + 24, botCreaseY), creasePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
