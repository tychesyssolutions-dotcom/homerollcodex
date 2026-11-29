import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// One folder for everything handed to other apps (card pictures, backup
/// files). It is emptied before each new file, so nothing piles up, and the
/// app's file-sharing setting covers only this folder.
Future<Directory> shareDir() async {
  final d = Directory('${(await getTemporaryDirectory()).path}/cards');
  if (await d.exists()) {
    for (final f in d.listSync()) {
      try {
        // Keep files from the last minute: a share may still be reading one.
        if (DateTime.now().difference(f.statSync().modified).inMinutes >= 1) {
          f.deleteSync(recursive: true);
        }
      } catch (_) {}
    }
  } else {
    await d.create(recursive: true);
  }
  return d;
}
