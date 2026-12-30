-dontwarn com.google.errorprone.annotations.**
-dontnote com.google.errorprone.annotations.**

# Used from native code by name.
-keep class com.artifex.mupdf.fitz.** { *; }
-keep class com.googlecode.** { *; }

# ONNX Runtime's Java bridge resolves classes and members through JNI.
-keep class ai.onnxruntime.** { *; }
