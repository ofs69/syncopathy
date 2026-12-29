import 'package:signals/signals_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:syncopathy/app_fonts.dart';
import 'package:syncopathy/helper/effect_dispose_mixin.dart';
import 'package:syncopathy/ioc.dart';
import 'package:syncopathy/logging.dart';
import 'package:uuid/uuid.dart';

/// Something the user can do about an alert, offered as a button on it.
class AlertAction {
  final String label;
  final VoidCallback onPressed;

  /// Whether there is still anything to do. The button goes when there is not,
  /// while the alert stays as a record.
  final ReadonlySignal<bool> offered;

  const AlertAction({
    required this.label,
    required this.onPressed,
    required this.offered,
  });
}

class AlertMessage {
  final String id;
  final String message;
  final LogLevel level;
  final StackTrace stackTrace;
  final DateTime timestamp;
  final AlertAction? action;
  bool isRead;

  AlertMessage({
    required this.message,
    required this.level,
    required this.stackTrace,
    this.action,
  }) : id = const Uuid().v4(),
       timestamp = DateTime.now(),
       isRead = false;
}

class AlertManager extends ChangeNotifier {
  static const int maxAlerts = 50;
  final List<AlertMessage> _alerts = [];
  final Signal<int> unreadCount = signal(0);

  /// The latest alert that offers something to do, for [AlertPopups].
  final Signal<AlertMessage?> latestOffer = signal(null);

  List<AlertMessage> get alerts => _alerts;

  void addAlert(
    String message,
    LogLevel level, [
    StackTrace? trace,
    AlertAction? action,
  ]) {
    switch (level) {
      case LogLevel.error:
        Logger.error(message, null, trace);
      case LogLevel.warning:
        Logger.warning(message);
      case LogLevel.info:
        Logger.info(message);
      case LogLevel.debug:
        Logger.debug(message);
    }

    final alert = AlertMessage(
      message: message,
      level: level,
      stackTrace: trace ?? StackTrace.empty,
      action: action,
    );

    // The same offer made again replaces the earlier one. Several buttons
    // that read alike but each do something else would be a guessing game.
    if (action != null) {
      _alerts.removeWhere((a) => a.action != null && a.message == message);
    }
    if (_alerts.length >= maxAlerts) {
      _alerts.removeLast();
    }

    _alerts.insert(0, alert);
    _updateUnreadCount();
    notifyListeners();
    if (action != null) latestOffer.value = alert;
  }

  /// Does what [alert] offers, which settles it.
  void takeAction(AlertMessage alert) {
    removeAlert(alert.id);
    alert.action?.onPressed();
  }

  void markAsRead(String id) {
    final index = _alerts.indexWhere((a) => a.id == id);
    if (index != -1 && !_alerts[index].isRead) {
      _alerts[index].isRead = true;
      _updateUnreadCount();
      notifyListeners();
    }
  }

  void removeAlert(String id) {
    _alerts.removeWhere((a) => a.id == id);
    _updateUnreadCount();
    notifyListeners();
  }

  void clearAll() {
    _alerts.clear();
    _updateUnreadCount();
    notifyListeners();
  }

  void _updateUnreadCount() {
    unreadCount.value = _alerts.where((a) => !a.isRead).length;
  }

  static void showSuccess(String message) {
    try {
      final manager = getIt<AlertManager>();
      manager.addAlert(message, LogLevel.info);
    } catch (e) {
      debugPrint('AlertManager not yet registered: $e');
    }
  }

  static void showWarning(String message, {AlertAction? action}) {
    try {
      final manager = getIt<AlertManager>();
      manager.addAlert(message, LogLevel.warning, null, action);
    } catch (e) {
      debugPrint('AlertManager not yet registered: $e');
    }
  }

  static void showError(String message, [StackTrace? trace]) {
    try {
      final manager = getIt<AlertManager>();
      manager.addAlert(message, LogLevel.error, trace);
    } catch (e) {
      debugPrint('AlertManager not yet registered: $e');
    }
  }
}

/// Shows alerts that offer something to do as a pop-up as well.
///
/// Such an alert answers what the user just did. As a number on the bell alone
/// it would look like the click had done nothing.
class AlertPopups extends StatefulWidget {
  final Widget child;

  const AlertPopups({super.key, required this.child});

  @override
  State<AlertPopups> createState() => _AlertPopupsState();
}

