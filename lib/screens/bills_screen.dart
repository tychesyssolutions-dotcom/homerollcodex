import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../billing.dart' show roundRupees;
import '../strings.dart';
import '../theme.dart';
import 'bill_screen.dart';
import 'today_screen.dart' show vendorNeedsRate;

class BillsScreen extends StatefulWidget {
  const BillsScreen({super.key, this.embedded = false});

  /// Inside the Payments tab: no own title bar.
  final bool embedded;

  @override
  State<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends State<BillsScreen> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = context.read<AppState>().now();
    _month = DateTime(now.year, now.month);
  }

  Future<void> _change(AppState s, int delta) async {
    final m = DateTime(_month.year, _month.month + delta);
    final now = s.now();
    if (m.isAfter(DateTime(now.year, now.month))) return;
    await s.ensureMonth(m);
    if (!mounted) return;
    setState(() => _month = m);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final now = s.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    final vendors = s.vendors;

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(
              title: Text(l('bills'),
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Row(
            children: [
              IconButton(onPressed: () => _change(s, -1), icon: const Icon(Icons.chevron_left)),
              Expanded(
                child: Text(
                  '${monthNames[s.lang]![_month.month - 1]} ${_month.year}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                  onPressed: isCurrent ? null : () => _change(s, 1),
                  icon: const Icon(Icons.chevron_right)),
            ],
          ),
          const SizedBox(height: 8),
          HeroCard(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                Expanded(
                  child: Text(l('helpersStillToPay').toUpperCase(),
                      style: TextStyle(
                          color: AppColors.gold,
                          fontSize: 12,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700)),
                ),
                Text(rupees(s.totalDue(_month)),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final v in vendors) ...[
            Builder(builder: (context) {
              final periodMonth = s.periodMonthInView(v, _month);
              final bill = s.billFor(v, periodMonth);
              final previous = s.previousBalanceFor(v, periodMonth);
              final total = roundRupees(bill.due + previous);
              // Hide helpers with nothing this period and nothing carried.
              if (bill.daysCounted == 0 && bill.gross == 0 && previous == 0) {
                return const SizedBox.shrink();
              }
              final paid = total <= 0;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(v.fullName(s.lang),
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${periodText(s.lang, bill.period.start, bill.period.end)} · '
                        '${l('earned')}: ${rupees(bill.gross.roundToDouble())}'
                        '${previous > 0 ? ' · ${l('previousDue')} ${rupees(previous)}' : ''}'),
                    // Paid ahead shows as such, not as a bare ₹0.
                    trailing: Text(
                      vendorNeedsRate(v)
                          ? l('noPriceYet')
                          : total < -0.5
                              ? l('aheadX').replaceAll('{x}', rupees((-total).roundToDouble()))
                              : paid
                                  ? l('settledTick')
                                  : rupees(total.roundToDouble()),
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: vendorNeedsRate(v)
                              ? AppColors.muted
                              : paid
                                  ? AppColors.success
                                  : AppColors.ink),
                    ),
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => BillScreen(vendorId: v.id!, month: periodMonth))),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
