import 'dart:convert';
import 'dart:io';

import 'package:editor_core/editor_core.dart';

class ToolSpec {
  const ToolSpec({
    required this.name,
    required this.description,
    required this.schema,
  });

  final String name;
  final String description;
  final Map<String, Object?> schema;
}

class ToolResponse {
  const ToolResponse(this.text, {this.isError = false, this.imagePath});

  final String text;
  final bool isError;
  final String? imagePath;
}

/// Turns MCP tool calls into [EditCommand]s. Transports stay outside this class.
class EditorTools {
  EditorTools({
    EditorSession? session,
    FfmpegRunner? runner,
    MediaProbe? probe,
  }) : session = session ?? EditorSession(),
       runner = runner ?? ProcessFfmpegRunner(),
       probe = probe ?? MediaProbe();

  EditorSession session;
  final FfmpegRunner runner;
  final MediaProbe probe;
  String? lastExportPath;
  String? lastExportError;
  bool exporting = false;
  void Function()? onBegin;
  void Function(ToolResponse response)? onFinished;

  static final List<ToolSpec> specs = [
    _spec('project_create', '新建一个剪辑工程并保存成 .qlproj。', {
      'path': _string('要保存的工程路径'),
      'width': _intProp('画面宽度，默认 1280'),
      'height': _intProp('画面高度，默认 720'),
      'fps': _number('帧率，默认 30'),
    }, ['path']),
    _spec('project_open', '打开一个已有的 .qlproj 工程。', {
      'path': _string('工程路径'),
    }, ['path']),
    _spec('project_save', '保存当前工程。', {
      'path': _string('不填就保存到上次的路径'),
    }),
    _spec('project_get_state', '读取当前工程的完整 JSON。', {}),
    _spec('media_import', '把视频、图片、动图或实况导入当前工程。', {
      'path': _string('素材文件路径'),
      'companion': _string('实况视频路径。iPhone 实况可以不填，会按同名文件找'),
    }, ['path']),
    _spec('media_probe', '查看一个文件的时长、尺寸和类型，不导入工程。', {
      'path': _string('文件路径'),
    }, ['path']),
    _spec('clip_add', '把素材放到时间线上。', {
      'assetId': _string('素材 id'),
      'sourceIn': _number('入点，秒'),
      'sourceOut': _number('出点，秒。图片可省略，默认 3 秒'),
      'timelineStart': _number('放在时间线的第几秒'),
      'speed': _number('速度，默认 1'),
      'trackId': _string('轨道 id，不填就放主视频轨'),
      'audio': _bool('为 true 时放到音轨'),
    }, ['assetId']),
    _spec('clip_trim', '修改片段的入点和出点。', {
      'clipId': _string('片段 id'),
      'sourceIn': _number('入点，秒'),
      'sourceOut': _number('出点，秒'),
    }, ['clipId', 'sourceIn', 'sourceOut']),
    _spec('clip_split', '在时间线上把片段切开。', {
      'clipId': _string('片段 id'),
      'time': _number('分割点，时间线上的秒数'),
    }, ['clipId', 'time']),
    _spec('clip_move', '移动片段。', {
      'clipId': _string('片段 id'),
      'timelineStart': _number('新的开始时间'),
      'trackId': _string('目标轨道，可不填'),
    }, ['clipId', 'timelineStart']),
    _spec('clip_delete', '从时间线删除片段。', {
      'clipId': _string('片段 id'),
    }, ['clipId']),
    _spec('clip_set_speed', '设置片段速度。', {
      'clipId': _string('片段 id'),
      'speed': _number('速度倍数'),
    }, ['clipId', 'speed']),
    _spec('clip_set_volume', '设置片段音量，1 是原始音量。', {
      'clipId': _string('片段 id'),
      'volume': _number('0 到 4'),
    }, ['clipId', 'volume']),
    _spec('clip_set_transform', '设置画中画的位置、缩放和旋转。', {
      'clipId': _string('片段 id'),
      'x': _number('左边距'),
      'y': _number('上边距'),
      'scale': _number('缩放，1 是原始大小'),
      'rotation': _number('旋转角度'),
      'opacity': _number('不透明度，0 到 1'),
    }, ['clipId']),
    _spec('clip_set_filter', '给片段设置滤镜。会替换这个片段上的全部滤镜。', {
      'clipId': _string('片段 id'),
      'name': _string('eq、hue 或 colorbalance'),
      'brightness': _number('eq 亮度，-1 到 1'),
      'contrast': _number('eq 对比度，默认 1'),
      'saturation': _number('eq 饱和度，默认 1'),
      'hue': _number('hue 色相角度'),
      'rs': _number('colorbalance 红色'),
      'gs': _number('colorbalance 绿色'),
      'bs': _number('colorbalance 蓝色'),
    }, ['clipId', 'name']),
    _spec('clip_set_transition', '设置片段接到下一段时的转场。', {
      'clipId': _string('片段 id'),
      'transition': _string('none、fade、wipeleft、slideleft'),
      'duration': _number('转场秒数'),
    }, ['clipId', 'transition', 'duration']),
    _spec('clip_set_keyframes', '设置片段关键帧。time 是相对片段开头的秒数。', {
      'clipId': _string('片段 id'),
      'property': _string('x、y、scale、opacity 或 volume'),
      'frames': _array('关键帧列表，每项含 time 和 value'),
    }, ['clipId', 'property', 'frames']),
    _spec('track_add', '新增一条视频轨或音轨。', {
      'kind': _string('video 或 audio'),
    }, ['kind']),
    _spec('image_crop', '裁剪图片。', {
      'assetId': _string('素材 id'),
      'x': _intProp('左'),
      'y': _intProp('上'),
      'width': _intProp('宽'),
      'height': _intProp('高'),
    }, ['assetId', 'x', 'y', 'width', 'height']),
    _spec('image_rotate', '旋转图片。', {
      'assetId': _string('素材 id'),
      'rotation': _intProp('0、90、180 或 270'),
    }, ['assetId', 'rotation']),
    _spec('image_resize', '缩放图片。宽或高可以只填一个。', {
      'assetId': _string('素材 id'),
      'width': _intProp('宽'),
      'height': _intProp('高'),
    }, ['assetId']),
    _spec('image_adjust', '调整图片亮度、对比度、饱和度。', {
      'assetId': _string('素材 id'),
      'brightness': _number('亮度，-1 到 1，默认 0'),
      'contrast': _number('对比度，默认 1'),
      'saturation': _number('饱和度，默认 1'),
    }, ['assetId']),
    _spec('text_add', '在画面上加文字。', {
      'text': _string('文字内容'),
      'timelineStart': _number('开始秒'),
      'duration': _number('持续秒'),
      'x': _number('左边距'),
      'y': _number('上边距'),
      'fontSize': _intProp('字号，默认 48'),
      'color': _string('颜色，例如 #FFFFFF'),
    }, ['text', 'timelineStart', 'duration']),
    _spec('text_delete', '删除文字。', {'textId': _string('文字 id')}, ['textId']),
    _spec('sticker_add', '把一张图当成贴纸叠到画面上。', {
      'assetId': _string('图片素材 id'),
      'timelineStart': _number('开始秒'),
      'duration': _number('持续秒'),
      'x': _number('左边距'),
      'y': _number('上边距'),
      'scale': _number('缩放'),
    }, ['assetId', 'timelineStart', 'duration']),
    _spec('sticker_delete', '删除贴纸。', {
      'stickerId': _string('贴纸 id'),
    }, ['stickerId']),
    _spec('subtitle_add', '加一条字幕。', {
      'text': _string('字幕'),
      'start': _number('开始秒'),
      'end': _number('结束秒'),
    }, ['text', 'start', 'end']),
    _spec('subtitle_delete', '删除字幕。', {'cueId': _string('字幕 id')}, ['cueId']),
    _spec('canvas_set', '设置成片的宽、高和帧率。', {
      'width': _intProp('宽'),
      'height': _intProp('高'),
      'fps': _number('帧率'),
    }, ['width', 'height', 'fps']),
    _spec('undo', '撤销上一步。', {}),
    _spec('redo', '重做。', {}),
    _spec('preview_frame', '导出时间线上某一秒的画面，方便查看剪辑结果。', {
      'time': _number('秒'),
      'path': _string('图片保存路径，不填就放在临时目录'),
    }),
    _spec('export_render', '把当前工程导出成文件。', {
      'path': _string('输出路径'),
      'kind': _string('video、gif、webp、image 或 frame'),
      'imageAssetId': _string('导出单张图片时的素材 id'),
      'assetId': _string('只导出某个动图素材时填写'),
      'fps': _intProp('动图帧率'),
      'width': _intProp('动图宽度'),
      'start': _number('动图入点'),
      'end': _number('动图出点'),
      'time': _number('frame 类型的时间点'),
    }, ['path']),
    _spec('export_status', '查看上一次导出的结果。', {}),
    _spec('live_extract', '从安卓实况图里抽出视频，或配对 iPhone 实况，并导入工程。', {
      'path': _string('实况封面或安卓动态照片'),
      'video': _string('已经分开的视频路径，可不填'),
      'output': _string('抽出的视频保存路径，可不填'),
    }, ['path']),
    _spec('live_set_cover', '设置实况或动图的封面时间。', {
      'assetId': _string('素材 id'),
      'time': _number('秒'),
    }, ['assetId', 'time']),
    _spec('live_pack', '把一张 JPEG 和一个视频打包成安卓实况图。', {
      'jpeg': _string('JPEG 路径'),
      'video': _string('MP4 路径'),
      'output': _string('输出路径'),
    }, ['jpeg', 'video', 'output']),
    _spec('animated_export', '把动图或实况导出成 GIF、WebP 或 MP4。', {
      'assetId': _string('素材 id'),
      'path': _string('输出路径'),
      'format': _string('gif、webp 或 mp4'),
      'fps': _intProp('帧率，默认 12'),
      'width': _intProp('宽度，可不填'),
      'start': _number('入点'),
      'end': _number('出点'),
    }, ['assetId', 'path']),
  ];

