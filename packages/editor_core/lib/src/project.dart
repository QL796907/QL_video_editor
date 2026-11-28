/// Serializable editing project (`.qlproj`).
library;

/// Thrown when a command does not fit the current project.
class EditException implements Exception {
  EditException(this.message);

  final String message;

  @override
  String toString() => message;
}

enum AssetType { video, image, animated, live }

enum TrackKind { video, audio }

/// Output frame of a video project.
class CanvasSpec {
  CanvasSpec({this.width = 1280, this.height = 720, this.fps = 30});

  int width;
  int height;
  double fps;

  Map<String, Object?> toJson() => {
    'width': width,
    'height': height,
    'fps': fps,
  };

  static CanvasSpec fromJson(Map<String, Object?> json) {
    return CanvasSpec(
      width: _int(json['width'], 1280),
      height: _int(json['height'], 720),
      fps: _double(json['fps'], 30),
    );
  }
}

/// Position of a clip or sticker on the canvas. Origin is the top left.
class ClipTransform {
  ClipTransform({
    this.x = 0,
    this.y = 0,
    this.scale = 1,
    this.rotation = 0,
    this.opacity = 1,
  });

  double x;
  double y;
  double scale;
  double rotation;
  double opacity;

  ClipTransform copy() => ClipTransform(
    x: x,
    y: y,
    scale: scale,
    rotation: rotation,
    opacity: opacity,
  );

  Map<String, Object?> toJson() => {
    'x': x,
    'y': y,
    'scale': scale,
    'rotation': rotation,
    'opacity': opacity,
  };

  static ClipTransform fromJson(Map<String, Object?> json) {
    return ClipTransform(
      x: _double(json['x'], 0),
      y: _double(json['y'], 0),
      scale: _double(json['scale'], 1),
      rotation: _double(json['rotation'], 0),
      opacity: _double(json['opacity'], 1),
    );
  }
}

class FilterSpec {
  FilterSpec({required this.name, Map<String, double>? values})
    : values = values ?? {};

  final String name;
  final Map<String, double> values;

  FilterSpec copy() => FilterSpec(name: name, values: Map.of(values));

  Map<String, Object?> toJson() => {'name': name, 'values': values};

  static FilterSpec fromJson(Map<String, Object?> json) {
    final raw = json['values'];
    final values = <String, double>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        values[entry.key.toString()] = _double(entry.value, 0);
      }
    }
    return FilterSpec(name: json['name'] as String? ?? 'eq', values: values);
  }
}

class Keyframe {
  Keyframe({required this.property, required this.time, required this.value});

  final String property;
  final double time;
  final double value;

  Map<String, Object?> toJson() => {
    'property': property,
    'time': time,
    'value': value,
  };

  static Keyframe fromJson(Map<String, Object?> json) {
    return Keyframe(
      property: json['property'] as String? ?? 'opacity',
      time: _double(json['time'], 0),
      value: _double(json['value'], 0),
    );
  }
}

class Asset {
  Asset({
    required this.id,
    required this.path,
    required this.type,
    this.duration,
    this.width,
    this.height,
    this.hasAudio = false,
    this.companionPath,
    this.coverTime = 0,
  });

  final String id;
  String path;
  AssetType type;
  double? duration;
  int? width;
  int? height;
  bool hasAudio;
  String? companionPath;
  double coverTime;

  Map<String, Object?> toJson() => {
    'id': id,
    'path': path,
    'type': type.name,
    'duration': duration,
    'width': width,
    'height': height,
    'hasAudio': hasAudio,
    'companionPath': companionPath,
    'coverTime': coverTime,
  };

  static Asset fromJson(Map<String, Object?> json) {
    return Asset(
      id: json['id'] as String,
      path: json['path'] as String? ?? '',
      type: AssetType.values.byName(json['type'] as String? ?? 'video'),
      duration: json['duration'] == null ? null : _double(json['duration'], 0),
      width: json['width'] == null ? null : _int(json['width'], 0),
      height: json['height'] == null ? null : _int(json['height'], 0),
      hasAudio: json['hasAudio'] as bool? ?? false,
      companionPath: json['companionPath'] as String?,
      coverTime: _double(json['coverTime'], 0),
    );
  }
}

