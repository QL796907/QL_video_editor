import 'project.dart';

/// One undoable change. [inverse] is computed from the project *before* [apply].
sealed class EditCommand {
  const EditCommand();

  String get type;

  void apply(Project project);

  EditCommand inverse(Project before);

  Map<String, Object?> toJson();

  static EditCommand fromJson(Map<String, Object?> json) {
    final type = json['type'] as String? ?? '';
    switch (type) {
      case 'importAsset':
        return ImportAsset.fromJson(json);
      case 'deleteAsset':
        return DeleteAsset.fromJson(json);
      case 'addClip':
        return AddClip.fromJson(json);
      case 'trimClip':
        return TrimClip.fromJson(json);
      case 'splitClip':
        return SplitClip.fromJson(json);
      case 'moveClip':
        return MoveClip.fromJson(json);
      case 'deleteClip':
        return DeleteClip.fromJson(json);
      case 'setClipSpeed':
        return SetClipSpeed.fromJson(json);
      case 'setClipVolume':
        return SetClipVolume.fromJson(json);
      case 'setClipTransform':
        return SetClipTransform.fromJson(json);
      case 'setClipFilters':
        return SetClipFilters.fromJson(json);
      case 'setClipKeyframes':
        return SetClipKeyframes.fromJson(json);
      case 'setClipTransition':
        return SetClipTransition.fromJson(json);
      case 'addTrack':
        return AddTrack.fromJson(json);
      case 'deleteTrack':
        return DeleteTrack.fromJson(json);
      case 'cropImage':
        return CropImage.fromJson(json);
      case 'rotateImage':
        return RotateImage.fromJson(json);
      case 'resizeImage':
        return ResizeImage.fromJson(json);
      case 'adjustImage':
        return AdjustImage.fromJson(json);
      case 'addText':
        return AddText.fromJson(json);
      case 'updateText':
        return UpdateText.fromJson(json);
      case 'deleteText':
        return DeleteText.fromJson(json);
      case 'addSticker':
        return AddSticker.fromJson(json);
      case 'deleteSticker':
        return DeleteSticker.fromJson(json);
      case 'addSubtitle':
        return AddSubtitle.fromJson(json);
      case 'deleteSubtitle':
        return DeleteSubtitle.fromJson(json);
      case 'setLiveCover':
        return SetLiveCover.fromJson(json);
      case 'setCanvas':
        return SetCanvas.fromJson(json);
      default:
        throw EditException('不认识的编辑命令：$type');
    }
  }
}

class ImportAsset extends EditCommand {
  ImportAsset(this.asset);

  final Asset asset;

  @override
  String get type => 'importAsset';

  @override
  void apply(Project project) {
    if (project.assetById(asset.id) != null) {
      throw EditException('素材 ${asset.id} 已经在工程里。');
    }
    project.assets.add(
      Asset(
        id: asset.id,
        path: asset.path,
        type: asset.type,
        duration: asset.duration,
        width: asset.width,
        height: asset.height,
        hasAudio: asset.hasAudio,
        companionPath: asset.companionPath,
        coverTime: asset.coverTime,
      ),
    );
  }

  @override
  EditCommand inverse(Project before) => DeleteAsset(asset.id);

  @override
  Map<String, Object?> toJson() => {'type': type, 'asset': asset.toJson()};

  static ImportAsset fromJson(Map<String, Object?> json) {
    return ImportAsset(Asset.fromJson(_objectMap(json['asset'])));
  }
}

class DeleteAsset extends EditCommand {
  DeleteAsset(this.assetId);

  final String assetId;

  @override
  String get type => 'deleteAsset';

  @override
  void apply(Project project) {
    final asset = project.assetById(assetId);
    if (asset == null) {
      throw EditException('找不到素材 $assetId。');
    }
    for (final track in project.tracks) {
      for (final clip in track.clips) {
        if (clip.assetId == assetId) {
          throw EditException('素材还在时间线上，先把片段删掉再移除素材。');
        }
      }
    }
    for (final sticker in project.stickers) {
      if (sticker.assetId == assetId) {
        throw EditException('素材还被贴纸使用。');
      }
    }
    project.assets.remove(asset);
    project.imageEdits.removeWhere((edit) => edit.assetId == assetId);
  }

  @override
  EditCommand inverse(Project before) {
    final asset = before.assetById(assetId);
    if (asset == null) {
      throw EditException('找不到素材 $assetId。');
    }
    return ImportAsset(asset);
  }

  @override
  Map<String, Object?> toJson() => {'type': type, 'assetId': assetId};

  static DeleteAsset fromJson(Map<String, Object?> json) {
    return DeleteAsset(json['assetId'] as String? ?? '');
  }
}

class AddClip extends EditCommand {
  AddClip({
    required this.clipId,
    required this.trackId,
    required this.assetId,
    required this.sourceIn,
    required this.sourceOut,
    required this.timelineStart,
    this.speed = 1,
    this.volume = 1,
  });

