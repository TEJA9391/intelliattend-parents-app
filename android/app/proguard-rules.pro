# Retain generic signatures (required for Gson and TypeToken)
-keepattributes Signature
-keepattributes InnerClasses
-keepattributes *Annotation*

# Retain TypeToken and its subclasses
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken

# Optional: General Gson rules often recommended for this plugin
-dontwarn sun.misc.**
-keep class com.dexterous.** { *; }

# Firebase / Play Services (keep public API surface; consumer rules also provided by SDK)
-keep class com.google.firebase.** { public *; }
-keep class com.google.android.gms.** { public *; }
-dontwarn com.google.firebase.**
-dontwarn com.google.android.gms.**