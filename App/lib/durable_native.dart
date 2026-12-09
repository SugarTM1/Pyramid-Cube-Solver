import 'dart:io';
import 'package:path_provider/path_provider.dart';

Future<File> dataFile() async =>
    File('${(await getApplicationSupportDirectory()).path}/pyramid-v1.json');
Future<String?> readDurable() async {
  final f = await dataFile();
  if (await f.exists()) return f.readAsString();
  final backup = File('${f.path}.bak');
  if (await backup.exists()) return backup.readAsString();
  return null;
}

Future<void> writeDurable(String value) async {
  final f = await dataFile();
  await f.parent.create(recursive: true);
  final temporary = File('${f.path}.pending');
  await temporary.writeAsString(value, flush: true);
  // Keep the prior complete snapshot for recovery, then replace on the same volume.
  if (await f.exists()) await f.copy('${f.path}.bak');
  await temporary.rename(f.path);
}

Future<void> purgeDurableHistory() async {
  final f = await dataFile();
  for (final suffix in ['.bak', '.pending']) {
    final old = File('${f.path}$suffix');
    if (await old.exists()) await old.delete();
  }
}