  final String clipId;
  final String trackId;
  final String assetId;
  final double sourceIn;
  final double sourceOut;
  final double timelineStart;
  final double speed;
  final double volume;

  @override
  String get type => 'addClip';

  @override
  void apply(Project project) {
    final track = _track(project, trackId);
    final asset = _asset(project, assetId);
    if (track.kind == TrackKind.audio &&
        asset.type != AssetType.video &&
        asset.type != AssetType.live &&
        !asset.hasAudio) {
      throw EditException('这个素材没有可以放到音轨上的声音。');
    }
    if (track.kind == TrackKind.video && asset.type == AssetType.video) {
      // video assets are allowed on video tracks
    }
    _checkRange(asset, sourceIn, sourceOut, speed);
    final clip = Clip(
      id: clipId,
      assetId: assetId,
      sourceIn: sourceIn,
      sourceOut: sourceOut,
      timelineStart: timelineStart,
      speed: speed,
      volume: volume,
    );
    _rejectOverlap(track, clip);
    track.clips.add(clip);
    track.clips.sort((a, b) => a.timelineStart.compareTo(b.timelineStart));
  }

  @override
  EditCommand inverse(Project before) => DeleteClip(clipId);

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'trackId': trackId,
    'assetId': assetId,
    'sourceIn': sourceIn,
    'sourceOut': sourceOut,
    'timelineStart': timelineStart,
    'speed': speed,
    'volume': volume,
  };

  static AddClip fromJson(Map<String, Object?> json) {
    return AddClip(
      clipId: json['clipId'] as String? ?? '',
      trackId: json['trackId'] as String? ?? '',
      assetId: json['assetId'] as String? ?? '',
      sourceIn: _num(json['sourceIn']),
      sourceOut: _num(json['sourceOut']),
      timelineStart: _num(json['timelineStart']),
      speed: _num(json['speed'], 1),
      volume: _num(json['volume'], 1),
    );
  }
}

class TrimClip extends EditCommand {
  TrimClip({
    required this.clipId,
    required this.sourceIn,
    required this.sourceOut,
  });

  final String clipId;
  final double sourceIn;
  final double sourceOut;

  @override
  String get type => 'trimClip';

  @override
  void apply(Project project) {
    final found = _clip(project, clipId);
    final asset = _asset(project, found.clip.assetId);
    _checkRange(asset, sourceIn, sourceOut, found.clip.speed);
    final next = found.clip.copy()
      ..sourceIn = sourceIn
      ..sourceOut = sourceOut;
    _rejectOverlap(found.track, next, ignoreId: clipId);
    found.clip
      ..sourceIn = sourceIn
      ..sourceOut = sourceOut;
  }

  @override
  EditCommand inverse(Project before) {
    final clip = _clip(before, clipId).clip;
    return TrimClip(
      clipId: clipId,
      sourceIn: clip.sourceIn,
      sourceOut: clip.sourceOut,
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'sourceIn': sourceIn,
    'sourceOut': sourceOut,
  };

  static TrimClip fromJson(Map<String, Object?> json) {
    return TrimClip(
      clipId: json['clipId'] as String? ?? '',
      sourceIn: _num(json['sourceIn']),
      sourceOut: _num(json['sourceOut']),
    );
  }
}

class SplitClip extends EditCommand {
  SplitClip({
    required this.clipId,
    required this.timelineTime,
    required this.newClipId,
  });

  final String clipId;
  final double timelineTime;
  final String newClipId;

  @override
  String get type => 'splitClip';

  @override
  void apply(Project project) {
    final found = _clip(project, clipId);
    final clip = found.clip;
    if (timelineTime <= clip.timelineStart + 0.01 ||
        timelineTime >= clip.timelineEnd - 0.01) {
      throw EditException('分割点要落在片段中间。');
    }
    final local =
        clip.sourceIn + (timelineTime - clip.timelineStart) * clip.speed;
    final created = Clip(
      id: newClipId,
      assetId: clip.assetId,
      sourceIn: local,
      sourceOut: clip.sourceOut,
      timelineStart: timelineTime,
      speed: clip.speed,
      volume: clip.volume,
      transform: clip.transform.copy(),
      filters: clip.filters.map((filter) => filter.copy()).toList(),
      keyframes: clip.keyframes
          .map(
            (frame) => Keyframe(
              property: frame.property,
              time: frame.time,
              value: frame.value,
            ),
          )
          .toList(),
      transition: clip.transition,
      transitionDuration: clip.transitionDuration,
    );
    clip.sourceOut = local;
    clip.transition = 'none';
    clip.transitionDuration = 0;
    found.track.clips.add(created);
    found.track.clips.sort(
      (a, b) => a.timelineStart.compareTo(b.timelineStart),
    );
  }

