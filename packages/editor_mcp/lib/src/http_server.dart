import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'tools.dart';

/// Local MCP server on Streamable HTTP. One JSON-RPC response per POST.
class HttpMcpServer {
  HttpMcpServer({required this.tools, String? token, this.host = '127.0.0.1'})
    : token = token ?? _randomToken();

  final EditorTools tools;
  final String token;
  final String host;
  HttpServer? _server;
  final String sessionId = _randomToken();

  int? get port => _server?.port;

  String get url => 'http://$host:${port ?? 0}/mcp';

  Future<void> start({int port = 0}) async {
    _server = await HttpServer.bind(host, port);
    _server!.listen(_handle);
  }

  Future<void> close() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handle(HttpRequest request) async {
    final header = request.headers.value(HttpHeaders.authorizationHeader);
    if (header != 'Bearer $token') {
      request.response.statusCode = HttpStatus.unauthorized;
      await request.response.close();
      return;
    }
    if (request.uri.path != '/mcp') {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    if (request.method == 'DELETE') {
      request.response.statusCode = HttpStatus.ok;
      await request.response.close();
      return;
    }
    if (request.method != 'POST') {
      request.response.statusCode = HttpStatus.methodNotAllowed;
      await request.response.close();
      return;
    }
    final body = await utf8.decoder.bind(request).join();
    final response = await handleMcpMessage(tools, body, sessionId: sessionId);
    request.response.headers.contentType = ContentType.json;
    request.response.headers.set('Mcp-Session-Id', sessionId);
    if (response == null) {
      request.response.statusCode = HttpStatus.accepted;
    } else {
      request.response.write(response);
    }
    await request.response.close();
  }
}

String _randomToken() {
  final random = Random.secure();
  final bytes = List<int>.generate(24, (_) => random.nextInt(256));
  return base64Url.encode(bytes);
}

/// Handles one JSON-RPC message. Notifications return null.
Future<String?> handleMcpMessage(
  EditorTools tools,
  String body, {
  required String sessionId,
}) async {
  final decoded = jsonDecode(body);
  if (decoded is! Map) {
    return jsonEncode(_error(null, -32600, '请求格式不对'));
  }
  final message = decoded.map(
    (key, value) => MapEntry(key.toString(), value as Object?),
  );
  final method = message['method'];
  final id = message['id'];
  if (method is! String) {
    return jsonEncode(_error(id, -32600, '缺少方法名'));
  }
  if (method.startsWith('notifications/')) {
    return null;
  }
  final params = message['params'];
  final map = params is Map
      ? params.map((key, value) => MapEntry(key.toString(), value as Object?))
      : <String, Object?>{};
  try {
    final result = await _method(tools, method, map, sessionId);
    return jsonEncode({
      'jsonrpc': '2.0',
      'id': id,
      'result': result,
    });
  } on _RpcError catch (error) {
    return jsonEncode(_error(id, error.code, error.message));
  }
}

Future<Map<String, Object?>> _method(
  EditorTools tools,
  String method,
  Map<String, Object?> params,
  String sessionId,
) async {
  switch (method) {
    case 'initialize':
      return {
        'protocolVersion': '2025-03-26',
        'capabilities': {
          'tools': {'listChanged': false},
          'resources': {'listChanged': false},
        },
        'serverInfo': {'name': 'ql_mcp', 'version': '0.1.0'},
        'instructions': '操作q剪的当前工程。改完可以调用 project_get_state 查看结果。',
      };
    case 'ping':
      return {};
    case 'tools/list':
      return {
        'tools': EditorTools.specs
            .map(
              (spec) => {
                'name': spec.name,
                'description': spec.description,
                'inputSchema': spec.schema,
              },
            )
            .toList(),
      };
    case 'tools/call':
      final name = params['name'];
      if (name is! String) {
        throw _RpcError(-32602, '缺少工具名');
      }
      final arguments = params['arguments'];
      final args = arguments is Map
          ? arguments.map(
              (key, value) => MapEntry(key.toString(), value as Object?),
            )
          : <String, Object?>{};
      final response = await tools.call(name, args);
      final content = <Map<String, Object?>>[
        {'type': 'text', 'text': response.text},
      ];
      final image = response.imagePath;
      if (image != null && !response.isError && File(image).existsSync()) {
        content.add({
          'type': 'image',
          'mimeType': 'image/png',
          'data': base64Encode(await File(image).readAsBytes()),
        });
      }
      return {'content': content, 'isError': response.isError};
    case 'resources/list':
      return {
        'resources': [
          {
            'uri': 'project://current',
            'name': '当前工程',
            'mimeType': 'application/json',
          },
        ],
      };
    case 'resources/read':
      return {
        'contents': [
          {
            'uri': 'project://current',
            'mimeType': 'application/json',
            'text': tools.projectJson,
          },
        ],
      };
    default:
      throw _RpcError(-32601, '不支持的方法 $method');
  }
}

Map<String, Object?> _error(Object? id, int code, String message) => {
  'jsonrpc': '2.0',
  'id': id,
  'error': {'code': code, 'message': message},
};

class _RpcError implements Exception {
  _RpcError(this.code, this.message);

  final int code;
  final String message;
}
