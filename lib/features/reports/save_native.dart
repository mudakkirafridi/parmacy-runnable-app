import 'package:flutter/services.dart';

Future<String> saveFile(String name, Uint8List bytes) async {
  await const MethodChannel(
    'pharmacy/history',
  ).invokeMethod<void>('save', {'name': name, 'bytes': bytes});
  return 'Saved in Downloads / Sher Pharmacy';
}
