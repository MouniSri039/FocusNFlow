import '../../materials/screens/materials_screen.dart';

import 'package:flutter/material.dart';

import '../models/student_profile.dart';
import '../services/profile_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _service = ProfileService();
  final _form = GlobalKey<FormState>();

  final _name = TextEditingController();
  final _program = TextEditingController();
  final _contact = TextEditingController();
  final _courses = TextEditingController();

  final Set<int> _days = {};

  int _start = 540;
  int _end = 1020;
  int _study = 50;
  int _break = 10;

  bool _loading = true;
  bool _saving = false;
  String? _error;

  static const _week = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final profile = await _service.load();
      if (!mounted) return;

      setState(() {
        _name.text = profile.name;
        _program.text = profile.program;
        _contact.text = profile.contact;
        _courses.text = profile.courses.join(', ');
        _days
          ..clear()
          ..addAll(profile.availableDays);
        _start = profile.startMinute;
        _end = profile.endMinute;
        _study = profile.studyMinutes;
        _break = profile.breakMinutes;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load your profile. Please retry.';
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;

    if (_days.isEmpty || _end <= _start) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select available days and a valid time range.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);

    try {
      await _service.save(
        StudentProfile(
          name: _name.text.trim(),
          program: _program.text.trim(),
          contact: _contact.text.trim(),
          courses: _courses.text
              .split(',')
              .map((course) => course.trim())
              .where((course) => course.isNotEmpty)
              .toSet()
              .toList(),
          availableDays: _days.toList()..sort(),
          startMinute: _start,
          endMinute: _end,
          studyMinutes: _study,
          breakMinutes: _break,
        ),
      );

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile saved successfully.')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to save profile. Please retry.')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _formatTime(int minute) {
    return TimeOfDay(hour: minute ~/ 60, minute: minute % 60).format(context);
  }

  Future<void> _pickTime(bool start) async {
    final current = start ? _start : _end;

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );

    if (time == null || !mounted) return;

    setState(() {
      final value = time.hour * 60 + time.minute;
      if (start) {
        _start = value;
      } else {
        _end = value;
      }
    });
  }

  Widget _heading(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(subtitle),
        ],
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    bool required = false,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: TextFormField(
        controller: controller,
        maxLength: 250,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          counterText: '',
          border: const OutlineInputBorder(),
        ),
        validator: (value) {
          if (required && (value == null || value.trim().isEmpty)) {
            return 'This field is required.';
          }
          return null;
        },
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _program.dispose();
    _contact.dispose();
    _courses.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My profile')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error!),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const CircleAvatar(
                    radius: 38,
                    child: Icon(Icons.person_outline, size: 38),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const MaterialsScreen(),
                      ),
                    ),
                    icon: const Icon(Icons.folder_outlined),
                    label: const Text('Study materials'),
                  ),
                  const SizedBox(height: 16),
                  _heading(
                    'Academic profile',
                    'Your information is private to your account.',
                  ),
                  _field(_name, 'Full name', required: true),
                  _field(_program, 'Academic program'),
                  _field(_contact, 'Contact email'),
                  _field(
                    _courses,
                    'Courses',
                    hint: 'Algorithms, Mobile Development',
                  ),
                  _heading(
                    'Weekly availability',
                    'Select the days and hours you can study.',
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(7, (index) {
                      final day = index + 1;
                      return FilterChip(
                        label: Text(_week[index]),
                        selected: _days.contains(day),
                        onSelected: (selected) {
                          setState(() {
                            if (selected) {
                              _days.add(day);
                            } else {
                              _days.remove(day);
                            }
                          });
                        },
                      );
                    }),
                  ),
                  const SizedBox(height: 12),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          title: const Text('Available from'),
                          trailing: Text(_formatTime(_start)),
                          onTap: () => _pickTime(true),
                        ),
                        ListTile(
                          title: const Text('Available until'),
                          trailing: Text(_formatTime(_end)),
                          onTap: () => _pickTime(false),
                        ),
                      ],
                    ),
                  ),
                  _heading(
                    'Study and recovery preferences',
                    'Personal scheduling preferences, not medical assessments.',
                  ),
                  Text('Preferred study block: $_study minutes'),
                  Slider(
                    value: _study.toDouble(),
                    min: 25,
                    max: 120,
                    divisions: 19,
                    label: '$_study min',
                    onChanged: (value) =>
                        setState(() => _study = value.round()),
                  ),
                  Text('Preferred recovery break: $_break minutes'),
                  Slider(
                    value: _break.toDouble(),
                    min: 0,
                    max: 30,
                    divisions: 6,
                    label: '$_break min',
                    onChanged: (value) =>
                        setState(() => _break = value.round()),
                  ),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'Saving...' : 'Save profile'),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}
