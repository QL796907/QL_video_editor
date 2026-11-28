import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'src/editor_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const QingJianApp());
}

class QingJianApp extends StatelessWidget {
  const QingJianApp({super.key, this.enablePreview = true});

  final bool enablePreview;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '轻剪',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2F6FED)),
        useMaterial3: true,
      ),
      home: EditorPage(enablePreview: enablePreview),
    );
  }
}
