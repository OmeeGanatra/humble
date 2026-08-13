import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../data/repos.dart';

/// Identity verification: a selfie in a pose we choose, compared by a
/// person against the gallery.
///
/// The pose is assigned here and cannot be re-rolled — that is the whole
/// mechanism. Someone using another person's photos can produce a face,
/// but not that face holding the gesture we happened to ask for.
class VerifyScreen extends ConsumerStatefulWidget {
  const VerifyScreen({super.key});

  @override
  ConsumerState<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends ConsumerState<VerifyScreen> {
  late String _pose = VerifyRepo.assignPose();
  bool _busy = false;

  Future<void> _capture() async {
    final shot = await ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 1600,
      imageQuality: 88,
    );
    if (shot == null) return;
    setState(() => _busy = true);
    try {
      await VerifyRepo.submit(File(shot.path), _pose);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Upload failed — try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final mine = ref.watch(myVerificationProvider).valueOrNull;

    return Scaffold(
      appBar: AppBar(title: const Text('Get verified')),
      body: ListView(
        padding: const EdgeInsets.all(H.s4),
        children: [
          if (mine != null && mine.pending) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(H.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('In review', style: text.titleLarge),
                    const SizedBox(height: H.s2),
                    Text(
                      'A reviewer is comparing your selfie with your photos. '
                      'Your selfie is never shown to anyone else, and is '
                      'deleted the moment they decide.',
                      style: text.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: H.s4),
          ],
          if (mine != null && mine.status == 'DECLINED') ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(H.s4),
                child: Text(
                  "That one didn't match your photos. You can try again "
                  'with a new pose below.',
                  style: text.bodyMedium,
                ),
              ),
            ),
            const SizedBox(height: H.s4),
          ],
          Text('Your pose', style: text.labelSmall),
          const SizedBox(height: H.s2),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(H.s4),
            decoration: BoxDecoration(
              color: H.accentSoft,
              borderRadius: BorderRadius.circular(H.r),
            ),
            child: Text(
              _pose,
              textAlign: TextAlign.center,
              style: text.headlineMedium?.copyWith(color: H.accentDeep),
            ),
          ),
          const SizedBox(height: H.s3),
          Text(
            'We pick the pose, not you — that is what makes it proof. A '
            'photo taken from someone else cannot be holding it.\n\n'
            'The selfie goes to a reviewer only. It is never added to your '
            'profile, never shown to anyone you match with, and is deleted '
            'as soon as the decision is made. We keep the answer, not the '
            'face.',
            style: text.bodyMedium,
          ),
          const SizedBox(height: H.s4),
          FilledButton(
            onPressed: _busy ? null : _capture,
            child: const Text('Take the selfie'),
          ),
          const SizedBox(height: H.s2),
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() => _pose = VerifyRepo.assignPose()),
            child: const Text('Give me a different pose'),
          ),
        ],
      ),
    );
  }
}
