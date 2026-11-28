import 'dart:async';
import 'dart:io';

import 'package:editor_core/editor_core.dart';
import 'package:editor_mcp/editor_mcp.dart';
import 'package:flutter/foundation.dart';

import 'runner.dart';

class EditorController extends ChangeNotifier {
  EditorController() {
    tools = EditorTools(runner: createRunner(), probe: createProbe());
    tools.onBegin = () {
      aiBusy = true;
      status = 'AI 正在编辑';
      _emit();
    };
    tools.onFinished = (response) {
      aiBusy = false;
      status = response.isError ? response.text : 'AI：${tools.session.lastAction}';
      dirty = true;
      _emit();
    };
  }

  late final EditorTools tools;
  HttpMcpServer? mcp;
  bool aiBusy = false;
  bool dirty = false;
  bool exporting = false;
  bool allowLan = false;
  String? status;
  String? externalNotice;
  String? selectedClipId;
  String? selectedAssetId;
  Timer? _watch;
  DateTime? _savedStamp;
  bool _closed = false;

  void _emit() {
    if (!_closed) {
      notifyListeners();
    }
  }

  EditorSession get session => tools.session;

  String? get mcpUrl => mcp?.url;

  String? get mcpToken => mcp?.token;

  String get connectionNote {
    final url = mcpUrl;
    final token = mcpToken;
    if (url == null || token == null) {
      return 'AI 连接还没打开。';
    }
    return '''
{
  "mcpServers": {
    "qingjian": {
      "url": "$url",
      "headers": {"Authorization": "Bearer $token"}
    }
  }
}''';
  }

  Future<void> startMcp() async {
    await mcp?.close();
    final server = HttpMcpServer(
      tools: tools,
      host: allowLan ? '0.0.0.0' : '127.0.0.1',
    );
    try {
      await server.start();
      mcp = server;
      status = 'AI 可以连接 $mcpUrl';
    } catch (error) {
      status = 'AI 连接没有打开：$error';
      mcp = null;
    }
    _emit();
  }

  void watchDisk() {
    _watch?.cancel();
    _watch = Timer.periodic(const Duration(seconds: 2), (_) => _checkDisk());
  }

  void _checkDisk() {
    final path = session.path;
    if (path == null) {
      return;
    }
    final file = File(path);
    if (!file.existsSync()) {
      return;
    }
    final stamp = file.lastModifiedSync();
    final saved = _savedStamp;
    if (saved != null && stamp.isAfter(saved.add(const Duration(milliseconds: 200)))) {
      externalNotice = '工程文件被别的程序改过了。';
      _emit();
    }
  }

  void markSaved() {
    final path = session.path;
    if (path != null && File(path).existsSync()) {
      _savedStamp = File(path).lastModifiedSync();
    }
    dirty = false;
    externalNotice = null;
  }

  void reloadFromDisk() {
    final path = session.path;
    if (path == null) {
      return;
    }
    tools.session = EditorSession.open(path);
    markSaved();
    status = '已重新打开工程';
    _emit();
  }

  Future<void> importFiles(List<String> paths) async {
    for (final path in paths) {
      final response = await tools.call('media_import', {'path': path});
      status = response.text;
      if (!response.isError) {
        dirty = true;
      }
    }
    _emit();
  }

  void run(EditCommand command) {
    try {
      session.execute(command);
      dirty = true;
      status = session.lastAction;
    } on EditException catch (error) {
      status = error.message;
    }
    _emit();
  }

  void undo() {
    try {
      session.undo();
      dirty = true;
      status = '已撤销';
    } on EditException catch (error) {
      status = error.message;
    }
    _emit();
  }

  void redo() {
    try {
      session.redo();
      dirty = true;
      status = '已重做';
    } on EditException catch (error) {
      status = error.message;
    }
    _emit();
  }

  void selectAsset(String? id) {
    selectedAssetId = id;
    _emit();
  }

  void selectClip(String? id) {
    selectedClipId = id;
    final found = id == null ? null : session.project.findClip(id);
    if (found != null) {
      selectedAssetId = found.clip.assetId;
    }
    _emit();
  }

  Future<void> saveAs(String path) async {
    session.saveTo(path);
    markSaved();
    status = '已保存';
    _emit();
  }

  Future<void> openProject(String path) async {
    tools.session = EditorSession.open(path);
    selectedClipId = null;
    markSaved();
    status = '已打开工程';
    _emit();
  }

  Future<void> exportTo(String path, {ExportKind kind = ExportKind.video, String? imageAssetId}) async {
    exporting = true;
    status = '正在导出…';
    _emit();
    try {
      await exportProject(
        ExportRequest(
          project: session.project,
          outputPath: path,
          kind: kind,
          imageAssetId: imageAssetId,
        ),
        tools.runner,
      );
      status = '已导出 $path';
    } on EditException catch (error) {
      status = error.message;
    } finally {
      exporting = false;
      _emit();
    }
  }

  @override
  void dispose() {
    _closed = true;
    _watch?.cancel();
    unawaited(mcp?.close());
    super.dispose();
  }
}
