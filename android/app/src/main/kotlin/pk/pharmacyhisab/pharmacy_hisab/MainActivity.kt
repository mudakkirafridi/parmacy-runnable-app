package pk.pharmacyhisab.pharmacy_hisab
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import android.content.ContentValues
import android.os.Build
import android.provider.MediaStore
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pharmacy/history").setMethodCallHandler { call, result ->
            if (call.method != "save" || Build.VERSION.SDK_INT < 29) {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val name = call.argument<String>("name")!!
            val bytes = call.argument<ByteArray>("bytes")!!
            Thread {
                try {
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                        put(MediaStore.MediaColumns.MIME_TYPE, if (name.endsWith(".pdf")) "application/pdf" else "image/png")
                        put(MediaStore.MediaColumns.RELATIVE_PATH, "Download/Sher Pharmacy")
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    val uri = checkNotNull(contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values))
                    try {
                        checkNotNull(contentResolver.openOutputStream(uri)).use { it.write(bytes) }
                        values.clear()
                        values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                        check(contentResolver.update(uri, values, null, null) == 1)
                    } catch (error: Exception) {
                        contentResolver.delete(uri, null, null)
                        throw error
                    }
                    result.success(null)
                } catch (error: Exception) {
                    result.error("save", error.message, null)
                }
            }.start()
        }
        flutterEngine.platformViewsController.registry.registerViewFactory("pharmacy/credential", CredentialFactory(flutterEngine.dartExecutor.binaryMessenger))
    }
}