  @override
  EditCommand inverse(Project before) {
    final found = _clip(before, clipId);
    return CompoundCommand([
      DeleteClip(newClipId),
      _PutClip(trackId: found.track.id, clip: found.clip.copy()),
    ]);
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'timelineTime': timelineTime,
    'newClipId': newClipId,
  };

  static SplitClip fromJson(Map<String, Object?> json) {
    return SplitClip(
      clipId: json['clipId'] as String? ?? '',
      timelineTime: _num(json['timelineTime']),
      newClipId: json['newClipId'] as String? ?? '',
    );
  }
}

class MoveClip extends EditCommand {
  MoveClip({
    required this.clipId,
    required this.timelineStart,
    this.trackId,
  });

  final String clipId;
  final double timelineStart;
  final String? trackId;

  @override
  String get type => 'moveClip';

  @override
  void apply(Project project) {
    final found = _clip(project, clipId);
    final destination = trackId == null
        ? found.track
        : _track(project, trackId!);
    if (timelineStart < 0) {
      throw EditException('片段不能放到 0 秒之前。');
    }
    final moving = found.clip.copy()..timelineStart = timelineStart;
    if (!identical(destination, found.track)) {
      if (destination.kind == TrackKind.audio) {
        final asset = _asset(project, found.clip.assetId);
        if (!asset.hasAudio &&
            asset.type != AssetType.video &&
            asset.type != AssetType.live) {
          throw EditException('这个片段没有声音，不能放到音轨。');
        }
      }
      _rejectOverlap(destination, moving);
      found.track.clips.remove(found.clip);
      found.clip.timelineStart = timelineStart;
      destination.clips.add(found.clip);
      destination.clips.sort(
        (a, b) => a.timelineStart.compareTo(b.timelineStart),
      );
      return;
    }
    _rejectOverlap(found.track, moving, ignoreId: clipId);
    found.clip.timelineStart = timelineStart;
    found.track.clips.sort(
      (a, b) => a.timelineStart.compareTo(b.timelineStart),
    );
  }

  @override
  EditCommand inverse(Project before) {
    final found = _clip(before, clipId);
    return MoveClip(
      clipId: clipId,
      timelineStart: found.clip.timelineStart,
      trackId: found.track.id,
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'timelineStart': timelineStart,
    'trackId': trackId,
  };

  static MoveClip fromJson(Map<String, Object?> json) {
    return MoveClip(
      clipId: json['clipId'] as String? ?? '',
      timelineStart: _num(json['timelineStart']),
      trackId: json['trackId'] as String?,
    );
  }
}

class DeleteClip extends EditCommand {
  DeleteClip(this.clipId);

  final String clipId;

  @override
  String get type => 'deleteClip';

  @override
  void apply(Project project) {
    final found = _clip(project, clipId);
    found.track.clips.remove(found.clip);
  }

  @override
  EditCommand inverse(Project before) {
    final found = _clip(before, clipId);
    return _PutClip(trackId: found.track.id, clip: found.clip.copy());
  }

  @override
  Map<String, Object?> toJson() => {'type': type, 'clipId': clipId};

  static DeleteClip fromJson(Map<String, Object?> json) {
    return DeleteClip(json['clipId'] as String? ?? '');
  }
}

class SetClipSpeed extends EditCommand {
  SetClipSpeed({required this.clipId, required this.speed});

  final String clipId;
  final double speed;

  @override
  String get type => 'setClipSpeed';

  @override
  void apply(Project project) {
    if (speed <= 0 || speed > 16) {
      throw EditException('速度要在 0 到 16 倍之间。');
    }
    final found = _clip(project, clipId);
    final next = found.clip.copy()..speed = speed;
    _rejectOverlap(found.track, next, ignoreId: clipId);
    found.clip.speed = speed;
  }

  @override
  EditCommand inverse(Project before) {
    return SetClipSpeed(clipId: clipId, speed: _clip(before, clipId).clip.speed);
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'speed': speed,
  };

  static SetClipSpeed fromJson(Map<String, Object?> json) {
    return SetClipSpeed(
      clipId: json['clipId'] as String? ?? '',
      speed: _num(json['speed'], 1),
    );
  }
}

class SetClipVolume extends EditCommand {
  SetClipVolume({required this.clipId, required this.volume});

  final String clipId;
  final double volume;

  @override
  String get type => 'setClipVolume';

  @override
  void apply(Project project) {
    if (volume < 0 || volume > 4) {
      throw EditException('音量要在 0 到 4 之间。');
    }
    _clip(project, clipId).clip.volume = volume;
  }