class Clip {
  Clip({
    required this.id,
    required this.assetId,
    required this.sourceIn,
    required this.sourceOut,
    required this.timelineStart,
    this.speed = 1,
    this.volume = 1,
    ClipTransform? transform,
    List<FilterSpec>? filters,
    List<Keyframe>? keyframes,
    this.transition = 'none',
    this.transitionDuration = 0,
  }) : transform = transform ?? ClipTransform(),
       filters = filters ?? [],
       keyframes = keyframes ?? [];

  final String id;
  String assetId;
  double sourceIn;
  double sourceOut;
  double timelineStart;
  double speed;
  double volume;
  ClipTransform transform;
  List<FilterSpec> filters;
  List<Keyframe> keyframes;
  String transition;
  double transitionDuration;

  double get timelineDuration {
    final span = (sourceOut - sourceIn) / (speed == 0 ? 1 : speed);
    return span < 0 ? 0 : span;
  }

  double get timelineEnd => timelineStart + timelineDuration;

  Clip copy() => Clip(
    id: id,
    assetId: assetId,
    sourceIn: sourceIn,
    sourceOut: sourceOut,
    timelineStart: timelineStart,
    speed: speed,
    volume: volume,
    transform: transform.copy(),
    filters: filters.map((filter) => filter.copy()).toList(),
    keyframes: keyframes
        .map(
          (frame) => Keyframe(
            property: frame.property,
            time: frame.time,
            value: frame.value,
          ),
        )
        .toList(),
    transition: transition,
    transitionDuration: transitionDuration,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'assetId': assetId,
    'sourceIn': sourceIn,
    'sourceOut': sourceOut,
    'timelineStart': timelineStart,
    'speed': speed,
    'volume': volume,
    'transform': transform.toJson(),
    'filters': filters.map((filter) => filter.toJson()).toList(),
    'keyframes': keyframes.map((frame) => frame.toJson()).toList(),
    'transition': transition,
    'transitionDuration': transitionDuration,
  };

  static Clip fromJson(Map<String, Object?> json) {
    return Clip(
      id: json['id'] as String,
      assetId: json['assetId'] as String? ?? '',
      sourceIn: _double(json['sourceIn'], 0),
      sourceOut: _double(json['sourceOut'], 0),
      timelineStart: _double(json['timelineStart'], 0),
      speed: _double(json['speed'], 1),
      volume: _double(json['volume'], 1),
      transform: json['transform'] is Map
          ? ClipTransform.fromJson(_map(json['transform']))
          : ClipTransform(),
      filters: _mapList(json['filters']).map(FilterSpec.fromJson).toList(),
      keyframes: _mapList(json['keyframes']).map(Keyframe.fromJson).toList(),
      transition: json['transition'] as String? ?? 'none',
      transitionDuration: _double(json['transitionDuration'], 0),
    );
  }
}

class Track {
  Track({required this.id, required this.kind, List<Clip>? clips})
    : clips = clips ?? [];

  final String id;
  final TrackKind kind;
  final List<Clip> clips;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'clips': clips.map((clip) => clip.toJson()).toList(),
  };

  static Track fromJson(Map<String, Object?> json) {
    return Track(
      id: json['id'] as String,
      kind: TrackKind.values.byName(json['kind'] as String? ?? 'video'),
      clips: _mapList(json['clips']).map(Clip.fromJson).toList(),
    );
  }
}

class ImageEdit {
  ImageEdit({
    required this.assetId,
    this.cropX = 0,
    this.cropY = 0,
    this.cropWidth = 0,
    this.cropHeight = 0,
    this.rotation = 0,
    this.targetWidth,
    this.targetHeight,
    this.brightness = 0,
    this.contrast = 1,
    this.saturation = 1,
    this.format,
  });

  final String assetId;
  int cropX;
  int cropY;
  int cropWidth;
  int cropHeight;
  int rotation;
  int? targetWidth;
  int? targetHeight;
  double brightness;
  double contrast;
  double saturation;
  String? format;

  bool get hasCrop => cropWidth > 0 && cropHeight > 0;

  ImageEdit copy() => ImageEdit(
    assetId: assetId,
    cropX: cropX,
    cropY: cropY,
    cropWidth: cropWidth,
    cropHeight: cropHeight,
    rotation: rotation,
    targetWidth: targetWidth,
    targetHeight: targetHeight,
    brightness: brightness,
    contrast: contrast,
    saturation: saturation,
    format: format,
  );

