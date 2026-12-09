import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';

/// Observes completed pointer taps on controls without consuming their events.
class ButtonTapObserver {
  ButtonTapObserver({required this.enabled, required this.onTap});

  final bool Function() enabled;
  final VoidCallback onTap;
  final _presses = <int, (RenderSemanticsAnnotations, Offset, Duration)>{};
  bool _active = false;

  void attach() {
    _active = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_pointer);
  }

  void dispose() {
    _active = false;
    _presses.clear();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_pointer);
  }

  RenderSemanticsAnnotations? _controlAt(PointerEvent event) {
    final hits = HitTestResult();
    WidgetsBinding.instance.hitTestInView(hits, event.position, event.viewId);
    for (final hit in hits.path) {
      final target = hit.target;
      if (target is! RenderSemanticsAnnotations) continue;
      final properties = target.properties;
      final role = properties.role;
      final control =
          properties.button == true ||
          properties.toggled != null ||
          properties.checked != null ||
          role == SemanticsRole.tab ||
          role == SemanticsRole.menuItem ||
          role == SemanticsRole.menuItemCheckbox;
      if (!control) continue;
      return properties.enabled == false ? null : target;
    }
    return null;
  }

  void _pointer(PointerEvent event) {
    if (!enabled()) {
      _presses.clear();
      return;
    }
    if (event is PointerDownEvent && event.buttons == kPrimaryButton) {
      final control = _controlAt(event);
      if (control != null) {
        _presses[event.pointer] = (control, event.position, event.timeStamp);
      }
    } else if (event is PointerMoveEvent) {
      final press = _presses[event.pointer];
      if (press != null && (event.position - press.$2).distance > kTouchSlop) {
        _presses.remove(event.pointer);
      }
    } else if (event is PointerCancelEvent) {
      _presses.remove(event.pointer);
    } else if (event is PointerUpEvent) {
      final press = _presses.remove(event.pointer);
      if (press == null ||
          event.timeStamp - press.$3 >= kLongPressTimeout ||
          (event.position - press.$2).distance > kTouchSlop ||
          !identical(_controlAt(event), press.$1))
        return;
      // Let the tapped control run its own callback and update the screen first.
      final binding = WidgetsBinding.instance;
      binding.addPostFrameCallback((_) {
        if (_active && enabled()) onTap();
      });
      binding.ensureVisualUpdate();
    }
  }
}