  @override
  EditCommand inverse(Project before) {
    return SetClipVolume(
      clipId: clipId,
      volume: _clip(before, clipId).clip.volume,
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'volume': volume,
  };

  static SetClipVolume fromJson(Map<String, Object?> json) {
    return SetClipVolume(
      clipId: json['clipId'] as String? ?? '',
      volume: _num(json['volume'], 1),
    );
  }
}

class SetClipTransform extends EditCommand {
  SetClipTransform({required this.clipId, required this.transform});

  final String clipId;
  final ClipTransform transform;

  @override
  String get type => 'setClipTransform';

  @override
  void apply(Project project) {
    _clip(project, clipId).clip.transform = transform.copy();
  }

  @override
  EditCommand inverse(Project before) {
    return SetClipTransform(
      clipId: clipId,
      transform: _clip(before, clipId).clip.transform.copy(),
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'transform': transform.toJson(),
  };

  static SetClipTransform fromJson(Map<String, Object?> json) {
    return SetClipTransform(
      clipId: json['clipId'] as String? ?? '',
      transform: ClipTransform.fromJson(_objectMap(json['transform'])),
    );
  }
}

class SetClipFilters extends EditCommand {
  SetClipFilters({required this.clipId, required this.filters});

  final String clipId;
  final List<FilterSpec> filters;

  @override
  String get type => 'setClipFilters';

  @override
  void apply(Project project) {
    _clip(project, clipId).clip.filters = filters
        .map((filter) => filter.copy())
        .toList();
  }

  @override
  EditCommand inverse(Project before) {
    return SetClipFilters(
      clipId: clipId,
      filters: _clip(before, clipId).clip.filters
          .map((filter) => filter.copy())
          .toList(),
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'filters': filters.map((filter) => filter.toJson()).toList(),
  };

  static SetClipFilters fromJson(Map<String, Object?> json) {
    final raw = json['filters'];
    final filters = <FilterSpec>[];
    if (raw is List) {
      for (final item in raw) {
        filters.add(FilterSpec.fromJson(_objectMap(item)));
      }
    }
    return SetClipFilters(clipId: json['clipId'] as String? ?? '', filters: filters);
  }
}

class SetClipKeyframes extends EditCommand {
  SetClipKeyframes({required this.clipId, required this.keyframes});

  final String clipId;
  final List<Keyframe> keyframes;

  @override
  String get type => 'setClipKeyframes';

  @override
  void apply(Project project) {
    _clip(project, clipId).clip.keyframes = keyframes
        .map(
          (frame) => Keyframe(
            property: frame.property,
            time: frame.time,
            value: frame.value,
          ),
        )
        .toList();
  }

  @override
  EditCommand inverse(Project before) {
    return SetClipKeyframes(
      clipId: clipId,
      keyframes: _clip(before, clipId).clip.keyframes
          .map(
            (frame) => Keyframe(
              property: frame.property,
              time: frame.time,
              value: frame.value,
            ),
          )
          .toList(),
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'keyframes': keyframes.map((frame) => frame.toJson()).toList(),
  };

  static SetClipKeyframes fromJson(Map<String, Object?> json) {
    final raw = json['keyframes'];
    final frames = <Keyframe>[];
    if (raw is List) {
      for (final item in raw) {
        frames.add(Keyframe.fromJson(_objectMap(item)));
      }
    }
    return SetClipKeyframes(
      clipId: json['clipId'] as String? ?? '',
      keyframes: frames,
    );
  }
}

class SetClipTransition extends EditCommand {
  SetClipTransition({
    required this.clipId,
    required this.transition,
    required this.duration,
  });

  final String clipId;
  final String transition;
  final double duration;

  @override
  String get type => 'setClipTransition';

  @override
  void apply(Project project) {
    const allowed = {'none', 'fade', 'wipeleft', 'slideleft'};
    if (!allowed.contains(transition)) {
      throw EditException('转场只支持 none、fade、wipeleft、slideleft。');
    }
    if (duration < 0 || duration > 5) {
      throw EditException('转场时长要在 0 到 5 秒之间。');
    }
    final clip = _clip(project, clipId).clip;
    clip.transition = transition;
    clip.transitionDuration = transition == 'none' ? 0 : duration;
  }

  @override
  EditCommand inverse(Project before) {
    final clip = _clip(before, clipId).clip;
    return SetClipTransition(
      clipId: clipId,
      transition: clip.transition,
      duration: clip.transitionDuration,
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'clipId': clipId,
    'transition': transition,
    'duration': duration,
  };

  static SetClipTransition fromJson(Map<String, Object?> json) {
    return SetClipTransition(
      clipId: json['clipId'] as String? ?? '',
      transition: json['transition'] as String? ?? 'none',
      duration: _num(json['duration']),
    );
  }
}

class AddTrack extends EditCommand {
  AddTrack({required this.trackId, required this.kind});

  final String trackId;
  final TrackKind kind;

  @override
  String get type => 'addTrack';

  @override
  void apply(Project project) {
    if (project.trackById(trackId) != null) {
      throw EditException('轨道 $trackId 已经存在。');
    }
    project.tracks.add(Track(id: trackId, kind: kind));
  }

