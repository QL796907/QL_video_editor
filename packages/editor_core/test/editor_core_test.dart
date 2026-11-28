import 'dart:io';
import 'dart:typed_data';

import 'package:editor_core/editor_core.dart';
import 'package:test/test.dart';

void main() {
  test('trim, undo and redo restore the clip', () {
    final session = _session();
    session.execute(
      AddClip(
        clipId: 'c1',
        trackId: 'track-video',
        assetId: 'a1',
        sourceIn: 0,
        sourceOut: 4,
        timelineStart: 0,
      ),
    );
    session.execute(TrimClip(clipId: 'c1', sourceIn: 1, sourceOut: 3));
    expect(session.project.findClip('c1')!.clip.sourceIn, 1);
    expect(session.lastAction, '裁剪片段');
    session.undo();
    expect(session.project.findClip('c1')!.clip.sourceOut, 4);
    session.redo();
    expect(session.project.findClip('c1')!.clip.sourceIn, 1);
  });

  test('split undo puts the original clip back', () {
    final session = _session();
    session.execute(
      AddClip(
        clipId: 'c1',
        trackId: 'track-video',
        assetId: 'a1',
        sourceIn: 0,
        sourceOut: 4,
        timelineStart: 0,
      ),
    );
    session.execute(
      SplitClip(clipId: 'c1', timelineTime: 1.5, newClipId: 'c2'),
    );
    expect(session.project.mainVideoTrack.clips, hasLength(2));
    session.undo();
    final clips = session.project.mainVideoTrack.clips;
    expect(clips, hasLength(1));
    expect(clips.single.sourceOut, 4);
  });

  test('overlapping clips are rejected', () {
    final session = _session();
    session.execute(
      AddClip(
        clipId: 'c1',
        trackId: 'track-video',
        assetId: 'a1',
        sourceIn: 0,
        sourceOut: 2,
        timelineStart: 0,
      ),
    );
    expect(
      () => session.execute(
        AddClip(
          clipId: 'c2',
          trackId: 'track-video',
          assetId: 'a1',
          sourceIn: 0,
          sourceOut: 2,
          timelineStart: 1,
        ),
      ),
      throwsA(isA<EditException>()),
    );
  });

  test('image crop stays inside the picture and survives a save', () {
    final session = _session();
    session.execute(
      CropImage(assetId: 'still', x: 10, y: 20, width: 100, height: 80),
    );
    expect(
      () => session.execute(
        CropImage(assetId: 'still', x: 0, y: 0, width: 999, height: 10),
      ),
      throwsA(isA<EditException>()),
    );
    final dir = Directory.systemTemp.createTempSync('qlproj');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/demo.qlproj';
    session.saveTo(path);
    final opened = EditorSession.open(path);
    expect(opened.project.imageEditFor('still').cropWidth, 100);
    session.undo();
    expect(
      session.project.imageEdits.where((edit) => edit.assetId == 'still'),
      isEmpty,
    );
  });

  test('commands round-trip through json', () {
    final command = SetClipSpeed(clipId: 'c1', speed: 1.5);
    final decoded = EditCommand.fromJson(command.toJson());
    expect(decoded, isA<SetClipSpeed>());
    expect((decoded as SetClipSpeed).speed, 1.5);
  });

  test('motion photo pack keeps the video at the tail', () {
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]);
    final mp4 = Uint8List.fromList(List<int>.generate(80, (index) => index));
    final packed = LivePhoto.pack(jpeg: jpeg, mp4: mp4);
    expect(LivePhoto.extractVideo(packed), mp4);
  });

  test('ffmpeg trims a clip and resizes a picture', () async {
    final dir = Directory.systemTemp.createTempSync('qlrender');
    addTearDown(() => dir.deleteSync(recursive: true));
    final video = '${dir.path}/src.mp4';
    final image = '${dir.path}/src.jpg';
    final cut = '${dir.path}/cut.mp4';
    final resized = '${dir.path}/out.jpg';
    await _ffmpeg([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'testsrc=duration=4:size=320x240:rate=30',
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=4',
      '-shortest',
      video,
    ]);
    await _ffmpeg([
      '-y',
      '-f',
      'lavfi',
      '-i',
      'color=c=red:s=200x100:d=0.1',
      '-frames:v',
      '1',
      image,
    ]);
    final session = EditorSession();
    final probe = MediaProbe();
    final videoAsset = await probe.inspect(video, id: 'v');
    final imageAsset = await probe.inspect(image, id: 'p');
    session.execute(ImportAsset(videoAsset));
    session.execute(ImportAsset(imageAsset));
    expect(videoAsset.type, AssetType.video);
    expect(imageAsset.type, AssetType.image);
    session.execute(
      AddClip(
        clipId: 'c1',
        trackId: 'track-video',
        assetId: 'v',
        sourceIn: 1,
        sourceOut: 3,
        timelineStart: 0,
      ),
    );
    await exportProject(
      ExportRequest(project: session.project, outputPath: cut),
      ProcessFfmpegRunner(),
    );
    final cutInfo = await probe.inspect(cut, id: 'cut');
    expect(cutInfo.duration!, closeTo(2, 0.2));
    session.execute(ResizeImage(assetId: 'p', width: 80, height: 40));
    await exportProject(
      ExportRequest(
        project: session.project,
        outputPath: resized,
        kind: ExportKind.image,
        imageAssetId: 'p',
      ),
      ProcessFfmpegRunner(),
    );
    final resizedInfo = await probe.inspect(resized, id: 'r');
    expect(resizedInfo.width, 80);
    expect(resizedInfo.height, 40);
  });
}

Future<void> _ffmpeg(List<String> args) async {
  final result = await Process.run('ffmpeg', args);
  expect(result.exitCode, 0, reason: result.stderr.toString());
}

EditorSession _session() {
  final session = EditorSession();
  session.execute(
    ImportAsset(
      Asset(
        id: 'a1',
        path: 'clip.mp4',
        type: AssetType.video,
        duration: 4,
        width: 320,
        height: 240,
        hasAudio: true,
      ),
    ),
  );
  session.execute(
    ImportAsset(
      Asset(
        id: 'still',
        path: 'still.jpg',
        type: AssetType.image,
        width: 200,
        height: 100,
      ),
    ),
  );
  return session;
}
