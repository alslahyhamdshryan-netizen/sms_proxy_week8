package com.sms_proxy.sms_proxy_app

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.telephony.SmsManager
import android.telephony.TelephonyManager
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

class MainActivity : FlutterActivity() {

    companion object {
        const val CHANNEL = "com.sms_proxy/sms"
        private const val ACTION_SMS_SENT_PREFIX = "com.sms_proxy.SMS_SENT_"
        private const val SEND_TIMEOUT_MS = 25_000L
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "sendSms" -> {
                        val to = call.argument<String>("to")
                        val body = call.argument<String>("body")
                        val messageId = call.argument<String>("messageId") ?: System.currentTimeMillis().toString()

                        if (to.isNullOrBlank() || body.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "Recipient phone number and message body are required.", null)
                            return@setMethodCallHandler
                        }
                        if (!hasSendSmsPermission()) {
                            result.error("PERMISSION_DENIED", "SEND_SMS permission is not granted.", null)
                            return@setMethodCallHandler
                        }
                        sendSmsViaManager(to, body, messageId, result)
                    }

                    "hasSmsPermission" -> {
                        result.success(hasSendSmsPermission())
                    }

                    "getSimInfo" -> {
                        val telephony = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
                        val operator = telephony?.networkOperatorName?.takeIf { it.isNotBlank() }
                            ?: telephony?.simOperatorName?.takeIf { it.isNotBlank() }
                            ?: "Unknown Carrier"
                        result.success(
                            mapOf(
                                "operator" to operator,
                                "simState" to (telephony?.simState ?: TelephonyManager.SIM_STATE_UNKNOWN),
                            )
                        )
                    }

                    "startForegroundService" -> {
                        val title = call.argument<String>("title") ?: "SMS Proxy Gateway"
                        val text = call.argument<String>("text") ?: "مراقبة طابور الرسائل نشطة..."
                        SmsGatewayService.start(this, title, text)
                        result.success(true)
                    }

                    "updateForegroundNotification" -> {
                        val title = call.argument<String>("title") ?: "SMS Proxy Gateway"
                        val text = call.argument<String>("text") ?: "نشط"
                        SmsGatewayService.start(this, title, text)
                        result.success(true)
                    }

                    "stopForegroundService" -> {
                        SmsGatewayService.stop(this)
                        result.success(true)
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun hasSendSmsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.SEND_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun resolveSmsManager(): SmsManager {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(SmsManager::class.java)
        } else {
            @Suppress("DEPRECATION")
            SmsManager.getDefault()
        }
    }

    private fun sendSmsViaManager(
        to: String,
        body: String,
        messageId: String,
        result: MethodChannel.Result
    ) {
        try {
            val smsManager = resolveSmsManager()
            val parts = smsManager.divideMessage(body)
            val totalParts = parts.size.coerceAtLeast(1)
            val action = "$ACTION_SMS_SENT_PREFIX$messageId"

            val completed = AtomicBoolean(false)
            val sentCount = AtomicInteger(0)
            var firstFailureCode: Int? = null
            val handler = Handler(Looper.getMainLooper())

            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    if (completed.get()) return
                    if (resultCode != Activity.RESULT_OK && firstFailureCode == null) {
                        firstFailureCode = resultCode
                    }
                    if (sentCount.incrementAndGet() >= totalParts) {
                        if (completed.compareAndSet(false, true)) {
                            handler.removeCallbacksAndMessages(action)
                            safeUnregister(this)
                            if (firstFailureCode == null) {
                                result.success(
                                    mapOf(
                                        "success" to true,
                                        "messageId" to messageId,
                                        "parts" to totalParts,
                                        "status" to "sent",
                                    )
                                )
                            } else {
                                result.error(
                                    "SMS_SEND_FAILED",
                                    smsErrorCodeToMessage(firstFailureCode!!),
                                    mapOf("code" to firstFailureCode, "parts" to totalParts)
                                )
                            }
                        }
                    }
                }
            }

            val filter = IntentFilter(action)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(receiver, filter)
            }

            // Timeout guard so Dart Future never hangs indefinitely on emulator/no-SIM
            handler.postAtTime(
                {
                    if (completed.compareAndSet(false, true)) {
                        safeUnregister(receiver)
                        result.error(
                            "SMS_TIMEOUT",
                            "Timed out waiting for carrier SENT confirmation after ${SEND_TIMEOUT_MS / 1000}s.",
                            mapOf("messageId" to messageId, "parts" to totalParts)
                        )
                    }
                },
                action,
                android.os.SystemClock.uptimeMillis() + SEND_TIMEOUT_MS
            )

            val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }

            if (totalParts == 1) {
                val sentIntent = PendingIntent.getBroadcast(
                    this,
                    messageId.hashCode(),
                    Intent(action).setPackage(packageName),
                    pendingFlags
                )
                smsManager.sendTextMessage(to, null, body, sentIntent, null)
            } else {
                val sentIntents = ArrayList<PendingIntent>(totalParts)
                for (i in 0 until totalParts) {
                    sentIntents.add(
                        PendingIntent.getBroadcast(
                            this,
                            messageId.hashCode() + i,
                            Intent(action).setPackage(packageName),
                            pendingFlags
                        )
                    )
                }
                smsManager.sendMultipartTextMessage(to, null, parts, sentIntents, null)
            }
        } catch (e: SecurityException) {
            result.error("SECURITY_EXCEPTION", e.localizedMessage ?: "Missing SMS permission", null)
        } catch (e: Exception) {
            result.error("SMS_EXCEPTION", e.localizedMessage ?: "Unexpected SmsManager error", null)
        }
    }

    private fun safeUnregister(receiver: BroadcastReceiver) {
        try {
            unregisterReceiver(receiver)
        } catch (_: IllegalArgumentException) {
            // Already unregistered
        }
    }

    private fun smsErrorCodeToMessage(code: Int): String = when (code) {
        SmsManager.RESULT_ERROR_GENERIC_FAILURE -> "Generic failure (check SIM balance/number format)"
        SmsManager.RESULT_ERROR_NO_SERVICE -> "No cellular service available"
        SmsManager.RESULT_ERROR_NULL_PDU -> "Null PDU provided"
        SmsManager.RESULT_ERROR_RADIO_OFF -> "Radio is turned off (Airplane mode?)"
        SmsManager.RESULT_ERROR_LIMIT_EXCEEDED -> "SMS rate limit exceeded by OS"
        SmsManager.RESULT_ERROR_SHORT_CODE_NOT_ALLOWED -> "Short code SMS not allowed"
        SmsManager.RESULT_ERROR_SHORT_CODE_NEVER_ALLOWED -> "Short code SMS permanently blocked"
        else -> "SmsManager failed with result code: $code"
    }
}
