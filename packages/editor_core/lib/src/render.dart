import 'dart:io';

import 'project.dart';

enum ExportKind { video, gif, webp, image, frame }

class ExportRequest {
  const ExportRequest({
    required this.project,
    required this.outputPath,
    this.kind = ExportKind.video,
    this.imageAssetId,
    this.frameTime = 0,
    this.animatedFps = 12,
    this.animatedWidth,
    this.animatedAssetId,
    this.animatedStart = 0,
    this.animatedEnd,
  });

  final Project project;
  final String outputPath;
  final ExportKind kind;
  final String? imageAssetId;
  final double frameTime;
  final int animatedFps;
  final int? animatedWidth;
  final String? animatedAssetId;
  final double animatedStart;
  final double? animatedEnd;
}

class FfmpegResult {
  const FfmpegResult({
    required this.exitCode,
    required this.stderr,
    required this.outputPath,
  });

  final int exitCode;
  final String stderr;
  final String outputPath;

  bool get ok => exitCode == 0;
}

abstract interface class FfmpegRunner {
  Future<FfmpegResult> run(List<String> arguments);
}

class ProcessFfmpegRunner implements FfmpegRunner {
  ProcessFfmpegRunner({this.executable = 'ffmpeg'});

  final String executable;

  @override
  Future<FfmpegResult> run(List<String> arguments) async {
    final result = await Process.run(executable, arguments);
    final err = result.stderr.toString();
    return FfmpegResult(
      exitCode: result.exitCode,
      stderr: err.length > 4000 ? err.substring(err.length - 4000) : err,
      outputPath: arguments.isEmpty ? '' : arguments.last,
    );
  }
}

Future<FfmpegResult> exportProject(
  ExportRequest request,
  FfmpegRunner runner, {
  String? fontFile,
}) async {
  final args = buildExportArgs(request, fontFile: fontFile ?? findFont());
  final result = await runner.run(args);
  if (!result.ok) {
    throw EditException('导出失败：${result.stderr}'.trim());
  }
  return result;
}

String? findFont() {
  const candidates = [
    '/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc',
    '/usr/share/fonts/truetype/noto/NotoSansCJK-Regular.ttc',
    '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf',
    r'C:\Windows\Fonts\msyh.ttc',
    r'C:\Windows\Fonts\arial.ttf',
  ];
  for (final path in candidates) {
    if (File(path).existsSync()) {
      return path;
    }
  }
  return null;
}

List<String> buildExportArgs(ExportRequest request, {String? fontFile}) {
  switch (request.kind) {
    case ExportKind.image:
      return _imageArgs(request);
    case ExportKind.gif:
    case ExportKind.webp:
      final assetId = request.animatedAssetId;
      if (assetId != null) {
        return _animatedAssetArgs(request);
      }
      return _timelineArgs(request, fontFile: fontFile);
    case ExportKind.video:
    case ExportKind.frame:
      return _timelineArgs(request, fontFile: fontFile);
  }
}

List<String> _imageArgs(ExportRequest request) {
  final assetId = request.imageAssetId;
  if (assetId == null) {
    throw EditException('导出图片要指定素材。');
  }
  final asset = request.project.assetById(assetId);
  if (asset == null) {
    throw EditException('找不到素材 $assetId。');
  }
  ImageEdit? edit;
  for (final item in request.project.imageEdits) {
    if (item.assetId == assetId) {
      edit = item;
    }
  }
  final filters = <String>[];
  if (edit != null) {
    filters.addAll(_imageEditParts(edit));
  }
  final args = <String>['-y', '-i', asset.path];
  if (filters.isNotEmpty) {
    args.addAll(['-vf', filters.join(',')]);
  }
  args.addAll(['-frames:v', '1', request.outputPath]);
  return args;
}

