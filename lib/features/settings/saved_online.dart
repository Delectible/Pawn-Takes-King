import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/online.dart';
import '../../core/store.dart';
import '../../ui/look.dart';
import '../games/chess_com.dart';

/// What's kept on our server, under which name, and on which devices.
class SavedOnline extends StatefulWidget {
  const SavedOnline({super.key});
  @override
  State<SavedOnline> createState() => _SavedOnlineState();
}

class _SavedOnlineState extends State<SavedOnline> {
  @override
  void initState() {
    super.initState();
    unawaited(Online.it?.sync().then((_) => Online.it?.look()));
  }

  static String _ago(int at) {
    final m = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(at)).inMinutes;
    return m < 1 ? 'just now' : m < 60 ? '$m ${m == 1 ? 'minute' : 'minutes'} ago' : dayAgo(at, DateTime.now());
  }

  @override
  Widget build(BuildContext context) {
    final o = Online.it;
    if (o == null) return const SizedBox();
    return ListenableBuilder(
      listenable: Listenable.merge([o, Store.it]),
      builder: (context, _) {
        final t = context.type, name = Store.it.name;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const SizedBox(height: 18),
          Text('Saved online', style: t.titleLarge),
          const SizedBox(height: 4),
          Text(
            o.toStart
                ? 'Not saved online yet: the server didn’t answer. It’s tried again by itself.'
                : !o.on
                ? '${o.gone ? 'The online copy was deleted from another device. ' : ''}Off: your training is on this device only.${name.isEmpty ? o.off ? ' To save it online, connect Chess.com first.' : ' Connect Chess.com to have it on every device.' : ''}'
                : name.isEmpty
                ? 'On, but no name opens it. Connect Chess.com to have it on your other devices.'
                : 'On. Type $name in this app on any device to open this training. No password, so anyone who types it can.',
            style: t.bodyMedium,
          ),
          if (o.on) ...[
            const SizedBox(height: 6),
            Text(
              o.failed ? 'The server didn’t answer. It’s safe on this device, and goes up later.' : o.savedAt == null ? 'Saving…' : 'Saved ${_ago(o.savedAt!)}.',
              style: t.bodyMedium!.copyWith(fontWeight: FontWeight.w700),
            ),
            if (o.devices.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Open on', style: t.titleMedium),
              for (final d in o.devices)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Text('${d.kind}, ${d.here ? 'this one' : _ago(d.seen.millisecondsSinceEpoch)}', style: t.bodyMedium),
                ),
            ],
          ],
          if (o.on || name.isNotEmpty) ...[
            const SizedBox(height: 10),
            Align(alignment: Alignment.centerLeft, child: o.on ? Btn('Stop saving online', o.busy ? null : () => _stop(context), quiet: true) : Btn('Save online', o.busy ? null : () => _start(context))),
          ],
        ]);
      },
    );
  }

  Future<void> _start(BuildContext context) async {
    if (await Online.it!.open(Store.it.name)) return;
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The server can’t be reached. Try again in a while.')));
  }

  Future<void> _stop(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Stop saving online?'),
        content: const Text('The online copy is deleted, for all your devices. Each keeps what’s on it now, and they no longer share.'),
        actions: [Btn('Keep saving', () => Navigator.pop(c, false), quiet: true), Btn('Stop and delete it', () => Navigator.pop(c, true))],
      ),
    );
    if (!(sure ?? false) || await Online.it!.stop()) return;
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The server can’t be reached, so nothing changed. Try again in a while.')));
  }
}