  String get projectJson =>
      const JsonEncoder.withIndent('  ').convert(session.project.toJson());

  Future<ToolResponse> call(String name, Map<String, Object?> args) async {
    onBegin?.call();
    try {
      exporting = name == 'export_render' || name == 'animated_export';
      final text = await _dispatch(name, args);
      exporting = false;
      final response = ToolResponse(
        text,
        imagePath: name == 'preview_frame' ? text : null,
      );
      onFinished?.call(response);
      return response;
    } on EditException catch (error) {
      exporting = false;
      lastExportError = error.message;
      final response = ToolResponse(error.message, isError: true);
      onFinished?.call(response);
      return response;
    } catch (error) {
      exporting = false;
      lastExportError = '$error';
      final response = ToolResponse('$error', isError: true);
      onFinished?.call(response);
      return response;
    }
  }

  Future<String> _dispatch(String name, Map<String, Object?> args) async {
    switch (name) {
      case 'project_create':
        return _create(args);
      case 'project_open':
        session = EditorSession.open(_req(args, 'path'));
        return '已打开 ${session.path}';
      case 'project_save':
        final path = _opt(args, 'path');
        if (path != null) {
          session.saveTo(path);
        } else {
          session.save();
        }
        return '已保存 ${session.path}';
      case 'project_get_state':
        return projectJson;
      case 'media_import':
        return _import(args);
      case 'media_probe':
        final asset = await probe.inspect(_req(args, 'path'), id: 'probe');
        return jsonEncode(asset.toJson());
      case 'clip_add':
        return _addClip(args);
      case 'clip_trim':
        final found = session.project.findClip(_req(args, 'clipId'));
        if (found == null) {
          throw EditException('找不到片段 ${_req(args, 'clipId')}。');
        }
        final clip = found.clip;
        session.execute(
          TrimClip(
            clipId: clip.id,
            sourceIn: _num(args, 'sourceIn', clip.sourceIn),
            sourceOut: _num(args, 'sourceOut', clip.sourceOut),
          ),
        );
        return '已裁剪 ${clip.id}';
      case 'clip_split':
        final id = session.project.allocateId('clip');
        session.execute(
          SplitClip(
            clipId: _req(args, 'clipId'),
            timelineTime: _num(args, 'time'),
            newClipId: id,
          ),
        );
        return '已分成两段，新片段是 $id';
      case 'clip_move':
        session.execute(
          MoveClip(
            clipId: _req(args, 'clipId'),
            timelineStart: _num(args, 'timelineStart'),
            trackId: _opt(args, 'trackId'),
          ),
        );
        return '已移动片段';
      case 'clip_delete':
        session.execute(DeleteClip(_req(args, 'clipId')));
        return '已删除片段';
      case 'clip_set_speed':
        session.execute(
          SetClipSpeed(clipId: _req(args, 'clipId'), speed: _num(args, 'speed')),
        );
        return '已调整速度';
      case 'clip_set_volume':
        session.execute(
          SetClipVolume(
            clipId: _req(args, 'clipId'),
            volume: _num(args, 'volume'),
          ),
        );
        return '已调整音量';
      case 'clip_set_transform':
        final clip = session.project.findClip(_req(args, 'clipId'))!.clip;
        session.execute(
          SetClipTransform(
            clipId: clip.id,
            transform: ClipTransform(
              x: _num(args, 'x', clip.transform.x),
              y: _num(args, 'y', clip.transform.y),
              scale: _num(args, 'scale', clip.transform.scale),
              rotation: _num(args, 'rotation', clip.transform.rotation),
              opacity: _num(args, 'opacity', clip.transform.opacity),
            ),
          ),
        );
        return '已调整位置';
      case 'clip_set_filter':
        return _filter(args);
      case 'clip_set_transition':
        session.execute(
          SetClipTransition(
            clipId: _req(args, 'clipId'),
            transition: _req(args, 'transition'),
            duration: _num(args, 'duration'),
          ),
        );
        return '已设置转场';
      case 'clip_set_keyframes':
        return _keyframes(args);
      case 'track_add':
        final id = session.project.allocateId('track');
        final kind = _req(args, 'kind') == 'audio'
            ? TrackKind.audio
            : TrackKind.video;
        session.execute(AddTrack(trackId: id, kind: kind));
        return id;
      case 'image_crop':
        session.execute(
          CropImage(
            assetId: _req(args, 'assetId'),
            x: _intArg(args, 'x'),
            y: _intArg(args, 'y'),
            width: _intArg(args, 'width'),
            height: _intArg(args, 'height'),
          ),
        );
        return '已裁剪图片';
      case 'image_rotate':
        session.execute(
          RotateImage(
            assetId: _req(args, 'assetId'),
            rotation: _intArg(args, 'rotation'),
          ),
        );
        return '已旋转图片';
      case 'image_resize':
        session.execute(
          ResizeImage(
            assetId: _req(args, 'assetId'),
            width: args['width'] == null ? null : _intArg(args, 'width'),
            height: args['height'] == null ? null : _intArg(args, 'height'),
          ),
        );
        return '已缩放图片';
      case 'image_adjust':
        final assetId = _req(args, 'assetId');
        ImageEdit? existing;
        for (final edit in session.project.imageEdits) {
          if (edit.assetId == assetId) {
            existing = edit;
          }
        }
        session.execute(
          AdjustImage(
            assetId: assetId,
            brightness: _num(args, 'brightness', existing?.brightness ?? 0),
            contrast: _num(args, 'contrast', existing?.contrast ?? 1),
            saturation: _num(args, 'saturation', existing?.saturation ?? 1),
          ),
        );
        return '已调整图片';
      case 'text_add':
        final id = session.project.allocateId('text');
        session.execute(
          AddText(
            TextItem(
              id: id,
              text: _req(args, 'text'),
              timelineStart: _num(args, 'timelineStart'),
              duration: _num(args, 'duration'),
              x: _num(args, 'x', 40),
              y: _num(args, 'y', 40),
              fontSize: args['fontSize'] == null ? 48 : _intArg(args, 'fontSize'),
              color: _opt(args, 'color') ?? '#FFFFFF',
            ),
          ),
        );
        return id;
      case 'text_delete':
        session.execute(DeleteText(_req(args, 'textId')));
        return '已删除文字';
      case 'sticker_add':
        final id = session.project.allocateId('sticker');
        session.execute(
          AddSticker(
            Sticker(
              id: id,
              assetId: _req(args, 'assetId'),
              timelineStart: _num(args, 'timelineStart'),
              duration: _num(args, 'duration'),
              x: _num(args, 'x'),
              y: _num(args, 'y'),
              scale: _num(args, 'scale', 1),
            ),
          ),
        );
        return id;
      case 'sticker_delete':
        session.execute(DeleteSticker(_req(args, 'stickerId')));
        return '已删除贴纸';
      case 'subtitle_add':
        final id = session.project.allocateId('sub');
        session.execute(
          AddSubtitle(
            SubtitleCue(
              id: id,
              text: _req(args, 'text'),
              start: _num(args, 'start'),
              end: _num(args, 'end'),
            ),
          ),
        );
        return id;
      case 'subtitle_delete':
        session.execute(DeleteSubtitle(_req(args, 'cueId')));
        return '已删除字幕';
      case 'canvas_set':
        session.execute(
          SetCanvas(
            width: _intArg(args, 'width'),
            height: _intArg(args, 'height'),
            fps: _num(args, 'fps'),
          ),
        );
        return '已设置画布';
      case 'undo':
        session.undo();
        return '已撤销';
      case 'redo':
        session.redo();
        return '已重做';
      case 'preview_frame':
        return _frame(args);
      case 'export_render':
        return _export(args);
      case 'export_status':
        if (exporting) {
          return '正在导出';
        }
        if (lastExportError != null && lastExportPath == null) {
          return '导出失败：$lastExportError';
        }
        return lastExportPath == null ? '还没有导出' : '已导出 $lastExportPath';
      case 'live_extract':
        return _liveExtract(args);
      case 'live_set_cover':
        session.execute(
          SetLiveCover(
            assetId: _req(args, 'assetId'),
            coverTime: _num(args, 'time'),
          ),
        );
        return '已设置封面时间';
      case 'live_pack':
        final output = _req(args, 'output');
        await LivePhoto.packFile(
          jpegPath: _req(args, 'jpeg'),
          videoPath: _req(args, 'video'),
          outputPath: output,
        );
        return output;
      case 'animated_export':
        return _animated(args);
      default:
        throw EditException('没有这个工具：$name');
    }
  }

