package de.retropeter.codexculinarium

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Geteilte Links und Rezepttexte nimmt das Teilen-Fenster (ShareActivity) an und legt sie in die
/// Warteliste; die App holt sie hier ab („pending“), beim Start und bei jedem Zurückwechseln.
class MainActivity : FlutterActivity() {
    private var ocr: Ocr? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ocr = Ocr(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "culinarium/share").setMethodCallHandler { call, result ->
            if (call.method == "pending") {
                result.success(ShareActivity.take(applicationContext))
            } else {
                result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        ocr?.close()
        ocr = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
