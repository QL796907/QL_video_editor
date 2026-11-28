import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'project.dart';

/// Android motion photo (JPEG with an MP4 appended) and iPhone still+video pairs.
class LivePhoto {
  static final _offsetQuoted = RegExp(
    r'MicroVideoOffset="(\d+)"',
    caseSensitive: false,
  );
  static final _offsetTag = RegExp(
    r'MicroVideoOffset>(\d+)<',
    caseSensitive: false,
  );
  static final _itemLength = RegExp(
    r'Semantic="MotionPhoto"[^>]*Length="(\d+)"',
    caseSensitive: false,
  );
  static final _itemLengthAlt = RegExp(
    r'Length="(\d+)"[^>]*Semantic="MotionPhoto"',
    caseSensitive: false,
  );

  /// Bytes of the embedded video, counted from the end of the file.
  static int? embeddedVideoLength(Uint8List bytes) {
    final header = bytes.length > 2000000 ? bytes.sublist(0, 2000000) : bytes;
    final text = String.fromCharCodes(header);
    for (final pattern in [_offsetQuoted, _offsetTag, _itemLength, _itemLengthAlt]) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        final length = int.tryParse(match.group(1)!);
        if (length != null && length > 32 && length < bytes.length) {
          return length;
        }
      }
    }
    return null;
  }

  static Uint8List? extractVideo(Uint8List bytes) {
    final length = embeddedVideoLength(bytes);
    if (length == null) {
      return null;
    }
    return Uint8List.sublistView(bytes, bytes.length - length);
  }

  static Future<File> extractVideoFile(String stillPath, String outputPath) async {
    final bytes = await File(stillPath).readAsBytes();
    final video = extractVideo(bytes);
    if (video == null) {
      throw EditException('这张图里没有嵌着的实况视频。');
    }
    final file = File(outputPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(video, flush: true);
    return file;
  }

  /// JPEG still plus MP4, written as an Android motion photo.
  static Uint8List pack({
    required Uint8List jpeg,
    required Uint8List mp4,
    int presentationTimestampUs = 0,
  }) {
    if (jpeg.length < 2 || jpeg[0] != 0xFF || jpeg[1] != 0xD8) {
      throw EditException('封面需要是 JPEG。');
    }
    final xml = _xmp(mp4.length, presentationTimestampUs);
    final packet = _app1(xml);
    final builder = BytesBuilder(copy: false);
    builder.add(jpeg.sublist(0, 2));
    builder.add(packet);
    builder.add(jpeg.sublist(2));
    builder.add(mp4);
    return builder.toBytes();
  }

  static Future<File> packFile({
    required String jpegPath,
    required String videoPath,
    required String outputPath,
    int presentationTimestampUs = 0,
  }) async {
    final jpeg = await File(jpegPath).readAsBytes();
    final mp4 = await File(videoPath).readAsBytes();
    final packed = pack(
      jpeg: jpeg,
      mp4: mp4,
      presentationTimestampUs: presentationTimestampUs,
    );
    final file = File(outputPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(packed, flush: true);
    return file;
  }

  /// iPhone live photos keep the still and the video side by side.
  static String? findCompanionVideo(String stillPath) {
    return _sibling(stillPath, const ['.mov', '.MOV', '.mp4', '.MP4']);
  }

  static String? findCompanionStill(String videoPath) {
    return _sibling(videoPath, const [
      '.heic',
      '.HEIC',
      '.jpg',
      '.JPG',
      '.jpeg',
      '.JPEG',
    ]);
  }

  static String? _sibling(String path, List<String> extensions) {
    final file = File(path);
    final dot = file.uri.pathSegments.last.lastIndexOf('.');
    final name = dot < 0
        ? file.uri.pathSegments.last
        : file.uri.pathSegments.last.substring(0, dot);
    for (final extension in extensions) {
      final candidate = File('${file.parent.path}/$name$extension');
      if (candidate.existsSync() && candidate.path != file.path) {
        return candidate.path;
      }
    }
    return null;
  }

  static String _xmp(int videoLength, int presentationUs) {
    return '''
<x:xmpmeta xmlns:x="adobe:ns:meta/">
 <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">
  <rdf:Description
    xmlns:GCamera="http://ns.google.com/photos/1.0/camera/"
    xmlns:Container="http://ns.google.com/photos/1.0/container/"
    xmlns:Item="http://ns.google.com/photos/1.0/container/item/"
    GCamera:MotionPhoto="1"
    GCamera:MicroVideo="1"
    GCamera:MicroVideoVersion="1"
    GCamera:MicroVideoOffset="$videoLength"
    GCamera:MicroVideoPresentationTimestampUs="$presentationUs">
   <Container:Directory>
    <rdf:Seq>
     <rdf:li Item:Semantic="Primary" Item:Mime="image/jpeg"/>
     <rdf:li Item:Semantic="MotionPhoto" Item:Mime="video/mp4" Item:Length="$videoLength"/>
    </rdf:Seq>
   </Container:Directory>
  </rdf:Description>
 </rdf:RDF>
</x:xmpmeta>
''';
  }

  static Uint8List _app1(String xml) {
    const header = 'http://ns.adobe.com/xap/1.0/\x00';
    final xmlBytes = utf8Bytes(xml.trim());
    final payload = utf8Bytes(header).length + xmlBytes.length;
    final length = payload + 2;
    if (length > 65535) {
      throw EditException('实况照片的描述信息太长了。');
    }
    final out = BytesBuilder(copy: false);
    out.add([0xFF, 0xE1, (length >> 8) & 0xFF, length & 0xFF]);
    out.add(utf8Bytes(header));
    out.add(xmlBytes);
    return out.toBytes();
  }

  static Uint8List utf8Bytes(String value) => Uint8List.fromList(utf8.encode(value));
}
