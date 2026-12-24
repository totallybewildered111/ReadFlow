package dev.readflow.readflow

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.*
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import javax.net.ssl.HttpsURLConnection

@Suppress("DEPRECATION")
class MainActivity : FlutterActivity() {
    private val executor = Executors.newSingleThreadExecutor()
    private val apk get() = File(cacheDir, "updates/ReadFlow.apk")
    private val installed get() = packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "readflow/update").setMethodCallHandler { call, result ->
            when (call.method) {
                "version" -> result.success(installed.versionCode)
                "apply" -> executor.execute {
                    try {
                        val from = installed.versionCode
                        val to = call.argument<Int>("to")!!
                        val size = call.argument<Int>("bytes")!!
                        val hash = call.argument<String>("sha256")!!
                        require(to > from && size in 1..100000000)
                        if (!apk.exists() || digest(apk) != hash) {
                            patch(from, to, size, call.argument<String>("base")!!)
                        }
                        require(digest(apk) == hash)
                        val target = packageManager.getPackageArchiveInfo(apk.path, PackageManager.GET_SIGNATURES)!!
                        require(target.packageName == packageName && target.versionCode == to)
                        require(!target.signatures.isNullOrEmpty() && target.signatures.contentEquals(installed.signatures))
                        runOnUiThread {
                            try {
                                if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
                                    startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                                    result.success(false)
                                } else {
                                    val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
                                    startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri,"application/vnd.android.package-archive")
                                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                                    result.success(true)
                                }
                            } catch (e: Exception) { result.error("installer", null, null) }
                        }
                    } catch (e: Exception) {
                        apk.delete()
                        runOnUiThread { result.error("patch", null, null) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun digest(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(65536)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                md.update(buffer, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    private fun patch(from: Int, to: Int, size: Int, base: String) {
        val original = File(applicationInfo.sourceDir)
        require(digest(original) == base)
        val url = URL("https://raw.githubusercontent.com/totallybewildered111/ReadFlow/main/updates/$from-$to.bin")
        val cn = url.openConnection() as HttpsURLConnection
        cn.connectTimeout = 15000
        cn.readTimeout = 60000
        cn.instanceFollowRedirects = false
        try {
            require(cn.responseCode == 200)
            apk.parentFile!!.mkdirs()
            DataInputStream(cn.inputStream.buffered()).use { delta ->
                RandomAccessFile(original, "r").use { old ->
                    apk.outputStream().buffered().use { out ->
                        val buf = ByteArray(65536)
                        var used = 4L
                        var written = 0L
                        val count = delta.readInt()
                        require(count in 1..50000)
                        repeat(count) {
                            val offset = delta.readInt()
                            var length = delta.readInt()
                            used += 8L + if (offset == -1) length.toLong() else 0L
                            written += length
                            require(offset >= -1 && length > 0 && used <= size && written <= 250000000)
                            if (offset >= 0) old.seek(offset.toLong())
                            while (length > 0) {
                                val n = minOf(length, buf.size)
                                if (offset == -1) delta.readFully(buf, 0, n) else old.readFully(buf, 0, n)
                                out.write(buf, 0, n)
                                length -= n
                            }
                        }
                        require(used == size.toLong() && delta.read() == -1)
                    }
                }
            }
        } finally { cn.disconnect() }
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }
}
