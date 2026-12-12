import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models.dart';
import '../strings.dart';
import '../theme.dart';
import 'widgets.dart';

/// The photo of the clothes handed to the dhobi, named after the entry.
Future<File> bundlePhotoFile(int entryId) async {
  final dir = Directory('${(await getApplicationSupportDirectory()).path}/dhobi');
  if (!await dir.exists()) await dir.create(recursive: true);
  return File('${dir.path}/bundle_$entryId.jpg');
}

Future<File?> bundlePhoto(int? entryId) async {
  if (entryId == null) return null;
  final f = await bundlePhotoFile(entryId);
  return await f.exists() ? f : null;
}

/// Saves a photo of a bundle from the camera or the gallery.
Future<bool> captureBundlePhoto(AppState s, int entryId, ImageSource source, {BuildContext? context}) async {
  try {
  final shot = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 80);
  if (shot == null) return false;
  await File(shot.path).copy((await bundlePhotoFile(entryId)).path);
  // Image widgets cache by path: clear so a replaced photo shows.
  PaintingBinding.instance.imageCache.clear();
  s.notifyAll();
  return true;
  } catch (_) {
    if (context != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr(s.lang, 'photoFailed'))));
    return false;
  }
}

/// Camera or gallery?
Future<ImageSource?> askPhotoSource(BuildContext context, String lang) =>
    showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr(lang, 'takePhoto'), style: const TextStyle(fontSize: 18)),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr(lang, 'pickPhoto'), style: const TextStyle(fontSize: 18)),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );

/// Deletes every bundle photo of this dhobi (when all clothes are back).
Future<int> deleteAllBundlePhotos(AppState s, Vendor v) async {
  var n = 0;
  for (final e in s.dhobiEntriesFor(v)) {
    final f = await bundlePhoto(e.id);
    if (f != null) {
      await f.delete();
      n++;
    }
  }
  PaintingBinding.instance.imageCache.clear();
  s.notifyAll();
  return n;
}

/// Asks "Take a photo of the clothes?" and saves it for [entryId].
Future<void> offerBundlePhoto(BuildContext context, AppState s, int entryId, double pieces) async {
  String l(String k) => tr(s.lang, k);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l('dhobiPhotoQ')),
      content: Text(l('dhobiPhotoWhy').replaceAll('{n}', qtyText(pieces)),
          style: const TextStyle(fontSize: 16, height: 1.5)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('notNow'))),
        FilledButton.icon(
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.photo_camera_outlined),
          label: Text(l('takePhoto')),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await captureBundlePhoto(s, entryId, ImageSource.camera, context: context);
}

/// After clothes come back: how many are still with the dhobi, with the
/// last bundle's photo to check against.
Future<void> showReturnCheck(BuildContext context, AppState s, Vendor v, double returned) async {
  String l(String k) => tr(s.lang, k);
  final pending = s.dhobiPendingFor(v);
  final lastGiven = s.dhobiEntriesFor(v).where((e) => e.status == DayStatus.given).firstOrNull;
  final photo = await bundlePhoto(lastGiven?.id);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(pending > 0
          ? l('dhobiStillWith').replaceAll('{n}', qtyText(pending))
          : l('dhobiAllBack')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l('dhobiReturnedNow').replaceAll('{n}', qtyText(returned)),
              style: const TextStyle(fontSize: 16)),
          if (photo != null && lastGiven != null) ...[
            const SizedBox(height: 12),
            Text(
                l('dhobiCheckPhoto')
                    .replaceAll('{n}', qtyText(lastGiven.qty))
                    .replaceAll('{d}', shortDate(s.lang, DateTime.parse(lastGiven.date))),
                style: TextStyle(fontSize: 14, color: AppColors.muted)),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(photo, height: 220, fit: BoxFit.cover),
            ),
          ],
        ],
      ),
      actions: [
        if (pending <= 0 && photo != null)
          TextButton.icon(
            onPressed: () async {
              await deleteAllBundlePhotos(s, v);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            icon: Icon(Icons.delete_outline, color: AppColors.warn),
            label: Text(l('dhobiClearPhotos'), style: TextStyle(color: AppColors.warn)),
          ),
        FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(l('done'))),
      ],
    ),
  );
}

/// Helper page: every bundle given (newest first) with its photo, or an
/// "Add photo" box if none was taken. Tap a photo: see it big, change it
/// or delete it.
class BundlePhotoStrip extends StatelessWidget {
  const BundlePhotoStrip({super.key, required this.vendor});
  final Vendor vendor;