List<String> _animatedAssetArgs(ExportRequest request) {
  final asset = request.project.assetById(request.animatedAssetId!);
  if (asset == null) {
    throw EditException('找不到动图素材。');
  }
  final input = asset.companionPath ?? asset.path;
  final filters = <String>[
    if (request.animatedEnd != null)
      'trim=start=${_n(request.animatedStart)}:end=${_n(request.animatedEnd!)},setpts=PTS-STARTPTS'
    else if (request.animatedStart > 0)
      'trim=start=${_n(request.animatedStart)},setpts=PTS-STARTPTS',
    'fps=${request.animatedFps}',
    if (request.animatedWidth != null)
      'scale=${request.animatedWidth}:-1:flags=lanczos',
  ];
  final chain = filters.join(',');
  final args = <String>['-y', '-i', input];
  if (request.kind == ExportKind.gif) {
    final body = chain.isEmpty ? '[0:v]split' : '[0:v]$chain,split';
    args.addAll([
      '-filter_complex',
      '$body[s0][s1];[s0]palettegen[p];[s1][p]paletteuse',
      request.outputPath,
    ]);
    return args;
  }
  args.addAll(['-vf', chain]);
  if (request.kind == ExportKind.webp) {
    args.addAll(['-c:v', 'libwebp', '-loop', '0', '-quality', '80']);
  } else {
    args.addAll(['-c:v', 'libx264', '-pix_fmt', 'yuv420p']);
  }
  args.add(request.outputPath);
  return args;
}

List<String> _imageEditParts(ImageEdit edit) {
  final parts = <String>[];
  if (edit.hasCrop) {
    parts.add(
      'crop=${edit.cropWidth}:${edit.cropHeight}:${edit.cropX}:${edit.cropY}',
    );
  }
  switch (edit.rotation) {
    case 90:
      parts.add('transpose=1');
    case 180:
      parts.add('hflip,vflip');
    case 270:
      parts.add('transpose=2');
    case 0:
      break;
    default:
      throw EditException('旋转只支持 0、90、180、270 度。');
  }
  if (edit.targetWidth != null || edit.targetHeight != null) {
    parts.add('scale=${edit.targetWidth ?? -1}:${edit.targetHeight ?? -1}');
  }
  if (edit.brightness != 0 || edit.contrast != 1 || edit.saturation != 1) {
    parts.add(
      'eq=brightness=${_n(edit.brightness)}:contrast=${_n(edit.contrast)}:saturation=${_n(edit.saturation)}',
    );
  }
  return parts;
}

class _Built {
  _Built(this.args, this.video, this.audio);

  final List<String> args;
  String video;
  String audio;
}

int _label = 0;

String _fresh(String prefix) {
  _label += 1;
  return '$prefix$_label';
}

List<String> _timelineArgs(ExportRequest request, {String? fontFile}) {
  _label = 0;
  final project = request.project;
  final duration = project.duration;
  if (duration <= 0) {
    throw EditException('时间线上还没有内容。');
  }
  final built = _buildBase(project);
  _overlayTracks(project, built);
  _stickers(project, built);
  _texts(project, built, fontFile, project.texts);
  _texts(
    project,
    built,
    fontFile,
    project.subtitles
        .map(
          (cue) => TextItem(
            id: cue.id,
            text: cue.text,
            timelineStart: cue.start,
            duration: cue.end - cue.start,
            y: project.canvas.height - 80,
          ),
        )
        .toList(),
  );
  var video = built.video;
  if (request.kind == ExportKind.frame) {
    final frame = 1 / project.canvas.fps;
    final start = request.frameTime.clamp(0, duration - frame);
    final out = _fresh('f');
    _currentFilters(built).add(
      '[$video]trim=start=${_n(start.toDouble())}:end=${_n(start.toDouble() + frame)},setpts=PTS-STARTPTS[$out]',
    );
    video = out;
  }
  final complex = _currentFilters(built).join(';');
  final args = <String>['-y', ...built.args, '-filter_complex', complex];
  if (request.kind == ExportKind.frame) {
    args.addAll(['-map', '[$video]', '-frames:v', '1', request.outputPath]);
    return args;
  }
  if (request.kind == ExportKind.gif) {
    final splitA = _fresh('g');
    final splitB = _fresh('g');
    final palette = _fresh('p');
    args
      ..removeLast()
      ..add(
        '$complex;[$video]split[$splitA][$splitB];[$splitA]palettegen[$palette];[$splitB][$palette]paletteuse',
      );
    args.add(request.outputPath);
    return args;
  }
  if (request.kind == ExportKind.webp) {
    args.addAll([
      '-map',
      '[$video]',
      '-c:v',
      'libwebp',
      '-loop',
      '0',
      '-an',
      '-quality',
      '75',
    ]);
  } else {
    args.addAll([
      '-map',
      '[$video]',
      '-map',
      '[${built.audio}]',
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '20',
      '-pix_fmt',
      'yuv420p',
      '-c:a',
      'aac',
      '-b:a',
      '160k',
      '-movflags',
      '+faststart',
    ]);
  }
  args.add(request.outputPath);
  return args;
}