  String _create(Map<String, Object?> args) {
    final path = _req(args, 'path');
    session = EditorSession(
      project: Project(
        canvas: CanvasSpec(
          width: args['width'] == null ? 1280 : _intArg(args, 'width'),
          height: args['height'] == null ? 720 : _intArg(args, 'height'),
          fps: _num(args, 'fps', 30),
        ),
      ),
    );
    session.saveTo(path);
    return '已创建 $path';
  }

  Future<String> _import(Map<String, Object?> args) async {
    final path = _req(args, 'path');
    final id = session.project.allocateId('asset');
    final companion = _opt(args, 'companion') ?? LivePhoto.findCompanionVideo(path);
    final embedded = companion == null && _looksLikeMotion(path);
    String? extracted;
    if (embedded) {
      extracted = '${Directory.systemTemp.path}/ql-live-$id.mp4';
      try {
        await LivePhoto.extractVideoFile(path, extracted);
      } on EditException {
        extracted = null;
      }
    }
    final inspected = await probe.inspect(extracted ?? companion ?? path, id: id);
    final type = extracted != null || companion != null
        ? AssetType.live
        : inspected.type;
    session.execute(
      ImportAsset(
        Asset(
          id: id,
          path: path,
          type: type,
          duration: inspected.duration,
          width: inspected.width,
          height: inspected.height,
          hasAudio: inspected.hasAudio || type == AssetType.live,
          companionPath: extracted ?? companion,
        ),
      ),
    );
    return '已导入 $id（${type.name}）';
  }

