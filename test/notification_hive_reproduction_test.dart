import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';

void main() {
  late Directory directory;
  late Box box;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();

    directory = await Directory.systemTemp.createTemp(
      'notification_hive_reproduction_',
    );

    Hive.init(directory.path);
    box = await Hive.openBox('notification_settings');
  });

  tearDownAll(() async {
    await Hive.close();

    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  });

  test('first write', () async {
  

    await box.put('test', {'enabled': true});

    
  });

  test('second write', () async {
    

    await box.put('test', {'enabled': false});

    
  });

  test('third write', () async {
    

    await box.put('test', {'enabled': true});

    
  });
}
