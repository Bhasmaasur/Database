import 'dart:async';

import 'package:dbui_components/components/liquid_selector.dart';
import 'package:dbui_components/components/loading/loading_component.dart';
import 'package:dbui_components/theme/colors.dart';
import 'package:dbui_components/theme/motion.dart';
import 'package:dbui_components/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

class ToggleSwitchComponent extends StatefulWidget {
  const ToggleSwitchComponent({
    super.key,
    required this.selected,
    required this.onChanged,
    this.showStateIcon = false,
    this.loadingDelay = const Duration(milliseconds: 300),
    this.minimumFeedbackDuration = const Duration(milliseconds: 200),
    this.successDuration = const Duration(seconds: 2),
  }) : _value = null;

  ToggleSwitchComponent.async({
    super.key,
    required ValueGetter<bool> value,
    required FutureOr<void> Function() onChanged,
    this.showStateIcon = true,
    this.loadingDelay = const Duration(milliseconds: 300),
    this.minimumFeedbackDuration = const Duration(milliseconds: 200),
    this.successDuration = const Duration(seconds: 2),
  }) : selected = value(),
       _value = value,
       onChanged = ((_) => onChanged());

  final bool selected;
  final FutureOr<void> Function(bool selected)? onChanged;
  final bool showStateIcon;
  final Duration loadingDelay;
  final Duration minimumFeedbackDuration;
  final Duration successDuration;
  final ValueGetter<bool>? _value;

  @override
  State<ToggleSwitchComponent> createState() => _ToggleSwitchComponentState();
}

class _ToggleSwitchComponentState extends State<ToggleSwitchComponent> {
  bool? _selected;
  _ToggleSwitchExecutionState _executionState =
      _ToggleSwitchExecutionState.idle;
  Timer? _loadingTimer;
  Timer? _successTimer;
  bool _isUpdating = false;

  @override
  void initState() {
    super.initState();
    _selected = _currentValue();
  }

  @override
  void didUpdateWidget(covariant ToggleSwitchComponent oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newValue = _currentValue();
    if (_selected != newValue && !_isUpdating) {
      _selected = newValue;
    }
  }

  @override
  void dispose() {
    _loadingTimer?.cancel();
    _successTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.componentColors;
    final enabled = widget.onChanged != null && !_isUpdating;
    final selected = _selected ?? widget.selected;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showStateIcon) ...[
          Padding(
            padding: const EdgeInsets.only(right: 2),
            child: AnimatedSwitcher(
              duration: Motion.standard,
              switchInCurve: Curves.easeInExpo,
              switchOutCurve: Curves.easeOutExpo,
              child: ExcludeSemantics(child: _stateIcon(colors)),
            ),
          ),
        ],
        GlassSwitch(
          value: selected,
          onChanged: enabled ? _handleChanged : null,
        ),
      ],
    );
  }

  bool _currentValue() => widget._value?.call() ?? widget.selected;

  Widget _stateIcon(ColorTokens colors) {
    return switch (_executionState) {
      _ToggleSwitchExecutionState.idle => const SizedBox(
        key: ValueKey('toggle-state-idle'),
        width: 24,
      ),
      _ToggleSwitchExecutionState.inProgress => const SizedBox.square(
        key: ValueKey('toggle-state-loading'),
        dimension: 22,
        child: LoadingComponent(size: LoadingComponentSize.small),
      ),
      _ToggleSwitchExecutionState.successful => Padding(
        key: const ValueKey('toggle-state-success'),
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Icon(Icons.check_outlined, size: 22, color: colors.primary),
      ),
    };
  }

  Future<void> _handleChanged(bool nextValue) async {
    if (!mounted || widget.onChanged == null) {
      return;
    }

    _loadingTimer?.cancel();
    _successTimer?.cancel();
    setState(() {
      _isUpdating = true;
      _selected = nextValue;
      _executionState = _ToggleSwitchExecutionState.idle;
    });

    _loadingTimer = Timer(widget.loadingDelay, () {
      if (!mounted) {
        return;
      }
      setState(() {
        _executionState = _ToggleSwitchExecutionState.inProgress;
      });
    });

    final stopwatch = Stopwatch()..start();
    try {
      await widget.onChanged!(nextValue);
    } catch (_) {
      await _waitForMinimumFeedback(stopwatch);
      _loadingTimer?.cancel();
      if (!mounted) {
        return;
      }
      setState(() {
        _selected = _currentValue();
        _executionState = _ToggleSwitchExecutionState.idle;
        _isUpdating = false;
      });
      return;
    }

    await _waitForMinimumFeedback(stopwatch);
    _loadingTimer?.cancel();
    if (!mounted) {
      return;
    }

    final confirmedValue = _currentValue();
    setState(() {
      if (_selected == confirmedValue) {
        if (_executionState == _ToggleSwitchExecutionState.inProgress) {
          _executionState = _ToggleSwitchExecutionState.successful;
          _successTimer = Timer(widget.successDuration, () {
            if (!mounted) {
              return;
            }
            setState(() {
              _executionState = _ToggleSwitchExecutionState.idle;
            });
          });
        } else {
          _executionState = _ToggleSwitchExecutionState.idle;
        }
      } else {
        _selected = confirmedValue;
        _executionState = _ToggleSwitchExecutionState.idle;
      }
      _isUpdating = false;
    });
  }

  Future<void> _waitForMinimumFeedback(Stopwatch stopwatch) async {
    final remaining =
        widget.minimumFeedbackDuration -
        Duration(milliseconds: stopwatch.elapsedMilliseconds);
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }
  }
}

enum _ToggleSwitchExecutionState { idle, inProgress, successful }
