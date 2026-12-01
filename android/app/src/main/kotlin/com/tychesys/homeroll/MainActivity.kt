package com.tychesys.homeroll

import android.content.Intent
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// FragmentActivity is needed by the fingerprint / screen-lock prompt
// (local_auth) used for the app lock.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "homeroll/settings")
            .setMethodCallHandler { call, result ->
                if (call.method != "notifications") return@setMethodCallHandler result.notImplemented()
                val intent = if (android.os.Build.VERSION.SDK_INT >= 26) {
                    Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, packageName)
                } else {
                    Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        android.net.Uri.parse("package:" + packageName))
                }
                startActivity(intent)
                result.success(null)
            }
        // With the app lock on: blank in "recent apps", no screenshots.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "homeroll/secure")
            .setMethodCallHandler { call, result ->
                if (call.method != "setSecure") return@setMethodCallHandler result.notImplemented()
                if (call.arguments == true) {
                    window.setFlags(WindowManager.LayoutParams.FLAG_SECURE,
                        WindowManager.LayoutParams.FLAG_SECURE)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                result.success(true)
            }
        // Opens WhatsApp on one person's chat with a picture and caption
        // ready to send (bill, receipt, grocery list).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ghar_hisab/whatsapp")
            .setMethodCallHandler { call, result ->
                if (call.method != "sendImage") return@setMethodCallHandler result.notImplemented()
                val path = call.argument<String>("path")!!
                val number = call.argument<String>("number")!!
                val text = call.argument<String>("text") ?: ""
                val uri = FileProvider.getUriForFile(
                    this, "$packageName.cards", File(path))
                for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b")) {
                    val i = Intent(Intent.ACTION_SEND).apply {
                        type = "image/png"
                        setPackage(pkg)
                        putExtra(Intent.EXTRA_STREAM, uri)
                        putExtra(Intent.EXTRA_TEXT, text)
                        putExtra("jid", "$number@s.whatsapp.net")
                        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    if (i.resolveActivity(packageManager) != null) {
                        startActivity(i)
                        return@setMethodCallHandler result.success(true)
                    }
                }
                result.success(false)
            }
    }
}