  @override
  EditCommand inverse(Project before) => DeleteTrack(trackId);

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'trackId': trackId,
    'kind': kind.name,
  };

  static AddTrack fromJson(Map<String, Object?> json) {
    return AddTrack(
      trackId: json['trackId'] as String? ?? '',
      kind: TrackKind.values.byName(json['kind'] as String? ?? 'video'),
    );
  }
}

class DeleteTrack extends EditCommand {
  DeleteTrack(this.trackId);

  final String trackId;

  @override
  String get type => 'deleteTrack';

  @override
  void apply(Project project) {
    final track = _track(project, trackId);
    if (track.clips.isNotEmpty) {
      throw EditException('轨道上还有片段，先清空再删除。');
    }
    final remaining = project.tracks.where((item) => item.kind == track.kind);
    if (remaining.length <= 1) {
      throw EditException('至少要留一条${track.kind == TrackKind.video ? '视频' : '音频'}轨。');
    }
    project.tracks.remove(track);
  }

  @override
  EditCommand inverse(Project before) {
    final track = _track(before, trackId);
    return AddTrack(trackId: track.id, kind: track.kind);
  }

  @override
  Map<String, Object?> toJson() => {'type': type, 'trackId': trackId};

  static DeleteTrack fromJson(Map<String, Object?> json) {
    return DeleteTrack(json['trackId'] as String? ?? '');
  }
}

class CropImage extends EditCommand {
  CropImage({
    required this.assetId,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
  });

  final String assetId;
  final int x;
  final int y;
  final int width;
  final int height;

  @override
  String get type => 'cropImage';

  @override
  void apply(Project project) {
    final asset = _asset(project, assetId);
    _requireStill(asset);
    if (width <= 0 || height <= 0) {
      throw EditException('裁剪宽高要大于 0。');
    }
    if (asset.width != null && asset.height != null) {
      if (x < 0 || y < 0 || x + width > asset.width! || y + height > asset.height!) {
        throw EditException('裁剪范围超出了图片。');
      }
    }
    final edit = project.imageEditFor(assetId);
    edit
      ..cropX = x
      ..cropY = y
      ..cropWidth = width
      ..cropHeight = height;
  }

  @override
  EditCommand inverse(Project before) => _restoreImage(before, assetId);

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'assetId': assetId,
    'x': x,
    'y': y,
    'width': width,
    'height': height,
  };

  static CropImage fromJson(Map<String, Object?> json) {
    return CropImage(
      assetId: json['assetId'] as String? ?? '',
      x: _int(json['x']),
      y: _int(json['y']),
      width: _int(json['width']),
      height: _int(json['height']),
    );
  }
}

class RotateImage extends EditCommand {
  RotateImage({required this.assetId, required this.rotation});

  final String assetId;
  final int rotation;

  @override
  String get type => 'rotateImage';

  @override
  void apply(Project project) {
    _requireStill(_asset(project, assetId));
    final turns = rotation % 360;
    if (turns != 0 && turns != 90 && turns != 180 && turns != 270) {
      throw EditException('旋转只支持 0、90、180、270 度。');
    }
    project.imageEditFor(assetId).rotation = turns;
  }

  @override
  EditCommand inverse(Project before) => _restoreImage(before, assetId);

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'assetId': assetId,
    'rotation': rotation,
  };

  static RotateImage fromJson(Map<String, Object?> json) {
    return RotateImage(
      assetId: json['assetId'] as String? ?? '',
      rotation: _int(json['rotation']),
    );
  }
}

class ResizeImage extends EditCommand {
  ResizeImage({required this.assetId, this.width, this.height});

  final String assetId;
  final int? width;
  final int? height;

  @override
  String get type => 'resizeImage';

  @override
  void apply(Project project) {
    _requireStill(_asset(project, assetId));
    if ((width != null && width! <= 0) || (height != null && height! <= 0)) {
      throw EditException('缩放后的宽高要大于 0。');
    }
    final edit = project.imageEditFor(assetId);
    edit
      ..targetWidth = width
      ..targetHeight = height;
  }

  @override
  EditCommand inverse(Project before) => _restoreImage(before, assetId);

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'assetId': assetId,
    'width': width,
    'height': height,
  };

  static ResizeImage fromJson(Map<String, Object?> json) {
    return ResizeImage(
      assetId: json['assetId'] as String? ?? '',
      width: json['width'] == null ? null : _int(json['width']),
      height: json['height'] == null ? null : _int(json['height']),
    );
  }
}

class AdjustImage extends EditCommand {
  AdjustImage({
    required this.assetId,
    required this.brightness,
    required this.contrast,
    required this.saturation,
  });

  final String assetId;
  final double brightness;
  final double contrast;
  final double saturation;

