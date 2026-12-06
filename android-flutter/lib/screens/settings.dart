import 'package:flutter/material.dart';
import '../domain/artwork.dart';
import '../services/photo_service.dart';

class StudioSettings extends StatefulWidget {
  final ArtworkStore store;
  const StudioSettings({super.key, required this.store});
  @override
  State<StudioSettings> createState() => _StudioSettingsState();
}

class _StudioSettingsState extends State<StudioSettings> {
  final keyField = TextEditingController();
  final ai = PrivateAI();
  bool configured = false, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    ai.configured().then((v) {
      if (mounted) setState(() => configured = v);
    });
  }

  @override
  void dispose() {
    keyField.dispose();
    ai.close();
    super.dispose();
  }

  Future<void> saveKey() async {
    setState(() => busy = true);
    try {
      await ai.saveKey(keyField.text);
      keyField.clear();
      if (mounted) {
        setState(() {
          configured = true;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Settings')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text(
              'Photo conversion',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: Icon(configured ? Icons.verified_user : Icons.key),
              title: Text(
                configured ? 'API key saved on this device' : 'Not configured',
              ),
              subtitle: const Text('Private development connection'),
            ),
            TextField(
              controller: keyField,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'API Key',
                hintText: 'Paste the complete key (sk-…)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : saveKey,
              child: const Text('Save API Key'),
            ),
            if (configured)
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder:
                        (_) => AlertDialog(
                          title: const Text('Remove API key?'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: const Text('Cancel'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text(
                                'Remove',
                                style: TextStyle(color: Colors.red),
                              ),
                            ),
                          ],
                        ),
                  );
                  if (ok == true) {
                    await ai.removeKey();
                    if (mounted) setState(() => configured = false);
                  }
                },
                child: const Text(
                  'Remove Key',
                  style: TextStyle(color: Colors.red),
                ),
              ),
            if (error != null)
              Text(error!, style: const TextStyle(color: Colors.red)),
            const Text(
              'The key is encrypted on this device. Selected photos are sent only after you confirm.',
            ),
            const SizedBox(height: 28),
            const Text(
              'Drawing',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            for (final pref
                in {
                  'fingerDrawing': 'Draw with finger',
                  'stayInside': 'Stay inside boundaries by default',
                }.entries)
              SwitchListTile(
                title: Text(pref.value),
                value: widget.store.preferences[pref.key] as bool? ?? true,
                onChanged: (v) {
                  setState(() => widget.store.preferences[pref.key] = v);
                  widget.store.save();
                },
              ),
            const SizedBox(height: 28),
            const Text(
              'Artwork is stored on this device. Export important work before uninstalling.\n\nPayments are in test mode. No purchase is charged.',
            ),
          ],
        ),
      ),
    ),
  );
}
