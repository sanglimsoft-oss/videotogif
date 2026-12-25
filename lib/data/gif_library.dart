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

  /// Entries whose file still exists. A damaged index reads as empty.
  List<GifRecord> load() {
    if (!_index.existsSync()) return [];
    try {
      final list = jsonDecode(_index.readAsStringSync()) as List<Object?>;
      return [
        for (final item in list)
          GifRecord.fromJson(item! as Map<String, Object?>),
      ].where((r) => file(r).existsSync()).toList();
    } on Object {
      return [];
    }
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
