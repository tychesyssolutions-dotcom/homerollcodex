import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';
import 'contacts_screen.dart';
import 'vendor_detail_screen.dart';
import 'vendor_form_screen.dart';

class VendorsScreen extends StatelessWidget {
  const VendorsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);

    return Scaffold(
      appBar: AppBar(
        title: Text(l('vendors'),
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        actions: [
          // Plumber, electrician, doctor... and the emergency numbers.
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: OutlinedButton.icon(
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const ContactsScreen())),
              icon: const Icon(Icons.contact_phone_outlined),
              label: Text(l('contactsTitle')),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context,
            MaterialPageRoute(builder: (_) => const VendorFormScreen())),
        icon: const Icon(Icons.add),
        label: Text(l('add')),
      ),
      body: s.vendors.isEmpty
          ? Center(child: Text(l('noVendors')))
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
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    leading: CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      foregroundColor: AppColors.primary,
                      child: Text(workPicture(v.presetKey, v.kind), style: const TextStyle(fontSize: 22)),
                    ),
                    title: Text(v.fullName(s.lang),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(stopped
                        ? l('stoppedOn').replaceAll(
                            '{d}', shortDate(s.lang, DateTime.parse(v.endDate)))
                        : l('kind_${v.kind.name}')),
                    trailing: Text(rupees(owed < 0 ? 0 : owed),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => VendorDetailScreen(vendorId: v.id!))),
                  ),
                );
              },
            ),
    );
  }
}
