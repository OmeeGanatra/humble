import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../data/repos.dart';

const kReportReasons = [
  'Harassment or threats',
  'Inappropriate messages',
  'Fake profile or scam',
  'Underage',
  'Inappropriate photos',
  'Something else',
];

/// Block & report — reachable from every surface that shows a person.
/// No state removes it; that's hard rule number one.
void showSafetySheet(
  BuildContext context,
  String uid,
  String name, {
  List<String> chatContext = const [],
}) {
  showModalBottomSheet<void>(
    context: context,
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.block, color: H.accent),
            title: Text('Block $name'),
            subtitle: const Text(
              'Permanent, both directions. They are never told.',
            ),
            onTap: () async {
              Navigator.of(sheet).pop();
              final sure = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text('Block $name?'),
                  content: const Text(
                    'This removes you from each other everywhere, '
                    'permanently. It cannot be undone.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(d).pop(false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(d).pop(true),
                      child: const Text('Block'),
                    ),
                  ],
                ),
              );
              if (sure == true) {
                await SafetyRepo.block(uid);
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('$name is blocked.')));
                }
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.flag_outlined, color: H.accent),
            title: Text('Report $name'),
            subtitle: const Text(
              'Reviewed by a human. Acknowledged within 24 hours.',
            ),
            onTap: () {
              Navigator.of(sheet).pop();
              _showReportFlow(context, uid, name, chatContext);
            },
          ),
        ],
      ),
    ),
  );
}

void _showReportFlow(
  BuildContext context,
  String uid,
  String name,
  List<String> chatContext,
) {
  final detail = TextEditingController();
  String? reason;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setState) => Padding(
        padding: EdgeInsets.only(
          left: H.s4,
          right: H.s4,
          top: H.s4,
          bottom: MediaQuery.viewInsetsOf(sheet).bottom + H.s4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Report $name', style: Theme.of(sheet).textTheme.titleLarge),
            const SizedBox(height: H.s2),
            const Text('Reporting also blocks them for you, immediately.'),
            const SizedBox(height: H.s3),
            for (final r in kReportReasons)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  reason == r
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: reason == r ? H.accent : null,
                  size: 20,
                ),
                title: Text(r),
                onTap: () => setState(() => reason = r),
              ),
            TextField(
              controller: detail,
              maxLength: 1000,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Anything else (optional)',
                counterText: '',
              ),
            ),
            const SizedBox(height: H.s3),
            FilledButton(
              onPressed: reason == null
                  ? null
                  : () async {
                      Navigator.of(sheet).pop();
                      await SafetyRepo.report(
                        uid: uid,
                        reason: reason!,
                        detail: detail.text.trim(),
                        context: chatContext,
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Reported. A human will review within 24 hours.',
                            ),
                          ),
                        );
                      }
                    },
              child: const Text('Submit report'),
            ),
          ],
        ),
      ),
    ),
  );
}
