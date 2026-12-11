import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../../core/services/firebase_environment.dart';

class MaterialsScreen extends StatefulWidget {
  const MaterialsScreen({super.key});

  @override
  State<MaterialsScreen> createState() => _MaterialsScreenState();
}

class _MaterialsScreenState extends State<MaterialsScreen> {
  static const maxBytes = 5 * 1024 * 1024;

  static const contentTypes = {
    'pdf': 'application/pdf',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'txt': 'text/plain',
  };

  List<Reference> _files = [];
  bool _loading = true;
  bool _uploading = false;
  double _progress = 0;
  String? _error;

  Reference get _folder {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('Sign in first.');
    }

    return FirebaseStorage.instance.ref().child('users/${user.uid}/materials');
  }

  @override
  void initState() {
    super.initState();

    if (FirebaseEnvironment.useEmulators) {
      _refresh();
    } else {
      _loading = false;
    }
  }

  void _message(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _refresh() async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await _folder.listAll();

      if (!mounted) return;

      setState(() {
        _files = result.items;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _error = 'Unable to load materials. Please retry.';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _upload() async {
    if (_uploading) return;

    setState(() {
      _uploading = true;
      _progress = 0;
    });

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: contentTypes.keys.toList(),
        allowMultiple: false,
        withData: true,
      );

      if (result == null) return;

      final file = result.files.single;
      final bytes = file.bytes;
      final type = contentTypes[file.extension?.toLowerCase()];

      if (bytes == null ||
          bytes.isEmpty ||
          bytes.length > maxBytes ||
          type == null) {
        _message('Select a supported file up to 5 MB.');
        return;
      }

      final safeName = file.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');

      final reference = _folder.child(
        '${DateTime.now().microsecondsSinceEpoch}_$safeName',
      );

      final task = reference.putData(
        bytes,
        SettableMetadata(contentType: type),
      );

      final subscription = task.snapshotEvents.listen((snapshot) {
        if (!mounted || snapshot.totalBytes == 0) return;

        setState(() {
          _progress = snapshot.bytesTransferred / snapshot.totalBytes;
        });
      }, onError: (Object _) {});

      try {
        await task;
      } finally {
        await subscription.cancel();
      }

      _message('Study material uploaded successfully.');
      await _refresh();
    } catch (_) {
      _message('Upload failed. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _uploading = false);
      }
    }
  }

  String _displayName(Reference reference) {
    return reference.name.replaceFirst(RegExp(r'^\d+_'), '');
  }

  Future<void> _verifyFile(Reference reference) async {
    try {
      final data = await reference.getData(maxBytes);

      if (data == null) {
        _message('File could not be retrieved.');
        return;
      }

      _message('Private file retrieved: ${data.length} bytes.');
    } catch (_) {
      _message('Unable to retrieve this file.');
    }
  }

  Future<void> _delete(Reference reference) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete material?'),
        content: Text(_displayName(reference)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await reference.delete();
      _message('Material deleted.');
      await _refresh();
    } catch (_) {
      _message('Unable to delete material.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!FirebaseEnvironment.useEmulators) {
      return Scaffold(
        appBar: AppBar(title: const Text('Study materials')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Study materials are available in local demo mode. '
              'Cloud Storage has not been deployed.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Study materials'),
        actions: [
          IconButton(
            onPressed: _uploading ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.folder_copy_outlined, size: 36),
                  const SizedBox(height: 12),
                  Text(
                    'Your private study library',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Upload notes, PDFs and images. '
                    'Only your account can access these files.',
                  ),
                  const SizedBox(height: 8),
                  const Text('PDF, JPG, PNG, TXT • Maximum 5 MB'),
                  const SizedBox(height: 8),
                  const Chip(label: Text('Local Firebase demo')),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _uploading ? null : _upload,
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Upload material'),
                  ),
                  if (_uploading) ...[
                    const SizedBox(height: 16),
                    LinearProgressIndicator(value: _progress),
                    const SizedBox(height: 8),
                    Text('Uploading ${(_progress * 100).round()}%'),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'My materials (${_files.length})',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Column(
              children: [
                Text(_error!),
                TextButton(onPressed: _refresh, child: const Text('Retry')),
              ],
            )
          else if (_files.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No materials uploaded yet.'),
              ),
            )
          else
            ..._files.map(
              (file) => Card(
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(_displayName(file)),
                  subtitle: const Text('Private study material'),
                  onTap: () => _verifyFile(file),
                  trailing: IconButton(
                    onPressed: _uploading ? null : () => _delete(file),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
