import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';
import 'days_flow_screen.dart';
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
            IconButton(
              tooltip: l('awayFromHome'),
              icon: const Icon(Icons.luggage_outlined),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const DaysFlowScreen())),
            ),
          IconButton(
            tooltip: l('settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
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
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      foregroundColor: AppColors.primary,
                      child: Text(workPicture(v.presetKey, v.kind),
                          style: const TextStyle(fontSize: 22)),
                    ),
                    title: Text(v.fullName(s.lang),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(stopped
                        ? l('stoppedOn')
                            .replaceAll('{d}', shortDate(s.lang, DateTime.parse(v.endDate)))
                        : l('kind_${v.kind.name}')),
                    trailing: Text(rupees(owed < 0 ? 0 : owed),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => VendorDetailScreen(vendorId: v.id!))),
                  ),
                );
              },
            ),
    );
  }
}
