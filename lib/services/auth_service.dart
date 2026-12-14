import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import 'api_service.dart';

class AuthService extends ChangeNotifier {
  final ApiService _api = ApiService();

  String _activeProfileId = AppConfig.defaultProfileId;
  String _activeProfileName = AppConfig.defaultProfileName;
  Map<String, String> _availableProfiles = {};
  final Map<String, String> _leagueCodes = {};

  Map<String, dynamic>? _currentUser;
  String? _authToken;
  bool _isGuest = false;
  bool _isLoading = true;

  String get activeProfileId => _activeProfileId;
  String get activeProfileName => _activeProfileName;
  Map<String, String> get availableProfiles => _availableProfiles;
  Map<String, dynamic>? get currentUser => _currentUser;
  String? get authToken => _authToken;
  bool get isAdmin {
    if (_currentUser == null) return false;
    final roles = _currentUser!['roles'];
    if (roles is List) {
      return roles.contains('app_admin') || roles.contains('profile_admin');
    }
    return _currentUser!['role'] == 'app_admin' || _currentUser!['role'] == 'profile_admin';
  }
  bool get isAppAdmin => _hasRole('app_admin');
  bool get isProfileAdmin => _hasRole('profile_admin');
  String? get activeLeagueCode => _leagueCodes[_activeProfileId];
  String? get activeTeamId {
    final user = _currentUser;
    if (user == null || user['assigned_profile_id']?.toString() != _activeProfileId) {
      return null;
    }
    return user['assigned_team_id']?.toString();
  }

  bool _hasRole(String role) {
    final roles = _currentUser?['roles'];
    return roles is List ? roles.contains(role) : _currentUser?['role'] == role;
  }

  bool get isLoading => _isLoading;
  bool get isLoggedIn => _currentUser != null && !_isGuest;
  bool get isApproved => _currentUser?['approved'] == true || _currentUser?['approved'] == 1;
  bool get isGuest => _isGuest;

  AuthService() {
    _initialize();
  }

  Future<void> _initialize() async {
    await _loadPreferences();
    if (_authToken != null && _authToken!.isNotEmpty) {
      try {
        _currentUser = await _loadAccountWithLeadTeam();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_session', jsonEncode(_currentUser));
      } catch (_) {
        _currentUser = null;
        _authToken = null;
        ApiService.authToken = null;
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('auth_token');
        await prefs.remove('user_session');
      }
    }
    await fetchLiveProfiles();
    _isLoading = false;
    notifyListeners();
  }

  /// Load cached preferences
  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedPid = prefs.getString('active_profile_id');
      final savedPname = prefs.getString('active_profile_name');
      final savedToken = prefs.getString('auth_token');
      final savedUser = prefs.getString('user_session');

      if (savedPid != null && savedPid.isNotEmpty) {
        _activeProfileId = savedPid;
        _activeProfileName = savedPname ?? 'Active League';
      }

      if (savedToken != null && savedToken.isNotEmpty) {
        _authToken = savedToken;
        ApiService.authToken = savedToken;
      }

