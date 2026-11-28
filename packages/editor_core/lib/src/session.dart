import 'dart:convert';
import 'dart:io';

import 'commands.dart';
import 'project.dart';

class _Step {
  _Step(this.done, this.undo);

  final EditCommand done;
  final EditCommand undo;
}

/// Holds one project plus undo and redo.
class EditorSession {
  EditorSession({Project? project, this.path}) : project = project ?? Project();

  Project project;
  String? path;
  final List<_Step> _undo = [];
  final List<_Step> _redo = [];

  String lastAction = '';

  bool get canUndo => _undo.isNotEmpty;

  bool get canRedo => _redo.isNotEmpty;

  void execute(EditCommand command) {
    executeAll([command]);
  }

  /// Several commands that undo and redo as one step.
  void executeAll(List<EditCommand> commands) {
    if (commands.isEmpty) {
      return;
    }
    final undos = <EditCommand>[];
    for (final command in commands) {
      undos.add(command.inverse(project));
      command.apply(project);
    }
    lastAction = describeCommand(commands.last);
    _undo.add(
      _Step(
        commands.length == 1 ? commands.single : CompoundCommand(commands),
        CompoundCommand(undos.reversed.toList()),
      ),
    );
    _redo.clear();
  }

  void undo() {
    if (_undo.isEmpty) {
      throw EditException('没有可以撤销的操作。');
    }
    final step = _undo.removeLast();
    step.undo.apply(project);
    _redo.add(step);
  }

  void redo() {
    if (_redo.isEmpty) {
      throw EditException('没有可以重做的操作。');
    }
    final step = _redo.removeLast();
    step.done.apply(project);
    _undo.add(step);
  }

  void save() {
    final filePath = path;
    if (filePath == null) {
      throw EditException('还没有保存路径。');
    }
    saveTo(filePath);
  }

  void saveTo(String filePath) {
    final file = File(filePath);
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync('${encoder.convert(project.toJson())}\n');
    path = filePath;
  }

  static EditorSession open(String filePath) {
    final raw = jsonDecode(File(filePath).readAsStringSync());
    if (raw is! Map) {
      throw EditException('工程文件不是有效的 JSON。');
    }
    final json = raw.map(
      (key, value) => MapEntry(key.toString(), value as Object?),
    );
    return EditorSession(project: Project.fromJson(json), path: filePath);
  }
}
