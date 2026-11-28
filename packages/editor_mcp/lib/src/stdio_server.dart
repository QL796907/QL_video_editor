import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dart_mcp/server.dart';
import 'package:dart_mcp/stdio.dart';

import 'http_server.dart';
import 'tools.dart';

Future<void> runStdioServer(List<String> args) async {
  final server = QlMcpServer(
    stdioChannel(input: stdin, output: stdout),
    EditorTools(),
  );
  await server.done;
}

base class QlMcpServer extends MCPServer with ToolsSupport, ResourcesSupport {
  QlMcpServer(super.channel, this.editor)
    : super.fromStreamChannel(
        implementation: Implementation(name: 'ql_mcp', version: '0.1.0'),
        instructions: '操作q剪工程。先 project_create 或 project_open，改完用 project_get_state 查看。',
      ) {
    for (final spec in EditorTools.specs) {
      registerTool(
        Tool(
          name: spec.name,
          description: spec.description,
          inputSchema: _objectSchema(spec.schema),
        ),
        (request) => _call(spec.name, request),
      );
    }
    addResource(
      Resource(
        uri: 'project://current',
        name: '当前工程',
        mimeType: 'application/json',
      ),
      _readProject,
    );
  }

  final EditorTools editor;

  Future<CallToolResult> _call(String name, CallToolRequest request) async {
    final response = await editor.call(
      name,
      request.arguments ?? <String, Object?>{},
    );
    final content = <Content>[TextContent(text: response.text)];
    final image = response.imagePath;
    if (!response.isError && image != null && File(image).existsSync()) {
      content.add(
        ImageContent(
          data: base64Encode(File(image).readAsBytesSync()),
          mimeType: 'image/png',
        ),
      );
    }
    return CallToolResult(content: content, isError: response.isError);
  }

  ReadResourceResult _readProject(ReadResourceRequest request) {
    return ReadResourceResult(
      contents: [
        TextResourceContents(
          uri: 'project://current',
          mimeType: 'application/json',
          text: editor.projectJson,
        ),
      ],
    );
  }
}

ObjectSchema _objectSchema(Map<String, Object?> json) {
  final properties = <String, Schema>{};
  final raw = json['properties'];
  if (raw is Map) {
    for (final entry in raw.entries) {
      if (entry.value is Map) {
        properties[entry.key.toString()] = _property(entry.value as Map);
      }
    }
  }
  final requiredRaw = json['required'];
  return ObjectSchema(
    properties: properties,
    required: requiredRaw is List
        ? requiredRaw.map((item) => item.toString()).toList()
        : null,
  );
}

Schema _property(Map<dynamic, dynamic> json) {
  final description = json['description'] as String?;
  switch (json['type']) {
    case 'integer':
      return IntegerSchema(description: description);
    case 'number':
      return NumberSchema(description: description);
    case 'boolean':
      return BooleanSchema(description: description);
    case 'array':
      return ListSchema(description: description, items: ObjectSchema());
    case 'string':
      return StringSchema(description: description);
    default:
      return StringSchema(description: description);
  }
}

/// Exposed so tests can drive the same JSON-RPC handler the HTTP transport uses.
Future<String?> debugHandle(EditorTools tools, String body) {
  return handleMcpMessage(tools, body, sessionId: 'test');
}