  String _addClip(Map<String, Object?> args) {
    final assetId = _req(args, 'assetId');
    final asset = session.project.assetById(assetId);
    if (asset == null) {
      throw EditException('找不到素材 $assetId。');
    }
    final audio = args['audio'] == true;
    final trackId =
        _opt(args, 'trackId') ??
        (audio
            ? session.project.tracks
                  .firstWhere((track) => track.kind == TrackKind.audio)
                  .id
            : session.project.mainVideoTrack.id);
    final sourceIn = _num(args, 'sourceIn');
    final sourceOut = args['sourceOut'] == null
        ? (asset.duration ?? sourceIn + 3)
        : _num(args, 'sourceOut');
    final id = session.project.allocateId('clip');
    session.execute(
      AddClip(
        clipId: id,
        trackId: trackId,
        assetId: assetId,
        sourceIn: sourceIn,
        sourceOut: sourceOut,
        timelineStart: _num(args, 'timelineStart'),
        speed: _num(args, 'speed', 1),
      ),
    );
    return id;
  }

  String _filter(Map<String, Object?> args) {
    final name = _req(args, 'name');
    final values = <String, double>{};
    switch (name) {
      case 'eq':
        values['brightness'] = _num(args, 'brightness');
        values['contrast'] = _num(args, 'contrast', 1);
        values['saturation'] = _num(args, 'saturation', 1);
      case 'hue':
        values['h'] = _num(args, 'hue');
      case 'colorbalance':
        values['rs'] = _num(args, 'rs');
        values['gs'] = _num(args, 'gs');
        values['bs'] = _num(args, 'bs');
      default:
        throw EditException('不支持的滤镜 $name。');
    }
    session.execute(
      SetClipFilters(
        clipId: _req(args, 'clipId'),
        filters: [FilterSpec(name: name, values: values)],
      ),
    );
    return '已设置滤镜';
  }

