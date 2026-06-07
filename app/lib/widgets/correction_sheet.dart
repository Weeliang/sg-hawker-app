import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config.dart';
import '../models/stall.dart';
import '../services/api_key_service.dart';

class CorrectionSheet extends StatefulWidget {
  final Stall stall;
  const CorrectionSheet({super.key, required this.stall});

  static Future<void> show(BuildContext context, Stall stall) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => CorrectionSheet(stall: stall),
    );
  }

  @override
  State<CorrectionSheet> createState() => _CorrectionSheetState();
}

class _CorrectionSheetState extends State<CorrectionSheet> {
  static const _fields = {
    'name': 'Stall Name',
    'cuisine_type': 'Cuisine Type',
    'opening_hours': 'Opening Hours',
    'is_closed': 'Permanently Closed',
  };

  String _selectedField = 'name';
  final _valueCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _prefillCurrentValue();
  }

  @override
  void dispose() {
    _valueCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _prefillCurrentValue() {
    _valueCtrl.text = switch (_selectedField) {
      'name' => widget.stall.name,
      'cuisine_type' => widget.stall.cuisineType ?? '',
      'opening_hours' => widget.stall.openingHours?.toString() ?? '',
      _ => '',
    };
  }

  Future<void> _submit() async {
    final value = _valueCtrl.text.trim();
    if (value.isEmpty) {
      setState(() => _error = 'Please enter the corrected value.');
      return;
    }

    setState(() { _submitting = true; _error = null; });

    try {
      String? apiKey = await ApiKeyService.instance.getStoredKey();
      if (apiKey == null && mounted) {
        apiKey = await _promptRegister();
        if (apiKey == null) {
          setState(() => _submitting = false);
          return;
        }
      }

      final uri = Uri.parse('${Config.baseUrl}/stalls/${widget.stall.id}/corrections');
      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'X-API-Key': apiKey!,
        },
        body: json.encode({
          'field': _selectedField,
          'value': value,
          if (_noteCtrl.text.trim().isNotEmpty) 'source_note': _noteCtrl.text.trim(),
        }),
      ).timeout(const Duration(seconds: 15));

      if (!mounted) return;
      if (response.statusCode == 200) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Correction submitted — thank you!'),
          behavior: SnackBarBehavior.floating,
        ));
      } else {
        final body = json.decode(response.body);
        setState(() {
          _error = body['detail']?.toString() ?? 'Submission failed (${response.statusCode})';
          _submitting = false;
        });
      }
    } catch (e) {
      setState(() { _error = e.toString(); _submitting = false; });
    }
  }

  Future<String?> _promptRegister() async {
    final emailCtrl = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        bool registering = false;
        String? regError;
        return StatefulBuilder(builder: (ctx, setDialogState) {
          return AlertDialog(
            title: const Text('Create a free contributor account'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enter your email to get a free API key. This lets us track and review corrections.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                ),
                if (regError != null) ...[
                  const SizedBox(height: 8),
                  Text(regError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: registering ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: registering
                    ? null
                    : () async {
                        setDialogState(() { registering = true; regError = null; });
                        try {
                          final result = await ApiKeyService.instance.register(emailCtrl.text);
                          if (ctx.mounted) Navigator.pop(ctx, result.apiKey);
                        } catch (e) {
                          setDialogState(() {
                            registering = false;
                            regError = e.toString();
                          });
                        }
                      },
                child: registering
                    ? const SizedBox(width: 16, height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Register'),
              ),
            ],
          );
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              const Icon(Icons.edit_note),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Suggest a correction',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              ),
            ]),
            const SizedBox(height: 4),
            Text(widget.stall.name,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                )),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: _selectedField,
              decoration: const InputDecoration(
                labelText: 'What needs correcting?',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: _fields.entries
                  .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                  .toList(),
              onChanged: (v) {
                setState(() => _selectedField = v!);
                _prefillCurrentValue();
              },
            ),
            const SizedBox(height: 14),
            if (_selectedField == 'is_closed')
              SwitchListTile(
                title: const Text('This stall is permanently closed'),
                value: _valueCtrl.text == 'true',
                onChanged: (v) => setState(() => _valueCtrl.text = v ? 'true' : 'false'),
                contentPadding: EdgeInsets.zero,
              )
            else
              TextField(
                controller: _valueCtrl,
                maxLines: _selectedField == 'opening_hours' ? 3 : 1,
                decoration: InputDecoration(
                  labelText: 'Correct value',
                  border: const OutlineInputBorder(),
                  helperText: _selectedField == 'cuisine_type'
                      ? 'E.g. CHINESE_MIXED, MALAY, INDIAN_SOUTH…'
                      : _selectedField == 'opening_hours'
                          ? 'E.g. Mon–Fri: 6am–3pm, Sat–Sun: 6am–2pm'
                          : null,
                ),
              ),
            const SizedBox(height: 14),
            TextField(
              controller: _noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Source / note (optional)',
                hintText: 'E.g. "Visited 5 Jun 2026" or "From their Facebook page"',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.note_outlined),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
            ],
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _submitting ? null : _submit,
                icon: _submitting
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send_outlined),
                label: Text(_submitting ? 'Submitting…' : 'Submit correction'),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Corrections are reviewed before going live.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
