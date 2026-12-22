# Room creates its databases by name; without this the widget's WorkManager stops the app at launch.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
