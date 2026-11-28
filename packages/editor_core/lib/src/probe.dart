import 'dart:convert';
import 'dart:io';

import 'project.dart';

/// Runs ffprobe and returns its JSON stdout.
typedef ProbeExecutor = Future<String> Function(List<String> arguments);

/// Reads duration, size, and type with ffprobe.
class MediaProbe {
  MediaProbe({this.ffprobePath = 'ffprobe', this.executor});

  final String ffprobePath;
  final ProbeExecutor? executor;

  Future<Asset> inspect(String path, {required String id}) async {
    final file = File(path);
    if (!file.existsSync()) {
      throw EditException('找不到文件：$path');
    }
    final arguments = [
      '-v',
      'error',
      '-print_format',
      'json',
      '-show_format',
      '-show_streams',
      path,
    ];
    final String stdout;
    final custom = executor;
    if (custom != null) {
      stdout = await custom(arguments);
    } else {
      final result = await Process.run(ffprobePath, arguments);
      if (result.exitCode != 0) {
        throw EditException('读取素材失败：${result.stderr}'.trim());
      }
      stdout = result.stdout as String;
    }
    final decoded = jsonDecode(stdout);
    if (decoded is! Map) {
      throw EditException('ffprobe 没有返回素材信息。');
    }
    final streams = decoded['streams'];
    final format = decoded['format'];
    var width = 0;
    var height = 0;
    var hasAudio = false;
    var hasVideo = false;
    String? videoCodec;
    var frames = 0;
    if (streams is List) {
      for (final stream in streams) {
        if (stream is! Map) {
          continue;
        }
        final codecType = stream['codec_type'];
        if (codecType == 'audio') {
          hasAudio = true;
        }
        if (codecType == 'video') {
          hasVideo = true;
          videoCodec = stream['codec_name'] as String?;
          width = _asInt(stream['width']);
          height = _asInt(stream['height']);
          frames = _asInt(stream['nb_frames']);
        }
      }
    }
    double? duration;
    if (format is Map && format['duration'] != null) {
      duration = double.tryParse(format['duration'].toString());
    }
    final type = _guessType(
      path: path,
      hasVideo: hasVideo,
      videoCodec: videoCodec,
      frames: frames,
      duration: duration,
    );
    return Asset(
      id: id,
      path: path,
      type: type,
      duration: type == AssetType.image ? null : duration,
      width: width == 0 ? null : width,
      height: height == 0 ? null : height,
      hasAudio: hasAudio,
    );
  }
}

AssetType _guessType({
  required String path,
  required bool hasVideo,
  required String? videoCodec,
  required int frames,
  required double? duration,
}) {
  final lower = path.toLowerCase();
  final animatedCodec =
      videoCodec == 'gif' || videoCodec == 'webp' || videoCodec == 'apng';
  final animatedExt =
      lower.endsWith('.gif') || lower.endsWith('.webp') || lower.endsWith('.apng');
  if (animatedCodec || (animatedExt && frames > 1)) {
    return AssetType.animated;
  }
  if (hasVideo && (duration ?? 0) > 0 && !animatedExt) {
    return AssetType.video;
  }
  return AssetType.image;
}

int _asInt(Object? value) {
  if (value is int) {
    return value;
  }
  if (value is num) {
    return value.toInt();
  }
  if (value is String) {
    return int.tryParse(value) ?? 0;
  }
  return 0;
}
