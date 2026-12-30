import 'dart:async';

import 'package:appactor/appactor.dart';
import 'package:flutter/material.dart';

import '../../widgets/info_row.dart';
import '../../widgets/section_card.dart';

class ScreensTab extends StatefulWidget {
  const ScreensTab({
    super.key,
    required this.ready,
    required this.onLog,
  });

  final bool ready;
  final void Function(String message) onLog;

  @override
  State<ScreensTab> createState() => _ScreensTabState();
}

class _ScreensTabState extends State<ScreensTab> {
  final _previewController = TextEditingController();
  final _placementController = TextEditingController();
  StreamSubscription<AppActorScreenEvent>? _eventSub;

  AppActorScreenEnvironment _environment = AppActorScreenEnvironment.production;
  String _status = 'Not configured';
  String _lastEvent = 'None';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _eventSub = AppActorUI.instance.onScreenEvent.listen((event) {
      if (!mounted) return;
      setState(() {
        _lastEvent = event.toString();
      });
      widget.onLog('Screen event: $event');
    });
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _previewController.dispose();
    _placementController.dispose();
    super.dispose();
  }

  Future<void> _run(String label, Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on ArgumentError catch (e) {
      if (!mounted) return;
      setState(() => _status = '$label invalid: ${e.message}');
    } on AppActorError catch (e) {
      if (!mounted) return;
      setState(() => _status = '$label error (${e.code}): ${e.message}');
      widget.onLog('$label error: ${e.message}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _configure() => _run('Configure UI', () async {
        await AppActorUI.instance.configure(environment: _environment);
        if (!mounted) return;
        final info = await AppActorUI.instance.getBridgeInfo();
        if (!mounted) return;
        setState(() {
          _status =
              'Configured (${_environment.wireValue}, bridge v${info.contractVersion})';
        });
        widget.onLog('UI configured: ${_environment.wireValue}');
      });

  Future<void> _openPreview() => _run('Preview', () async {
        final input = _previewController.text.trim();
        if (input.isEmpty) {
          throw ArgumentError('Preview link or token must not be blank.');
        }
        await AppActorUI.instance.configure(environment: _environment);
        if (!mounted) return;
        await AppActorUI.instance.presentPreview(input);
        if (!mounted) return;
        setState(() {
          _status = AppActorUI.instance.isPresenting
              ? 'Presenting preview'
              : 'Preview dismissed';
        });
        widget.onLog('Presented preview');
      });

  Future<void> _openPlacement() => _run('Placement', () async {
        final key = _placementController.text.trim();
        if (key.isEmpty) {
          throw ArgumentError('Placement key must not be blank.');
        }
        await AppActorUI.instance.configure(environment: _environment);
        if (!mounted) return;
        await AppActorUI.instance.presentPlacement(key);
        if (!mounted) return;
        setState(() {
          _status = AppActorUI.instance.isPresenting
              ? 'Presenting placement ($key)'
              : 'Placement dismissed ($key)';
        });
        widget.onLog('Presented placement $key');
      });

  Future<void> _dismiss() => _run('Dismiss', () async {
        final dismissed = await AppActorUI.instance.dismiss();
        if (!mounted) return;
        setState(() {
          _status = dismissed ? 'Dismissed' : 'No active screen to dismiss';
        });
      });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          title: 'Screen Bridge',
          children: [
            InfoRow('SDK Ready', widget.ready ? 'Yes' : 'No'),
            InfoRow('Status', _status),
            InfoRow('Last Event', _lastEvent),
            const SizedBox(height: 8),
            SegmentedButton<AppActorScreenEnvironment>(
              segments: const [
                ButtonSegment(
                  value: AppActorScreenEnvironment.production,
                  label: Text('Production'),
                ),
                ButtonSegment(
                  value: AppActorScreenEnvironment.sandbox,
                  label: Text('Sandbox'),
                ),
              ],
              selected: {_environment},
              onSelectionChanged: _busy
                  ? null
                  : (selection) {
                      setState(() => _environment = selection.first);
                    },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: _busy ? null : _configure,
                  child: const Text('Configure UI'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : _dismiss,
                  child: const Text('Dismiss'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Open Screen',
          children: [
            TextField(
              controller: _previewController,
              decoration: const InputDecoration(
                labelText: 'Preview Link or Token',
                border: OutlineInputBorder(),
              ),
              autocorrect: false,
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _openPreview,
              child: const Text('Open Screen'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _placementController,
              decoration: const InputDecoration(
                labelText: 'Placement Key',
                border: OutlineInputBorder(),
              ),
              autocorrect: false,
            ),
            const SizedBox(height: 8),
            FilledButton.tonal(
              onPressed: _busy ? null : _openPlacement,
              child: const Text('Open Placement'),
            ),
          ],
        ),
      ],
    );
  }
}
