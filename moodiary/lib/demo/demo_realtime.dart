import 'dart:async';

import 'demo_store.dart';

/// A room event, named like the Socket.IO events the API emitted
/// (`friends:message`, `friends:typing`, ...).
class DemoRoomEvent {
  const DemoRoomEvent(this.event, this.payload);

  final String event;
  final Json payload;
}

/// Stands in for the Socket.IO server in the demo. The demo backend pushes
/// the same events here that the API pushed over the socket, and the app
/// listens to them instead of a socket connection.
class DemoRealtime {
  DemoRealtime._();

  static final DemoRealtime instance = DemoRealtime._();

  final StreamController<Json> _notifications =
      StreamController<Json>.broadcast();
  final StreamController<DemoRoomEvent> _rooms =
      StreamController<DemoRoomEvent>.broadcast();

  /// `notifications:new` events for the signed-in user.
  Stream<Json> get notifications => _notifications.stream;

  /// Chat room events for every friendship; listeners filter by
  /// `friendshipId`, as the socket rooms did.
  Stream<DemoRoomEvent> get roomEvents => _rooms.stream;

  void pushNotification(Json payload) => _notifications.add(payload);

  void emitRoom(String event, Json payload) =>
      _rooms.add(DemoRoomEvent(event, payload));
}