  String _keyframes(Map<String, Object?> args) {
    final property = _req(args, 'property');
    final raw = args['frames'];
    if (raw is! List) {
      throw EditException('frames 需要是列表。');
    }
    final frames = <Keyframe>[];
    for (final item in raw) {
      if (item is! Map) {
        throw EditException('关键帧格式不对。');
      }
      frames.add(
        Keyframe(
          property: property,
          time: _asDouble(item['time']),
          value: _asDouble(item['value']),
        ),
      );
    }
    final clip = session.project.findClip(_req(args, 'clipId'))!.clip;
    final kept = clip.keyframes
        .where((frame) => frame.property != property)
        .toList();
    session.execute(
      SetClipKeyframes(clipId: clip.id, keyframes: [...kept, ...frames]),
    );
    return '已设置关键帧';
  }

  Future<String> _frame(Map<String, Object?> args) async {
    final path =
        _opt(args, 'path') ??
        '${Directory.systemTemp.path}/ql-frame-${DateTime.now().microsecondsSinceEpoch}.png';
    await exportProject(
      ExportRequest(
        project: session.project,
        outputPath: path,
        kind: ExportKind.frame,
        frameTime: _num(args, 'time'),
      ),
      runner,
    );
    return path;
  }

  Future<String> _export(Map<String, Object?> args) async {
    final path = _req(args, 'path');
    final kind = _kind(_opt(args, 'kind') ?? 'video');
    try {
      await exportProject(
        ExportRequest(
          project: session.project,
          outputPath: path,
          kind: kind,
          imageAssetId: _opt(args, 'imageAssetId'),
          animatedAssetId: _opt(args, 'assetId'),
          animatedFps: args['fps'] == null ? 12 : _intArg(args, 'fps'),
          animatedWidth: args['width'] == null ? null : _intArg(args, 'width'),
          animatedStart: _num(args, 'start'),
          animatedEnd: args['end'] == null ? null : _num(args, 'end'),
          frameTime: _num(args, 'time'),
        ),
        runner,
      );
      lastExportPath = path;
      lastExportError = null;
      return '已导出 $path';
    } on EditException {
      lastExportPath = null;
      rethrow;
    }
  }

