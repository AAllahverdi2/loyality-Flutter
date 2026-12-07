import 'package:loyallig_flutter/core/constants/api_endpoints.dart';
import 'package:signalr_netcore/ihub_protocol.dart';
import 'package:signalr_netcore/signalr_client.dart';

/// SignalR bağlantıları üçün Gateway `X-App-Token` başlığını daşıyan yeni [MessageHeaders] qaytarır.
MessageHeaders createSignalRAppTokenHeaders() {
  final headers = MessageHeaders();
  headers.setHeaderValue(ApiEndpoints.appTokenHeader, ApiEndpoints.appToken);
  return headers;
}

/// SignalR-in bütün HTTP sorğularına (negotiate, long polling, SSE send və s.)
/// `X-App-Token` başlığını avtomatik əlavə edən HTTP klient.
class AppTokenSignalRHttpClient extends WebSupportingHttpClient {
  AppTokenSignalRHttpClient([super.logger]);

  @override
  Future<SignalRHttpResponse> send(SignalRHttpRequest request) {
    final headers = MessageHeaders();
    headers.addMessageHeaders(request.headers);
    headers.setHeaderValue(ApiEndpoints.appTokenHeader, ApiEndpoints.appToken);
    request.headers = headers;
    return super.send(request);
  }
}
