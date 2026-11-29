// Deleted items: everything deleted in the last 30 days, with Bring back.

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';

class BinScreen extends StatelessWidget {
  const BinScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final today = s.now();

    Future<void> emptyAll() async {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l('binEmptyQ')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.warn),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l('delete'))),
          ],
        ),
      );
      if (yes == true) await s.emptyBin();
    }

    return Scaffold(
      appBar: AppBar(title: Text(l('binTitle'))),
      // Rebuilt on every change (AppState notifies), so the list is fresh.
      body: FutureBuilder(
        future: s.binItems(),
        builder: (context, snap) {
          final items = snap.data;
          if (items == null) return const Center(child: CircularProgressIndicator());
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              Text(l('binSub'), style: TextStyle(fontSize: 15, color: AppColors.muted)),
              const SizedBox(height: 14),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Text('🗑️\n\n${l('binEmpty')}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 16, color: AppColors.muted)),
                )
              else ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: AppDecor.card(radius: 18),
                  child: Column(
                    children: [
                      for (var i = 0; i < items.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: AppColors.divider),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(items[i].label,
                                        style: const TextStyle(
                                            fontSize: 16, fontWeight: FontWeight.w700)),
                                    Text(l('binKind_${items[i].kind}'),
                                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                                    Text(
                                        l('binDaysLeft')
                                            .replaceAll('{d}', shortDate(s.lang, items[i].at))
                                            .replaceAll('{n}',
                                                '${(AppState.binDays - DateTime(today.year, today.month, today.day).difference(DateTime(items[i].at.year, items[i].at.month, items[i].at.day)).inDays).clamp(0, AppState.binDays)}'),
                                        style: TextStyle(fontSize: 13, color: AppColors.muted)),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton(
                                onPressed: () async {
                                  final messenger = ScaffoldMessenger.of(context);
                                  await s.restoreFromBin(items[i].id);
                                  messenger
                                    ..hideCurrentSnackBar()
                                    ..showSnackBar(SnackBar(content: Text(l('binRestored'))));
                                },
                                child: Text(l('binBring'),
                                    style: const TextStyle(fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: emptyAll,
                    child: Text(l('binEmptyNow'),
                        style: TextStyle(color: AppColors.warn, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
