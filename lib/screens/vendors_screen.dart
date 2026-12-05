import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart' show VendorKind;
import '../strings.dart';
import '../theme.dart';
import 'days_flow_screen.dart';
import 'today_screen.dart' show KindIcon, vendorNeedsRate;
import 'vendor_detail_screen.dart';
import 'vendor_form_screen.dart';
import 'settings_screen.dart' show SettingsScreen;

class VendorsScreen extends StatelessWidget {
  const VendorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);

    return Scaffold(
      appBar: AppBar(
        actions: [
          if (s.vendors.isNotEmpty)
            // Labelled: a suitcase alone does not say "mark several days".
            TextButton.icon(
              icon: const Icon(Icons.date_range_outlined),
              label: Text(l('severalDays')),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const DaysFlowScreen())),
            ),
        ],
        title:
            Text(l('vendors'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
      ),
      floatingActionButton: s.vendors.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const VendorFormScreen())),
              icon: const Icon(Icons.add),
              label: Text(l('add')),
            ),
      body: s.vendors.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(l('noVendors'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text(l('addFirst'),
                            textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          onPressed: () => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => const VendorFormScreen())),
                          icon: const Icon(Icons.add),
                          label: Text(l('addHelper')),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              itemCount: s.vendors.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final v = s.vendors[i];
                final owed = s.outstandingFor(v);
                final stopped = !v.worksOn(s.now());
                return Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: KindIcon(v.kind, preset: v.presetKey, color: helperColor(v.id)),
                    title: Text(v.fullName(s.lang),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(stopped
                        ? l('stoppedOn')
                            .replaceAll('{d}', shortDate(s.lang, DateTime.parse(v.endDate)))
                        : l('kind_${v.kind.name}')),
                    // Shrinks with large text rather than overflowing the row.
                    trailing: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 130),
                      child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                    Text(
                        vendorNeedsRate(v)
                            ? l(v.kind == VendorKind.staff ? 'salaryNotSet' : 'noRateYet')
                            : owed < -0.5
                                ? l('aheadX').replaceAll('{x}', rupees((-owed).roundToDouble()))
                                : owed > 0.5
                                    ? rupees(owed.roundToDouble())
                                    : l('settledTick'),
                        style: TextStyle(
                            fontFamily: amountFont,
                            fontSize: vendorNeedsRate(v) ? 14 : 16,
                            fontWeight: FontWeight.w700,
                            color: owed > 0.5 && !vendorNeedsRate(v) ? AppColors.ink : AppColors.muted)),
                    if (!vendorNeedsRate(v) && owed > 0.5)
                      Text(l('toGiveLabel'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                    ),
                    ),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: v.id!))),
                  ),
                );
              },
            ),
    );
  }
}
