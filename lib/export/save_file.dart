import 'dart:typed_data';

import 'save_file_io.dart' if (dart.library.js_interop) 'save_file_web.dart'
    as impl;

/// Saves [bytes] as [fileName]: a download in the browser, the share sheet
/// (save to Files, WhatsApp, email, …) on phones.
Future<void> saveFile(Uint8List bytes,
        {required String fileName, required String mimeType}) =>
    impl.saveFile(bytes, fileName: fileName, mimeType: mimeType);

const xlsxMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
const pdfMime = 'application/pdf';
