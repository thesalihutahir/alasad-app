# Admin app live streaming (RootEncoder): keep the library whole; it is small and some of it
# is reached by reflection (codec and socket classes). Harmless for the public app, which
# does not include it.
-keep class com.pedro.** { *; }
-dontwarn com.pedro.**
-dontwarn org.bouncycastle.**
-dontwarn org.conscrypt.**
-dontwarn org.openjsse.**
-dontwarn io.ktor.**
-dontwarn org.slf4j.**
