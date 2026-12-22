import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

class PickedFileData {
  const PickedFileData({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Cross-platform file picker and saver built solely on `file_selector`.
class FileIoService {
  const FileIoService();

  Future<PickedFileData?> pickJsonFile() async {
    const jsonType = XTypeGroup(label: 'JSON', extensions: ['json']);
    final picked = await openFile(
      acceptedTypeGroups: const [jsonType],
      confirmButtonText: '导入',
    );
    if (picked == null) return null;
    final bytes = await picked.readAsBytes();
    return PickedFileData(name: picked.name, bytes: bytes);
  }

  /// Prompts the user to save [bytes] (or triggers browser download on Web).
  ///
  /// Returns the selected destination path, or `null` if the user cancelled.
  Future<String?> saveFileBytes({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String typeLabel = 'JSON',
    List<String> extensions = const ['json'],
  }) async {
    final location = await getSaveLocation(
      suggestedName: fileName,
      acceptedTypeGroups: [XTypeGroup(label: typeLabel, extensions: extensions)],
    );
    if (location == null) return null;
    final file = XFile.fromData(bytes, mimeType: mimeType, name: fileName);
    await file.saveTo(location.path);
    return location.path;
  }
}
