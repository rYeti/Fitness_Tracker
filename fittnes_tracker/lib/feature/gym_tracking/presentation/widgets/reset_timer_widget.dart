import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:ForgeForm/core/design_tokens.dart';
import 'package:ForgeForm/l10n/app_localizations.dart';

/// A countdown timer widget for rest periods between sets
class RestTimerWidget extends StatefulWidget {
  final int defaultSeconds;
  final VoidCallback? onTimerComplete;
  const RestTimerWidget({
    super.key,
    this.defaultSeconds = 90,
    this.onTimerComplete,
  });
  @override
  State<RestTimerWidget> createState() => _RestTimerWidgetState();
}

class _RestTimerWidgetState extends State<RestTimerWidget>
    with WidgetsBindingObserver {
  Timer? _timer;
  int _remainingSeconds = 0;
  bool _isRunning = false;
  DateTime? _endTime;
  final AudioPlayer _audioPlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.defaultSeconds;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _audioPlayer.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _playCompleteSound() async {
    await _audioPlayer.play(AssetSource('sounds/timer_complete.wav'));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isRunning && _endTime != null) {
      final remaining = _endTime!.difference(DateTime.now()).inSeconds;
      if (remaining <= 0) {
        _timer?.cancel();
        setState(() {
          _remainingSeconds = 0;
          _isRunning = false;
          _endTime = null;
        });
        _playCompleteSound();
        widget.onTimerComplete?.call();
      } else {
        setState(() => _remainingSeconds = remaining);
      }
    }
  }

  void _startTimer() {
    if (_isRunning) return;
    _endTime = DateTime.now().add(Duration(seconds: _remainingSeconds));
    setState(() => _isRunning = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_endTime == null) return;
      final remaining = _endTime!.difference(DateTime.now()).inSeconds;
      if (remaining > 0) {
        setState(() => _remainingSeconds = remaining);
      } else {
        _timer?.cancel();
        setState(() {
          _remainingSeconds = 0;
          _isRunning = false;
          _endTime = null;
        });
        _playCompleteSound();
        widget.onTimerComplete?.call();
      }
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    setState(() {
      _isRunning = false;
      _endTime = null;
    });
  }

  void _resetTimer() {
    _timer?.cancel();
    setState(() {
      _remainingSeconds = widget.defaultSeconds;
      _isRunning = false;
      _endTime = null;
    });
  }

  void _addTime(int seconds) {
    setState(() {
      _remainingSeconds = (_remainingSeconds + seconds).clamp(0, 3600);
      if (_isRunning && _endTime != null) {
        _endTime = _endTime!.add(Duration(seconds: seconds));
      }
    });
  }

  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;

    return '${minutes.toString().padLeft(2, '0')}:'
        '${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final progress = _remainingSeconds / widget.defaultSeconds;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            l10n.restTimer,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16), // Circular progress indicator with time
          SizedBox(
            width: 120,
            height: 120,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 120,
                  height: 120,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 8,
                    backgroundColor: theme.colorScheme.surfaceContainerHighest,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _remainingSeconds <= 10
                          ? ForgeColors.statusBadFor(Theme.of(context).brightness)
                          : theme.colorScheme.primary,
                    ),
                  ),
                ),
                Text(
                  _formatTime(_remainingSeconds),
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: _remainingSeconds <= 10 ? ForgeColors.statusBadFor(Theme.of(context).brightness) : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16), // Control buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (!_isRunning) ...[
                FilledButton.icon(
                  onPressed: _startTimer,
                  icon: const Icon(Icons.play_arrow),
                  label: Text(l10n.startTimer),
                  style: FilledButton.styleFrom(
                    // The darker tones in either theme: white text sits on the fill,
                    // and the raw tones measure 3.3 (green) and 2.0 (amber).
                    backgroundColor: ForgeColors.statusOkOnLight,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: _resetTimer,
                  icon: const Icon(Icons.refresh),
                  label: Text(l10n.resetTimer),
                ),
              ] else ...[
                FilledButton.icon(
                  onPressed: _stopTimer,
                  icon: const Icon(Icons.pause),
                  label: Text(l10n.pauseTimer),
                  style: FilledButton.styleFrom(
                    backgroundColor: ForgeColors.statusWarnOnLight,
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () {
                    _stopTimer();
                    _resetTimer();
                  },
                  child: Text(l10n.stopTimer),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12), // Quick time adjust buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildTimeButton('-30s', () => _addTime(-30)),
              const SizedBox(width: 8),
              _buildTimeButton('-15s', () => _addTime(-15)),
              const SizedBox(width: 8),
              _buildTimeButton('+15s', () => _addTime(15)),
              const SizedBox(width: 8),
              _buildTimeButton('+30s', () => _addTime(30)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeButton(String label, VoidCallback onPressed) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        minimumSize: const Size(60, 36),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }
}

/// Show rest timer as a bottom sheet
void showRestTimer(BuildContext context, {int defaultSeconds = 90}) {
  showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    builder:
        // The one modal sheet in the app without a SafeArea: on a phone using
        // gesture navigation its controls sat under the home indicator.
        (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: RestTimerWidget(
              defaultSeconds: defaultSeconds,
              onTimerComplete: () {
                final l10n = AppLocalizations.of(context)!;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n.restTimeComplete),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
            ),
          ),
        ),
  );
}
