import 'package:flutter/material.dart';
import '../services/api_service.dart';

class LeagueRequestsScreen extends StatefulWidget {
  const LeagueRequestsScreen({super.key});

  @override
  State<LeagueRequestsScreen> createState() => _LeagueRequestsScreenState();
}

class _LeagueRequestsScreenState extends State<LeagueRequestsScreen> {
  final _api = ApiService();
  late Future<List<dynamic>> _requests = _api.leagueRequests();
  bool _saving = false;

  Future<void> _decide(String id, bool approve) async {
    setState(() => _saving = true);
    try {
      await _api.leagueRequests(id: id, approve: approve);
      if (mounted) setState(() => _requests = _api.leagueRequests());
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('League requests'),
        actions: [
          IconButton(
            tooltip: 'Refresh requests',
            icon: const Icon(Icons.refresh),
            onPressed: _saving
                ? null
                : () => setState(() => _requests = _api.leagueRequests()),
          ),
        ],
      ),
      body: FutureBuilder<List<dynamic>>(
        future: _requests,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(snapshot.error.toString()));
          }
          final requests = snapshot.data ?? [];
          if (requests.isEmpty) {
            return const Center(child: Text('No pending requests'));
          }
          return ListView(
            children: [
              for (final request in requests)
                ListTile(
                  title: Text(request['league_name'].toString()),
                  subtitle: Text(request['display_name'].toString()),
                  trailing: Wrap(
                    children: [
                      TextButton(
                        onPressed: _saving ? null : () => _decide(request['id'].toString(), false),
                        child: const Text('Reject'),
                      ),
                      TextButton(
                        onPressed: _saving ? null : () => _decide(request['id'].toString(), true),
                        child: const Text('Approve'),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
