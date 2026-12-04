package la.ldb.atm_stock_app

import android.os.Build
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "la.ldb/p10printer")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isP10" -> result.success(
                        Build.MANUFACTURER.equals("Kozen", ignoreCase = true))
                    "printImage" -> {
                        val bytes = call.argument<ByteArray>("png")
                        if (bytes == null) result.error("ARG", "png is null", null)
                        else Thread {
                            val r = try { P10Printer.printImage(this, bytes) }
                                    catch (e: Throwable) { "error: $e" }
                            runOnUiThread { result.success(r) }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
