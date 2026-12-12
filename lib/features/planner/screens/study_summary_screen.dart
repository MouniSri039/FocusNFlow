import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/services/firebase_environment.dart';

class StudySummaryScreen extends StatefulWidget {
  const StudySummaryScreen({super.key});

  @override
  State<StudySummaryScreen> createState() => _StudySummaryScreenState();
}

class _StudySummaryScreenState extends State<StudySummaryScreen> {
  Map<String, dynamic>? _summary;
  bool _loading = false;
  String? _error;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('getStudySummary')
          .call();

      if (!mounted) return;

      setState(() {
        _summary = Map<String, dynamic>.from(result.data as Map);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to retrieve summary. Please retry.';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Widget _metrics(Map<String, dynamic> data) {
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.assignment_outlined),
          title: const Text('Total tasks'),
          trailing: Text('${data['total'] ?? 0}'),
        ),
        ListTile(
          leading: const Icon(Icons.pending_actions),
          title: const Text('Pending tasks'),
          trailing: Text('${data['pending'] ?? 0}'),
        ),
        ListTile(
          leading: const Icon(Icons.check_circle_outline),
          title: const Text('Completed tasks'),
          trailing: Text('${data['completed'] ?? 0}'),
        ),
        ListTile(
          leading: const Icon(Icons.timer_outlined),
          title: const Text('Remaining study time'),
          trailing: Text('${data['remainingMinutes'] ?? 0} min'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    if (!FirebaseEnvironment.useEmulators || user == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Study summary')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Cloud Functions are available in authenticated '
              'local demo mode.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Study summary')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Chip(label: Text('Local Firebase demo')),
          const SizedBox(height: 12),
          Text(
            'Server-generated insights',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Review your workload using authenticated '
            'server-side task calculations.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.analytics_outlined),
            label: const Text('Calculate study summary'),
          ),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
          if (_summary != null) Card(child: _metrics(_summary!)),
          const SizedBox(height: 24),
          Text(
            'Automatically updated statistics',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Updated by a Firestore trigger whenever '
            'your tasks change.',
          ),
          const SizedBox(height: 12),
          StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .collection('statistics')
                .doc('studySummary')
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Unable to load statistics.');
              }

              if (snapshot.connectionState == ConnectionState.waiting) {
                return const LinearProgressIndicator();
              }

              final data = snapshot.data?.data();

              if (data == null) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Create or update a study task to '
                      'generate automatic statistics.',
                    ),
                  ),
                );
              }

              return Card(child: _metrics(data));
            },
          ),
        ],
      ),
    );
  }
}
