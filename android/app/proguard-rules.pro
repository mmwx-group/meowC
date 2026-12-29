
-keep class com.appshub.bettbox.models.**{ *; }

# app_links 6.4.1 logs incoming intents, including subscription and login credentials.
-assumenosideeffects class android.util.Log {
    public static int d(java.lang.String, java.lang.String);
}
