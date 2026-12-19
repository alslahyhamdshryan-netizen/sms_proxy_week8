import 'package:url_launcher/url_launcher.dart';

/// خدمة التفعيل بدون SMS عبر فتح محادثة WhatsApp مسبقة التعبئة مع المشرف.
class WhatsAppActivationService {
  static String normalizePhoneE164(String input) {
    final cleaned = input.replaceAll(RegExp(r'[\s\-\(\)]'), '');
    if (cleaned.startsWith('00')) return '+${cleaned.substring(2)}';
    if (cleaned.startsWith('+')) return cleaned;
    // رقم يمني محلي شائع (9 أرقام يبدأ بـ 7)
    if (RegExp(r'^7\d{8}$').hasMatch(cleaned)) return '+967$cleaned';
    return '+$cleaned';
  }

  static String buildActivationMessage({
    required String requestId,
    required String deviceId,
    required String phoneNumber,
    required String deviceModel,
    required String activationCode,
    required String ownerName,
  }) {
    return [
      '🔐 طلب تفعيل بوابة رسائل (SMS Proxy Gateway)',
      'الاسم: $ownerName',
      'رقم البوابة: $phoneNumber',
      'كود التفعيل: $activationCode',
      'معرّف الطلب: $requestId',
      'معرّف الجهاز: $deviceId',
      'الطراز: $deviceModel',
      'يرجى مراجعة الطلب في لوحة المشرف والموافقة عليه.',
    ].join('\n');
  }

  static Uri buildWhatsAppUri({
    required String adminWhatsApp,
    required String message,
  }) {
    final digitsOnly = adminWhatsApp.replaceAll(RegExp(r'[^\d]'), '');
    return Uri.parse(
      'https://wa.me/$digitsOnly?text=${Uri.encodeComponent(message)}',
    );
  }

  static Future<bool> openWhatsApp({
    required String adminWhatsApp,
    required String message,
  }) async {
    final uri = buildWhatsAppUri(
      adminWhatsApp: adminWhatsApp,
      message: message,
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
