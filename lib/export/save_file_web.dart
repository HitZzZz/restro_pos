import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<void> saveFile(Uint8List bytes,
    {required String fileName, required String mimeType}) async {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mimeType));
  final url = web.URL.createObjectURL(blob);
  final link = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body!.append(link);
  link.click();
  link.remove();
  // Give the browser a moment to start the download before freeing it.
  Future<void>.delayed(
      const Duration(seconds: 5), () => web.URL.revokeObjectURL(url));
}
