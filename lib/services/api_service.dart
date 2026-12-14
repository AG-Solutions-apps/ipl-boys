import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/fpl_team.dart';
import '../models/player.dart';
import '../models/gameweek.dart';
import '../models/trade.dart';
import '../models/player_match_stat.dart';

class ApiService {
  final http.Client _client = http.Client();
  static String? authToken;

  /// Headers sent with each request
  Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (authToken != null && authToken!.isNotEmpty) {
      headers['Authorization'] = 'Bearer $authToken';
    }
    return headers;
  }

  /// =========================================================================
  /// AUTHENTICATION APIS
  /// =========================================================================

  /// Sign In with Email & Password
  Future<Map<String, dynamic>> login(String email, String password) async {
    try {
      final uri = Uri.parse('${AppConfig.cleanBaseUrl}/auth/login');
      final response = await _client.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
        }),
      ).timeout(const Duration(seconds: 15));

      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final token = decoded['session']?['access_token']?.toString();
        if (token != null) {
          authToken = token;
        }
        return {'success': true, 'data': decoded};
      } else {
        final msg = decoded['error'] ?? decoded['message'] ?? 'Login failed (${response.statusCode})';
        return {'success': false, 'error': msg.toString()};
      }
    } catch (e) {
      return {'success': false, 'error': 'Network connection error: $e'};
    }
  }

  /// Sign Up / Register New User
  Future<Map<String, dynamic>> signup(String email, String password, String displayName, {
    required String mobile,
    required String teamName,
    String? leagueName,
    String? leagueId,
  }) async {
    try {
      final uri = Uri.parse('${AppConfig.cleanBaseUrl}/auth/signup');
      final response = await _client.post(
        uri,
        headers: _headers,
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
          'mobile': mobile,
          'team_name': teamName,
          'league_lead': leagueName != null,
          if (leagueName != null) 'league_name': leagueName,
          if (leagueId != null) 'league_id': leagueId,
          'options': {
            'data': {
              'display_name': displayName.trim(),
            }
          }
        }),
      ).timeout(const Duration(seconds: 15));

      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final token = decoded['session']?['access_token']?.toString();
        if (token != null) {
          authToken = token;
        }
        return {'success': true, 'data': decoded};
      } else {
        final msg = decoded['error'] ?? decoded['message'] ?? 'Registration failed (${response.statusCode})';
        return {'success': false, 'error': msg.toString()};
      }
    } catch (e) {
      return {'success': false, 'error': 'Network connection error: $e'};
    }
  }

  Future<List<dynamic>> leagueRequests({String? id, bool? approve}) async {
    final base = '${AppConfig.cleanBaseUrl}/league-requests';
    final response = await (id == null
        ? _client.get(Uri.parse(base), headers: _headers)
        : _client.post(
            Uri.parse('$base/${Uri.encodeComponent(id)}'),
            headers: _headers,
            body: jsonEncode({'approve': approve}),
          )).timeout(const Duration(seconds: 15));
    final data = jsonDecode(response.body);
    if (response.statusCode >= 400) {
      throw Exception(data['message'] ?? 'Unable to update league requests');
    }
    return id == null ? data as List<dynamic> : const [];
  }

  Future<void> logout() async {
    try {
      await _client.post(Uri.parse('${AppConfig.cleanBaseUrl}/auth/logout'), headers: _headers)
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // Clear local credentials even if the device is offline.
    }
  }

  Future<Map<String, dynamic>> getCurrentUser() async {
    final response = await _client.get(Uri.parse('${AppConfig.cleanBaseUrl}/auth/user'), headers: _headers)
        .timeout(const Duration(seconds: 12));
    final decoded = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(decoded is Map ? (decoded['error'] ?? 'Session expired') : 'Session expired');
    }
    final user = decoded is Map ? decoded['user'] : null;
    if (user is! Map<String, dynamic>) throw Exception('Session is invalid');
    return user;
  }

  Future<void> setupLeadTeam(String teamName, {String? profileId}) async {
    final response = await _client.post(
      Uri.parse('${AppConfig.cleanBaseUrl}/auth/lead-team'),
      headers: _headers,
      body: jsonEncode({
        'team_name': teamName,
        if (profileId != null) 'profile_id': profileId,
      }),
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    final data = jsonDecode(response.body);
    throw Exception(data['error'] ?? data['message'] ?? 'Could not create your team.');
  }

  /// Core Dynamic GET query builder for any table
  Future<List<dynamic>> queryTable(
    String table, {
    Map<String, String>? filters,
    String? order,
    int? limit,
  }) async {
    try {
      final queryParams = <String, String>{};
      if (filters != null) {
        queryParams.addAll(filters);
      }
      if (order != null) {
        queryParams['order'] = order;
      }
      if (limit != null) {
        queryParams['limit'] = limit.toString();
      }

      final uri = Uri.parse('${AppConfig.cleanBaseUrl}/$table')
          .replace(queryParameters: queryParams.isEmpty ? null : queryParams);
      final response = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 15));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body);
        if (decoded is List) return decoded;
        if (decoded is Map && decoded['data'] is List) return decoded['data'];
        return [decoded];
      } else {
        print('API Notice [GET $table]: status ${response.statusCode}');
        return [];
      }
    } catch (e) {
      print('Network Exception [GET $table]: $e');
      return [];
    }
  }

  /// Core Dynamic POST query for insert/upsert
  Future<bool> insertRecord(String table, Map<String, dynamic> data) async {
    try {
      final uri = Uri.parse('${AppConfig.cleanBaseUrl}/$table');
      final response = await _client.post(
        uri,
        headers: _headers,
        body: jsonEncode(data),
      ).timeout(const Duration(seconds: 15));

      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      print('Network Exception [POST $table]: $e');
      return false;
    }
  }

  /// Core Dynamic PATCH query for updates
  Future<bool> updateRecord(String table, String id, Map<String, dynamic> data) async {
    try {
      final uri = Uri.parse('${AppConfig.cleanBaseUrl}/$table?eq[id]=$id');
      final response = await _client.patch(
        uri,
        headers: _headers,
        body: jsonEncode(data),
      ).timeout(const Duration(seconds: 15));

      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      print('Network Exception [PATCH $table]: $e');
      return false;
    }
  }

  /// =========================================================================
  /// DYNAMIC ENTITY APIS
  /// =========================================================================

  /// Fetch all Dynamic Profiles from live backend
  Future<List<Map<String, dynamic>>> getProfiles() async {
    if (authToken != null && authToken!.isNotEmpty) {
      try {
        final response = await _client.get(
          Uri.parse('${AppConfig.cleanBaseUrl}/auth/profiles'),
          headers: _headers,
        ).timeout(const Duration(seconds: 15));
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final decoded = jsonDecode(response.body);
          if (decoded is List) return decoded.cast<Map<String, dynamic>>();
        }
      } catch (e) {
        print('Could not fetch assigned profiles: $e');
      }
      return [];
    }
    var list = await queryTable('game_profiles');
    if (list.isEmpty) {
      list = await queryTable('profiles');
    }
    return list.cast<Map<String, dynamic>>();
  }

  /// Fetch all Dynamic IPL Teams from live backend
  Future<List<Map<String, dynamic>>> getIplTeams() async {
    final list = await queryTable('ipl_teams');
    return list.cast<Map<String, dynamic>>();
  }

  /// Fetch all IPL Players dynamically (sorted alphabetically by name)
  Future<List<Player>> getPlayers() async {
    final list = await queryTable('players', order: 'name.asc');
    return list.map((json) => Player.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Fetch Fantasy Teams scoped to active League Profile
  Future<List<FplTeam>> getFplTeams({String? profileId}) async {
    final filters = <String, String>{};
    if (profileId != null && profileId.isNotEmpty) {
      filters['profile_id'] = profileId;
    }
    final list = await queryTable('fpl_teams', filters: filters.isEmpty ? null : filters, order: 'sort_order.asc');
    return list.map((json) => FplTeam.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Fetch Single FPL Team by ID
  Future<FplTeam?> getFplTeamById(String teamId) async {
    final list = await queryTable('fpl_teams', filters: {'id': teamId}, limit: 1);
    if (list.isNotEmpty) {
      return FplTeam.fromJson(list.first as Map<String, dynamic>);
    }
    return null;
  }

  /// Fetch All Gameweeks dynamically (ordered by gameweek number)
  Future<List<Gameweek>> getGameweeks() async {
    final list = await queryTable('gameweeks', order: 'number.asc');
    return list.map((json) => Gameweek.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Fetch Trades dynamically for active profile
  Future<List<Trade>> getTrades({String? profileId}) async {
    final filters = <String, String>{};
    if (profileId != null && profileId.isNotEmpty) {
      filters['profile_id'] = profileId;
    }
    final list = await queryTable('trades', filters: filters.isEmpty ? null : filters, order: 'created_at.desc');
    return list.map((json) => Trade.fromJson(json as Map<String, dynamic>)).toList();
  }

  /// Fetch Player Match Stats dynamically
  Future<List<PlayerMatchStat>> getPlayerMatchStats({String? profileId, String? gameweekId}) async {
    final filters = <String, String>{};
    if (profileId != null && profileId.isNotEmpty) filters['profile_id'] = profileId;
    if (gameweekId != null && gameweekId.isNotEmpty) filters['gameweek_id'] = gameweekId;
    final list = await queryTable('player_match_stats', filters: filters.isEmpty ? null : filters);
    return list.map((json) => PlayerMatchStat.fromJson(json as Map<String, dynamic>)).toList();
  }

  Future<Map<String, dynamic>> auction(
    String profileId, {
    Map<String, dynamic>? action,
    bool catalog = false,
  }) async {
    final league = Uri.encodeComponent(profileId);
    final uri = Uri.parse('${AppConfig.cleanBaseUrl}/leagues/$league/auction')
        .replace(queryParameters: catalog ? {'catalog': '1'} : null);
    final response = await (action == null
            ? _client.get(uri, headers: _headers)
            : _client.post(uri, headers: _headers, body: jsonEncode(action)))
        .timeout(const Duration(seconds: 12));
    final data = jsonDecode(response.body) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw Exception(data['message'] ?? 'Unable to contact the auction.');
    }
    return data;
  }

  Future<List<Map<String, dynamic>>> getIplFixtures() =>
      _getIplRows('ipl-fixtures');

  Future<List<Map<String, dynamic>>> getIplMatchStats(
    String profileId, {
    String? playerId,
    int? matchNumber,
  }) => _getIplRows('ipl-match-stats', {
    'profile_id': profileId,
    if (playerId != null) 'player_id': playerId,
    if (matchNumber != null) 'match_number': '$matchNumber',
  });

  Future<List<Map<String, dynamic>>> _getIplRows(
    String path, [
    Map<String, String>? query,
  ]) async {
    final uri = Uri.parse('${AppConfig.cleanBaseUrl}/$path')
        .replace(queryParameters: query);
    final response = await _client.get(uri, headers: _headers)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError('IPL details are unavailable (${response.statusCode}).');
    }
    return (jsonDecode(response.body) as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> getSeasonScoreboard(String profileId) async {
    final uri = Uri.parse('${AppConfig.cleanBaseUrl}/scoreboard').replace(
      queryParameters: {'profile_id': profileId},
    );
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) {
      throw StateError('Unable to load scoreboard (${response.statusCode})');
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  /// Fetch Team Gameweek Scores (Leaderboard) dynamically
  Future<List<Map<String, dynamic>>> getTeamScores({String? profileId, String? gameweekId}) async {
    final filters = <String, String>{};
    if (profileId != null && profileId.isNotEmpty) filters['profile_id'] = profileId;
    if (gameweekId != null && gameweekId.isNotEmpty) filters['gameweek_id'] = gameweekId;
    final list = await queryTable('team_gw_scores', filters: filters.isEmpty ? null : filters, order: 'points.desc');
    return list.cast<Map<String, dynamic>>();
  }

  /// Fetch Commissioner Comments / League Notes dynamically
  Future<List<Map<String, dynamic>>> getCommissionComments({String? profileId}) async {
    final filters = <String, String>{};
    if (profileId != null && profileId.isNotEmpty) filters['profile_id'] = profileId;
    final list = await queryTable('commission_comments', filters: filters.isEmpty ? null : filters, order: 'created_at.desc');
    return list.cast<Map<String, dynamic>>();
  }

  /// Fetch Admin Bonuses dynamically
  Future<List<Map<String, dynamic>>> getAdminBonuses({String? profileId}) async {
    final filters = <String, String>{};
    if (profileId != null && profileId.isNotEmpty) filters['profile_id'] = profileId;
    final list = await queryTable('admin_bonuses', filters: filters.isEmpty ? null : filters);
    return list.cast<Map<String, dynamic>>();
  }

  /// Update Starting XI & Substitutes for an FPL Team
  Future<bool> saveSquadLineup({
    required String teamId,
    required List<String> startingXi,
    required List<String> substitutes,
    String? captain,
    String? viceCaptain,
    Map<String, dynamic>? chips,
  }) async {
    final payload = <String, dynamic>{
      'starting_xi': startingXi,
      'substitutes': substitutes,
      'captain': captain,
      'vice_captain': viceCaptain,
      if (chips != null) 'chips': chips,
    };

    return await updateRecord('fpl_teams', teamId, payload);
  }

  /// Execute Trade RPC
  Future<String?> executeTrade(String tradeId) {
    return _tradeRequest('execute_trade', {'trade_id': tradeId});
  }

  Future<String?> createTrade({
    required String profileId,
    required String fromTeamId,
    required String toTeamId,
    required List<String> playersFrom,
    required List<String> playersTo,
    required int moneyFrom,
    required int moneyTo,
    required bool isPermanent,
    String? gameweek,
    String? loanStartGameweek,
    String? loanEndGameweek,
  }) => _tradeRequest('create_trade', {
        'profile_id': profileId,
        'from_team_id': fromTeamId,
        'to_team_id': toTeamId,
        'players_from': playersFrom,
        'players_to': playersTo,
        'money_from': moneyFrom,
        'money_to': moneyTo,
        'is_permanent': isPermanent,
        if (gameweek != null) 'gameweek': gameweek,
        if (!isPermanent) 'gameweek_loan_start': loanStartGameweek,
        if (!isPermanent) 'gameweek_loan_end': loanEndGameweek,
      });

  Future<String?> _tradeRequest(String functionName, Map<String, dynamic> params) async {
    try {
      final response = await _client.post(
        Uri.parse('${AppConfig.cleanBaseUrl}/rpc/$functionName'),
        headers: _headers,
        body: jsonEncode(params),
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode >= 200 && response.statusCode < 300) return null;
      final data = jsonDecode(response.body);
      return (data['error'] ?? data['message'] ?? 'Trade request failed').toString();
    } catch (_) {
      return 'Could not confirm the trade request. Refresh the Trades Hub to check its status.';
    }
  }

  /// Execute Remote Procedure Call
  Future<bool> callRpc(String functionName, Map<String, dynamic> params) async {
    try {
      final uri = Uri.parse('${AppConfig.cleanBaseUrl}/rpc/$functionName');
      final response = await _client.post(
        uri,
        headers: _headers,
        body: jsonEncode(params),
      ).timeout(const Duration(seconds: 15));

      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      print('RPC Exception [$functionName]: $e');
      return false;
    }
  }

  /// Test Connection directly to Live Backend
  Future<bool> testBackendConnection() async {
    try {
      final uri = Uri.parse('${AppConfig.cleanBaseUrl}/gameweeks?limit=1');
      final response = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (_) {
      return false;
    }
  }
}
