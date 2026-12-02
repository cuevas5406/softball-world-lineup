# WorkManager opens this Room database from AndroidX Startup before Dart runs.
# Room locates the generated implementation by name and calls its constructor.
-keep class androidx.work.impl.WorkDatabase { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