  @override
  String get type => 'adjustImage';

  @override
  void apply(Project project) {
    _requireStill(_asset(project, assetId));
    if (brightness < -1 || brightness > 1) {
      throw EditException('亮度要在 -1 到 1 之间。');
    }
    if (contrast < 0 || contrast > 3 || saturation < 0 || saturation > 3) {
      throw EditException('对比度和饱和度要在 0 到 3 之间。');
    }
    final edit = project.imageEditFor(assetId);
    edit
      ..brightness = brightness
      ..contrast = contrast
      ..saturation = saturation;
  }

  @override
  EditCommand inverse(Project before) => _restoreImage(before, assetId);

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'assetId': assetId,
    'brightness': brightness,
    'contrast': contrast,
    'saturation': saturation,
  };

  static AdjustImage fromJson(Map<String, Object?> json) {
    return AdjustImage(
      assetId: json['assetId'] as String? ?? '',
      brightness: _num(json['brightness']),
      contrast: _num(json['contrast'], 1),
      saturation: _num(json['saturation'], 1),
    );
  }
}

class _ReplaceImageEdit extends EditCommand {
  _ReplaceImageEdit(this.assetId, this.previous);

  final String assetId;
  final ImageEdit? previous;

  @override
  String get type => 'replaceImageEdit';

  @override
  void apply(Project project) {
    project.imageEdits.removeWhere((edit) => edit.assetId == assetId);
    final restored = previous;
    if (restored != null) {
      project.imageEdits.add(restored.copy());
    }
  }

  @override
  EditCommand inverse(Project before) => _restoreImage(before, assetId);

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'assetId': assetId,
    'previous': previous?.toJson(),
  };
}

class AddText extends EditCommand {
  AddText(this.item);

  final TextItem item;

  @override
  String get type => 'addText';

  @override
  void apply(Project project) {
    if (item.text.trim().isEmpty) {
      throw EditException('文字不能是空的。');
    }
    if (item.duration <= 0) {
      throw EditException('文字显示时长要大于 0。');
    }
    project.texts.add(item.copy());
  }

  @override
  EditCommand inverse(Project before) => DeleteText(item.id);

  @override
  Map<String, Object?> toJson() => {'type': type, 'item': item.toJson()};

  static AddText fromJson(Map<String, Object?> json) {
    return AddText(TextItem.fromJson(_objectMap(json['item'])));
  }
}

class UpdateText extends EditCommand {
  UpdateText(this.item);

  final TextItem item;

  @override
  String get type => 'updateText';

  @override
  void apply(Project project) {
    final index = project.texts.indexWhere((text) => text.id == item.id);
    if (index < 0) {
      throw EditException('找不到文字 ${item.id}。');
    }
    project.texts[index] = item.copy();
  }

  @override
  EditCommand inverse(Project before) {
    for (final text in before.texts) {
      if (text.id == item.id) {
        return UpdateText(text.copy());
      }
    }
    throw EditException('找不到文字 ${item.id}。');
  }

  @override
  Map<String, Object?> toJson() => {'type': type, 'item': item.toJson()};

  static UpdateText fromJson(Map<String, Object?> json) {
    return UpdateText(TextItem.fromJson(_objectMap(json['item'])));
  }
}

class DeleteText extends EditCommand {
  DeleteText(this.textId);

  final String textId;

  @override
  String get type => 'deleteText';

  @override
  void apply(Project project) {
    final before = project.texts.length;
    project.texts.removeWhere((text) => text.id == textId);
    if (project.texts.length == before) {
      throw EditException('找不到文字 $textId。');
    }
  }

  @override
  EditCommand inverse(Project before) {
    for (final text in before.texts) {
      if (text.id == textId) {
        return AddText(text.copy());
      }
    }
    throw EditException('找不到文字 $textId。');
  }

  @override
  Map<String, Object?> toJson() => {'type': type, 'textId': textId};

  static DeleteText fromJson(Map<String, Object?> json) {
    return DeleteText(json['textId'] as String? ?? '');
  }
}

class AddSticker extends EditCommand {
  AddSticker(this.sticker);

  final Sticker sticker;

  @override
  String get type => 'addSticker';

  @override
  void apply(Project project) {
    _asset(project, sticker.assetId);
    if (sticker.duration <= 0) {
      throw EditException('贴纸显示时长要大于 0。');
    }
    project.stickers.add(sticker.copy());
  }

  @override
  EditCommand inverse(Project before) => DeleteSticker(sticker.id);

  @override
  Map<String, Object?> toJson() => {'type': type, 'sticker': sticker.toJson()};

  static AddSticker fromJson(Map<String, Object?> json) {
    return AddSticker(Sticker.fromJson(_objectMap(json['sticker'])));
  }
}

class DeleteSticker extends EditCommand {
  DeleteSticker(this.stickerId);

  final String stickerId;

