import 'dart:io';

import 'package:editor_core/editor_core.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';

FfmpegRunner createRunner() {
  if (Platform.isAndroid) {
    return KitFfmpegRunner();
  }
  return ProcessFfmpegRunner(executable: bundledTool('ffmpeg'));
}

MediaProbe createProbe() {
  if (Platform.isAndroid) {
    return MediaProbe(executor: _probeWithKit);
  }
  return MediaProbe(ffprobePath: bundledTool('ffprobe'));
}

String bundledTool(String name) {
  final fileName = Platform.isWindows ? '$name.exe' : name;
  final beside = File(
    '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}$fileName',
  );
  if (beside.existsSync()) {
    return beside.path;
  }
  return name;
}

class KitFfmpegRunner implements FfmpegRunner {
  @override
  Future<FfmpegResult> run(List<String> arguments) async {
    final session = await FFmpegKit.executeWithArguments(arguments);
    final code = await session.getReturnCode();
    final output = await session.getOutput() ?? '';
    return FfmpegResult(
      exitCode: ReturnCode.isSuccess(code) ? 0 : 1,
      stderr: output,
      outputPath: arguments.isEmpty ? '' : arguments.last,
    );
  }
}

Future<String> _probeWithKit(List<String> arguments) async {
  final session = await FFprobeKit.executeWithArguments(arguments);
  final code = await session.getReturnCode();
  final output = await session.getOutput() ?? '';
  if (!ReturnCode.isSuccess(code)) {
    throw EditException('读取素材失败：$output');
  }
  return output;
}
