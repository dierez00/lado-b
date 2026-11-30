import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/network/api_client.dart';
import 'core/network/api_origin.dart';
import 'features/accounts/account_repository.dart';
import 'features/accounts/session_store.dart';
import 'features/catalog/catalog_repository.dart';
import 'features/engagement/engagement_repository.dart';
import 'features/cinema/admin_repository.dart';
import 'features/cinema/cinema_repository.dart';
import 'features/discovery/discovery_repository.dart';
import 'features/discovery/live_radio.dart';
import 'features/discovery/notification_permission.dart';
import 'features/discovery/radio_playback.dart';
import 'features/readiness/health_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Background playback and the media notification for the live radio.
  await JustAudioBackground.init(
    androidNotificationChannelId: 'dev.ladob.lado_b.radio',
    androidNotificationChannelName: 'LADO B radio',
    androidNotificationOngoing: true,
  );
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Barlow Condensed',
    ], await rootBundle.loadString('assets/fonts/OFL-Barlow.txt'));
    yield LicenseEntryWithLineBreaks([
      'Source Sans 3',
    ], await rootBundle.loadString('assets/fonts/OFL-SourceSans3.txt'));
    yield LicenseEntryWithLineBreaks([
      'Flite and the CMU US SLT stock synthesizer',
    ], await rootBundle.loadString('assets/radio/FLITE-NOTICE.txt'));
  });
  runApp(const _EntryPoint());
}

class _EntryPoint extends StatefulWidget {
  const _EntryPoint();

  @override
  State<_EntryPoint> createState() => _EntryPointState();
}

class _EntryPointState extends State<_EntryPoint> {
  final _httpClient = http.Client();
  late final _origin = _apiOrigin();
  late final _repository = HttpHealthRepository(_httpClient, _origin);
  late final _api = ApiClient(_httpClient, _origin);
  late final _accounts = AccountRepository(_api);
  late final _catalog = CatalogRepository(_api);
  late final _engagement = EngagementRepository(_api);
  late final _cinema = CinemaRepository(_api);
  late final _admin = AdminRepository(_api);
  late final _discovery = DiscoveryRepository(_api);
  late final _sessionStore = SecureSessionStore(_origin);
  late final _engine = JustAudioRadio();
  late final _radio = LiveRadio(
    audio: _engine,
    clips: _engine.clips,
    permission: const AndroidNotificationPermission(),
  );

  Uri? _apiOrigin() {
    const configured = String.fromEnvironment('API_BASE_URL');
    if (configured.isNotEmpty) {
      return parseApiOrigin(configured, allowHttp: kDebugMode);
    }
    if (!kDebugMode) return null;

    final host = defaultTargetPlatform == TargetPlatform.android
        ? '10.0.2.2'
        : '127.0.0.1';
    return Uri.http('$host:3333');
  }

  @override
  void dispose() {
    _radio.dispose();
    unawaited(_engine.dispose());
    _httpClient.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LadoBApp(
      healthRepository: _repository,
      apiConfigured: _origin != null,
      accounts: _accounts,
      sessionStore: _sessionStore,
      catalog: _catalog,
      engagement: _engagement,
      cinema: _cinema,
      admin: _admin,
      discovery: _discovery,
      liveRadio: _radio,
    );
  }
}
