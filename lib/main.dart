import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

const String kServiceUuid = '6e400001-b5a3-f393-e0a9-e50e24dcca9e';
const String kWriteCharUuid = '6e400002-b5a3-f393-e0a9-e50e24dcca9e';

void main() {
  runApp(const FeederApp());
}

class FeederApp extends StatelessWidget {
  const FeederApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Cat Feeder',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: const ScanPage(),
    );
  }
}

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  List<ScanResult> _results = [];
  bool _scanning = false;
  StreamSubscription<List<ScanResult>>? _resultsSub;
  StreamSubscription<bool>? _isScanningSub;

  @override
  void initState() {
    super.initState();
    _resultsSub = FlutterBluePlus.scanResults.listen((r) {
      if (mounted) setState(() => _results = r);
    });
    _isScanningSub = FlutterBluePlus.isScanning.listen((s) {
      if (mounted) setState(() => _scanning = s);
    });
  }

  @override
  void dispose() {
    _resultsSub?.cancel();
    _isScanningSub?.cancel();
    FlutterBluePlus.stopScan();
    super.dispose();
  }

  Future<bool> _requestPermissions() async {
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();
    return statuses.values.every((s) => s.isGranted || s.isLimited);
  }

  Future<void> _startScan() async {
    final ok = await _requestPermissions();
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permissions denied')),
        );
      }
      return;
    }
    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 8));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Scan error: $e')),
        );
      }
    }
  }

  Future<void> _connect(BluetoothDevice device) async {
    await FlutterBluePlus.stopScan();
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ControlPage(device: device)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan Devices')),
      body: ListView.builder(
        itemCount: _results.length,
        itemBuilder: (_, i) {
          final r = _results[i];
          final name = r.device.platformName.isNotEmpty
              ? r.device.platformName
              : r.advertisementData.advName.isNotEmpty
                  ? r.advertisementData.advName
                  : '(unknown)';
          return ListTile(
            title: Text(name),
            subtitle: Text(r.device.remoteId.str),
            trailing: Text('${r.rssi} dBm'),
            onTap: () => _connect(r.device),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _scanning ? () => FlutterBluePlus.stopScan() : _startScan,
        icon: Icon(_scanning ? Icons.stop : Icons.bluetooth_searching),
        label: Text(_scanning ? 'Stop' : 'Scan'),
      ),
    );
  }
}

class ControlPage extends StatefulWidget {
  final BluetoothDevice device;
  const ControlPage({super.key, required this.device});

  @override
  State<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends State<ControlPage> {
  BluetoothCharacteristic? _writeChar;
  bool _connected = false;
  String _status = 'Connecting...';
  StreamSubscription<BluetoothConnectionState>? _connSub;

  final _pinCtrl = TextEditingController(text: '13');
  final _delayCtrl = TextEditingController(text: '30');
  final _pulseCtrl = TextEditingController(text: '3');

  Timer? _countdown;
  int _remaining = 0;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _connSub?.cancel();
    widget.device.disconnect();
    _pinCtrl.dispose();
    _delayCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    _connSub = widget.device.connectionState.listen((state) {
      if (!mounted) return;
      setState(() {
        _connected = state == BluetoothConnectionState.connected;
        _status = _connected ? 'Connected' : 'Disconnected';
      });
    });
    try {
      await widget.device.connect(timeout: const Duration(seconds: 10));
      final services = await widget.device.discoverServices();
      for (final s in services) {
        if (s.uuid.str128.toLowerCase() == kServiceUuid) {
          for (final c in s.characteristics) {
            if (c.uuid.str128.toLowerCase() == kWriteCharUuid) {
              _writeChar = c;
              break;
            }
          }
        }
      }
      if (_writeChar == null) {
        setState(() => _status = 'Service not found');
      } else {
        setState(() => _status = 'Ready');
      }
    } catch (e) {
      if (mounted) setState(() => _status = 'Error: $e');
    }
  }

  Future<void> _send(String cmd) async {
    if (_writeChar == null) {
      _snack('Not connected');
      return;
    }
    try {
      await _writeChar!.write(utf8.encode('$cmd\n'), withoutResponse: false);
      _snack('Sent: $cmd');
    } catch (e) {
      _snack('Write failed: $e');
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 1)),
    );
  }

  int? _parsePositiveInt(TextEditingController c) {
    final v = int.tryParse(c.text.trim());
    if (v == null || v < 0) return null;
    return v;
  }

  Future<void> _setPin() async {
    final pin = _parsePositiveInt(_pinCtrl);
    if (pin == null) {
      _snack('Invalid pin');
      return;
    }
    await _send('PIN:$pin');
  }

  Future<void> _startTimer() async {
    final delay = _parsePositiveInt(_delayCtrl);
    final pulse = _parsePositiveInt(_pulseCtrl);
    if (delay == null || pulse == null || pulse == 0) {
      _snack('Invalid timer values');
      return;
    }
    await _send('FEED:$delay:$pulse');
    _countdown?.cancel();
    setState(() => _remaining = delay);
    _countdown = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _remaining--);
      if (_remaining <= 0) t.cancel();
    });
  }

  Future<void> _cancelTimer() async {
    _countdown?.cancel();
    setState(() => _remaining = 0);
    await _send('CANCEL');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.device.platformName.isNotEmpty
            ? widget.device.platformName
            : 'Device'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(_connected ? Icons.bluetooth_connected : Icons.bluetooth_disabled,
                        color: _connected ? Colors.green : Colors.red),
                    const SizedBox(width: 8),
                    Text(_status),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            const Text('Pin', style: TextStyle(fontWeight: FontWeight.bold)),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _pinCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'GPIO pin',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(onPressed: _setPin, child: const Text('Set')),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Manual', style: TextStyle(fontWeight: FontWeight.bold)),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _send('ON'),
                    icon: const Icon(Icons.power),
                    label: const Text('ON'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.green, foregroundColor: Colors.white),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _send('OFF'),
                    icon: const Icon(Icons.power_off),
                    label: const Text('OFF'),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red, foregroundColor: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Timer (oneshot)',
                style: TextStyle(fontWeight: FontWeight.bold)),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _delayCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Delay (s)',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _pulseCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      labelText: 'Pulse (s)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _startTimer,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Start'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _cancelTimer,
                    icon: const Icon(Icons.cancel),
                    label: const Text('Cancel'),
                  ),
                ),
              ],
            ),
            if (_remaining > 0) ...[
              const SizedBox(height: 16),
              Center(
                child: Text('Fires in: ${_remaining}s',
                    style: const TextStyle(fontSize: 24)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
