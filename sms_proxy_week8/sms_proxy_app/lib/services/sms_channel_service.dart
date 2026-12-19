import 'package:flutter/services.dart';

class SmsSendResult {
  final bool success;
  final String messageId;
  final int parts;
  final String? errorMessage;

  const SmsSendResult({
    required this.success,
    required this.messageId,
    this.parts = 1,
    this.errorMessage,
  });
}

/// جسر MethodChannel للتواصل المباشر مع SmsManager و Foreground Service في Kotlin.
class SmsChannelService {
  static const MethodChannel _channel = MethodChannel('com.sms_proxy/sms');

  Future<bool> hasSmsPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>('hasSmsPermission');
      return granted ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<String> getSimOperator() async {
    try {
      final info = await _channel.invokeMapMethod<String, dynamic>('getSimInfo');
      return (info?['operator'] ?? 'Unknown Carrier').toString();
    } on PlatformException {
      return 'Unknown Carrier';
    }
  }

  Future<SmsSendResult> sendSms({
    required String to,
    required String body,
    required String messageId,
  }) async {
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>('sendSms', {
        'to': to,
        'body': body,
        'messageId': messageId,
      });
      final ok = res?['success'] == true;
      final parts = (res?['parts'] as num?)?.toInt() ?? 1;
      return SmsSendResult(
        success: ok,
        messageId: messageId,
        parts: parts,
        errorMessage: ok ? null : 'Unknown send failure',
      );
    } on PlatformException catch (e) {
      return SmsSendResult(
        success: false,
        messageId: messageId,
        errorMessage: '${e.code}: ${e.message ?? 'SmsManager error'}',
      );
    }
  }

  Future<void> startForegroundService({
    required String title,
    required String text,
  }) async {
    try {
      await _channel.invokeMethod('startForegroundService', {
        'title': title,
        'text': text,
      });
    } on PlatformException {
      // Non-fatal on unsupported platforms
    }
  }

  Future<void> updateNotification({
    required String title,
    required String text,
  }) async {
    try {
      await _channel.invokeMethod('updateForegroundNotification', {
        'title': title,
        'text': text,
      });
    } on PlatformException {
      // Ignore
    }
  }

  Future<void> stopForegroundService() async {
    try {
      await _channel.invokeMethod('stopForegroundService');
    } on PlatformException {
      // Ignore
    }
  }
}