  @override
  String get type => 'deleteSticker';

  @override
  void apply(Project project) {
    final before = project.stickers.length;
    project.stickers.removeWhere((sticker) => sticker.id == stickerId);
    if (project.stickers.length == before) {
      throw EditException('找不到贴纸 $stickerId。');
    }
  }

  @override
  EditCommand inverse(Project before) {
    for (final sticker in before.stickers) {
      if (sticker.id == stickerId) {
        return AddSticker(sticker.copy());
      }
    }
    throw EditException('找不到贴纸 $stickerId。');
  }

  @override
  Map<String, Object?> toJson() => {'type': type, 'stickerId': stickerId};

  static DeleteSticker fromJson(Map<String, Object?> json) {
    return DeleteSticker(json['stickerId'] as String? ?? '');
  }
}

class AddSubtitle extends EditCommand {
  AddSubtitle(this.cue);

  final SubtitleCue cue;

  @override
  String get type => 'addSubtitle';

  @override
  void apply(Project project) {
    if (cue.end <= cue.start) {
      throw EditException('字幕结束时间要晚于开始时间。');
    }
    project.subtitles.add(cue.copy());
    project.subtitles.sort((a, b) => a.start.compareTo(b.start));
  }

  @override
  EditCommand inverse(Project before) => DeleteSubtitle(cue.id);

  @override
  Map<String, Object?> toJson() => {'type': type, 'cue': cue.toJson()};

  static AddSubtitle fromJson(Map<String, Object?> json) {
    return AddSubtitle(SubtitleCue.fromJson(_objectMap(json['cue'])));
  }
}

class DeleteSubtitle extends EditCommand {
  DeleteSubtitle(this.cueId);

  final String cueId;

  @override
  String get type => 'deleteSubtitle';

  @override
  void apply(Project project) {
    final before = project.subtitles.length;
    project.subtitles.removeWhere((cue) => cue.id == cueId);
    if (project.subtitles.length == before) {
      throw EditException('找不到字幕 $cueId。');
    }
  }

  @override
  EditCommand inverse(Project before) {
    for (final cue in before.subtitles) {
      if (cue.id == cueId) {
        return AddSubtitle(cue.copy());
      }
    }
    throw EditException('找不到字幕 $cueId。');
  }

  @override
  Map<String, Object?> toJson() => {'type': type, 'cueId': cueId};

  static DeleteSubtitle fromJson(Map<String, Object?> json) {
    return DeleteSubtitle(json['cueId'] as String? ?? '');
  }
}

class SetLiveCover extends EditCommand {
  SetLiveCover({required this.assetId, required this.coverTime});

  final String assetId;
  final double coverTime;

  @override
  String get type => 'setLiveCover';

  @override
  void apply(Project project) {
    final asset = _asset(project, assetId);
    if (asset.type != AssetType.live && asset.type != AssetType.animated) {
      throw EditException('只有实况或动图可以设置封面时间。');
    }
    if (coverTime < 0) {
      throw EditException('封面时间不能是负数。');
    }
    if (asset.duration != null && coverTime > asset.duration!) {
      throw EditException('封面时间超出了素材时长。');
    }
    asset.coverTime = coverTime;
  }

  @override
  EditCommand inverse(Project before) {
    return SetLiveCover(
      assetId: assetId,
      coverTime: _asset(before, assetId).coverTime,
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'assetId': assetId,
    'coverTime': coverTime,
  };

  static SetLiveCover fromJson(Map<String, Object?> json) {
    return SetLiveCover(
      assetId: json['assetId'] as String? ?? '',
      coverTime: _num(json['coverTime']),
    );
  }
}

class SetCanvas extends EditCommand {
  SetCanvas({required this.width, required this.height, required this.fps});

  final int width;
  final int height;
  final double fps;

  @override
  String get type => 'setCanvas';

  @override
  void apply(Project project) {
    if (width < 16 || height < 16 || fps <= 0 || fps > 120) {
      throw EditException('画布至少 16 像素，帧率要在 0 到 120 之间。');
    }
    project.canvas
      ..width = width
      ..height = height
      ..fps = fps;
  }

  @override
  EditCommand inverse(Project before) {
    return SetCanvas(
      width: before.canvas.width,
      height: before.canvas.height,
      fps: before.canvas.fps,
    );
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'width': width,
    'height': height,
    'fps': fps,
  };

  static SetCanvas fromJson(Map<String, Object?> json) {
    return SetCanvas(
      width: _int(json['width'], 1280),
      height: _int(json['height'], 720),
      fps: _num(json['fps'], 30),
    );
  }
}

class _PutClip extends EditCommand {
  _PutClip({required this.trackId, required this.clip});

  final String trackId;
  final Clip clip;

  @override
  String get type => 'putClip';

