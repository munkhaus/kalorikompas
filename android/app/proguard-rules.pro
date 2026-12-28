# Keep ONNX Runtime Java/JNI classes intact for libonnxruntime4j_jni.so (FindClass/GetMethodID).
# Without these rules, R8 renames TensorInfo, OnnxJavaType, OrtException, and OrtSession$Result
# in release builds, causing immediate native JNI crashes when running MobileCLIP inference.
-keep class ai.onnxruntime.** { *; }
-keep class com.masicai.flutteronnxruntime.** { *; }
-keep class com.google.mlkit.** { *; }
-dontwarn ai.onnxruntime.**
-dontwarn com.google.mlkit.**