  Map<String, Object?> toJson() => {
    'assetId': assetId,
    'cropX': cropX,
    'cropY': cropY,
    'cropWidth': cropWidth,
    'cropHeight': cropHeight,
    'rotation': rotation,
    'targetWidth': targetWidth,
    'targetHeight': targetHeight,
    'brightness': brightness,
    'contrast': contrast,
    'saturation': saturation,
    'format': format,
  };

  static ImageEdit fromJson(Map<String, Object?> json) {
    return ImageEdit(
      assetId: json['assetId'] as String,
      cropX: _int(json['cropX'], 0),
      cropY: _int(json['cropY'], 0),
      cropWidth: _int(json['cropWidth'], 0),
      cropHeight: _int(json['cropHeight'], 0),
      rotation: _int(json['rotation'], 0),
      targetWidth: json['targetWidth'] == null
          ? null
          : _int(json['targetWidth'], 0),
      targetHeight: json['targetHeight'] == null
          ? null
          : _int(json['targetHeight'], 0),
      brightness: _double(json['brightness'], 0),
      contrast: _double(json['contrast'], 1),
      saturation: _double(json['saturation'], 1),
      format: json['format'] as String?,
    );
  }
}

class TextItem {
  TextItem({
    required this.id,
    required this.text,
    required this.timelineStart,
    required this.duration,
    this.x = 40,
    this.y = 40,
    this.fontSize = 48,
    this.color = '#FFFFFF',
  });

  final String id;
  String text;
  double timelineStart;
  double duration;
  double x;
  double y;
  int fontSize;
  String color;

  TextItem copy() => TextItem(
    id: id,
    text: text,
    timelineStart: timelineStart,
    duration: duration,
    x: x,
    y: y,
    fontSize: fontSize,
    color: color,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    'timelineStart': timelineStart,
    'duration': duration,
    'x': x,
    'y': y,
    'fontSize': fontSize,
    'color': color,
  };

  static TextItem fromJson(Map<String, Object?> json) {
    return TextItem(
      id: json['id'] as String,
      text: json['text'] as String? ?? '',
      timelineStart: _double(json['timelineStart'], 0),
      duration: _double(json['duration'], 1),
      x: _double(json['x'], 40),
      y: _double(json['y'], 40),
      fontSize: _int(json['fontSize'], 48),
      color: json['color'] as String? ?? '#FFFFFF',
    );
  }
}

class Sticker {
  Sticker({
    required this.id,
    required this.assetId,
    required this.timelineStart,
    required this.duration,
    this.x = 0,
    this.y = 0,
    this.scale = 1,
  });

  final String id;
  String assetId;
  double timelineStart;
  double duration;
  double x;
  double y;
  double scale;

  Sticker copy() => Sticker(
    id: id,
    assetId: assetId,
    timelineStart: timelineStart,
    duration: duration,
    x: x,
    y: y,
    scale: scale,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'assetId': assetId,
    'timelineStart': timelineStart,
    'duration': duration,
    'x': x,
    'y': y,
    'scale': scale,
  };

  static Sticker fromJson(Map<String, Object?> json) {
    return Sticker(
      id: json['id'] as String,
      assetId: json['assetId'] as String? ?? '',
      timelineStart: _double(json['timelineStart'], 0),
      duration: _double(json['duration'], 1),
      x: _double(json['x'], 0),
      y: _double(json['y'], 0),
      scale: _double(json['scale'], 1),
    );
  }
}

class SubtitleCue {
  SubtitleCue({
    required this.id,
    required this.text,
    required this.start,
    required this.end,
  });

  final String id;
  String text;
  double start;
  double end;

  SubtitleCue copy() =>
      SubtitleCue(id: id, text: text, start: start, end: end);

  Map<String, Object?> toJson() => {
    'id': id,
    'text': text,
    'start': start,
    'end': end,
  };

  static SubtitleCue fromJson(Map<String, Object?> json) {
    return SubtitleCue(
      id: json['id'] as String,
      text: json['text'] as String? ?? '',
      start: _double(json['start'], 0),
      end: _double(json['end'], 0),
    );
  }
}

class Project {
  Project({
    this.version = projectFileVersion,
    CanvasSpec? canvas,
    List<Asset>? assets,
    List<Track>? tracks,
    List<ImageEdit>? imageEdits,
    List<TextItem>? texts,
    List<Sticker>? stickers,
    List<SubtitleCue>? subtitles,
    this.idSeed = 0,
  }) : canvas = canvas ?? CanvasSpec(),
       assets = assets ?? [],
       tracks =
           tracks ??
           [
             Track(id: 'track-video', kind: TrackKind.video),
             Track(id: 'track-audio', kind: TrackKind.audio),
           ],
       imageEdits = imageEdits ?? [],
       texts = texts ?? [],
       stickers = stickers ?? [],
       subtitles = subtitles ?? [];

