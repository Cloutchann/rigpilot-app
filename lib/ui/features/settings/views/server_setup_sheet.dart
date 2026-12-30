import 'package:material_ui/material_ui.dart';

import '../../../../data/models/chat_models.dart';
import '../../../core/theme.dart';

class ServerSetupSheet extends StatefulWidget {
  const ServerSetupSheet({
    super.key,
    required this.initialConfig,
    required this.onTest,
    required this.onSave,
  });

  final ServerConfig initialConfig;
  final Future<void> Function(ServerConfig config) onTest;
  final Future<void> Function(ServerConfig config) onSave;

  @override
  State<ServerSetupSheet> createState() => _ServerSetupSheetState();
}

class _ServerSetupSheetState extends State<ServerSetupSheet> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _bearerCtrl;
  late final TextEditingController _cfIdCtrl;
  late final TextEditingController _cfSecretCtrl;
  late AuthMode _authMode;
  bool _testing = false;
  String? _statusMsg;
  bool _statusOk = false;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.initialConfig.baseUrl);
    _bearerCtrl = TextEditingController(text: widget.initialConfig.bearerToken);
    _cfIdCtrl = TextEditingController(text: widget.initialConfig.cfClientId);
    _cfSecretCtrl = TextEditingController(text: widget.initialConfig.cfClientSecret);
    _authMode = widget.initialConfig.authMode;
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _bearerCtrl.dispose();
    _cfIdCtrl.dispose();
    _cfSecretCtrl.dispose();
    super.dispose();
  }

  ServerConfig _buildConfig() {
    return ServerConfig(
      baseUrl: _urlCtrl.text.trim(),
      authMode: _authMode,
      bearerToken: _bearerCtrl.text.trim(),
      cfClientId: _cfIdCtrl.text.trim(),
      cfClientSecret: _cfSecretCtrl.text.trim(),
    );
  }

  Future<void> _runTest() async {
    setState(() {
      _testing = true;
      _statusMsg = null;
    });
    try {
      await widget.onTest(_buildConfig());
      if (!mounted) return;
      setState(() {
        _statusOk = true;
        _statusMsg = 'Connected to RigPilot Server!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusOk = false;
        _statusMsg = e.toString();
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final cfg = _buildConfig();
    await widget.onSave(cfg);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 24 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Text(
              'Connect RigPilot Server',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            const Text(
              'Point to your home RigPilot server URL (Cloudflare Tunnel HTTPS or local LAN/Tailscale IP).',
              style: TextStyle(fontSize: 13, color: RigPilotColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Server URL',
                hintText: 'https://chat.yourdomain.com or http://192.168.1.50:5000',
                filled: true,
                fillColor: RigPilotColors.background,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Authentication',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: RigPilotColors.textSecondary),
            ),
            const SizedBox(height: 8),
            SegmentedButton<AuthMode>(
              segments: const <ButtonSegment<AuthMode>>[
                ButtonSegment<AuthMode>(value: AuthMode.none, label: Text('None')),
                ButtonSegment<AuthMode>(value: AuthMode.bearerToken, label: Text('Token')),
                ButtonSegment<AuthMode>(value: AuthMode.cloudflareServiceToken, label: Text('CF Access')),
              ],
              selected: <AuthMode>{_authMode},
              onSelectionChanged: (s) => setState(() => _authMode = s.first),
            ),
            if (_authMode == AuthMode.bearerToken) ...<Widget>[
              const SizedBox(height: 12),
              TextField(
                controller: _bearerCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'MOBILE_API_TOKEN',
                  hintText: 'Matches MOBILE_API_TOKEN in your server .env',
                  filled: true,
                  fillColor: RigPilotColors.background,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
            if (_authMode == AuthMode.cloudflareServiceToken) ...<Widget>[
              const SizedBox(height: 12),
              TextField(
                controller: _cfIdCtrl,
                decoration: InputDecoration(
                  labelText: 'CF-Access-Client-Id',
                  filled: true,
                  fillColor: RigPilotColors.background,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _cfSecretCtrl,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: 'CF-Access-Client-Secret',
                  filled: true,
                  fillColor: RigPilotColors.background,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
            if (_statusMsg != null) ...<Widget>[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: (_statusOk ? RigPilotColors.accentGreen : RigPilotColors.accentRed)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      _statusOk ? Icons.check_circle_outline : Icons.error_outline,
                      size: 18,
                      color: _statusOk ? RigPilotColors.accentGreen : RigPilotColors.accentRed,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMsg!,
                        style: TextStyle(
                          fontSize: 12,
                          color: _statusOk ? RigPilotColors.accentGreen : RigPilotColors.accentRed,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _testing ? null : _runTest,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: _testing
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Test'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    onPressed: _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: RigPilotColors.accentBlue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Save & Connect'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
