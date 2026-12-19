class DeviceRequest {
  final String requestId;
  final String deviceId;
  final String requesterUid;
  final String ownerName;
  final String phoneNumber;
  final String deviceModel;
  final String androidVersion;
  final String activationCode;
  final String status; // pending | approved | rejected
  final bool whatsappSent;
  final int createdAt;
  final int updatedAt;

  const DeviceRequest({
    required this.requestId,
    required this.deviceId,
    required this.requesterUid,
    required this.ownerName,
    required this.phoneNumber,
    required this.deviceModel,
    required this.androidVersion,
    required this.activationCode,
    required this.status,
    required this.whatsappSent,
    required this.createdAt,
    required this.updatedAt,
  });

  factory DeviceRequest.fromMap(String id, Map<dynamic, dynamic> map) {
    return DeviceRequest(
      requestId: (map['request_id'] ?? id).toString(),
      deviceId: (map['device_id'] ?? '').toString(),
      requesterUid: (map['requester_uid'] ?? '').toString(),
      ownerName: (map['owner_name'] ?? 'جهاز غير مسمى').toString(),
      phoneNumber: (map['phone_number'] ?? '').toString(),
      deviceModel: (map['device_model'] ?? 'Android').toString(),
      androidVersion: (map['android_version'] ?? '').toString(),
      activationCode: (map['activation_code'] ?? '').toString(),
      status: (map['status'] ?? 'pending').toString(),
      whatsappSent: map['whatsapp_sent'] == true,
      createdAt: _asInt(map['created_at']),
      updatedAt: _asInt(map['updated_at']),
    );
  }

  Map<String, dynamic> toMap() => {
        'request_id': requestId,
        'device_id': deviceId,
        'requester_uid': requesterUid,
        'owner_name': ownerName,
        'phone_number': phoneNumber,
        'device_model': deviceModel,
        'android_version': androidVersion,
        'activation_code': activationCode,
        'status': status,
        'whatsapp_sent': whatsappSent,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };
}

class GatewayDevice {
  final String gatewayId;
  final String deviceId;
  final String authUid;
  final String ownerName;
  final String deviceModel;
  final String phoneNumber;
  final String status; // approved | suspended | revoked
  final bool online;
  final String simOperator;
  final int sentToday;
  final int dailyLimit;
  final int totalSent;
  final int totalFailed;
  final int lastSeen;

  const GatewayDevice({
    required this.gatewayId,
    required this.deviceId,
    required this.authUid,
    required this.ownerName,
    required this.deviceModel,
    required this.phoneNumber,
    required this.status,
    required this.online,
    required this.simOperator,
    required this.sentToday,
    required this.dailyLimit,
    required this.totalSent,
    required this.totalFailed,
    required this.lastSeen,
  });

  factory GatewayDevice.fromMap(String id, Map<dynamic, dynamic> map) {
    return GatewayDevice(
      gatewayId: (map['gateway_id'] ?? id).toString(),
      deviceId: (map['device_id'] ?? '').toString(),
      authUid: (map['auth_uid'] ?? '').toString(),
      ownerName: (map['owner_name'] ?? '').toString(),
      deviceModel: (map['device_model'] ?? 'Android').toString(),
      phoneNumber: (map['phone_number'] ?? '').toString(),
      status: (map['status'] ?? 'suspended').toString(),
      online: map['online'] == true,
      simOperator: (map['sim_operator'] ?? 'Unknown').toString(),
      sentToday: _asInt(map['sent_today']),
      dailyLimit: _asInt(map['daily_limit'], fallback: 200),
      totalSent: _asInt(map['total_sent']),
      totalFailed: _asInt(map['total_failed']),
      lastSeen: _asInt(map['last_seen']),
    );
  }
}

class LicenseInfo {
  final String gatewayId;
  final String plan;
  final String status; // active | expired | suspended
  final int maxSmsPerDay;
  final int expiresAt;

  const LicenseInfo({
    required this.gatewayId,
    required this.plan,
    required this.status,
    required this.maxSmsPerDay,
    required this.expiresAt,
  });

  bool get isValid =>
      status == 'active' && expiresAt > DateTime.now().millisecondsSinceEpoch;

  factory LicenseInfo.fromMap(String id, Map<dynamic, dynamic> map) {
    return LicenseInfo(
      gatewayId: (map['gateway_id'] ?? id).toString(),
      plan: (map['plan'] ?? 'standard').toString(),
      status: (map['status'] ?? 'suspended').toString(),
      maxSmsPerDay: _asInt(map['max_sms_per_day'], fallback: 200),
      expiresAt: _asInt(map['expires_at']),
    );
  }
}

class SmsQueueItem {
  final String messageId;
  final String gatewayId;
  final String to;
  final String body;
  final String status; // queued | processing | sent | failed
  final String? claimedBy;
  final String senderUid;
  final int createdAt;
  final int? claimedAt;
  final int? sentAt;
  final String? errorMessage;

  const SmsQueueItem({
    required this.messageId,
    required this.gatewayId,
    required this.to,
    required this.body,
    required this.status,
    required this.senderUid,
    required this.createdAt,
    this.claimedBy,
    this.claimedAt,
    this.sentAt,
    this.errorMessage,
  });

  factory SmsQueueItem.fromMap(String id, Map<dynamic, dynamic> map) {
    return SmsQueueItem(
      messageId: (map['message_id'] ?? id).toString(),
      gatewayId: (map['gateway_id'] ?? '').toString(),
      to: (map['to'] ?? '').toString(),
      body: (map['body'] ?? '').toString(),
      status: (map['status'] ?? 'queued').toString(),
      senderUid: (map['sender_uid'] ?? '').toString(),
      claimedBy: map['claimed_by']?.toString(),
      createdAt: _asInt(map['created_at']),
      claimedAt: map['claimed_at'] == null ? null : _asInt(map['claimed_at']),
      sentAt: map['sent_at'] == null ? null : _asInt(map['sent_at']),
      errorMessage: map['error_message']?.toString(),
    );
  }
}

int _asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}
