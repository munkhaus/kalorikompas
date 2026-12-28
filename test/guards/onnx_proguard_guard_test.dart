import 'dart:io';

import 'package:test/test.dart';

void main() {
  test('Android release build keeps ONNX Runtime JNI classes from R8 obfuscation', () {
    final proguard = File('android/app/proguard-rules.pro');
    expect(proguard.existsSync(), isTrue, reason: 'android/app/proguard-rules.pro must exist');
    final rules = proguard.readAsStringSync();
    expect(rules, contains('-keep class ai.onnxruntime.** { *; }'));
    expect(rules, contains('-keep class com.masicai.flutteronnxruntime.** { *; }'));
    expect(rules, contains('-keep class com.google.mlkit.** { *; }'));

    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('proguard-rules.pro'));
  });
}