final _filterBag = Expando<List<String>>();

List<String> _currentFilters(_Built built) {
  return _filterBag[built] ??= <String>[];
}

_Built _buildBase(Project project) {
  final videoTracks = project.tracks
      .where((track) => track.kind == TrackKind.video)
      .toList();
  final base = videoTracks.isEmpty ? null : videoTracks.first;
  final clips = [...?base?.clips]
    ..sort((a, b) => a.timelineStart.compareTo(b.timelineStart));
  final args = <String>[];
  final filters = <String>[];
  final segments = <_Seg>[];
  var cursor = 0.0;
  for (final clip in clips) {
    if (clip.timelineStart > cursor + 0.02) {
      segments.add(_Seg.gap(clip.timelineStart - cursor));
    }
    segments.add(_Seg.clip(clip));
    final end = clip.timelineEnd;
    if (end > cursor) {
      cursor = end;
    }
  }
  if (project.duration > cursor + 0.02) {
    segments.add(_Seg.gap(project.duration - cursor));
  }
  if (segments.isEmpty) {
    segments.add(_Seg.gap(project.duration));
  }
  final builtSegs = <_Ready>[];
  for (final segment in segments) {
    builtSegs.add(_readySegment(project, segment, args, filters));
  }
  var video = builtSegs.first.video;
  var audio = builtSegs.first.audio;
  var cursorTime = builtSegs.first.duration;
  for (var i = 1; i < builtSegs.length; i++) {
    final transition = builtSegs[i - 1].transition;
    final transDur = builtSegs[i - 1].transitionDuration;
    final next = builtSegs[i];
    if (transition != 'none' &&
        transDur > 0 &&
        !builtSegs[i - 1].isGap &&
        !next.isGap) {
      final overlap = _min3(transDur, cursorTime, next.duration);
      final offset = cursorTime - overlap;
      final videoOut = _fresh('x');
      final audioOut = _fresh('x');
      filters.add(
        '[$video][${next.video}]xfade=transition=$transition:duration=${_n(overlap)}:offset=${_n(offset)}[$videoOut]',
      );
      filters.add(
        '[$audio][${next.audio}]acrossfade=d=${_n(overlap)}[$audioOut]',
      );
      video = videoOut;
      audio = audioOut;
      cursorTime = offset + next.duration;
      continue;
    }
    final videoOut = _fresh('c');
    final audioOut = _fresh('c');
    filters.add(
      '[$video][$audio][${next.video}][${next.audio}]concat=n=2:v=1:a=1[$videoOut][$audioOut]',
    );
    video = videoOut;
    audio = audioOut;
    cursorTime += next.duration;
  }
  final built = _Built(args, video, audio);
  _filterBag[built] = filters;
  return built;
}

class _Seg {
  _Seg.gap(this.duration) : clip = null, isGap = true;
  _Seg.clip(this.clip) : duration = clip!.timelineDuration, isGap = false;

  final Clip? clip;
  final double duration;
  final bool isGap;
}

class _Ready {
  _Ready({
    required this.video,
    required this.audio,
    required this.duration,
    required this.transition,
    required this.transitionDuration,
    required this.isGap,
  });

  final String video;
  final String audio;
  final double duration;
  final String transition;
  final double transitionDuration;
  final bool isGap;
}

