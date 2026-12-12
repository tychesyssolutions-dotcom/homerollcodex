import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_lock.dart';
import '../app_state.dart';
import '../strings.dart';
import '../theme.dart';

/// Covers the app until the phone's fingerprint / face / screen lock is used.
/// Asks straight away; the button asks again if the prompt was dismissed.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _asking = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_asking) return;
    setState(() => _asking = true);
    final s = context.read<AppState>();
    var ok = await AppLock.unlock(tr(s.lang, 'unlockReason'));
    // The phone's own screen lock was removed since: there is nothing to
    // unlock with, so asking again would shut them out of their accounts
    // for good. The phone is open anyway, so let them in and switch the
    // app lock off (they can turn it on again after setting a phone lock).
    if (!ok && !await AppLock.available()) {
      await s.setLockEnabled(false);
      ok = true;
    }
    if (!mounted) return;
    setState(() { _asking = false; _failed = !ok; });
    if (ok) widget.onUnlocked();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    return Material(
      color: AppColors.ground,
      child: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  child: Icon(Icons.lock_outline, size: 44, color: AppColors.primary),
                ),
                const SizedBox(height: 20),
                Text(l('locked'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                if (_failed) Text(l('unlockHelp'), textAlign: TextAlign.center),
                const SizedBox(height: 28),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(220, 56)),
                  onPressed: _asking ? null : _unlock,
                  icon: const Icon(Icons.fingerprint),
                  label: Text(l('unlock')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
