import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:database/vault/vault_server.dart';

/// The address the app believes its server has. Names ending in ".invalid" can never exist, so a
/// request that slips past [VaultHttpAdapter] cannot reach anyone.
const vaultEndpoint = 'https://database.invalid';

/// Hands the app's server requests to the vault on this phone instead of the network, and refuses
/// all others.
class VaultHttpAdapter implements HttpClientAdapter {
  final VaultServer Function() _server;

  VaultHttpAdapter(this._server);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final uri = options.uri;
    if (uri.origin != vaultEndpoint) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'This app has no server',
      );
    }
    final bytes = BytesBuilder(copy: false);
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        bytes.add(chunk);
      }
    }
    final body = bytes.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(utf8.decode(bytes.takeBytes())) as Map<String, dynamic>;
    final response = await _server().handle(
      options.method.toUpperCase(),
      uri.path,
      uri.queryParameters,
      body,
    );
    return ResponseBody.fromString(
      jsonEncode(response.body),
      response.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
