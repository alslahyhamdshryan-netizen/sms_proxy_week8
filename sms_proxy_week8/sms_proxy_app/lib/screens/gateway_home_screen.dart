import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/models.dart';
import '../services/device_id_service.dart';
import '../services/gateway_rtdb_service.dart';
import '../services/sms_channel_service.dart';
import 'admin_panel_screen.dart';

class GatewayHomeScreen extends StatefulWidget {
  final String gatewayId;
  final String phoneNumber;

  const GatewayHomeScreen({
    super.key,
    required this.gatewayId,
    required this.phoneNumber,
  });

  @override
  State<GatewayHomeScreen> createState() => _GatewayHomeScreenState();
}

class _GatewayHomeScreenState extends State<GatewayHomeScreen> {
  final _rtdb = GatewayRtdbService();
  final _smsChannel = SmsChannelService();
  final _deviceIdService = DeviceIdService();

  String _deviceId = '';
  String _simOperator = 'Checking...';
  bool _hasSmsPermission = false;
  bool _serviceRunning = false;
  bool _autoProcess = true;
  final Set<String> _inFlight = {};

  GatewayDevice? _gateway;
  LicenseInfo? _license;
  List<SmsQueueItem> _queue = [];

  StreamSubscription<GatewayDevice?>? _gwSub;
  StreamSubscription<LicenseInfo?>? _licSub;
  StreamSubscription<List<SmsQueueItem>>? _queueSub;
  Timer? _heartbeatTimer;

  int _adminTapCount = 0;
  DateTime? _lastTap;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final identity = await _deviceIdService.getDeviceIdentity();
    final hasPerm = await _smsChannel.hasSmsPermission();
    final operator = await _smsChannel.getSimOperator();

    setState(() {
      _deviceId = identity.deviceId;
      _hasSmsPermission = hasPerm;
      _simOperator = operator;
    });

    _gwSub = _rtdb.watchGateway(widget.gatewayId).listen((gw) {
      if (mounted) setState(() => _gateway = gw);
    });
    _licSub = _rtdb.watchLicense(widget.gatewayId).listen((lic) {
      if (mounted) setState(() => _license = lic);
    });
    _queueSub = _rtdb.watchQueue(widget.gatewayId).listen((items) {
      if (mounted) setState(() => _queue = items);
      if (_autoProcess && _hasSmsPermission && (_license?.isValid ?? false)) {
        for (final item in items.where((m) => m.status == 'queued')) {
          _tryProcess(item);
        }
      }
    });

