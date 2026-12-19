import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/device_id_service.dart';
import '../services/gateway_rtdb_service.dart';
import '../services/whatsapp_activation_service.dart';
import 'admin_panel_screen.dart';

class ActivationScreen extends StatefulWidget {
  final void Function(String gatewayId, String phoneNumber) onActivated;

  const ActivationScreen({super.key, required this.onActivated});

  @override
  State<ActivationScreen> createState() => _ActivationScreenState();
}

class _ActivationScreenState extends State<ActivationScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  final _deviceIdService = DeviceIdService();
  final _rtdbService = GatewayRtdbService();

  DeviceIdentity? _identity;
  String? _pendingRequestId;
  DeviceRequest? _pendingRequest;
  StreamSubscription<DeviceRequest?>? _reqSub;
  bool _loading = false;
  String? _statusMsg;

  // عدّاد النقرات للدخول إلى وضع المشرف المخفي (7 نقرات متتالية على الشعار)
  int _adminTapCount = 0;
  DateTime? _lastTap;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final identity = await _deviceIdService.getDeviceIdentity();
    final savedReq = await _deviceIdService.getPendingRequestId();
    setState(() {
      _identity = identity;
      _pendingRequestId = savedReq;
    });
    if (savedReq != null && FirebaseAuth.instance.currentUser != null) {
      _listenToRequest(savedReq);
    }
  }

  void _handleHiddenAdminTap() {
    final now = DateTime.now();
    if (_lastTap == null || now.difference(_lastTap!).inSeconds > 3) {
      _adminTapCount = 1;
    } else {
      _adminTapCount++;
    }
    _lastTap = now;

    if (_adminTapCount >= 7) {
      _adminTapCount = 0;
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AdminPanelScreen()),
      );
    }
  }

  Future<void> _ensureSignedIn() async {
    if (FirebaseAuth.instance.currentUser != null) return;
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();
    if (email.isNotEmpty && password.isNotEmpty) {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
    } else {
      // Fallback: Anonymous Auth إذا كان مفعلاً في Firebase Console
      await FirebaseAuth.instance.signInAnonymously();
    }
  }

  Future<void> _submitActivationRequest() async {
    final name = _nameCtrl.text.trim();
    final rawPhone = _phoneCtrl.text.trim();
    if (name.isEmpty || rawPhone.isEmpty || _identity == null) {
      setState(() => _statusMsg = 'يرجى إدخال اسم المالك ورقم هاتف البوابة.');
      return;
    }

    final normalizedPhone = WhatsAppActivationService.normalizePhoneE164(rawPhone);
    if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(normalizedPhone)) {
      setState(() => _statusMsg = 'صيغة الرقم غير صحيحة. استخدم الصيغة الدولية مثل +96777XXXXXXX');
      return;
    }

    setState(() {
      _loading = true;
      _statusMsg = null;
    });

    try {
      await _ensureSignedIn();

      // إذا كان الرقم معتمداً مسبقاً ومربوطاً في phone_index، اربطه مباشرة
      final existingGw = await _rtdbService.resolveGatewayByPhone(normalizedPhone);
      if (existingGw != null) {
        await _deviceIdService.saveBinding(
          gatewayId: existingGw,
          phoneNumber: normalizedPhone,
        );
        if (mounted) widget.onActivated(existingGw, normalizedPhone);
        return;
      }

      final code = _deviceIdService.generateActivationCode();
      final req = await _rtdbService.submitDeviceRequest(
        deviceId: _identity!.deviceId,
        ownerName: name,
        phoneNumber: normalizedPhone,
        deviceModel: _identity!.model,
        androidVersion: _identity!.androidVersion,
        activationCode: code,
      );

      await _deviceIdService.savePendingRequestId(req.requestId);
      setState(() {
        _pendingRequestId = req.requestId;
        _pendingRequest = req;
        _statusMsg = 'تم تسجيل الطلب في /device_requests وجارٍ فتح WhatsApp لإرساله للمشرف...';
      });
      _listenToRequest(req.requestId);

      // فتح WhatsApp بدون SMS
      final adminWa = await _rtdbService.fetchAdminWhatsApp();
      final msg = WhatsAppActivationService.buildActivationMessage(
        requestId: req.requestId,
        deviceId: req.deviceId,
        phoneNumber: req.phoneNumber,
        deviceModel: req.deviceModel,
        activationCode: req.activationCode,
        ownerName: req.ownerName,
      );
      await WhatsAppActivationService.openWhatsApp(
        adminWhatsApp: adminWa,
        message: msg,
      );
    } catch (e) {
      setState(() => _statusMsg = 'فشل إرسال الطلب: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _listenToRequest(String requestId) {
    _reqSub?.cancel();
    _reqSub = _rtdbService.watchDeviceRequest(requestId).listen((req) async {
      if (!mounted || req == null) return;
      setState(() => _pendingRequest = req);

      if (req.status == 'approved') {
        final gwId = await _rtdbService.resolveGatewayByPhone(req.phoneNumber);
        if (gwId != null) {
          await _deviceIdService.saveBinding(
            gatewayId: gwId,
            phoneNumber: req.phoneNumber,
          );
          await _deviceIdService.clearPendingRequest();
          if (mounted) widget.onActivated(gwId, req.phoneNumber);
        }
      }
    });
  }

  @override
  void dispose() {
    _reqSub?.cancel();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: GestureDetector(
            onTap: _handleHiddenAdminTap,
            child: const Text('تفعيل بوابة الرسائل (بدون SMS)'),
          ),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GestureDetector(
                onTap: _handleHiddenAdminTap,
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.cell_tower_rounded, color: Color(0xFF38BDF8), size: 44),
                      const SizedBox(height: 8),
                      const Text(
                        'SMS Proxy Gateway',
                        style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _identity == null
                            ? 'جارٍ قراءة معرّف الجهاز...'
                            : 'Device ID: ${_identity!.deviceId} · ${_identity!.model}',
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (_pendingRequestId != null && _pendingRequest == null) ...[
                Card(
                  color: Colors.blue.shade50,
                  child: ListTile(
                    leading: const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    title: const Text('جارٍ مزامنة حالة طلب التفعيل...'),
                    subtitle: Text('Request ID: $_pendingRequestId'),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              if (_pendingRequest != null) ...[
                Card(
                  color: _pendingRequest!.status == 'rejected'
                      ? Colors.red.shade50
                      : Colors.amber.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _pendingRequest!.status == 'rejected'
                              ? 'تم رفض طلب التفعيل'
                              : 'الطلب قيد المراجعة (${_pendingRequest!.status})',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        Text('كود التفعيل: ${_pendingRequest!.activationCode}'),
                        Text('الرقم: ${_pendingRequest!.phoneNumber}'),
                        Text('معرّف الطلب: ${_pendingRequest!.requestId}'),
                        const SizedBox(height: 10),
                        const Text(
                          'بمجرد موافقة المشرف من لوحة الإدارة المخفية، سيتحول التطبيق تلقائياً إلى وضع البوابة النشطة.',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              TextField(
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'اسم المالك / الفرع',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'رقم هاتف شريحة البوابة (مثال: +967771112233)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.phone_android),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'بيانات دخول Firebase (اختيارية عند تفعيل Anonymous Auth):',
                style: TextStyle(fontSize: 12, color: Colors.black54),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'البريد الإلكتروني (اختياري)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email_outlined),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _passwordCtrl,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: 'كلمة المرور (اختياري)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock_outline),
                ),
              ),
              const SizedBox(height: 18),
              if (_statusMsg != null) ...[
                Text(
                  _statusMsg!,
                  style: TextStyle(
                    color: _statusMsg!.startsWith('فشل') ? Colors.red : Colors.teal.shade800,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FilledButton.icon(
                onPressed: _loading ? null : _submitActivationRequest,
                icon: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.chat_outlined),
                label: const Text('إنشاء طلب تفعيل وإرساله عبر WhatsApp'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  backgroundColor: const Color(0xFF0D9488),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'تلميح: اضغط 7 نقرات متتالية على الشعار بالأعلى للدخول إلى وضع المشرف المخفي.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: Colors.black38),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