  Future<void> _open(BuildContext context, AppState s, DayEntry e, File f) async {
    String l(String k) => tr(s.lang, k);
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Image.file(f, fit: BoxFit.contain),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Text(
                  '${shortDate(s.lang, DateTime.parse(e.date))} · ${qtyText(e.qty)} ${l('pieces')}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  TextButton.icon(
                    onPressed: () => Navigator.pop(ctx, 'delete'),
                    icon: Icon(Icons.delete_outline, color: AppColors.warn),
                    label: Text(l('delete'), style: TextStyle(color: AppColors.warn)),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => Navigator.pop(ctx, 'change'),
                    icon: const Icon(Icons.photo_camera_outlined),
                    label: Text(l('changePhoto')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (action == 'delete') {
      await _confirmDelete(context, s, f);
    } else if (action == 'change') {
      final src = await askPhotoSource(context, s.lang);
      if (src != null && context.mounted) await captureBundlePhoto(s, e.id!, src, context: context);
    }
  }

  Future<void> _confirmDelete(BuildContext context, AppState s, File f) async {
    String l(String k) => tr(s.lang, k);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(l('deletePhotoQ')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('delete'))),
        ],
      ),
    );
    if (ok == true) {
      await f.delete();
      PaintingBinding.instance.imageCache.clear();
      s.notifyAll();
    }
  }

  Future<void> _add(BuildContext context, AppState s, DayEntry e) async {
    final src = await askPhotoSource(context, s.lang);
    if (src != null && context.mounted) await captureBundlePhoto(s, e.id!, src, context: context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final given =
        s.dhobiEntriesFor(vendor).where((e) => e.status == DayStatus.given).take(12).toList();
    if (given.isEmpty) return const SizedBox.shrink();
    return FutureBuilder<List<(DayEntry, File?)>>(
      future: (() async => [for (final e in given) (e, await bundlePhoto(e.id))])(),
      builder: (context, snap) {
        final items = snap.data ?? const [];
        if (items.isEmpty) return const SizedBox.shrink();
        Widget caption(DayEntry e) =>
            Text('${shortDate(s.lang, DateTime.parse(e.date))} · ${qtyText(e.qty)}',
                style: TextStyle(fontSize: 12, color: AppColors.muted));
        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l('dhobiPhotos'),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              SizedBox(
                height: 132,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final (e, f) in items)
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => f == null ? _add(context, s, e) : _open(context, s, e, f),
                          child: Column(
                            children: [
                              if (f != null)
                                SizedBox(
                                  width: 96,
                                  height: 96,
                                  child: Stack(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(12),
                                        child:
                                            Image.file(f, width: 96, height: 96, fit: BoxFit.cover),
                                      ),
                                      // Delete right here, without opening it.
                                      Positioned(
                                        top: 2,
                                        right: 2,
                                        child: Material(
                                          color: Colors.black54,
                                          shape: const CircleBorder(),
                                          child: IconButton(
                                            tooltip: l('delete'),
                                            visualDensity: VisualDensity.compact,
                                            iconSize: 20,
                                            icon: const Icon(Icons.delete_outline,
                                                color: Colors.white),
                                            onPressed: () => _confirmDelete(context, s, f),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              else
                                // Missed the photo: add it now.
                                Container(
                                  width: 96,
                                  height: 96,
                                  decoration: BoxDecoration(
                                    color: AppColors.cream,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: AppColors.line, width: 2),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(Icons.add_a_photo_outlined,
                                          color: AppColors.primary, size: 30),
                                      const SizedBox(height: 4),
                                      Text(l('addPhoto'),
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: AppColors.primary,
                                              fontWeight: FontWeight.w600)),
                                    ],
                                  ),
                                ),
                              const SizedBox(height: 4),
                              caption(e),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// "Given": how many of each type, with − / +. Returns type → count.
Future<Map<String, double>?> askGivenItems(BuildContext context, AppState s, Vendor v) {
  String l(String k) => tr(s.lang, k);
  final items = dhobiItemsFor(v);
  final counts = {for (final t in items) t: 0.0};
  final today = s.now();
  return showModalBottomSheet<Map<String, double>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: StatefulBuilder(builder: (ctx, set) {
        final total = counts.values.fold(0.0, (a, x) => a + x);
        final amount = counts.entries.fold(0.0, (a, x) => a + x.value * dhobiRate(v, x.key, today));
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l('givenWhat'),
                  style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
              if (items.every((t) => dhobiRate(v, t, today) <= 0))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(l('noRateYet'),
                      style: TextStyle(fontSize: 13, color: AppColors.warn)),
                ),
              const SizedBox(height: 8),
              for (final t in items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(dhobiItemPic(t), style: const TextStyle(fontSize: 26)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(dhobiItemTypes.contains(t) ? l('item_$t') : t,
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                            Text(rupees(dhobiRate(v, t, today)),
                                style: TextStyle(fontSize: 13, color: AppColors.muted)),
                          ],
                        ),
                      ),
                      IconButton.outlined(
                        tooltip: l('less'),
                        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed:
                            counts[t]! <= 0 ? null : () => set(() => counts[t] = counts[t]! - 1),
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: 44,
                        child: Text(qtyText(counts[t]!),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      ),
                      IconButton.outlined(
                        tooltip: l('more'),
                        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed: () => set(() => counts[t] = counts[t]! + 1),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(58)),
                onPressed: total <= 0
                    ? null
                    : () => Navigator.pop(ctx, {
                          for (final e in counts.entries)
                            if (e.value > 0) e.key: e.value
                        }),
                child: Text(
                    '${l('save')} · ${l('totalPieces').replaceAll('{n}', qtyText(total)).replaceAll('{x}', rupees(amount))}',
                    style: const TextStyle(fontSize: 17)),
              ),
            ],
          ),
        );
      }),
    ),
  );
}

/// Records clothes given to / returned by the dhobi, then offers the bundle
/// photo or the return check. Used on Today (both versions) and the helper
/// page.
Future<void> recordDhobi(BuildContext context, AppState s, Vendor v, DayStatus st) async {
  String l(String k) => tr(s.lang, k);
  if (st == DayStatus.given) {
    final items = await askGivenItems(context, s, v);
    if (items == null || items.isEmpty || !context.mounted) return;
    final total = items.values.fold(0.0, (a, x) => a + x);
    final id = await s.addDhobi(v, st, total, items: items);
    if (!context.mounted) return;
    showSaved(context, s.lang);
    await offerBundlePhoto(context, s, id, total);
    return;
  }
  final res = await askNumber(context,
      lang: s.lang, title: l('returned'), label: l('pieces'), withNote: true);
  if (res == null || res.value <= 0 || !context.mounted) return;
  // More back than were given? Ask before saving (a typo is likely).
  final pending = s.dhobiPendingFor(v);
  if (res.value > pending) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(
            l('moreThanWith')
                .replaceAll('{n}', qtyText(pending))
                .replaceAll('{m}', qtyText(res.value)),
            style: const TextStyle(fontSize: 17, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l('saveAnyway'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
  }
  await s.addDhobi(v, st, res.value, note: res.note);
  if (!context.mounted) return;
  showSaved(context, s.lang);
  await showReturnCheck(context, s, v, res.value);
}

/// Helper page: every given / returned entry, newest first, each with a
/// delete button to fix mistakes.
class DhobiHistory extends StatelessWidget {
  const DhobiHistory({super.key, required this.vendor});
  final Vendor vendor;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    String l(String k) => tr(s.lang, k);
    final list = s.dhobiEntriesFor(vendor).take(20).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l('dhobiHistory'),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            for (final e in list)
              Row(
                children: [
                  Icon(e.status == DayStatus.given ? Icons.arrow_upward : Icons.arrow_downward,
                      color: e.status == DayStatus.given ? AppColors.primary : AppColors.success),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                            '${shortDate(s.lang, DateTime.parse(e.date))} · ${l(e.status == DayStatus.given ? 'given' : 'returned')} ${qtyText(e.qty)}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        if (e.items.isNotEmpty)
                          Text(
                              e.items.entries
                                  .map((x) => '${dhobiItemPic(x.key)} ${qtyText(x.value)}')
                                  .join('  '),
                              style: TextStyle(fontSize: 13, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: l('delete'),
                    icon: Icon(Icons.delete_outline, color: AppColors.warn),
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          content: Text(l('deleteEntryQ')),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: Text(l('cancel'))),
                            FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: Text(l('delete'))),
                          ],
                        ),
                      );
                      if (ok == true) await s.deleteDhobiEntry(vendor, e);
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// The two big buttons: clothes given / clothes back.
class DhobiButtons extends StatelessWidget {
  const DhobiButtons({super.key, required this.vendor});
  final Vendor vendor;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    String l(String k) => tr(s.lang, k);
    Widget b(DayStatus st, IconData icon, Color c) => Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: c,
                foregroundColor: AppColors.onStrong,
                minimumSize: const Size.fromHeight(60)),
            onPressed: () => recordDhobi(context, s, vendor, st),
            icon: Icon(icon),
            label: Text(l(st == DayStatus.given ? 'given' : 'returned'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
        );
    return Row(
      children: [
        b(DayStatus.given, Icons.arrow_upward, AppColors.primary),
        const SizedBox(width: 10),
        b(DayStatus.returned, Icons.arrow_downward, AppColors.success),
      ],
    );
  }
}
