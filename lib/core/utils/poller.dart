import 'dart:async';

import 'package:flutter/widgets.dart';

/// Sondeo periódico que:
///  - no corre con la app en segundo plano (ahí avisan las push), y
///  - no encima peticiones: si la anterior sigue esperando (Render despertando tarda
///    hasta 45 s), se salta el turno en vez de mandar otra.
/// Al volver a primer plano refresca una vez de inmediato.
class Poller {
  Poller(this.every, this.task) {
    _timer = Timer.periodic(every, (_) => tick());
    _lifecycle = AppLifecycleListener(onResume: tick);
  }

  final Duration every;
  final Future<void> Function() task;
  late final Timer _timer;
  late final AppLifecycleListener _lifecycle;
  bool _running = false;

  bool get _foreground {
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  void tick() {
    if (_running || !_foreground) return;
    _running = true;
    task().catchError((_) {}).whenComplete(() => _running = false);
  }

  void cancel() {
    _timer.cancel();
    _lifecycle.dispose();
  }
}
