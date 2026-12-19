import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';

import '../models/models.dart';
import 'sms_channel_service.dart';

/// خدمة Firebase RTDB الأساسية لبوابة الرسائل:
/// - إنشاء طلب تفعيل بدون SMS في /device_requests
/// - الحجز الذري للرسائل في /sms_queue عبر runTransaction (منع الإرسال المزدوج)
/// - مراقبة حالة الجهاز والترخيص
/// - عمليات المشرف المخفي (الموافقة، الرفض، إصدار الترخيص، تحديث phone_index)
class GatewayRtdbService {
  final FirebaseDatabase _db = FirebaseDatabase.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  DatabaseReference get _root => _db.ref();

  User? get currentUser => _auth.currentUser;

  /// التحقق هل المستخدم الحالي مسجّل في عقدة /admins/{uid}
  Future<bool> isAdmin(String uid) async {
    final snap = await _root.child('admins/$uid').get();
    return snap.value == true;
  }

  Future<String> fetchAdminWhatsApp() async {
    final snap = await _root.child('settings/admin_whatsapp').get();
    return (snap.value ?? '+967770000000').toString();
  }

  /// إرسال طلب تفعيل جهاز جديد بدون SMS إلى /device_requests
  Future<DeviceRequest> submitDeviceRequest({
    required String deviceId,
    required String ownerName,
    required String phoneNumber,
    required String deviceModel,
    required String androidVersion,
    required String activationCode,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('يجب تسجيل الدخول إلى Firebase Auth أولاً.');
    }

    final ref = _root.child('device_requests').push();
    final now = DateTime.now().millisecondsSinceEpoch;
    final req = DeviceRequest(
      requestId: ref.key!,
      deviceId: deviceId,
      requesterUid: user.uid,
      ownerName: ownerName,
      phoneNumber: phoneNumber,
      deviceModel: deviceModel,
      androidVersion: androidVersion,
      activationCode: activationCode,
      status: 'pending',
      whatsappSent: true,
      createdAt: now,
      updatedAt: now,
    );

    await ref.set(req.toMap());
    return req;
  }

