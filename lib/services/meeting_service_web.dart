import 'package:url_launcher/url_launcher.dart';

/// Jitsi in a browser tab.
///
/// The native SDK does not build for web, so the browser opens the same public
/// room on meet.jit.si. The URL carries the display name and the muted-start
/// flag the mobile version sets through the SDK.
class MeetingService {
  MeetingService();

  static const String serverUrl = 'https://meet.jit.si';

  static String roomFor(String caseId) {
    final String cleaned = caseId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    return 'PhishGuard-$cleaned';
  }

  static String roomUrl(String caseId) => '$serverUrl/${roomFor(caseId)}';

  Future<void> join({
    required String caseId,
    required String displayName,
    String? email,
  }) async {
    final String name = Uri.encodeComponent(displayName);
    final Uri uri = Uri.parse(
      '${roomUrl(caseId)}#config.startWithAudioMuted=true'
      '&userInfo.displayName=%22$name%22',
    );
    await launchUrl(uri, webOnlyWindowName: '_blank');
  }

  Future<void> hangUp() async {
    // The call lives in its own tab; closing it hangs up.
  }
}
