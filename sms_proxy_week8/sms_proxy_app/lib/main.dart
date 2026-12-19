import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/activation_screen.dart';
import 'screens/gateway_home_screen.dart';
import 'services/device_id_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const SmsProxyApp());
}

class SmsProxyApp extends StatelessWidget {
  const SmsProxyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SMS Proxy Gateway',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0D9488)),
      ),
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  final _deviceService = DeviceIdService();
  bool _loading = true;
  String? _gatewayId;
  String? _phoneNumber;

  @override
  void initState() {
    super.initState();
    _loadBinding();
  }

  Future<void> _loadBinding() async {
    final gw = await _deviceService.getSavedGatewayId();
    final ph = await _deviceService.getSavedPhone();
    setState(() {
      _gatewayId = gw;
      _phoneNumber = ph;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_gatewayId != null && _phoneNumber != null) {
      return GatewayHomeScreen(
        gatewayId: _gatewayId!,
        phoneNumber: _phoneNumber!,
      );
    }
    return ActivationScreen(
      onActivated: (gatewayId, phoneNumber) {
        setState(() {
          _gatewayId = gatewayId;
          _phoneNumber = phoneNumber;
        });
      },
    );
  }
}
