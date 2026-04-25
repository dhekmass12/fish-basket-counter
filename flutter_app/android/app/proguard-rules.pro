# ── TensorFlow Lite ───────────────────────────────────────────────────────────
# tflite_flutter loads interpreter, delegates and related classes via JNI/
# reflection at runtime. R8 cannot see these references statically, so we
# must keep the entire org.tensorflow.lite namespace.
-keep class org.tensorflow.** { *; }
-keep interface org.tensorflow.** { *; }
-dontwarn org.tensorflow.**

# Keep GPU delegate factory and options explicitly (the class that triggers
# the "Missing class" error).
-keep class org.tensorflow.lite.gpu.GpuDelegateFactory { *; }
-keep class org.tensorflow.lite.gpu.GpuDelegateFactory$Options { *; }
-keep class org.tensorflow.lite.gpu.GpuDelegate { *; }

# ── Flutter ───────────────────────────────────────────────────────────────────
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-dontwarn io.flutter.**