  Future<String> _animated(Map<String, Object?> args) async {
    final format = _opt(args, 'format') ?? 'gif';
    final path = _req(args, 'path');
    await exportProject(
      ExportRequest(
        project: session.project,
        outputPath: path,
        kind: _kind(format),
        animatedAssetId: _req(args, 'assetId'),
        animatedFps: args['fps'] == null ? 12 : _intArg(args, 'fps'),
        animatedWidth: args['width'] == null ? null : _intArg(args, 'width'),
        animatedStart: _num(args, 'start'),
        animatedEnd: args['end'] == null ? null : _num(args, 'end'),
      ),
      runner,
    );
    lastExportPath = path;
    lastExportError = null;
    return '已导出 $path';
  }

  Future<String> _liveExtract(Map<String, Object?> args) async {
    final path = _req(args, 'path');
    var video = _opt(args, 'video') ?? LivePhoto.findCompanionVideo(path);
    if (video == null) {
      final output =
          _opt(args, 'output') ??
          '${Directory.systemTemp.path}/ql-live-${DateTime.now().microsecondsSinceEpoch}.mp4';
      await LivePhoto.extractVideoFile(path, output);
      video = output;
    }
    final id = session.project.allocateId('asset');
    final inspected = await probe.inspect(video, id: id);
    session.execute(
      ImportAsset(
        Asset(
          id: id,
          path: path,
          type: AssetType.live,
          duration: inspected.duration,
          width: inspected.width,
          height: inspected.height,
          hasAudio: inspected.hasAudio,
          companionPath: video,
        ),
      ),
    );
    return '已导入实况 $id，视频在 $video';
  }
}

