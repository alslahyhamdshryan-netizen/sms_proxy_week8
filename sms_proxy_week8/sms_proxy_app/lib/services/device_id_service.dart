import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceIdentity {
  final String deviceId;
  final String model;
  final String androidVersion;

  const DeviceIdentity({
    required this.deviceId,
    required this.model,
    required this.androidVersion,
  });
}

class DeviceIdService {
  static const _kDeviceIdKey = 'sms_proxy_device_id';
  static const _kGatewayIdKey = 'sms_proxy_gateway_id';
  static const _kPhoneKey = 'sms_proxy_phone';
  static const _kRequestIdKey = 'sms_proxy_request_id';

  Future<DeviceIdentity> getDeviceIdentity() async {
    final prefs = await SharedPreferences.getInstance();
    var savedId = prefs.getString(_kDeviceIdKey);

    final infoPlugin = DeviceInfoPlugin();
    final android = await infoPlugin.androidInfo;
    final model = '${android.manufacturer} ${android.model}'.trim();
    final version = android.version.release;

    if (savedId == null || savedId.isEmpty) {
      final raw = '${android.id}_${android.fingerprint}_${Random.secure().nextInt(1 << 30)}';
      final digest = sha256.convert(utf8.encode(raw)).toString().substring(0, 16);
      savedId = 'android_$digest';
      await prefs.setString(_kDeviceIdKey, savedId);
    }

    return DeviceIdentity(
      deviceId: savedId,
      model: model.isEmpty ? 'Android Device' : model,
      androidVersion: version,
    );
  }

  Future<void> saveBinding({
    required String gatewayId,
    required String phoneNumber,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kGatewayIdKey, gatewayId);
    await prefs.setString(_kPhoneKey, phoneNumber);
  }

  Future<String?> getSavedGatewayId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kGatewayIdKey);
  }

  Future<String?> getSavedPhone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kPhoneKey);
  }

  Future<void> savePendingRequestId(String requestId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kRequestIdKey, requestId);
  }

  Future<String?> getPendingRequestId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kRequestIdKey);
  }

  Future<void> clearPendingRequest() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kRequestIdKey);
  }

  String generateActivationCode() {
    const alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    String chunk(int len) =>
        List.generate(len, (_) => alphabet[rnd.nextInt(alphabet.length)]).join();
    return 'ACT-${chunk(4)}-${chunk(4)}';
  }
}
