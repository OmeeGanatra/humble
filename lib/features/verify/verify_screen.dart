import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../data/repos.dart';

/// Identity verification: a selfie in a pose the SERVER chooses, compared
/// by a person against the gallery.
///
/// The order is the mechanism. You ask; a Cloud Function assigns a pose
/// you could not predict; you photograph yourself holding it. Someone
/// using stolen photos can produce a face, but not that face in the
/// gesture assigned after they asked — and the rules refuse any client
/// write that touches the pose.
class VerifyScreen extends ConsumerStatefulWidget {
  const VerifyScreen({super.key});

  @override
  ConsumerState<VerifyScreen> createState() => _VerifyScreenState();
}

class _VerifyScreenState extends ConsumerState<VerifyScreen> {
  bool _busy = false;

  Future<void> _guard(Future<void> Function() action, String failure) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(failure)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _capture() async {
    final shot = await ImagePicker().pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 1600,
      imageQuality: 88,
    );
    if (shot == null) return;
    await _guard(
      () => VerifyRepo.submit(File(shot.path)),
      'Upload failed — try again.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final v = ref.watch(myVerificationProvider).valueOrNull;
    final status = v?.status;

    return Scaffold(
      appBar: AppBar(title: const Text('Get verified')),
      body: ListView(
        padding: const EdgeInsets.all(H.s4),
        children: [
          if (status == 'PENDING') ...[
            _card(
              text,
              'In review',
              'A reviewer is comparing your selfie with your photos. Your '
                  'selfie is never shown to anyone else, and is deleted the '
                  'moment they decide.',
            ),
          ] else if (status == 'REQUESTED') ...[
            const Center(
              child: Padding(
                padding: EdgeInsets.all(H.s5),
                child: CircularProgressIndicator(),
              ),
            ),
            Text(
              'Choosing your pose…',
              textAlign: TextAlign.center,
              style: text.titleMedium,
            ),
          ] else if (status == 'POSED') ...[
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
                v!.pose,
                textAlign: TextAlign.center,
                style: text.headlineMedium?.copyWith(color: H.accentDeep),
              ),
            ),
            const SizedBox(height: H.s3),
            Text(
              'The pose was picked for you just now — that is what makes '
              'it proof. A photo taken from someone else cannot be '
              'holding it.\n\n'
              'The selfie goes to a reviewer only. It is never added to '
              'your profile, never shown to anyone you match with, and is '
              'deleted as soon as the decision is made. We keep the '
              'answer, not the face.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: H.s4),
            FilledButton(
              onPressed: _busy ? null : _capture,
              child: const Text('Take the selfie'),
            ),
          ] else ...[
            if (status == 'DECLINED') ...[
              _card(
                text,
                'Not this time',
                "That selfie didn't match your photos. Ask again and "
                    'you\'ll get a fresh pose.',
              ),
              const SizedBox(height: H.s3),
            ],
            Text(
              'Prove your photos are you. We assign a pose, you take one '
              'selfie holding it, and a human compares it with your '
              'gallery. Approved profiles carry a badge on their card.',
              style: text.bodyMedium,
            ),
            const SizedBox(height: H.s4),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _guard(
                      VerifyRepo.request,
                      "Couldn't start — try again.",
                    ),
              child: const Text('Get my pose'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _card(TextTheme text, String title, String body) => Card(
    child: Padding(
      padding: const EdgeInsets.all(H.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.titleLarge),
          const SizedBox(height: H.s2),
          Text(body, style: text.bodyMedium),
        ],
      ),
    ),
  );
}
