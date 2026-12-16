import 'package:jitsi_meet_flutter_sdk/jitsi_meet_flutter_sdk.dart';

/// Per-case war-room video call.
///
/// The room name is derived from the case id, so two analysts who open the same
/// case land in the same call with no server, no account and no key of ours.
/// The native Jitsi SDK is used rather than a WebView because Android WebView
/// does not grant camera and microphone to WebRTC without extra native
/// plumbing, while the SDK asks for them properly.
class MeetingService {
  MeetingService({JitsiMeet? jitsi}) : _jitsi = jitsi ?? JitsiMeet();

  final JitsiMeet _jitsi;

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
    final JitsiMeetConferenceOptions options = JitsiMeetConferenceOptions(
      serverURL: serverUrl,
      room: roomFor(caseId),
      userInfo: JitsiMeetUserInfo(displayName: displayName, email: email),
      configOverrides: <String, Object>{
        'startWithAudioMuted': true,
        'startWithVideoMuted': false,
      },
      featureFlags: <String, Object>{
        'welcomepage.enabled': false,
        'prejoinpage.enabled': true,
        'unsaferoomwarning.enabled': false,
      },
    );
    await _jitsi.join(options);
  }

  Future<void> hangUp() => _jitsi.hangUp();
}