  Stream<DeviceRequest?> watchDeviceRequest(String requestId) {
    return _root.child('device_requests/$requestId').onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return null;
      return DeviceRequest.fromMap(requestId, raw);
    });
  }

  /// البحث عن gatewayId المربوط برقم الهاتف أو معرّف الجهاز
  Future<String?> resolveGatewayByPhone(String normalizedPhone) async {
    final snap = await _root.child('phone_index/$normalizedPhone').get();
    if (snap.value is Map) {
      final data = snap.value as Map;
      if (data['active'] == true && data['gateway_id'] != null) {
        return data['gateway_id'].toString();
      }
    }
    return null;
  }

  Stream<GatewayDevice?> watchGateway(String gatewayId) {
    return _root.child('gateways/$gatewayId').onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return null;
      return GatewayDevice.fromMap(gatewayId, raw);
    });
  }

  Stream<LicenseInfo?> watchLicense(String gatewayId) {
    return _root.child('licenses/$gatewayId').onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return null;
      return LicenseInfo.fromMap(gatewayId, raw);
    });
  }

  Stream<List<SmsQueueItem>> watchQueue(String gatewayId) {
    return _root
        .child('sms_queue/$gatewayId')
        .orderByChild('created_at')
        .limitToLast(50)
        .onValue
        .map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return <SmsQueueItem>[];
      final items = raw.entries
          .where((e) => e.value is Map)
          .map((e) => SmsQueueItem.fromMap(e.key.toString(), e.value as Map))
          .toList();
      items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return items;
    });
  }

  Future<void> updateHeartbeat({
    required String gatewayId,
    required bool online,
    String? simOperator,
  }) async {
    final updates = <String, dynamic>{
      'online': online,
      'last_seen': ServerValue.timestamp,
    };
    if (simOperator != null && simOperator.isNotEmpty) {
      updates['sim_operator'] = simOperator;
    }
    await _root.child('gateways/$gatewayId').update(updates);
  }

  /// الحجز الذري (Atomic Claim) عبر runTransaction:
  /// يضمن أن رسالة واحدة في حالة `queued` لا يمكن حجزها إلا من جهاز واحد فقط
  /// حتى لو عملت عدة مثيلات أو خدمات خلفية بالتوازي.
  Future<SmsQueueItem?> claimMessageAtomically({
    required String gatewayId,
    required String messageId,
    required String deviceId,
  }) async {
    final msgRef = _root.child('sms_queue/$gatewayId/$messageId');
    final now = DateTime.now().millisecondsSinceEpoch;

    final txResult = await msgRef.runTransaction((Object? currentData) {
      if (currentData == null || currentData is! Map) {
        return Transaction.abort();
      }
      final current = Map<String, dynamic>.from(currentData);
      if (current['status'] != 'queued') {
        // تم حجزها مسبقاً أو ليست في الطابور
        return Transaction.abort();
      }

      current['status'] = 'processing';
      current['claimed_by'] = deviceId;
      current['claimed_at'] = now;
      current['attempts'] = ((current['attempts'] as num?)?.toInt() ?? 0) + 1;

      final lifecycle = current['lifecycle'] is Map
          ? Map<String, dynamic>.from(current['lifecycle'] as Map)
          : <String, dynamic>{'queued_at': current['created_at'] ?? now};
      lifecycle['processing_at'] = now;
      current['lifecycle'] = lifecycle;

      return Transaction.success(current);
    }, applyLocally: false);

    if (!txResult.committed || txResult.snapshot.value is! Map) {
      return null;
    }
    return SmsQueueItem.fromMap(
      messageId,
      txResult.snapshot.value as Map,
    );
  }

  /// معالجة كاملة لرسالة: حجز ذري -> إرسال عبر MethodChannel/SmsManager -> توثيق sent/failed
  Future<bool> processQueuedMessage({
    required String gatewayId,
    required String messageId,
    required String deviceId,
    required SmsChannelService smsChannel,
  }) async {
    final claimed = await claimMessageAtomically(
      gatewayId: gatewayId,
      messageId: messageId,
      deviceId: deviceId,
    );
    if (claimed == null) return false;

    final sendResult = await smsChannel.sendSms(
      to: claimed.to,
      body: claimed.body,
      messageId: claimed.messageId,
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    final msgRef = _root.child('sms_queue/$gatewayId/$messageId');

    if (sendResult.success) {
      await msgRef.update({
        'status': 'sent',
        'parts': sendResult.parts,
        'sent_at': now,
        'lifecycle/sent_at': now,
      });
      await _root.child('gateways/$gatewayId').update({
        'sent_today': ServerValue.increment(1),
        'total_sent': ServerValue.increment(1),
        'last_seen': ServerValue.timestamp,
      });
      return true;
    } else {
      await msgRef.update({
        'status': 'failed',
        'error_message': sendResult.errorMessage ?? 'Send failed',
        'failed_at': now,
        'lifecycle/failed_at': now,
      });
      await _root.child('gateways/$gatewayId').update({
        'total_failed': ServerValue.increment(1),
        'last_seen': ServerValue.timestamp,
      });
      return false;
    }
  }

  // ===================== عمليات المشرف المخفي (Admin Only) =====================

  Stream<List<DeviceRequest>> watchAllDeviceRequests() {
    return _root.child('device_requests').onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return <DeviceRequest>[];
      final list = raw.entries
          .where((e) => e.value is Map)
          .map((e) => DeviceRequest.fromMap(e.key.toString(), e.value as Map))
          .toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Stream<List<GatewayDevice>> watchAllGateways() {
    return _root.child('gateways').onValue.map((event) {
      final raw = event.snapshot.value;
      if (raw is! Map) return <GatewayDevice>[];
      return raw.entries
          .where((e) => e.value is Map)
          .map((e) => GatewayDevice.fromMap(e.key.toString(), e.value as Map))
          .toList();
    });
  }

  /// موافقة ذرية متعددة المسارات (multi-path atomic update):
  /// 1. تحديث الطلب إلى approved
  /// 2. إنشاء البوابة في /gateways/{gatewayId}
  /// 3. إصدار الترخيص في /licenses/{gatewayId}
  /// 4. تسجيل الرقم في /phone_index/{phoneNumber} للربط السريع connectByPhone
  /// 5. تسجيل العملية في /audit_logs
  Future<String> approveDeviceRequest({
    required DeviceRequest request,
    int licenseDays = 30,
    int dailyLimit = 200,
    String plan = 'pro_monthly',
  }) async {
    final adminUid = _auth.currentUser?.uid;
    if (adminUid == null) throw StateError('Admin not signed in');

    final now = DateTime.now().millisecondsSinceEpoch;
    final expiresAt = now + Duration(days: licenseDays).inMilliseconds;
    final gatewayId = 'gw_${request.deviceId.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '')}';
    final logKey = _root.child('audit_logs').push().key!;

    final updates = <String, dynamic>{
      'device_requests/${request.requestId}/status': 'approved',
      'device_requests/${request.requestId}/approved_gateway_id': gatewayId,
      'device_requests/${request.requestId}/approved_by': adminUid,
      'device_requests/${request.requestId}/updated_at': now,
      'gateways/$gatewayId': {
        'gateway_id': gatewayId,
        'device_id': request.deviceId,
        'auth_uid': request.requesterUid,
        'owner_name': request.ownerName,
        'device_model': request.deviceModel,
        'phone_number': request.phoneNumber,
        'status': 'approved',
        'online': false,
        'sim_operator': 'Pending Sync',
        'sent_today': 0,
        'daily_limit': dailyLimit,
        'total_sent': 0,
        'total_failed': 0,
        'app_version': '1.0.0',
        'created_at': request.createdAt,
        'approved_at': now,
        'approved_by': adminUid,
        'last_seen': now,
      },
      'licenses/$gatewayId': {
        'gateway_id': gatewayId,
        'plan': plan,
        'status': 'active',
        'max_sms_per_day': dailyLimit,
        'issued_at': now,
        'expires_at': expiresAt,
        'issued_by': adminUid,
        'notes': 'معتمد تلقائياً من وضع المشرف المخفي',
      },
      'phone_index/${request.phoneNumber}': {
        'gateway_id': gatewayId,
        'active': true,
        'display_name': request.ownerName,
        'updated_at': now,
      },
      'audit_logs/$logKey': {
        'action': 'approve_device_request',
        'actor_uid': adminUid,
        'target': gatewayId,
        'details': 'تمت الموافقة على الطلب ${request.requestId} وتفعيل الرقم ${request.phoneNumber}',
        'timestamp': now,
      },
    };

    await _root.update(updates);
    return gatewayId;
  }

  Future<void> rejectDeviceRequest(DeviceRequest request) async {
    final adminUid = _auth.currentUser?.uid;
    if (adminUid == null) throw StateError('Admin not signed in');
    final now = DateTime.now().millisecondsSinceEpoch;
    final logKey = _root.child('audit_logs').push().key!;

    await _root.update({
      'device_requests/${request.requestId}/status': 'rejected',
      'device_requests/${request.requestId}/updated_at': now,
      'audit_logs/$logKey': {
        'action': 'reject_device_request',
        'actor_uid': adminUid,
        'target': request.requestId,
        'details': 'تم رفض طلب التفعيل للرقم ${request.phoneNumber}',
        'timestamp': now,
      },
    });
  }

  Future<void> toggleGatewayStatus({
    required GatewayDevice gateway,
    required bool active,
  }) async {
    final adminUid = _auth.currentUser?.uid;
    if (adminUid == null) throw StateError('Admin not signed in');
    final now = DateTime.now().millisecondsSinceEpoch;
    await _root.update({
      'gateways/${gateway.gatewayId}/status': active ? 'approved' : 'suspended',
      'licenses/${gateway.gatewayId}/status': active ? 'active' : 'suspended',
      'phone_index/${gateway.phoneNumber}/active': active,
      'phone_index/${gateway.phoneNumber}/updated_at': now,
    });
  }
}