      if (savedUser != null) {
        _currentUser = jsonDecode(savedUser);
      }
    } catch (_) {}
  }

  /// Dynamically load all League Profiles directly from the live API
  Future<void> fetchLiveProfiles() async {
    final assigned = _currentUser?['assigned_profile_id']?.toString();
    if (!isAppAdmin && assigned != null && assigned != _activeProfileId) {
      _activeProfileId = assigned;
      _activeProfileName = 'League';
    }
    try {
      final list = await _api.getProfiles();
      _availableProfiles = {};
      _leagueCodes.clear();
      if (list.isNotEmpty) {
        final Map<String, String> map = {};
        for (final item in list) {
          final id = item['id']?.toString() ?? '';
          final name = item['name']?.toString() ?? item['display_name']?.toString() ?? id;
          if (id.isNotEmpty && (isAppAdmin || assigned == null || assigned == id)) {
            final code = item['join_code']?.toString();
            if (code != null && code.isNotEmpty) _leagueCodes[id] = code;
            map[id] = name;
          }
        }

        if (map.isNotEmpty) {
          _availableProfiles = map;
          if (!_availableProfiles.containsKey(_activeProfileId)) {
            _activeProfileId = _availableProfiles.keys.first;
            _activeProfileName = _availableProfiles.values.first;
          } else {
            _activeProfileName = _availableProfiles[_activeProfileId] ?? _activeProfileName;
          }
        }
      }
    } catch (e) {
      print('Error fetching live profiles: $e');
    } finally {
      notifyListeners();
    }
  }

  /// Switch the active fantasy league profile dynamically
  Future<void> switchProfile(String newProfileId) async {
    if (!_availableProfiles.containsKey(newProfileId)) return;
    _activeProfileId = newProfileId;
    _activeProfileName = _availableProfiles[newProfileId] ?? 'League $newProfileId';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_profile_id', _activeProfileId);
    await prefs.setString('active_profile_name', _activeProfileName);
    notifyListeners();
  }

  /// Sign In with real backend API
  Future<Map<String, dynamic>> login(String email, String password) async {
    final res = await _api.login(email, password);
    if (res['success'] == true) {
      final data = res['data'] as Map<String, dynamic>;
      final user = data['user'] as Map<String, dynamic>;
      final token = data['session']?['access_token']?.toString() ?? '';

      _currentUser = user;
      _authToken = token;
      _isGuest = false;
      ApiService.authToken = token;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('auth_token', token);
      await prefs.setString('user_session', jsonEncode(user));
      await fetchLiveProfiles();
      notifyListeners();
      return {'success': true};
    } else {
      return {'success': false, 'error': res['error'] ?? 'Login failed'};
    }
  }

  /// Sign Up with real backend API
  Future<Map<String, dynamic>> signup(String email, String password, String displayName, {
    required String mobile,
    required String teamName,
    String? leagueName,
    String? leagueId,
  }) async {
    final res = await _api.signup(email, password, displayName,
        mobile: mobile, teamName: teamName, leagueName: leagueName, leagueId: leagueId);
    if (res['success'] == true) {
      final data = res['data'] as Map<String, dynamic>;
      final user = data['user'] as Map<String, dynamic>;
      final token = data['session']?['access_token']?.toString() ?? '';

      _currentUser = user;
      _authToken = token;
      _isGuest = false;
      ApiService.authToken = token;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('auth_token', token);
      await prefs.setString('user_session', jsonEncode(user));
      await fetchLiveProfiles();
      notifyListeners();
      return {'success': true};
    } else {
      return {'success': false, 'error': res['error'] ?? 'Registration failed'};
    }
  }

  Future<Map<String, dynamic>> _loadAccountWithLeadTeam() async {
    final account = await _api.getCurrentUser();
    final roles = account['roles'];
    final savedName = account['requested_team_name']?.toString().trim();
    if (roles is! List ||
        !roles.contains('profile_admin') ||
        account['league_request_status'] != 'approved' ||
        account['assigned_profile_id'] == null ||
        account['assigned_team_id'] != null ||
        savedName == null ||
        savedName.isEmpty) {
      return account;
    }

    try {
      await _api.setupLeadTeam(savedName);
      return await _api.getCurrentUser();
    } catch (error) {
      debugPrint('Could not restore the lead team: $error');
      return account;
    }
  }

  Future<void> refreshSession() async {
    _currentUser = await _loadAccountWithLeadTeam();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_session', jsonEncode(_currentUser));
    await fetchLiveProfiles();
  }

  /// Continue as Guest without logging in
  void continueAsGuest() {
    _isGuest = true;
    notifyListeners();
  }

  /// Logout
  Future<void> logout() async {
    await _api.logout();
    _currentUser = null;
    _authToken = null;
    _isGuest = false;
    _availableProfiles = {};
    _leagueCodes.clear();
    ApiService.authToken = null;

    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('user_session');
    notifyListeners();
  }
}