  static const int projectFileVersion = 1;

  int version;
  CanvasSpec canvas;
  final List<Asset> assets;
  final List<Track> tracks;
  final List<ImageEdit> imageEdits;
  final List<TextItem> texts;
  final List<Sticker> stickers;
  final List<SubtitleCue> subtitles;
  int idSeed;

  String allocateId(String prefix) {
    idSeed += 1;
    return '$prefix-$idSeed';
  }

  Asset? assetById(String id) {
    for (final asset in assets) {
      if (asset.id == id) {
        return asset;
      }
    }
    return null;
  }

  Track? trackById(String id) {
    for (final track in tracks) {
      if (track.id == id) {
        return track;
      }
    }
    return null;
  }

  Track get mainVideoTrack {
    for (final track in tracks) {
      if (track.kind == TrackKind.video) {
        return track;
      }
    }
    final created = Track(id: allocateId('track'), kind: TrackKind.video);
    tracks.insert(0, created);
    return created;
  }

  ({Track track, Clip clip})? findClip(String clipId) {
    for (final track in tracks) {
      for (final clip in track.clips) {
        if (clip.id == clipId) {
          return (track: track, clip: clip);
        }
      }
    }
    return null;
  }

  ImageEdit imageEditFor(String assetId) {
    for (final edit in imageEdits) {
      if (edit.assetId == assetId) {
        return edit;
      }
    }
    final created = ImageEdit(assetId: assetId);
    imageEdits.add(created);
    return created;
  }

  double get duration {
    var end = 0.0;
    for (final track in tracks) {
      for (final clip in track.clips) {
        if (clip.timelineEnd > end) {
          end = clip.timelineEnd;
        }
      }
    }
    for (final text in texts) {
      final textEnd = text.timelineStart + text.duration;
      if (textEnd > end) {
        end = textEnd;
      }
    }
    for (final sticker in stickers) {
      final stickerEnd = sticker.timelineStart + sticker.duration;
      if (stickerEnd > end) {
        end = stickerEnd;
      }
    }
    return end;
  }

  Map<String, Object?> toJson() => {
    'version': version,
    'canvas': canvas.toJson(),
    'assets': assets.map((asset) => asset.toJson()).toList(),
    'tracks': tracks.map((track) => track.toJson()).toList(),
    'imageEdits': imageEdits.map((edit) => edit.toJson()).toList(),
    'texts': texts.map((text) => text.toJson()).toList(),
    'stickers': stickers.map((sticker) => sticker.toJson()).toList(),
    'subtitles': subtitles.map((cue) => cue.toJson()).toList(),
    'idSeed': idSeed,
  };

  static Project fromJson(Map<String, Object?> json) {
    final version = _int(json['version'], projectFileVersion);
    if (version > projectFileVersion) {
      throw EditException('工程文件版本 $version 比当前软件新，先更新软件再打开。');
    }
    return Project(
      version: version,
      canvas: json['canvas'] is Map
          ? CanvasSpec.fromJson(_map(json['canvas']))
          : CanvasSpec(),
      assets: _mapList(json['assets']).map(Asset.fromJson).toList(),
      tracks: _mapList(json['tracks']).map(Track.fromJson).toList(),
      imageEdits: _mapList(json['imageEdits']).map(ImageEdit.fromJson).toList(),
      texts: _mapList(json['texts']).map(TextItem.fromJson).toList(),
      stickers: _mapList(json['stickers']).map(Sticker.fromJson).toList(),
      subtitles: _mapList(json['subtitles']).map(SubtitleCue.fromJson).toList(),
      idSeed: _int(json['idSeed'], 0),
    );
  }
}

int _int(Object? value, int fallback) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return fallback;
}

double _double(Object? value, double fallback) {
  if (value is num) {
    return value.toDouble();
  }
  return fallback;
}

Map<String, Object?> _map(Object? value) {
  if (value is Map<String, Object?>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item as Object?));
  }
  return {};
}

List<Map<String, Object?>> _mapList(Object? value) {
  if (value is! List) {
    return [];
  }
  return value.map(_map).toList();
}
