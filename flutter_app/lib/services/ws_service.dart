import "dart:convert";

import "package:web_socket_channel/web_socket_channel.dart";

class WsService {
  WsService({required this.url});

  final String url;
  WebSocketChannel? _channel;

  Stream<Map<String, dynamic>> connect() {
    _channel = WebSocketChannel.connect(Uri.parse(url));
    return _channel!.stream.map((event) {
      return jsonDecode(event as String) as Map<String, dynamic>;
    });
  }

  void keepAlive() {
    try {
      _channel?.sink.add("ping");
    } catch (_) {
      // Ignore send failures; HomePage reconnects websocket on stream close/error.
    }
  }

  void dispose() {
    _channel?.sink.close();
  }
}
