# Keep rules for the release build (R8 on).
# WorkManager (pulled in by the ads SDK) creates its Room database by name at
# start-up; R8 once removed it and the app crashed on launch (D-053).
-keep class * extends androidx.room.RoomDatabase { *; }
-keep class androidx.work.impl.WorkDatabase { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-keep class androidx.work.impl.** { *; }
-keep class androidx.startup.** { *; }
-keep class * extends androidx.startup.Initializer
-dontwarn com.google.android.play.core.**
