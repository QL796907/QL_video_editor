import 'dart:io';

import 'package:editor_core/editor_core.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide ResizeImage;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'controller.dart';

class EditorPage extends StatefulWidget {
  const EditorPage({super.key, this.enablePreview = true});

  final bool enablePreview;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  late final EditorController controller;
  Player? player;
  VideoController? video;

  @override
  void initState() {
    super.initState();
    controller = EditorController()
      ..watchDisk()
      ..addListener(_onChange);
    if (!Platform.isAndroid) {
      controller.startMcp();
    }
    if (widget.enablePreview) {
      player = Player();
      video = VideoController(player!);
    }
  }

  void _onChange() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    controller
      ..removeListener(_onChange)
      ..dispose();
    player?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final project = controller.session.project;
    return Scaffold(
      appBar: AppBar(
        title: const Text('q剪'),
        actions: [
          IconButton(
            tooltip: '撤销',
            onPressed: controller.session.canUndo ? controller.undo : null,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: '重做',
            onPressed: controller.session.canRedo ? controller.redo : null,
            icon: const Icon(Icons.redo),
          ),
          IconButton(
            tooltip: '打开工程',
            onPressed: _open,
            icon: const Icon(Icons.folder_open),
          ),
          IconButton(tooltip: '保存', onPressed: _save, icon: const Icon(Icons.save)),
          IconButton(
            tooltip: '导出',
            onPressed: controller.exporting ? null : _export,
            icon: const Icon(Icons.ios_share),
          ),
          IconButton(
            tooltip: '给 AI 用',
            onPressed: _showAi,
            icon: Icon(controller.aiBusy ? Icons.auto_awesome : Icons.smart_toy_outlined),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 800;
          final notices = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (controller.aiBusy) const LinearProgressIndicator(),
              if (controller.externalNotice != null)
                MaterialBanner(
                  content: Text(controller.externalNotice!),
                  actions: [
                    TextButton(
                      onPressed: controller.reloadFromDisk,
                      child: const Text('重新打开'),
                    ),
                  ],
                ),
            ],
          );
          final timeline = _timeline(project, height: wide ? 160 : 120);
          final status = controller.status == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    controller.status!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
          if (wide) {
            return Column(
              children: [
                notices,
                Expanded(
                  child: Row(
                    children: [
                      SizedBox(width: 220, child: _assets(project)),
                      Expanded(child: _preview(project)),
                      SizedBox(width: 260, child: _properties(project)),
                    ],
                  ),
                ),
                timeline,
                status,
              ],
            );
          }
          return Column(
            children: [
              notices,
              SizedBox(height: 180, child: _preview(project)),
              SizedBox(height: 108, child: _assets(project)),
              Expanded(child: _properties(project)),
              timeline,
              status,
            ],
          );
        },
      ),
    );
  }

  Widget _assets(Project project) {
    return Column(
      children: [
        ListTile(
          title: const Text('素材'),
          trailing: IconButton(onPressed: _import, icon: const Icon(Icons.add)),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final asset in project.assets)
                ListTile(
                  selected: asset.id == controller.selectedAssetId,
                  title: Text(_fileName(asset.path)),
                  subtitle: Text(asset.type.name),
                  onTap: () => controller.selectAsset(asset.id),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _preview(Project project) {
    final assetId = controller.selectedAssetId;
    final asset = assetId == null ? null : project.assetById(assetId);
    if (asset == null) {
      return const Center(child: Text('导入视频或图片，拖到下面的时间线。'));
    }
    if (asset.type == AssetType.image || !widget.enablePreview) {
      final file = File(asset.path);
      if (!file.existsSync()) {
        return Center(child: Text(asset.path));
      }
      return Center(child: Image.file(file, fit: BoxFit.contain));
    }
    final current = video;
    if (current == null) {
      return const Center(child: Text('这个环境不能预览视频。'));
    }
    return Column(
      children: [
        Expanded(child: Video(controller: current)),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              onPressed: () => _play(asset),
              icon: const Icon(Icons.play_arrow),
            ),
            IconButton(
              onPressed: () => player?.pause(),
              icon: const Icon(Icons.pause),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _play(Asset asset) async {
    final mediaPath = asset.type == AssetType.live
        ? (asset.companionPath ?? asset.path)
        : asset.path;
    await player?.open(Media(mediaPath));
    final clipId = controller.selectedClipId;
    final clip = clipId == null ? null : controller.session.project.findClip(clipId)?.clip;
    if (clip != null) {
      await player?.seek(Duration(milliseconds: (clip.sourceIn * 1000).round()));
    }
  }

  Widget _properties(Project project) {
    final clipId = controller.selectedClipId;
    final found = clipId == null ? null : project.findClip(clipId);
    final assetId = controller.selectedAssetId;
    final asset = assetId == null ? null : project.assetById(assetId);
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (found != null) ...[
          Text('片段 ${found.clip.id}'),
          Text('速度 ${found.clip.speed.toStringAsFixed(2)}'),
          _CommitSlider(
            value: found.clip.speed,
            min: 0.25,
            max: 4,
            onCommit: (value) => controller.run(
              SetClipSpeed(clipId: found.clip.id, speed: value),
            ),
          ),
          Text('音量 ${found.clip.volume.toStringAsFixed(2)}'),
          _CommitSlider(
            value: found.clip.volume,
            max: 2,
            onCommit: (value) => controller.run(
              SetClipVolume(clipId: found.clip.id, volume: value),
            ),
          ),
          DropdownButton<String>(
            value: found.clip.transition,
            items: const [
              DropdownMenuItem(value: 'none', child: Text('无转场')),
              DropdownMenuItem(value: 'fade', child: Text('淡入淡出')),
              DropdownMenuItem(value: 'wipeleft', child: Text('向左擦除')),
              DropdownMenuItem(value: 'slideleft', child: Text('向左滑入')),
            ],
            onChanged: (value) {
              if (value == null) {
                return;
              }
              controller.run(
                SetClipTransition(
                  clipId: found.clip.id,
                  transition: value,
                  duration: value == 'none' ? 0 : 0.5,
                ),
              );
            },
          ),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => controller.run(
                  SplitClip(
                    clipId: found.clip.id,
                    timelineTime: found.clip.timelineStart + found.clip.timelineDuration / 2,
                    newClipId: project.allocateId('clip'),
                  ),
                ),
                child: const Text('从中间切开'),
              ),
              OutlinedButton(
                onPressed: () {
                  controller.run(DeleteClip(found.clip.id));
                  controller.selectClip(null);
                },
                child: const Text('删除片段'),
              ),
            ],
          ),
        ],
        if (asset != null &&
            (asset.type == AssetType.image || asset.type == AssetType.animated)) ...[
          const Divider(),
          const Text('图片'),
          OutlinedButton(
            onPressed: () => controller.run(RotateImage(assetId: asset.id, rotation: 90)),
            child: const Text('旋转 90°'),
          ),
          if (asset.width != null && asset.height != null)
            OutlinedButton(
              onPressed: () {
                final width = asset.width!;
                final height = asset.height!;
                final side = width < height ? width : height;
                controller.run(
                  CropImage(
                    assetId: asset.id,
                    x: (width - side) ~/ 2,
                    y: (height - side) ~/ 2,
                    width: side,
                    height: side,
                  ),
                );
              },
              child: const Text('裁成正方形'),
            ),
          OutlinedButton(
            onPressed: () {
              final width = asset.width;
              final height = asset.height;
              controller.run(
                ResizeImage(
                  assetId: asset.id,
                  width: width == null ? 960 : (width ~/ 2 < 1 ? 1 : width ~/ 2),
                  height: height == null ? null : (height ~/ 2 < 1 ? 1 : height ~/ 2),
                ),
              );
            },
            child: const Text('缩小一半'),
          ),
          OutlinedButton(
            onPressed: () => controller.run(
              AdjustImage(
                assetId: asset.id,
                brightness: 0.1,
                contrast: 1.1,
                saturation: 1.1,
              ),
            ),
            child: const Text('稍微提亮'),
          ),
        ],
        const Divider(),
        OutlinedButton(
          onPressed: asset == null
              ? null
              : () {
                  final id = project.allocateId('clip');
                  controller.run(
                    AddClip(
                      clipId: id,
                      trackId: project.mainVideoTrack.id,
                      assetId: asset.id,
                      sourceIn: 0,
                      sourceOut: asset.duration ?? 3,
                      timelineStart: project.duration,
                    ),
                  );
                  controller.selectClip(id);
                },
          child: const Text('放到时间线末尾'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () {
            final id = project.allocateId('text');
            controller.run(
              AddText(
                TextItem(
                  id: id,
                  text: '文字',
                  timelineStart: 0,
                  duration: 3,
                ),
              ),
            );
          },
          child: const Text('加一段文字'),
        ),
        OutlinedButton(
          onPressed: () {
            final id = project.allocateId('track');
            controller.run(AddTrack(trackId: id, kind: TrackKind.video));
          },
          child: const Text('加一条视频轨'),
        ),
      ],
    );
  }

  Widget _timeline(Project project, {required double height}) {
    const pps = 80.0;
    final tracks = project.tracks.where((track) => track.kind == TrackKind.video).toList();
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: SizedBox(
        height: height,
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            for (final track in tracks)
              SizedBox(
                height: 64,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    SizedBox(
                      width: 56,
                      child: Center(
                        child: Text(
                          track.id == project.mainVideoTrack.id ? '主轨' : '画中画',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ),
                    for (final clip in track.clips)
                      _ClipBlock(
                        clip: clip,
                        pps: pps,
                        selected: clip.id == controller.selectedClipId,
                        onTap: () => controller.selectClip(clip.id),
                        onMove: (start) => controller.run(
                          MoveClip(
                            clipId: clip.id,
                            timelineStart: start < 0 ? 0 : start,
                          ),
                        ),
                        onTrim: (sourceIn, sourceOut) => controller.run(
                          TrimClip(
                            clipId: clip.id,
                            sourceIn: sourceIn,
                            sourceOut: sourceOut,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _import() async {
    final result = await FilePicker.platform.pickFiles(allowMultiple: true);
    if (result == null) {
      return;
    }
    await controller.importFiles(result.paths.whereType<String>().toList());
  }

  Future<void> _save() async {
    final existing = controller.session.path;
    final path = existing ??
        await FilePicker.platform.saveFile(
          dialogTitle: '保存工程',
          fileName: '未命名.qlproj',
        );
    if (path == null) {
      return;
    }
    await controller.saveAs(path.endsWith('.qlproj') ? path : '$path.qlproj');
  }

  Future<void> _open() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['qlproj', 'json'],
    );
    final path = result?.files.single.path;
    if (path == null) {
      return;
    }
    await controller.openProject(path);
  }

  Future<void> _export() async {
    final path = await FilePicker.platform.saveFile(
      dialogTitle: '导出成片',
      fileName: '成片.mp4',
    );
    if (path == null) {
      return;
    }
    final lower = path.toLowerCase();
    final kind = lower.endsWith('.gif')
        ? ExportKind.gif
        : lower.endsWith('.webp')
        ? ExportKind.webp
        : lower.endsWith('.jpg') || lower.endsWith('.png')
        ? ExportKind.image
        : ExportKind.video;
    await controller.exportTo(
      path,
      kind: kind,
      imageAssetId: kind == ExportKind.image ? controller.selectedAssetId : null,
    );
  }

  Future<void> _showAi() async {
    if (controller.mcp == null) {
      await controller.startMcp();
    }
    if (!mounted) {
      return;
    }
    final note = controller.connectionNote;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('给 AI 用'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('软件开着的时候，把下面这段配置交给 Cursor 或 Claude，AI 就能直接改你正在剪的工程。'),
            const SizedBox(height: 12),
            SelectableText(note),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('允许同一网络里的手机连接'),
              value: controller.allowLan,
              onChanged: (value) async {
                controller.allowLan = value;
                await controller.startMcp();
                if (context.mounted) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: note));
              Navigator.of(context).pop();
            },
            child: const Text('复制'),
          ),
        ],
      ),
    );
  }
}

class _ClipBlock extends StatefulWidget {
  const _ClipBlock({
    required this.clip,
    required this.pps,
    required this.selected,
    required this.onTap,
    required this.onMove,
    required this.onTrim,
  });

  final Clip clip;
  final double pps;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<double> onMove;
  final void Function(double sourceIn, double sourceOut) onTrim;

  @override
  State<_ClipBlock> createState() => _ClipBlockState();
}

class _ClipBlockState extends State<_ClipBlock> {
  double bodyDelta = 0;
  double leftDelta = 0;
  double rightDelta = 0;

  @override
  Widget build(BuildContext context) {
    final clip = widget.clip;
    final width = (clip.timelineDuration * widget.pps).clamp(48, 2000).toDouble();
    return GestureDetector(
      onTap: widget.onTap,
      onHorizontalDragUpdate: (details) => bodyDelta += details.delta.dx,
      onHorizontalDragEnd: (_) {
        final seconds = bodyDelta / widget.pps;
        bodyDelta = 0;
        if (seconds.abs() > 0.05) {
          widget.onMove(clip.timelineStart + seconds);
        }
      },
      child: Container(
        width: width,
        margin: const EdgeInsets.only(right: 8),
        decoration: BoxDecoration(
          color: widget.selected ? const Color(0xFF2F6FED) : const Color(0xFFD7E3FF),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            _handle(
              onUpdate: (dx) => leftDelta += dx,
              onEnd: () {
                final sourceDelta = leftDelta / widget.pps * clip.speed;
                leftDelta = 0;
                final next = clip.sourceIn + sourceDelta;
                if (next < clip.sourceOut - 0.05) {
                  widget.onTrim(next < 0 ? 0 : next, clip.sourceOut);
                }
              },
            ),
            Expanded(
              child: Center(
                child: Text(
                  clip.id,
                  style: TextStyle(
                    color: widget.selected ? Colors.white : Colors.black87,
                  ),
                ),
              ),
            ),
            _handle(
              onUpdate: (dx) => rightDelta += dx,
              onEnd: () {
                final sourceDelta = rightDelta / widget.pps * clip.speed;
                rightDelta = 0;
                final next = clip.sourceOut + sourceDelta;
                if (next > clip.sourceIn + 0.05) {
                  widget.onTrim(clip.sourceIn, next);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _handle({
    required ValueChanged<double> onUpdate,
    required VoidCallback onEnd,
  }) {
    return GestureDetector(
      onHorizontalDragUpdate: (details) => onUpdate(details.delta.dx),
      onHorizontalDragEnd: (_) => onEnd(),
      child: const SizedBox(width: 14, child: Center(child: Text('|'))),
    );
  }
}

class _CommitSlider extends StatefulWidget {
  const _CommitSlider({
    required this.value,
    required this.onCommit,
    this.min = 0,
    required this.max,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onCommit;

  @override
  State<_CommitSlider> createState() => _CommitSliderState();
}

class _CommitSliderState extends State<_CommitSlider> {
  double? dragging;

  @override
  Widget build(BuildContext context) {
    final shown = (dragging ?? widget.value).clamp(widget.min, widget.max).toDouble();
    return Slider(
      value: shown,
      min: widget.min,
      max: widget.max,
      onChanged: (value) => setState(() => dragging = value),
      onChangeEnd: (value) {
        setState(() => dragging = null);
        widget.onCommit(value);
      },
    );
  }
}

String _fileName(String path) {
  final slash = path.replaceAll('\\', '/');
  final index = slash.lastIndexOf('/');
  return index < 0 ? path : slash.substring(index + 1);
}
