import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../group_chat/providers/group_chat_provider.dart';
import '../../focus_timer/providers/focus_session_provider.dart';
import '../logic/study_group_filter.dart';
import '../models/study_group.dart';
import '../providers/study_group_provider.dart';
import '../../study_sessions/providers/study_session_provider.dart';
import 'create_study_group_screen.dart';
import 'study_group_details_screen.dart';
import '../widgets/study_group_card.dart';

class StudyGroupDiscoveryScreen extends StatefulWidget {
  const StudyGroupDiscoveryScreen({
    super.key,
    required this.provider,
    required this.chatProvider,
    required this.sessionProvider,
    required this.focusSessionProvider,
    required this.currentUserId,
    this.isMockData = false,
  });

  final StudyGroupProvider provider;
  final GroupChatProvider chatProvider;
  final StudySessionProvider sessionProvider;
  final FocusSessionProvider focusSessionProvider;
  final String currentUserId;
  final bool isMockData;

  @override
  State<StudyGroupDiscoveryScreen> createState() =>
      _StudyGroupDiscoveryScreenState();
}

class _StudyGroupDiscoveryScreenState extends State<StudyGroupDiscoveryScreen> {
  late Future<List<StudyGroup>> _groupsFuture;
  final _searchController = TextEditingController();

  String? _subject;
  int? _minimumAvailableSeats;
  bool _onlyWithAvailableCapacity = false;

  @override
  void initState() {
    super.initState();
    _groupsFuture = Future.sync(widget.provider.loadGroups);
  }