_Ready _readySegment(
  Project project,
  _Seg segment,
  List<String> args,
  List<String> filters,
) {
  final clip = segment.clip;
  if (clip == null) {
    return _gap(project, segment.duration, args, filters);
  }
  final asset = project.assetById(clip.assetId);
  if (asset == null) {
    throw EditException('片段 ${clip.id} 的素材不见了。');
  }
  final source = _mediaPath(asset);
  final inputIndex = _inputCount(args);
  if (asset.type == AssetType.image) {
    args.addAll([
      '-loop',
      '1',
      '-framerate',
      _n(project.canvas.fps),
      '-t',
      _n(clip.sourceOut),
      '-i',
      source,
    ]);
  } else {
    args.addAll(['-i', source]);
  }
  final video = _fresh('v');
  final chain = <String>[
    'trim=start=${_n(clip.sourceIn)}:end=${_n(clip.sourceOut)}',
    'setpts=PTS-STARTPTS',
    if ((clip.speed - 1).abs() > 0.001) 'setpts=PTS/${_n(clip.speed)}',
    'scale=${project.canvas.width}:${project.canvas.height}:force_original_aspect_ratio=decrease',
    'pad=${project.canvas.width}:${project.canvas.height}:(ow-iw)/2:(oh-ih)/2',
    'fps=${_n(project.canvas.fps)}',
    'format=yuv420p',
    'setpts=PTS-STARTPTS',
  ];
  ImageEdit? edit;
  for (final item in project.imageEdits) {
    if (item.assetId == asset.id) {
      edit = item;
    }
  }
  if (edit != null &&
      (asset.type == AssetType.image || asset.type == AssetType.animated)) {
    chain.insertAll(0, _imageEditParts(edit));
  }
  for (final filter in clip.filters) {
    chain.add(_filterSpec(filter));
  }
  filters.add('[$inputIndex:v]${chain.join(',')}[$video]');
  final audio = _fresh('a');
  if (asset.hasAudio && asset.type != AssetType.image) {
    final audioChain = <String>[
      'atrim=start=${_n(clip.sourceIn)}:end=${_n(clip.sourceOut)}',
      'asetpts=PTS-STARTPTS',
      ..._atempo(clip.speed),
      _volumeFilter(clip),
      'aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo',
    ];
    filters.add('[$inputIndex:a]${audioChain.join(',')}[$audio]');
  } else {
    final silence = _inputCount(args);
    args.addAll([
      '-f',
      'lavfi',
      '-t',
      _n(clip.timelineDuration),
      '-i',
      'anullsrc=r=48000:cl=stereo',
    ]);
    filters.add(
      '[$silence:a]aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,asetpts=PTS-STARTPTS[$audio]',
    );
  }
  return _Ready(
    video: video,
    audio: audio,
    duration: clip.timelineDuration,
    transition: clip.transition,
    transitionDuration: clip.transitionDuration,
    isGap: false,
  );
}

_Ready _gap(
  Project project,
  double duration,
  List<String> args,
  List<String> filters,
) {
  final videoIndex = _inputCount(args);
  args.addAll([
    '-f',
    'lavfi',
    '-t',
    _n(duration),
    '-i',
    'color=c=black:s=${project.canvas.width}x${project.canvas.height}:r=${_n(project.canvas.fps)}',
  ]);
  final audioIndex = _inputCount(args);
  args.addAll([
    '-f',
    'lavfi',
    '-t',
    _n(duration),
    '-i',
    'anullsrc=r=48000:cl=stereo',
  ]);
  final video = _fresh('v');
  final audio = _fresh('a');
  filters.add('[$videoIndex:v]format=yuv420p,fps=${_n(project.canvas.fps)},setpts=PTS-STARTPTS[$video]');
  filters.add(
    '[$audioIndex:a]aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,asetpts=PTS-STARTPTS[$audio]',
  );
  return _Ready(
    video: video,
    audio: audio,
    duration: duration,
    transition: 'none',
    transitionDuration: 0,
    isGap: true,
  );
}

