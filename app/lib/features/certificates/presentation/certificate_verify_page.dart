import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

class CertificateVerifyPage extends StatefulWidget {
  const CertificateVerifyPage({super.key, this.code});
  final String? code;

  @override
  State<CertificateVerifyPage> createState() => _CertificateVerifyPageState();
}

class _CertificateVerifyPageState extends State<CertificateVerifyPage> {
  final _controller = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _result;
  String? _error;

  @override
  void initState() {
    super.initState();
    final code = widget.code;
    if (code != null && code.isNotEmpty) {
      _controller.text = code;
      _verify(code);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _verify(String code) async {
    setState(() { _loading = true; _error = null; _result = null; });
    try {
      const base = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:4000');
      final dio = Dio(BaseOptions(baseUrl: base));
      final res = await dio.get<dynamic>('/certificates/verify/${Uri.encodeComponent(code.trim())}');
      setState(() { _result = res.data as Map<String, dynamic>; });
    } catch (e) {
      setState(() { _error = 'Certificate not found or invalid.'; });
    } finally {
      if (mounted) setState(() { _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cert = _result?['certificate'] as Map<String, dynamic>?;
    final valid = _result?['valid'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Verify certificate')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Verify a QuizArena certificate', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            decoration: const InputDecoration(labelText: 'Verification code'),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _loading ? null : () => _verify(_controller.text),
            child: Text(_loading ? 'Checking...' : 'Verify'),
          ),
          const SizedBox(height: 24),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (cert != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(valid ? 'Valid certificate' : 'Revoked certificate', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Text('Student: ${cert['studentName']}'),
                  Text('Course: ${cert['courseName']}'),
                  Text('Issued: ${cert['issuedAt']}'),
                  Text('Code: ${cert['verificationCode']}'),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
