import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Куда складывается профиль.
///
/// 🔴 Один JSON-файл, а не SQLite с кодогенерацией. §3.2 ТЗ допускает
/// «файловое хранилище или эквивалент» наравне с Room/SQLite. Данных здесь —
/// один профиль, один питомец, пять недель и несколько десятков записей
/// журнала; типизированные запросы и миграции такому объёму не нужны, а
/// build_runner у людей, впервые видящих Dart, съедает день на «generated
/// code is out of date».
abstract interface class Storage {
  Future<Map<String, Object?>?> read(String key);
  Future<void> write(String key, Map<String, Object?> value);
  Future<void> delete(String key);
}

class FileStorage implements Storage {
  const FileStorage(this._dir);

  final Directory _dir;

  static Future<FileStorage> open() async {
    final Directory d = await getApplicationDocumentsDirectory();
    final Directory sub = Directory('${d.path}/finlit');
    if (!sub.existsSync()) sub.createSync(recursive: true);
    return FileStorage(sub);
  }

  File _file(String key) => File('${_dir.path}/$key.json');

  @override
  Future<Map<String, Object?>?> read(String key) async {
    final File f = _file(key);
    if (!f.existsSync()) return null;
    try {
      return (jsonDecode(await f.readAsString()) as Map<Object?, Object?>)
          .cast<String, Object?>();
    } on FormatException {
      // Битый файл не должен ронять запуск: §3.4 запрещает потерю прогресса,
      // но упавшее на старте приложение хуже, чем начатая заново игра.
      await f.delete();
      return null;
    }
  }

  @override
  Future<void> write(String key, Map<String, Object?> value) async {
    // Запись через временный файл: обрыв на середине не оставит
    // наполовину записанный профиль.
    final File tmp = File('${_file(key).path}.tmp');
    await tmp.writeAsString(jsonEncode(value), flush: true);
    await tmp.rename(_file(key).path);
  }

  @override
  Future<void> delete(String key) async {
    final File f = _file(key);
    if (f.existsSync()) await f.delete();
  }
}

/// Хранилище в памяти — для тестов и для предпросмотра экранов.
class MemoryStorage implements Storage {
  final Map<String, Map<String, Object?>> _data =
      <String, Map<String, Object?>>{};

  @override
  Future<Map<String, Object?>?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, Map<String, Object?> value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(String key) async => _data.remove(key);
}