void _overlayTracks(Project project, _Built built) {
  final videoTracks = project.tracks
      .where((track) => track.kind == TrackKind.video)
      .toList();
  if (videoTracks.length < 2) {
    _mixAudioTracks(project, built, skipFirstVideo: true);
    return;
  }
  final filters = _currentFilters(built);
  for (final track in videoTracks.skip(1)) {
    for (final clip in track.clips) {
      final asset = project.assetById(clip.assetId);
      if (asset == null) {
        throw EditException('找不到素材 ${clip.assetId}。');
      }
      final inputIndex = _inputCount(built.args);
      built.args.addAll(['-i', _mediaPath(asset)]);
      final scaled = _fresh('p');
      final scaleExpr = _kf(clip, 'scale', clip.transform.scale);
      filters.add(
        '[$inputIndex:v]trim=start=${_n(clip.sourceIn)}:end=${_n(clip.sourceOut)},setpts=PTS-STARTPTS,scale=w=\'iw*($scaleExpr)\':h=\'ih*($scaleExpr)\':eval=frame,format=rgba[$scaled]',
      );
      final out = _fresh('o');
      final x = _kf(clip, 'x', clip.transform.x);
      final y = _kf(clip, 'y', clip.transform.y);
      filters.add(
        '[${built.video}][$scaled]overlay=x=\'$x\':y=\'$y\':enable=\'between(t,${_n(clip.timelineStart)},${_n(clip.timelineEnd)})\'[$out]',
      );
      built.video = out;
    }
  }
  _mixAudioTracks(project, built, skipFirstVideo: true);
}

void _mixAudioTracks(Project project, _Built built, {required bool skipFirstVideo}) {
  final filters = _currentFilters(built);
  var skippedVideo = false;
  for (final track in project.tracks) {
    if (track.kind == TrackKind.video) {
      if (skipFirstVideo && !skippedVideo) {
        skippedVideo = true;
        continue;
      }
    }
    if (track.kind == TrackKind.video && skipFirstVideo) {
      // extra video-track audio is mixed below
    }
    for (final clip in track.clips) {
      if (track.kind == TrackKind.video && track == project.tracks.where((item) => item.kind == TrackKind.video).first) {
        continue;
      }
      final asset = project.assetById(clip.assetId);
      if (asset == null || !asset.hasAudio) {
        continue;
      }
      if (track.kind == TrackKind.video) {
        // The overlay input was already added. Mixing its audio needs the same
        // input index, which we did not keep. Add the file again.
      }
      final inputIndex = _inputCount(built.args);
      built.args.addAll(['-i', _mediaPath(asset)]);
      final delayed = _fresh('d');
      final delayMs = (clip.timelineStart * 1000).round();
      filters.add(
        '[$inputIndex:a]atrim=start=${_n(clip.sourceIn)}:end=${_n(clip.sourceOut)},asetpts=PTS-STARTPTS,${_volumeFilter(clip)},adelay=$delayMs|$delayMs,aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo[$delayed]',
      );
      final mixed = _fresh('m');
      filters.add(
        '[${built.audio}][$delayed]amix=inputs=2:duration=first:dropout_transition=0[$mixed]',
      );
      built.audio = mixed;
    }
  }
}

void _stickers(Project project, _Built built) {
  final filters = _currentFilters(built);
  for (final sticker in project.stickers) {
    final asset = project.assetById(sticker.assetId);
    if (asset == null) {
      throw EditException('找不到贴纸素材 ${sticker.assetId}。');
    }
    final inputIndex = _inputCount(built.args);
    built.args.addAll([
      '-loop',
      '1',
      '-framerate',
      _n(project.canvas.fps),
      '-t',
      _n(project.duration),
      '-i',
      asset.path,
    ]);
    final scaled = _fresh('s');
    final out = _fresh('o');
    filters.add(
      '[$inputIndex:v]scale=iw*${_n(sticker.scale)}:ih*${_n(sticker.scale)},format=rgba[$scaled]',
    );
    filters.add(
      '[${built.video}][$scaled]overlay=x=${_n(sticker.x)}:y=${_n(sticker.y)}:enable=\'between(t,${_n(sticker.timelineStart)},${_n(sticker.timelineStart + sticker.duration)})\'[$out]',
    );
    built.video = out;
  }
}

void _texts(Project project, _Built built, String? fontFile, List<TextItem> items) {
  if (items.isEmpty) {
    return;
  }
  final filters = _currentFilters(built);
  var current = built.video;
  for (final item in items) {
    final out = _fresh('t');
    final font = fontFile == null ? '' : "fontfile='${_escapePath(fontFile)}':";
    filters.add(
      '[$current]drawtext=$font'
      "text='${_escapeDrawtext(item.text)}':"
      'x=${_n(item.x)}:y=${_n(item.y)}:fontsize=${item.fontSize}:'
      'fontcolor=${item.color.replaceFirst('#', '0x')}:'
      "enable='between(t,${_n(item.timelineStart)},${_n(item.timelineStart + item.duration)})'"
      '[$out]',
    );
    current = out;
  }
  built.video = current;
}

