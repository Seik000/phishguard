/// Per-case war-room video call.
///
/// Two implementations behind one name: the native Jitsi SDK on mobile, and a
/// browser tab on the same public server for web. The room name is derived
/// from the case id in both, so an analyst on a phone and an analyst in a
/// browser land in the same call.
library;
export 'meeting_service_web.dart' if (dart.library.io) 'meeting_service_io.dart';
