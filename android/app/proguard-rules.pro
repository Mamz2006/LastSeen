# Abaikan aksara opsional OCR yang tidak dipakai
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Pertahankan kelas ML Kit & ComponentRegistrar agar tidak dihapus R8
-keep class com.google.mlkit.** { *; }
-keep class com.google_mlkit_translation.** { *; }
-keep class com.google_mlkit_text_recognition.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class * implements com.google.firebase.components.ComponentRegistrar { *; }