  @override
  void didUpdateWidget(covariant StudyGroupDiscoveryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider) {
      _groupsFuture = Future.sync(widget.provider.loadGroups);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _retry() {
    setState(() {
      _groupsFuture = Future.sync(widget.provider.loadGroups);
    });
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _resetFilters();
    });
  }

  void _resetFilters() {
    _subject = null;
    _minimumAvailableSeats = null;
    _onlyWithAvailableCapacity = false;
  }

  Future<void> _createGroup() async {
    try {
      final created = await Navigator.of(context).push<StudyGroup>(
        MaterialPageRoute<StudyGroup>(
          builder: (_) => CreateStudyGroupScreen(
            provider: widget.provider,
            creatorId: widget.currentUserId,
          ),
        ),
      );
      if (!mounted || created == null) return;

      _searchController.clear();
      setState(() {
        _resetFilters();
        _groupsFuture = Future.sync(widget.provider.loadGroups);
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('"${created.name}" was created.')),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not open the create group form.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Study groups',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const ValueKey('study-group-create-action'),
        onPressed: _createGroup,
        backgroundColor: const Color(0xFF1D4E78),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.group_add_outlined),
        label: const Text('Create Study Group'),
      ),
      body: FutureBuilder<List<StudyGroup>>(
        future: _groupsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const _LoadingState();
          }
          if (snapshot.hasError) {
            return _ErrorState(onRetry: _retry);
          }
          final groups = snapshot.data;
          if (groups == null) {
            return _ErrorState(onRetry: _retry);
          }
          if (groups.isEmpty) return const _NoGroupsState();
          return _buildGroupList(context, groups);
        },
      ),
    );
  }

  Widget _buildGroupList(BuildContext context, List<StudyGroup> groups) {
    final filters = StudyGroupFilters(
      searchQuery: _searchController.text,
      subject: _subject,
      minimumAvailableSeats: _minimumAvailableSeats,
      onlyWithAvailableCapacity: _onlyWithAvailableCapacity,
    );
    final filteredGroups = filterStudyGroups(groups, filters: filters);
    final subjects = groups.map((group) => group.subject).toSet().toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    return LayoutBuilder(
      builder: (context, constraints) {
        final controlWidth = constraints.maxWidth > 680
            ? (constraints.maxWidth - 12) / 2
            : constraints.maxWidth;

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 104),
          children: [
            if (widget.isMockData) ...[
              const _SampleDataNotice(),
              const SizedBox(height: 22),
            ],
            Text(
              'Find your study group',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(color: AppTheme.ink, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            const Text(
              'Connect with classmates and find a group for your next study session.',
              style: TextStyle(color: Color(0xFF626274), height: 1.45),
            ),
            const SizedBox(height: 20),
            Card(
              margin: EdgeInsets.zero,
              color: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: const BorderSide(color: Color(0xFFEAEAF2)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    TextField(
                      key: const ValueKey('study-group-search'),
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      textInputAction: TextInputAction.search,
                      decoration: InputDecoration(
                        labelText: 'Search groups, subjects, or topics',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searchController.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        SizedBox(
                          width: controlWidth,
                          child: _buildDropdown<String>(
                            key: const ValueKey('study-group-subject-filter'),
                            label: 'Subject',
                            value: _subject ?? '',
                            items: [
                              const DropdownMenuItem(
                                value: '',
                                child: Text('All subjects'),
                              ),
                              ...subjects.map(
                                (subject) => DropdownMenuItem(
                                  value: subject,
                                  child: Text(
                                    subject,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () => _subject = value == null || value.isEmpty
                                  ? null
                                  : value,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: controlWidth,
                          child: _buildDropdown<_CapacityAvailability>(
                            key: const ValueKey(
                              'study-group-availability-filter',
                            ),
                            label: 'Availability',
                            value: _onlyWithAvailableCapacity
                                ? _CapacityAvailability.openSeats
                                : _CapacityAvailability.any,
                            items: const [
                              DropdownMenuItem(
                                value: _CapacityAvailability.any,
                                child: Text('Any capacity'),
                              ),
                              DropdownMenuItem(
                                value: _CapacityAvailability.openSeats,
                                child: Text('Seats available'),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () => _onlyWithAvailableCapacity =
                                  value == _CapacityAvailability.openSeats,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: controlWidth,
                          child: _buildDropdown<int>(
                            key: const ValueKey(
                              'study-group-minimum-seats-filter',
                            ),
                            label: 'Minimum available seats',
                            value: _minimumAvailableSeats ?? 0,
                            items: const [
                              DropdownMenuItem(
                                value: 0,
                                child: Text('Any number'),
                              ),
                              DropdownMenuItem(
                                value: 1,
                                child: Text('At least 1 seat'),
                              ),
                              DropdownMenuItem(
                                value: 2,
                                child: Text('At least 2 seats'),
                              ),
                              DropdownMenuItem(
                                value: 3,
                                child: Text('At least 3 seats'),
                              ),
                              DropdownMenuItem(
                                value: 4,
                                child: Text('At least 4 seats'),
                              ),
                            ],
                            onChanged: (value) => setState(
                              () => _minimumAvailableSeats = value == 0
                                  ? null
                                  : value,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${filteredGroups.length} ${filteredGroups.length == 1 ? 'group' : 'groups'}',
                    style: const TextStyle(
                      color: AppTheme.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Reset filters'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (filteredGroups.isEmpty)
              const _NoMatchesState()
            else
              ...filteredGroups.map(
                (group) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: StudyGroupCard(
                    group: group,
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => StudyGroupDetailsScreen(
                          group: group,
                          provider: widget.provider,
                          chatProvider: widget.chatProvider,
                          sessionProvider: widget.sessionProvider,
                          focusSessionProvider: widget.focusSessionProvider,
                          currentUserId: widget.currentUserId,
                          isDemoData: widget.isMockData,
                          onMembershipChanged: _retry,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildDropdown<T>({
    required Key key,
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          key: key,
          value: value,
          isExpanded: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

enum _CapacityAvailability { any, openSeats }

class _SampleDataNotice extends StatelessWidget {
  const _SampleDataNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F1FF),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        children: [
          Icon(Icons.science_outlined, color: AppTheme.primary),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'SAMPLE DATA  \u00B7  Demo groups only; no live memberships.',
              style: TextStyle(color: AppTheme.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 16),
          Text('Loading study groups…'),
        ],
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 44,
              color: AppTheme.primary,
            ),
            const SizedBox(height: 14),
            Text(
              'Study groups could not be loaded',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            const Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoGroupsState extends StatelessWidget {
  const _NoGroupsState();

  @override
  Widget build(BuildContext context) {
    return const _EmptyStateContent(
      icon: Icons.groups_outlined,
      title: 'No study groups yet',
      message: 'Study groups will appear here when they are available.',
    );
  }
}

class _NoMatchesState extends StatelessWidget {
  const _NoMatchesState();

  @override
  Widget build(BuildContext context) {
    return const _EmptyStateContent(
      icon: Icons.search_off_rounded,
      title: 'No groups match your filters',
      message: 'Try a different search or reset the selected filters.',
    );
  }
}

class _EmptyStateContent extends StatelessWidget {
  const _EmptyStateContent({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFEAEAF2)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 42, color: AppTheme.primary),
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700, color: AppTheme.ink),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF626274)),
          ),
        ],
      ),
    );
  }
}
