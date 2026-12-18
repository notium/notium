import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../core/log/app_log.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/empty_state.dart';

/// Journaux (S15) : les lignes d'un jour, la plus récente en premier, avec
/// le choix du jour parmi ceux qui ont un journal (7 au plus, D-20).
class LogsScreen extends StatefulWidget {
  const LogsScreen({super.key});

  @override
  State<LogsScreen> createState() => _LogsScreenState();
}

class _LogsScreenState extends State<LogsScreen> {
  late final AppLog _log = NotesScope.read(context).log;
  late final Future<List<DateTime>> _days = _log.days();
  DateTime? _day;
  Future<List<LogEntry>>? _entries;

  void _select(DateTime day) => setState(() {
    _day = day;
    _entries = _log.read(day);
  });

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _date(DateTime d) =>
      '${_two(d.day)}/${_two(d.month)}/${d.year}';

  static String _time(DateTime t) =>
      '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

  static String _line(LogEntry e) =>
      [_time(e.time), e.level.toUpperCase(), e.event, ?e.detail].join('  ');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.logsTitle),
        actions: [
          if (_entries != null)
            IconButton(
              key: const Key('logs-copy'),
              tooltip: l10n.logsCopy,
              icon: const Icon(Icons.copy),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final entries = await _entries!;
                await Clipboard.setData(
                  ClipboardData(text: entries.map(_line).join('\n')),
                );
                messenger.showSnackBar(
                  SnackBar(content: Text(l10n.logsCopied)),
                );
              },
            ),
        ],
      ),
      body: FutureBuilder(
        future: _days,
        builder: (context, days) {
          if (!days.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          if (days.data!.isEmpty) {
            return EmptyState(icon: Icons.receipt_long, message: l10n.logsNone);
          }
          if (_day == null) {
            // Le jour le plus récent, au premier affichage.
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => mounted && _day == null ? _select(days.data!.first) : null,
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Text(
                  l10n.logsPrivacy,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final day in days.data!)
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: ChoiceChip(
                          key: ValueKey('logs-day-${_date(day)}'),
                          label: Text(_date(day)),
                          selected: day == _day,
                          onSelected: (_) => _select(day),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: FutureBuilder(
                  future: _entries,
                  builder: (context, entries) {
                    if (!entries.hasData) return const SizedBox.shrink();
                    if (entries.data!.isEmpty) {
                      return EmptyState(
                        icon: Icons.receipt_long,
                        message: l10n.logsEmpty,
                      );
                    }
                    return ListView.builder(
                      itemCount: entries.data!.length,
                      itemBuilder: (context, i) {
                        final e = entries.data![i];
                        final error = e.level == 'error';
                        return ListTile(
                          dense: true,
                          leading: Icon(
                            error ? Icons.error_outline : Icons.info_outline,
                            color: error
                                ? Theme.of(context).colorScheme.error
                                : null,
                          ),
                          title: Text('${_time(e.time)}  ${e.event}'),
                          subtitle: e.detail == null
                              ? null
                              : SelectableText(
                                  e.detail!,
                                  style: const TextStyle(fontFamily: 'AppCode'),
                                ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
