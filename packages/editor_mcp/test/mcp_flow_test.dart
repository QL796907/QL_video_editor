import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:async/async.dart';
import 'package:editor_core/editor_core.dart';
import 'package:editor_mcp/editor_mcp.dart';
import 'package:test/test.dart';

void main() {
  test('stdio protocol lists tools and reads the project resource', () async {
    final process = await Process.start(Platform.resolvedExecutable, [
      'run',
      '--no-serve-devtools',
      'apps/ql_mcp/bin/ql_mcp.dart',
    ]);
    addTearDown(() => process.kill());
    final incoming = StreamQueue(
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    addTearDown(incoming.cancel);
    final errors = StringBuffer();
    process.stderr.transform(utf8.decoder).listen(errors.write);

    process.stdin.writeln(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 1,
        'method': 'initialize',
        'params': {
          'protocolVersion': '2025-03-26',
          'capabilities': <String, Object?>{},
          'clientInfo': <String, Object?>{'name': 'test', 'version': '0.0.1'},
        },
      }),
    );
    final init = await _read(incoming, 1);
    expect(init['result'], isNotNull);

    process.stdin.writeln(
      jsonEncode({'jsonrpc': '2.0', 'method': 'notifications/initialized'}),
    );
    process.stdin.writeln(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 2,
        'method': 'tools/list',
        'params': <String, Object?>{},
      }),
    );
    final tools = await _read(incoming, 2);
    final names = ((tools['result'] as Map)['tools'] as List)
        .map((tool) => (tool as Map)['name'])
        .toList();
    expect(names, containsAll(['project_create', 'clip_trim', 'export_render', 'live_extract']));

    process.stdin.writeln(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 3,
        'method': 'resources/read',
        'params': {'uri': 'project://current'},
      }),
    );
    final resource = await _read(incoming, 3);
    expect(jsonEncode(resource), contains('track-video'));
    expect(errors.toString(), isNot(contains('Unhandled')));
  });

  test('tools trim a real video and export it', () async {
    final dir = Directory.systemTemp.createTempSync('qlmcp');
    addTearDown(() => dir.deleteSync(recursive: true));
    final source = '${dir.path}/src.mp4';
    final project = '${dir.path}/demo.qlproj';
    final output = '${dir.path}/out.mp4';
    final made = await Process.run('ffmpeg', [
      '-y',
      '-f',
      'lavfi',
      '-i',
      'testsrc=duration=4:size=160x120:rate=15',
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=4',
      '-shortest',
      source,
    ]);
    expect(made.exitCode, 0, reason: made.stderr.toString());

    final tools = EditorTools();
    expect(
      (await tools.call('project_create', {'path': project, 'width': 160, 'height': 120, 'fps': 15})).isError,
      isFalse,
    );
    final imported = await tools.call('media_import', {'path': source});
    expect(imported.isError, isFalse, reason: imported.text);
    final assetId = RegExp(r'asset-\d+').firstMatch(imported.text)!.group(0)!;
    final clip = await tools.call('clip_add', {
      'assetId': assetId,
      'sourceIn': 1,
      'sourceOut': 3,
      'timelineStart': 0,
    });
    expect(clip.isError, isFalse, reason: clip.text);
    final exported = await tools.call('export_render', {'path': output, 'kind': 'video'});
    expect(exported.isError, isFalse, reason: exported.text);
    final info = await MediaProbe().inspect(output, id: 'out');
    expect(info.duration!, closeTo(2, 0.25));
    expect((await tools.call('export_status', {})).text, contains(output));

    final server = HttpMcpServer(tools: tools, token: 'test-token');
    await server.start();
    addTearDown(server.close);
    final client = HttpClient();
    final request = await client.post(server.host, server.port!, '/mcp');
    request.headers.set(HttpHeaders.authorizationHeader, 'Bearer test-token');
    request.write(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': 7,
        'method': 'tools/call',
        'params': <String, Object?>{
          'name': 'project_get_state',
          'arguments': <String, Object?>{},
        },
      }),
    );
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    expect(response.statusCode, 200);
    expect(body, contains(assetId));
    client.close();
  });
}

Future<Map<String, Object?>> _read(StreamQueue<String> incoming, int id) async {
  while (true) {
    final line = await incoming.next.timeout(const Duration(seconds: 30));
    if (line.trim().isEmpty) {
      continue;
    }
    final decoded = jsonDecode(line);
    if (decoded is Map) {
      final mapped = <String, Object?>{
        for (final entry in decoded.entries) entry.key.toString(): entry.value as Object?,
      };
      if (mapped['id'] == id) {
        return mapped;
      }
    }
  }
}
