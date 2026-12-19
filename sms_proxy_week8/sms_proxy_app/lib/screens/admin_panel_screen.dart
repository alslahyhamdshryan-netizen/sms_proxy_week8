import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/gateway_rtdb_service.dart';

/// وضع المشرف المخفي (Hidden Admin Mode):
/// يفتح بعد 7 نقرات على شعار التطبيق، ويتحقق من وجود المستخدم في /admins/{uid}.
class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _rtdb = GatewayRtdbService();

  bool _checking = true;
  bool _isAdmin = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _verifyCurrentAdmin();
  }

  Future<void> _verifyCurrentAdmin() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final ok = await _rtdb.isAdmin(user.uid);
        setState(() => _isAdmin = ok);
      } catch (_) {
        setState(() => _isAdmin = false);
      }
    } else {
      setState(() => _isAdmin = false);
    }
    setState(() => _checking = false);
  }

  Future<void> _signInAsAdmin() async {
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text.trim(),
      );
      final ok = await _rtdb.isAdmin(cred.user!.uid);
      if (!ok) {
        setState(() {
          _isAdmin = false;
          _error = 'هذا الحساب ليس ضمن قائمة المشرفين /admins/{uid}.';
        });
      } else {
        setState(() => _isAdmin = true);
      }
    } catch (e) {
      setState(() => _error = 'فشل تسجيل الدخول: $e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  void dispose() {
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
          title: const Text('وضع المشرف المخفي (Admin Mode)'),
          backgroundColor: const Color(0xFF0F172A),
          foregroundColor: Colors.white,
        ),
        body: _checking
            ? const Center(child: CircularProgressIndicator())
            : !_isAdmin
                ? _buildLoginView()
                : _buildAdminDashboard(),
      ),
    );
  }

  Widget _buildLoginView() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.admin_panel_settings, size: 54, color: Color(0xFF0F172A)),
          const SizedBox(height: 12),
          const Text(
            'تسجيل دخول المشرف',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _emailCtrl,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Admin Email',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordCtrl,
            textDirection: TextDirection.ltr,
            obscureText: true,
            decoration: const InputDecoration(
              labelText: 'Password',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _signInAsAdmin,
            child: const Text('تحقق ودخول'),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminDashboard() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.pending_actions), text: 'طلبات الأجهزة'),
              Tab(icon: Icon(Icons.router), text: 'البوابات المعتمدة'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildRequestsTab(),
                _buildGatewaysTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestsTab() {
    return StreamBuilder<List<DeviceRequest>>(
      stream: _rtdb.watchAllDeviceRequests(),
      builder: (context, snap) {
        final items = snap.data ?? [];
        if (items.isEmpty) {
          return const Center(child: Text('لا توجد طلبات أجهزة مسجلة.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final req = items[i];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(req.ownerName, style: const TextStyle(fontWeight: FontWeight.bold)),
                        Chip(
                          label: Text(req.status, style: const TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                    Text('الرقم: ${req.phoneNumber}', textDirection: TextDirection.ltr),
                    Text('كود التفعيل: ${req.activationCode}'),
                    Text('الجهاز: ${req.deviceModel} (${req.deviceId})', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    if (req.status == 'pending') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () async {
                                await _rtdb.approveDeviceRequest(request: req);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('تم اعتماد ${req.phoneNumber} وتفعيل الترخيص 30 يوماً')),
                                  );
                                }
                              },
                              icon: const Icon(Icons.check),
                              label: const Text('موافقة وتفعيل'),
                              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0D9488)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () => _rtdb.rejectDeviceRequest(req),
                            icon: const Icon(Icons.close, color: Colors.red),
                            label: const Text('رفض', style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildGatewaysTab() {
    return StreamBuilder<List<GatewayDevice>>(
      stream: _rtdb.watchAllGateways(),
      builder: (context, snap) {
        final items = snap.data ?? [];
        if (items.isEmpty) {
          return const Center(child: Text('لا توجد بوابات معتمدة بعد.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: items.length,
          itemBuilder: (context, i) {
            final gw = items[i];
            final active = gw.status == 'approved';
            return Card(
              child: SwitchListTile(
                title: Text('${gw.ownerName} (${gw.phoneNumber})'),
                subtitle: Text('ID: ${gw.gatewayId} · مرسل: ${gw.totalSent} · الحالة: ${gw.status}'),
                value: active,
                onChanged: (val) => _rtdb.toggleGatewayStatus(gateway: gw, active: val),
              ),
            );
          },
        );
      },
    );
  }
}