ExportKind _kind(String name) {
  switch (name) {
    case 'video':
    case 'mp4':
      return ExportKind.video;
    case 'gif':
      return ExportKind.gif;
    case 'webp':
      return ExportKind.webp;
    case 'image':
      return ExportKind.image;
    case 'frame':
      return ExportKind.frame;
    default:
      throw EditException('不认识的导出类型 $name。');
  }
}

bool _looksLikeMotion(String path) {
  final lower = path.toLowerCase();
  return lower.endsWith('.jpg') || lower.endsWith('.jpeg');
}

ToolSpec _spec(
  String name,
  String description,
  Map<String, Object?> properties, [
  List<String> required = const [],
]) {
  return ToolSpec(
    name: name,
    description: description,
    schema: {
      'type': 'object',
      'properties': properties,
      'required': required,
    },
  );
}

Map<String, Object?> _string(String description) => {
  'type': 'string',
  'description': description,
};

Map<String, Object?> _number(String description) => {
  'type': 'number',
  'description': description,
};

Map<String, Object?> _intProp(String description) => {
  'type': 'integer',
  'description': description,
};

Map<String, Object?> _bool(String description) => {
  'type': 'boolean',
  'description': description,
};

Map<String, Object?> _array(String description) => {
  'type': 'array',
  'description': description,
  'items': {'type': 'object'},
};

String _req(Map<String, Object?> args, String key) {
  final value = args[key];
  if (value is! String || value.isEmpty) {
    throw EditException('缺少参数 $key。');
  }
  return value;
}

String? _opt(Map<String, Object?> args, String key) {
  final value = args[key];
  if (value is String && value.isNotEmpty) {
    return value;
  }
  return null;
}

double _num(Map<String, Object?> args, String key, [double fallback = 0]) {
  final value = args[key];
  if (value == null) {
    return fallback;
  }
  return _asDouble(value);
}

double _asDouble(Object? value) {
  if (value is num) {
    return value.toDouble();
  }
  if (value is String) {
    return double.tryParse(value) ?? 0;
  }
  return 0;
}

int _intArg(Map<String, Object?> args, String key) {
  final value = args[key];
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  throw EditException('参数 $key 需要是整数。');
}
