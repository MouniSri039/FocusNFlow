import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../study_groups/models/study_group.dart';
import '../models/focus_session_draft.dart';
import '../models/focus_session_snapshot.dart';
import '../providers/focus_session_provider.dart';

class CreateFocusSessionScreen extends StatefulWidget {
  const CreateFocusSessionScreen({
    super.key,
    required this.group,
    required this.currentUserId,
    required this.provider,
  });

  final StudyGroup group;
  final String currentUserId;
  final FocusSessionProvider provider;

  @override
  State<CreateFocusSessionScreen> createState() =>
      _CreateFocusSessionScreenState();
}

class _CreateFocusSessionScreenState extends State<CreateFocusSessionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _focusController = TextEditingController(text: '25');
  final _breakController = TextEditingController(text: '5');
  bool _repeatCycles = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _focusController.dispose();
    _breakController.dispose();
    super.dispose();
  }

  String? _requiredName(String? value) =>
      (value ?? '').trim().isEmpty ? 'Enter a session name.' : null;

  String? _durationError(String? value, {required bool focus}) {
    final parsed = int.tryParse((value ?? '').trim());
    final min = focus
        ? FocusSessionDraft.minFocusDuration.inMinutes
        : FocusSessionDraft.minBreakDuration.inMinutes;
    final max = focus
        ? FocusSessionDraft.maxFocusDuration.inMinutes
        : FocusSessionDraft.maxBreakDuration.inMinutes;
    if (parsed == null) return 'Enter a whole number of minutes.';
    if (parsed < min || parsed > max) {
      return 'Choose between $min and $max minutes.';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    final draft = FocusSessionDraft(
      groupId: widget.group.id,
      creatorUid: widget.currentUserId,
      name: _nameController.text.trim(),
      focusDuration: Duration(minutes: int.parse(_focusController.text.trim())),
      breakDuration: Duration(minutes: int.parse(_breakController.text.trim())),
      repeatCycles: _repeatCycles,
    );

    setState(() => _isSaving = true);
    try {
      final created = await widget.provider.createSession(
        draft,
        userUid: widget.currentUserId,
      );
      if (mounted) Navigator.of(context).pop<FocusSessionSnapshot>(created);
    } catch (error) {
      if (!mounted) return;
      final message =
          error is FocusSessionUnauthorizedException ||
              error is FocusSessionGroupNotFoundException
          ? 'You no longer have access to create sessions for this group.'
          : error is FocusSessionOfflineException
          ? 'You appear to be offline. Reconnect and try again.'
          : 'Could not create the focus session. Please try again.';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
      setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create focus session'),
        leading: IconButton(
          key: const ValueKey('focus-session-create-back'),
          tooltip: 'Back',
          onPressed: _isSaving ? null : () => Navigator.maybePop(context),
          icon: const Icon(Icons.arrow_back),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            children: [
              Text(
                widget.group.name,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFF1D4E78),
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Set up a shared focus session for current group members.',
                style: TextStyle(color: Color(0xFF626274), height: 1.4),
              ),
              const SizedBox(height: 22),
              TextFormField(
                key: const ValueKey('focus-session-name'),
                controller: _nameController,
                enabled: !_isSaving,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Session name',
                  prefixIcon: Icon(Icons.edit_note_rounded),
                ),
                validator: _requiredName,
              ),
              const SizedBox(height: 16),
              _durationField(
                key: const ValueKey('focus-session-focus-minutes'),
                controller: _focusController,
                enabled: !_isSaving,
                label: 'Focus duration (minutes)',
                hint:
                    '${FocusSessionDraft.minFocusDuration.inMinutes}–'
                    '${FocusSessionDraft.maxFocusDuration.inMinutes}',
                validator: (value) => _durationError(value, focus: true),
              ),
              const SizedBox(height: 16),
              _durationField(
                key: const ValueKey('focus-session-break-minutes'),
                controller: _breakController,
                enabled: !_isSaving,
                label: 'Break duration (minutes)',
                hint:
                    '${FocusSessionDraft.minBreakDuration.inMinutes}–'
                    '${FocusSessionDraft.maxBreakDuration.inMinutes}',
                validator: (value) => _durationError(value, focus: false),
              ),
              const SizedBox(height: 8),
              SwitchListTile.adaptive(
                key: const ValueKey('focus-session-repeat-cycles'),
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: const Text('Repeat focus and break cycles'),
                subtitle: const Text('Keep cycling until the creator ends it.'),
                value: _repeatCycles,
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() => _repeatCycles = value),
              ),
              const SizedBox(height: 22),
              FilledButton.icon(
                key: const ValueKey('focus-session-create-submit'),
                onPressed: _isSaving ? null : _submit,
                icon: _isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.bolt_rounded),
                label: Text(_isSaving ? 'Creating…' : 'Create session'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1D4E78),
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
              const SizedBox(height: 16),
              const _DemoNote(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _durationField({
    required Key key,
    required TextEditingController controller,
    required bool enabled,
    required String label,
    required String hint,
    required String? Function(String?) validator,
  }) => TextFormField(
    key: key,
    controller: controller,
    enabled: enabled,
    keyboardType: const TextInputType.numberWithOptions(decimal: false),
    decoration: InputDecoration(
      labelText: label,
      helperText: 'Allowed range: $hint minutes',
      prefixIcon: const Icon(Icons.schedule_rounded),
    ),
    validator: validator,
  );
}

class _DemoNote extends StatelessWidget {
  const _DemoNote();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppTheme.background,
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Text(
      'Demo sessions are stored in memory only and are not persistent.',
      style: TextStyle(color: AppTheme.ink, height: 1.4),
    ),
  );
}
