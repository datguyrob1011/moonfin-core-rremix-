package org.moonfin.androidtv

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hands an update APK that Dart downloaded to Android's package installer, for
 * builds that update from a private feed (UPDATE_FEED_URL). A TV has no
 * browser to open the APK link, so the app has to install it itself.
 */
class ApkInstallHelper(private val activity: Activity) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "com.moonfin/apk_install"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // Android 8+ asks the user once to let this app install others.
            "canInstall" -> result.success(
                Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                    activity.packageManager.canRequestPackageInstalls(),
            )
            "openInstallSettings" -> {
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    result.success(false)
                    return
                }
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${activity.packageName}"),
                )
                result.success(start(intent))
            }
            "install" -> {
                val path = call.argument<String>("path")
                val file = path?.let(::File)
                if (file == null || !file.isFile) {
                    result.error("missing_file", "No APK at $path", null)
                    return
                }
                val uri = FileProvider.getUriForFile(
                    activity,
                    "${activity.packageName}.updates",
                    file,
                )
                val intent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                result.success(start(intent))
            }
            else -> result.notImplemented()
        }
    }

    private fun start(intent: Intent): Boolean = try {
        activity.startActivity(intent)
        true
    } catch (_: ActivityNotFoundException) {
        false
    }
}

/** Own subclass so it can't clash with a plugin's FileProvider entry. */
class UpdateFileProvider : FileProvider()
