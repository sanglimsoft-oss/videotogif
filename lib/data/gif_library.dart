import 'dart:convert';
import 'dart:io';

/// One finished GIF.
class GifRecord {
  const GifRecord({
    required this.name,
    required this.created,
    required this.width,
    required this.height,
    required this.bytes,
  });

  factory GifRecord.fromJson(Map<String, Object?> json) => GifRecord(
    name: json['name']! as String,
    created: DateTime.fromMillisecondsSinceEpoch(json['created']! as int),
    width: json['width']! as int,
    height: json['height']! as int,
    bytes: json['bytes']! as int,
  );

  /// File name inside the library folder.
  final String name;
  final DateTime created;
  final int width;
  final int height;
  final int bytes;

  Map<String, Object?> toJson() => {
    'name': name,
    'created': created.millisecondsSinceEpoch,
    'width': width,
    'height': height,
    'bytes': bytes,
  };
}

/// Result files plus `gifs.json`, newest first.
class GifLibrary {
  GifLibrary(this.directory);

  final Directory directory;

  File get _index => File('${directory.path}/gifs.json');

  File file(GifRecord record) => File('${directory.path}/${record.name}');

  /// A path for a new result.
  String newPath() {
    directory.createSync(recursive: true);
    return '${directory.path}/gif_${DateTime.now().millisecondsSinceEpoch}.gif';
  }

  /// Entries whose file still exists. A damaged index is rebuilt from the
  /// finished GIF files, and a damaged entry is skipped.
  List<GifRecord> load() {
    if (!_index.existsSync()) return [];
    final List<Object?> list;
    try {
      list = jsonDecode(_index.readAsStringSync()) as List<Object?>;
    } on Object {
      return _scan();
    }
    final records = <GifRecord>[];
    for (final item in list) {
      try {
        final record = GifRecord.fromJson(item! as Map<String, Object?>);
        if (file(record).existsSync()) records.add(record);
      } on Object {
        // Skip this entry only.
      }
    }
    return records;
  }

  /// Records read from the GIF files themselves, newest first.
  List<GifRecord> _scan() {
    final records = <GifRecord>[];
    for (final entry in directory.listSync().whereType<File>()) {
      if (!entry.path.endsWith('.gif')) continue;
      try {
        final input = entry.openSync();
        try {
          final length = input.lengthSync();
          if (length < 14) continue;
          final head = input.readSync(10);
          input.setPositionSync(length - 1);
          // A file cut off while being written has no trailer.
          if (String.fromCharCodes(head, 0, 3) != 'GIF' ||
              input.readByteSync() != 0x3b) {
            continue;
          }
          records.add(
            GifRecord(
              name: entry.uri.pathSegments.last,
              created: entry.lastModifiedSync(),
              width: head[6] | head[7] << 8,
              height: head[8] | head[9] << 8,
              bytes: length,
            ),
          );
        } finally {
          input.closeSync();
        }
      } on FileSystemException {
        // An unreadable file is left out.
      }
    }
    return records..sort((a, b) => b.created.compareTo(a.created));
  }

  void _save(List<GifRecord> records) {
    directory.createSync(recursive: true);
    final temp = File('${_index.path}.tmp')
      ..writeAsStringSync(jsonEncode([for (final r in records) r.toJson()]));
    temp.renameSync(_index.path);
  }

  void add(GifRecord record) => _save([record, ...load()]);

  void remove(GifRecord record) {
    final rest = load().where((r) => r.name != record.name).toList();
    final target = file(record);
    if (target.existsSync()) target.deleteSync();
    _save(rest);
  }
}