class _AlertPopupsState extends State<AlertPopups> with EffectDispose {
  @override
  void initState() {
    super.initState();
    final manager = context.read<AlertManager>();
    // Only what is offered from here on, not what the panel already holds.
    var shown = manager.latestOffer.peek();
    effectAdd([
      effect(() {
        final alert = manager.latestOffer.value;
        if (alert == null || identical(alert, shown)) return;
        shown = alert;
        // An alert can be raised while widgets are being built.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _show(manager, alert);
        });
        WidgetsBinding.instance.ensureVisualUpdate();
      }),
    ]);
  }

  void _show(AlertManager manager, AlertMessage alert) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(alert.message),
          duration: const Duration(seconds: 8),
          // The panel keeps it, so it need not stay in the way.
          persist: false,
          action: SnackBarAction(
            label: alert.action!.label,
            onPressed: () => manager.takeAction(alert),
          ),
        ),
      );
  }

  @override
  void dispose() {
    effectDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AlertPanel extends StatelessWidget {
  const AlertPanel({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AlertManager>(
      builder: (context, manager, child) {
        return Drawer(
          width: 400,
          child: Column(
            children: [
              AppBar(
                title: Text(
                  manager.alerts.isEmpty
                      ? 'Alerts'
                      : 'Alerts (${manager.alerts.length})',
                ),
                automaticallyImplyLeading: false,
                actions: [
                  if (manager.alerts.isNotEmpty)
                    TextButton(
                      onPressed: manager.clearAll,
                      child: const Text('Clear All'),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Expanded(
                child: manager.alerts.isEmpty
                    ? const Center(child: Text('No alerts'))
                    : ListView.builder(
                        itemCount: manager.alerts.length,
                        itemBuilder: (context, index) {
                          final alert = manager.alerts[index];
                          return AlertItem(alert: alert);
                        },
                      ),
              ),
              // The oldest alert is dropped once the list is full; say so rather
              // than letting entries vanish silently.
              if (manager.alerts.length >= AlertManager.maxAlerts)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Text(
                    'Showing the latest ${AlertManager.maxAlerts} alerts; '
                    'older ones are discarded.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class AlertItem extends StatefulWidget {
  final AlertMessage alert;

  const AlertItem({super.key, required this.alert});

  @override
  State<AlertItem> createState() => _AlertItemState();
}

class _AlertItemState extends State<AlertItem> {
  bool _isExpanded = false;

  /// Shows just the time for today's alerts, and includes the date otherwise so
  /// alerts spanning multiple days aren't ambiguous.
  String _formatTimestamp(DateTime ts) {
    final now = DateTime.now();
    final hh = ts.hour.toString().padLeft(2, '0');
    final mm = ts.minute.toString().padLeft(2, '0');
    final isToday =
        ts.year == now.year && ts.month == now.month && ts.day == now.day;
    if (isToday) return '$hh:$mm';
    final mo = ts.month.toString().padLeft(2, '0');
    final da = ts.day.toString().padLeft(2, '0');
    return '${ts.year}-$mo-$da $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    final manager = Provider.of<AlertManager>(context, listen: false);
    final scheme = Theme.of(context).colorScheme;
    // Error maps to the theme's error role; warning/info/debug keep conventional
    // severity colors (Material has no theme role for these).
    final color = switch (widget.alert.level) {
      LogLevel.warning => Colors.orange,
      LogLevel.error => scheme.error,
      LogLevel.info => Colors.blue,
      LogLevel.debug => Colors.grey,
    };

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: widget.alert.isRead ? null : scheme.primaryContainer,
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              widget.alert.level == LogLevel.error
                  ? Icons.error_outline
                  : Icons.info_outline,
              color: color,
            ),
            title: Text(
              widget.alert.message,
              maxLines: _isExpanded ? null : 2,
              overflow: _isExpanded ? null : TextOverflow.ellipsis,
            ),
            subtitle: Text(_formatTimestamp(widget.alert.timestamp)),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, size: 20),
              tooltip: 'Dismiss',
              onPressed: () => manager.removeAlert(widget.alert.id),
            ),
            onTap: () {
              setState(() {
                _isExpanded = !_isExpanded;
              });
              if (!widget.alert.isRead) {
                manager.markAsRead(widget.alert.id);
              }
            },
          ),
          if (widget.alert.action case final action?)
            SignalBuilder(
              builder: (context) => action.offered.value
                  ? Align(
                      alignment: Alignment.centerRight,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                        child: TextButton(
                          onPressed: () => manager.takeAction(widget.alert),
                          child: Text(action.label),
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          if (_isExpanded && widget.alert.stackTrace.toString().isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: SelectableText(
                widget.alert.stackTrace.toString(),
                style: const TextStyle(fontFamily: AppFonts.mono, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}
