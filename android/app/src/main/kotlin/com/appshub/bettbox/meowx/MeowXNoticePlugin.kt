package com.appshub.bettbox.meowx

import android.Manifest
import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import com.appshub.bettbox.R
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/**
 * MeowX：主控通知（入口切换、订阅更新等，规格 MeowX 仓库 Design/panel-notices.md）发成系统通知的通道「meowx/notice」，
 * 只挂在 App 界面的引擎上。文字、开关与节流都在 Dart（`lib/meowx/state/panel_notices.dart`），这里只管发与权限：
 * - `post`（id / title / body）：发到渠道「主控通知」（重要性：默认）；点通知只是打开 App。没有通知权限时回 false、静默丢弃。
 * - `requestPermission`：安卓 13+ 弹系统的通知权限框（已经有权限、系统更老、界面不在时什么都不做）。回「现在有没有权限」。
 */
class MeowXNoticePlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    companion object {
        private const val CHANNEL_ID = "meowx_panel_notices"
        private const val CHANNEL_NAME = "主控通知"

        // 权限请求码：与 AppPlugin 的几个错开，结果没人要（下次发通知时现查权限）
        private const val REQUEST_CODE = 0x4D58
    }

    private var context: Context? = null
    private var channel: MethodChannel? = null
    private var activity: WeakReference<Activity>? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "meowx/notice").also { it.setMethodCallHandler(this) }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        context = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = WeakReference(binding.activity)
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = WeakReference(binding.activity)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val ctx = context ?: return result.success(false)
        when (call.method) {
            "post" -> result.success(
                post(
                    ctx,
                    call.argument<Int>("id") ?: 0,
                    call.argument<String>("title").orEmpty(),
                    call.argument<String>("body").orEmpty(),
                ),
            )
            "requestPermission" -> result.success(requestPermission(ctx))
            else -> result.notImplemented()
        }
    }

    private fun granted(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    private fun requestPermission(ctx: Context): Boolean {
        if (granted(ctx)) return true
        activity?.get()?.let {
            runCatching { ActivityCompat.requestPermissions(it, arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_CODE) }
        }
        return false
    }

    private fun post(ctx: Context, id: Int, title: String, body: String): Boolean {
        if (title.isEmpty() || !granted(ctx)) return false
        val manager = ctx.getSystemService(NotificationManager::class.java) ?: return false
        if (!manager.areNotificationsEnabled()) return false
        // 同一个 ID 再建一次不动用户在系统设置里对这个渠道的改动
        manager.createNotificationChannel(NotificationChannel(CHANNEL_ID, CHANNEL_NAME, NotificationManager.IMPORTANCE_DEFAULT))
        val launch = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)
            ?.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        val open = launch?.let {
            PendingIntent.getActivity(ctx, 0, it, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        val notification = NotificationCompat.Builder(ctx, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setAutoCancel(true)
            .setContentIntent(open)
            .build()
        return runCatching { manager.notify(id, notification) }.isSuccess
    }
}