  @override
  void apply(Project project) {
    final track = _track(project, trackId);
    for (final other in project.tracks) {
      other.clips.removeWhere((item) => item.id == clip.id);
    }
    track.clips.add(clip.copy());
    track.clips.sort((a, b) => a.timelineStart.compareTo(b.timelineStart));
  }

  @override
  EditCommand inverse(Project before) => DeleteClip(clip.id);

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'trackId': trackId,
    'clip': clip.toJson(),
  };
}

class CompoundCommand extends EditCommand {
  CompoundCommand(this.steps);

  final List<EditCommand> steps;

  @override
  String get type => 'run';

  @override
  void apply(Project project) {
    for (final step in steps) {
      step.apply(project);
    }
  }

  @override
  EditCommand inverse(Project before) {
    throw EditException('组合撤销不能再反向。');
  }

  @override
  Map<String, Object?> toJson() => {
    'type': type,
    'steps': steps.map((step) => step.toJson()).toList(),
  };
}

EditCommand _restoreImage(Project before, String assetId) {
  ImageEdit? existing;
  for (final edit in before.imageEdits) {
    if (edit.assetId == assetId) {
      existing = edit.copy();
    }
  }
  return _ReplaceImageEdit(assetId, existing);
}

void _requireStill(Asset asset) {
  if (asset.type != AssetType.image && asset.type != AssetType.animated) {
    throw EditException('这项调整只用于图片或动图。');
  }
}

void _checkRange(Asset asset, double sourceIn, double sourceOut, double speed) {
  if (speed <= 0) {
    throw EditException('速度要大于 0。');
  }
  if (sourceOut - sourceIn < 0.05) {
    throw EditException('片段至少要有 0.05 秒。');
  }
  if (sourceIn < 0) {
    throw EditException('入点不能小于 0。');
  }
  final duration = asset.duration;
  if (duration != null && sourceOut > duration + 0.02) {
    throw EditException('出点超过了素材时长。');
  }
}

void _rejectOverlap(Track track, Clip candidate, {String? ignoreId}) {
  for (final clip in track.clips) {
    if (clip.id == ignoreId || clip.id == candidate.id) {
      continue;
    }
    final overlaps =
        candidate.timelineStart < clip.timelineEnd - 0.01 &&
        clip.timelineStart < candidate.timelineEnd - 0.01;
    if (overlaps) {
      throw EditException('片段和同一轨道上的其他片段重叠了。');
    }
  }
}

Asset _asset(Project project, String id) {
  final asset = project.assetById(id);
  if (asset == null) {
    throw EditException('找不到素材 $id。');
  }
  return asset;
}

Track _track(Project project, String id) {
  final track = project.trackById(id);
  if (track == null) {
    throw EditException('找不到轨道 $id。');
  }
  return track;
}

({Track track, Clip clip}) _clip(Project project, String id) {
  final found = project.findClip(id);
  if (found == null) {
    throw EditException('找不到片段 $id。');
  }
  return found;
}

String describeCommand(EditCommand command) {
  switch (command) {
    case ImportAsset():
      return '导入素材';
    case DeleteAsset():
      return '移除素材';
    case AddClip():
      return '添加片段';
    case TrimClip():
      return '裁剪片段';
    case SplitClip():
      return '分割片段';
    case MoveClip():
      return '移动片段';
    case DeleteClip():
      return '删除片段';
    case SetClipSpeed():
      return '调整速度';
    case SetClipVolume():
      return '调整音量';
    case SetClipTransform():
      return '调整位置';
    case SetClipFilters():
      return '设置滤镜';
    case SetClipKeyframes():
      return '设置关键帧';
    case SetClipTransition():
      return '设置转场';
    case AddTrack():
      return '添加轨道';
    case DeleteTrack():
      return '删除轨道';
    case CropImage():
      return '裁剪图片';
    case RotateImage():
      return '旋转图片';
    case ResizeImage():
      return '缩放图片';
    case AdjustImage():
      return '调整图片';
    case AddText():
      return '添加文字';
    case UpdateText():
      return '修改文字';
    case DeleteText():
      return '删除文字';
    case AddSticker():
      return '添加贴纸';
    case DeleteSticker():
      return '删除贴纸';
    case AddSubtitle():
      return '添加字幕';
    case DeleteSubtitle():
      return '删除字幕';
    case SetLiveCover():
      return '设置封面';
    case SetCanvas():
      return '设置画布';
    case _ReplaceImageEdit():
      return '恢复图片调整';
    case _PutClip():
      return '放回片段';
    case CompoundCommand():
      return '组合修改';
  }
}

double _num(Object? value, [double fallback = 0]) {
  if (value is num) {
    return value.toDouble();
  }
  return fallback;
}

int _int(Object? value, [int fallback = 0]) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  return fallback;
}

Map<String, Object?> _objectMap(Object? value) {
  if (value is Map<String, Object?>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item as Object?));
  }
  return {};
}