    await _rtdb.updateHeartbeat(
      gatewayId: widget.gatewayId,
      online: true,
      simOperator: operator,
    );
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _rtdb.updateHeartbeat(
        gatewayId: widget.gatewayId,
        online: _serviceRunning,
        simOperator: _simOperator,
      );
    });
  }

  Future<void> _requestPermissions() async {
    final statuses = await [
      Permission.sms,
      Permission.phone,
      Permission.notification,
    ].request();
    final granted = statuses[Permission.sms]?.isGranted ?? false;
    final op = await _smsChannel.getSimOperator();
    setState(() {
      _hasSmsPermission = granted;
      _simOperator = op;
    });
  }

  Future<void> _toggleBackgroundService() async {
    if (_serviceRunning) {
      await _smsChannel.stopForegroundService();
      setState(() => _serviceRunning = false);
      await _rtdb.updateHeartbeat(gatewayId: widget.gatewayId, online: false);
    } else {
      if (!_hasSmsPermission) await _requestPermissions();
      await _smsChannel.startForegroundService(
        title: 'SMS Proxy Gateway — نشط',
        text: 'مراقبة الطابور للرقم ${widget.phoneNumber}',
      );
      setState(() => _serviceRunning = true);
      await _rtdb.updateHeartbeat(
        gatewayId: widget.gatewayId,
        online: true,
        simOperator: _simOperator,
      );
    }
  }

  Future<void> _tryProcess(SmsQueueItem item) async {
    if (_inFlight.contains(item.messageId)) return;
    _inFlight.add(item.messageId);
    try {
      await _rtdb.processQueuedMessage(
        gatewayId: widget.gatewayId,
        messageId: item.messageId,
        deviceId: _deviceId,
        smsChannel: _smsChannel,
      );
    } finally {
      _inFlight.remove(item.messageId);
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

  @override
  void dispose() {
    _gwSub?.cancel();
    _licSub?.cancel();
    _queueSub?.cancel();
    _heartbeatTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final licValid = _license?.isValid ?? false;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: GestureDetector(
            onTap: _handleHiddenAdminTap,
            child: const Text('لوحة بوابة الرسائل (Gateway)'),
          ),
          actions: [
            IconButton(
              icon: Icon(_serviceRunning ? Icons.stop_circle : Icons.play_circle_fill),
              tooltip: _serviceRunning ? 'إيقاف خدمة الخلفية' : 'تشغيل خدمة الخلفية',
              onPressed: _toggleBackgroundService,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: const Color(0xFF0F172A),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          widget.phoneNumber,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Chip(
                          label: Text(
                            licValid ? 'الترخيص نشط' : 'غير نشط / منتهي',
                            style: const TextStyle(color: Colors.white, fontSize: 11),
                          ),
                          backgroundColor: licValid ? const Color(0xFF0D9488) : Colors.red,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Gateway ID: ${widget.gatewayId} · الشبكة: $_simOperator',
                      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _statBadge('المرسل اليوم', '${_gateway?.sentToday ?? 0}/${_gateway?.dailyLimit ?? 200}'),
                        const SizedBox(width: 8),
                        _statBadge('الإجمالي المرسل', '${_gateway?.totalSent ?? 0}'),
                        const SizedBox(width: 8),
                        _statBadge('الفاشل', '${_gateway?.totalFailed ?? 0}'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (!_hasSmsPermission)
              Card(
                color: Colors.orange.shade50,
                child: ListTile(
                  leading: const Icon(Icons.warning_amber_rounded, color: Colors.orange),
                  title: const Text('صلاحية SEND_SMS غير مفعّلة'),
                  subtitle: const Text('فعّل الصلاحيات لاستخدام SmsManager الحقيقي.'),
                  trailing: FilledButton(
                    onPressed: _requestPermissions,
                    child: const Text('تفعيل'),
                  ),
                ),
              ),
            SwitchListTile(
              title: const Text('المعالجة الذرية التلقائية للطابور (runTransaction)'),
              subtitle: const Text('حجز queued → processing → sent/failed فور وصولها'),
              value: _autoProcess,
              onChanged: (v) => setState(() => _autoProcess = v),
            ),
            const Divider(),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('آخر رسائل الطابور', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            ),
            if (_queue.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('لا توجد رسائل في الطابور حالياً.')),
              ),
            ..._queue.map((msg) => _QueueTile(
                  item: msg,
                  onManualSend: msg.status == 'queued' ? () => _tryProcess(msg) : null,
                )),
          ],
        ),
      ),
    );
  }

  Widget _statBadge(String label, String value) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(value, style: const TextStyle(color: Color(0xFF38BDF8), fontWeight: FontWeight.bold)),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
          ],
        ),
      ),
    );
  }
}

class _QueueTile extends StatelessWidget {
  final SmsQueueItem item;
  final VoidCallback? onManualSend;

  const _QueueTile({required this.item, this.onManualSend});

  Color _statusColor() {
    switch (item.status) {
      case 'sent':
        return const Color(0xFF0D9488);
      case 'processing':
        return Colors.blue;
      case 'failed':
        return Colors.red;
      default:
        return Colors.amber.shade800;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _statusColor().withValues(alpha: 0.15),
          child: Icon(Icons.sms_outlined, color: _statusColor(), size: 20),
        ),
        title: Text(item.to, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.body, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 2),
            Text(
              'الحالة: ${item.status}'
              '${item.claimedBy != null ? ' · المحجوز بواسطة: ${item.claimedBy}' : ''}'
              '${item.errorMessage != null ? '\nخطأ: ${item.errorMessage}' : ''}',
              style: const TextStyle(fontSize: 11, color: Colors.black54),
            ),
          ],
        ),
        trailing: onManualSend != null
            ? IconButton(
                icon: const Icon(Icons.send_rounded),
                onPressed: onManualSend,
                tooltip: 'حجز وإرسال الآن',
              )
            : null,
      ),
    );
  }
}
