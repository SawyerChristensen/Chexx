# What R8 must keep in a release build of Hex Chess, beyond what each library asks for itself
# (OkHttp, kotlinx.serialization, Play Games and Compose ship their own rules).

# The server's and the save files' JSON: a class's serializer is found through its companion.
-keepattributes *Annotation*, InnerClasses, Signature
-keepclassmembers @kotlinx.serialization.Serializable class com.owlorchard.hexchess.** {
    *** Companion;
    kotlinx.serialization.KSerializer serializer(...);
}
-keepclasseswithmembers class com.owlorchard.hexchess.** {
    kotlinx.serialization.KSerializer serializer(...);
}

# A crash report's lines should name the app's own files.
-keepattributes SourceFile, LineNumberTable
-renamesourcefileattribute SourceFile

# An annotation Play's in-app review library names and no library ships: nothing calls it.
-dontwarn com.google.android.gms.common.annotation.NoNullnessRewrite