String _mediaPath(Asset asset) {
  if (asset.type == AssetType.live && asset.companionPath != null) {
    return asset.companionPath!;
  }
  return asset.path;
}

String _filterSpec(FilterSpec spec) {
  switch (spec.name) {
    case 'eq':
      return 'eq=brightness=${_n(spec.values['brightness'] ?? 0)}:contrast=${_n(spec.values['contrast'] ?? 1)}:saturation=${_n(spec.values['saturation'] ?? 1)}';
    case 'hue':
      return 'hue=h=${_n(spec.values['h'] ?? 0)}';
    case 'colorbalance':
      return 'colorbalance=rs=${_n(spec.values['rs'] ?? 0)}:gs=${_n(spec.values['gs'] ?? 0)}:bs=${_n(spec.values['bs'] ?? 0)}';
    default:
      throw EditException('不支持的滤镜 ${spec.name}。可用的有 eq、hue、colorbalance。');
  }
}

String _volumeFilter(Clip clip) {
  final frames = clip.keyframes.where((frame) => frame.property == 'volume');
  if (frames.isEmpty) {
    return 'volume=${_n(clip.volume)}';
  }
  return "volume='${_kf(clip, 'volume', clip.volume)}':eval=frame";
}

String _kf(Clip clip, String property, double fallback) {
  final frames = clip.keyframes.where((frame) => frame.property == property).toList()
    ..sort((a, b) => a.time.compareTo(b.time));
  if (frames.isEmpty) {
    return _n(fallback);
  }
  var expr = _n(frames.last.value);
  for (var i = frames.length - 2; i >= 0; i--) {
    final t0 = clip.timelineStart + frames[i].time;
    final t1 = clip.timelineStart + frames[i + 1].time;
    final v0 = _n(frames[i].value);
    final v1 = _n(frames[i + 1].value);
    final span = t1 - t0;
    final lerp = span.abs() < 0.0001
        ? v1
        : '$v0+($v1-($v0))*(t-${_n(t0)})/${_n(span)}';
    expr = 'if(lt(t\\,${_n(t1)})\\,$lerp\\,$expr)';
  }
  final first = clip.timelineStart + frames.first.time;
  return 'if(lt(t\\,${_n(first)})\\,${_n(frames.first.value)}\\,$expr)';
}

List<String> _atempo(double speed) {
  if ((speed - 1).abs() < 0.001) {
    return [];
  }
  final filters = <String>[];
  var remain = speed;
  while (remain > 2) {
    filters.add('atempo=2');
    remain /= 2;
  }
  while (remain < 0.5) {
    filters.add('atempo=0.5');
    remain /= 0.5;
  }
  filters.add('atempo=${_n(remain)}');
  return filters;
}

int _inputCount(List<String> args) {
  var count = 0;
  for (final arg in args) {
    if (arg == '-i') {
      count += 1;
    }
  }
  return count;
}

double _min3(double a, double b, double c) {
  var value = a;
  if (b < value) {
    value = b;
  }
  if (c < value) {
    value = c;
  }
  return value;
}

String _escapeDrawtext(String text) {
  return text
      .replaceAll('\\', r'\\')
      .replaceAll(':', r'\:')
      .replaceAll("'", r"\'")
      .replaceAll('%', r'\%')
      .replaceAll(',', r'\,')
      .replaceAll('\n', ' ');
}

String _escapePath(String path) {
  return path.replaceAll('\\', '/').replaceAll(':', r'\:').replaceAll("'", r"\'");
}

String _n(double value) {
  if (value.isNaN || value.isInfinite) {
    return '0';
  }
  var text = value.toStringAsFixed(4);
  text = text.replaceFirst(RegExp(r'0+$'), '');
  text = text.replaceFirst(RegExp(r'\.$'), '');
  if (text == '-0') {
    return '0';
  }
  return text;
}
