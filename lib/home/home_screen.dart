import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/hydration_tips.dart';
import '../services/notification_service.dart';
import '../services/reminder_scheduler.dart';
import '../settings/reminder_settings.dart';
import '../util/next_fire_time.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.initError});

  /// Non-null when app startup could not complete.
  final String? initError;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  ReminderSettings? _settings;
  bool _busy = false;
  String? _error;
  String? _tip;

  @override
  void initState() {
    super.initState();
    _error = widget.initError;
    _load();
    _loadTip();
  }

  Future<void> _loadTip() async {
    final tip = await HydrationTips.currentForHome();
    if (!mounted) return;
    setState(() => _tip = tip);
  }

  Future<void> _showNextTip() async {
    final tip = await HydrationTips.nextForHome();
    if (!mounted) return;
    setState(() => _tip = tip);
  }

  Future<void> _load() async {
    // Every path must end with non-null settings, otherwise the screen would
    // sit on the loading spinner forever.
    ReminderSettings settings;
    try {
      settings = await ReminderSettings.load();
    } catch (e) {
      settings = ReminderSettings(
        enabled: false,
        intervalMinutes: ReminderSettings.defaultIntervalMinutes,
      );
      if (mounted) setState(() => _error = 'Could not read settings: $e');
    }
    if (!mounted) return;
    setState(() => _settings = settings);

    try {
      await ReminderScheduler.instance.restoreIfNeeded();
      final refreshed = await ReminderSettings.load();
      if (!mounted) return;
      setState(() => _settings = refreshed);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not restore schedule: $e');
    }
  }

  Future<void> _setEnabled(bool enabled) async {
    final current = _settings;
    if (current == null || _busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final ReminderSettings next;
      if (enabled) {
        next = await ReminderScheduler.instance.enable(current);
        if (mounted && Platform.isAndroid) {
          await _maybeShowBatteryTip();
        }
      } else {
        next = await ReminderScheduler.instance.disable(current);
      }
      if (!mounted) return;
      setState(() => _settings = next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _maybeShowBatteryTip() async {
    if (await ReminderSettings.batteryTipShown()) return;
    if (!mounted) return;

    final openSettings = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.battery_saver_outlined),
        title: const Text('Reliable reminders'),
        content: const Text(
          'On some phones, battery optimization can delay alarms. '
          'Allow “unrestricted” battery use for Water Reminder '
          'if notifications stop while the app is closed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
    await ReminderSettings.markBatteryTipShown();
    if (openSettings == true) {
      await ReminderScheduler.instance.promptBatteryOptimizationIfNeeded();
    }
  }

  Future<void> _pickInterval(int minutes) async {
    final current = _settings;
    if (current == null || _busy) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await ReminderScheduler.instance.updateInterval(
        settings: current,
        intervalMinutes: minutes,
      );
      if (!mounted) return;
      setState(() => _settings = next);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendTestNotification() async {
    try {
      await ReminderScheduler.instance.ensurePermissions();
      await NotificationService.instance.showDrinkWaterReminder();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Test reminder sent')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not send test reminder: $e');
    }
  }

  Future<void> _pickCustomInterval() async {
    if (_busy) return;
    final value = await showDialog<int>(
      context: context,
      builder: (context) => _CustomIntervalDialog(
        initialMinutes: _settings?.intervalMinutes ??
            ReminderSettings.defaultIntervalMinutes,
      ),
    );
    if (value != null) await _pickInterval(value);
  }

  String _nextLine(ReminderSettings s) {
    if (!s.enabled || s.nextFireAt == null) return 'Next reminder: —';
    final t = s.nextFireAt!.toLocal();
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return 'Next reminder at $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = _settings;
    final isCustom =
        settings != null && !ReminderSettings.presets.contains(settings.intervalMinutes);

    return Scaffold(
      body: SafeArea(
        child: settings == null
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.water_drop,
                          size: 32,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Water Reminder',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _InfoLine(
                      icon: settings.enabled
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_off_outlined,
                      text: settings.enabled
                          ? 'Reminders on · every ${formatInterval(settings.intervalMinutes)}'
                          : 'Reminders off',
                    ),
                    const SizedBox(height: 6),
                    _InfoLine(
                      icon: Icons.schedule,
                      text: _nextLine(settings),
                    ),
                    const SizedBox(height: 24),
                    _TipCard(tip: _tip, onNext: _showNextTip),
                    const Spacer(),
                    Row(
                      children: [
                        Icon(
                          Icons.alarm,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Reminders',
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        Switch.adaptive(
                          value: settings.enabled,
                          onChanged: _busy ? null : _setEnabled,
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        Icon(
                          Icons.timer_outlined,
                          size: 20,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Text('Interval', style: theme.textTheme.titleMedium),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final preset in ReminderSettings.presets)
                          ChoiceChip(
                            label: Text('$preset min'),
                            selected: settings.intervalMinutes == preset,
                            onSelected:
                                _busy ? null : (_) => _pickInterval(preset),
                          ),
                        ChoiceChip(
                          avatar: Icon(
                            Icons.tune,
                            size: 18,
                            color: isCustom
                                ? theme.colorScheme.onSecondaryContainer
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                          label: Text(
                            isCustom
                                ? formatInterval(settings.intervalMinutes)
                                : 'Custom',
                          ),
                          selected: isCustom,
                          onSelected:
                              _busy ? null : (_) => _pickCustomInterval(),
                        ),
                      ],
                    ),
                    if (settings.intervalMinutes <
                        kPreciseIntervalThresholdMinutes) ...[
                      const SizedBox(height: 12),
                      const _InfoLine(
                        icon: Icons.info_outline,
                        text: 'Reminders under '
                            '$kPreciseIntervalThresholdMinutes minutes use '
                            'alarm-clock precision, so an alarm icon appears in '
                            'the status bar.',
                      ),
                    ],
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _busy ? null : _sendTestNotification,
                        icon: const Icon(Icons.notifications_none, size: 18),
                        label: const Text('Send a test reminder'),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 24),
                      _InfoLine(
                        icon: Icons.error_outline,
                        text: _error!,
                        color: theme.colorScheme.error,
                      ),
                    ],
                    const Spacer(),
                    if (_busy) const LinearProgressIndicator(minHeight: 2),
                  ],
                ),
              ),
      ),
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard({required this.tip, required this.onNext});

  final String? tip;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.lightbulb_outline,
                  size: 18,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Text(
                  'Why it matters',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                tip ?? '',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                  height: 1.4,
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: onNext,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Another tip'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.text,
    this.color,
  });


  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: tint),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(color: tint),
          ),
        ),
      ],
    );
  }
}

class _CustomIntervalDialog extends StatefulWidget {
  const _CustomIntervalDialog({required this.initialMinutes});

  final int initialMinutes;

  @override
  State<_CustomIntervalDialog> createState() => _CustomIntervalDialogState();
}

class _CustomIntervalDialogState extends State<_CustomIntervalDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: '${widget.initialMinutes}');
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < kMinIntervalMinutes) {
      setState(() => _errorText = 'Enter at least $kMinIntervalMinutes minute');
      return;
    }
    if (parsed > kMaxIntervalMinutes) {
      setState(() => _errorText = 'Maximum is $kMaxIntervalMinutes minutes');
      return;
    }
    Navigator.pop(context, parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      icon: const Icon(Icons.tune),
      title: const Text('Custom interval'),
      content: TextField(
        controller: _controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        autofocus: true,
        onSubmitted: (_) => _submit(),
        onChanged: (_) {
          if (_errorText != null) setState(() => _errorText = null);
        },
        decoration: InputDecoration(
          labelText: 'Minutes',
          helperText: '$kMinIntervalMinutes–$kMaxIntervalMinutes minutes',
          errorText: _errorText,
          prefixIcon: const Icon(Icons.timer_outlined),
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
