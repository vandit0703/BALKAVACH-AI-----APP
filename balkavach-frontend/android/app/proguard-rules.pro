# Keep BALKAVACH native channels and speech/TTS plugins intact under R8 release shrinking.
-keep class com.balkavach.balkavach_app.** { *; }
-keep class com.csdcorp.speech_to_text.** { *; }
-keepclassmembers enum com.csdcorp.speech_to_text.** { *; }
-keepclassmembers class * implements android.speech.RecognitionListener { *; }
-keepclassmembers class * implements android.speech.RecognitionSupportCallback { *; }
-keepclassmembers class * extends android.content.BroadcastReceiver { *; }
-keep class com.eyeblood.flutter_tts.** { *; }
-keep class com.turingtechnologies.** { *; }
