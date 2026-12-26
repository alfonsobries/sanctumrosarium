# The widget draws through WorkManager, which creates these by name. Without their constructors
# the app stops at launch or the widget never leaves its loading state.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-keep class * extends androidx.work.InputMerger { <init>(); }
-keep class * extends androidx.work.ListenableWorker {
    <init>(android.content.Context, androidx.work.WorkerParameters);
}
