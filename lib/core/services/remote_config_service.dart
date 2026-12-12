import 'package:firebase_remote_config/firebase_remote_config.dart';

class RemoteConfigService {
  static String announcement = '';

  static Future<void> initialize() async {
    try {
      final config = FirebaseRemoteConfig.instance;

      await config.setDefaults({
        'announcement_message': '',
        'announcement_enabled': false,
      });

      await config.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 5),
          minimumFetchInterval: const Duration(minutes: 15),
        ),
      );

      try {
        await config.fetchAndActivate();
      } catch (_) {
        // Previously activated values remain available.
      }

      announcement = config.getBool('announcement_enabled')
          ? config.getString('announcement_message').trim()
          : '';
    } catch (_) {
      announcement = '';
    }
  }
}
