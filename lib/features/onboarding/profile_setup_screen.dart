import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/geo.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';

const kInterests = [
  'Music',
  'Films',
  'Books',
  'Food',
  'Travel',
  'Fitness',
  'Art',
  'Gaming',
  'Cricket',
  'Football',
  'Hiking',
  'Coffee',
  'Chai',
  'Comedy',
  'Dancing',
  'Photography',
  'Cooking',
  'Startups',
  'Poetry',
  'Astronomy',
];

const kPromptQuestions = [
  'A hill I will die on',
  'My most controversial food take',
  'The way to win me over is',
  'Two truths and a lie',
  "Something I'll never do again",
  'My simple pleasures',
];

/// Create OR edit the dating profile. The location permission exists to
/// compute one coarse ~5 km cell — nothing finer is ever stored.
class ProfileSetupScreen extends ConsumerStatefulWidget {
  const ProfileSetupScreen({super.key, this.existing});
  final DatingProfile? existing;

  @override
  ConsumerState<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends ConsumerState<ProfileSetupScreen> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _bio = TextEditingController(text: widget.existing?.bio ?? '');
  late final _work = TextEditingController(text: widget.existing?.work ?? '');
  late final _education = TextEditingController(
    text: widget.existing?.education ?? '',
  );
  late String _gender = widget.existing?.gender ?? 'W';
  late final Set<String> _seeking = {
    ...widget.existing?.seeking ?? ['W', 'M', 'NB'],
  };
  late String _intention = widget.existing?.intention ?? 'FIGURING_OUT';
  late final Set<String> _interests = {...widget.existing?.interests ?? []};
  late int _radiusKm = widget.existing?.radiusKm ?? 25;
  late final List<({String q, TextEditingController a})> _prompts = [
    for (final p in widget.existing?.prompts ?? [])
      (q: p['q']!, a: TextEditingController(text: p['a'])),
  ];
  final int? _age = _computeAgeFallback();
  bool _busy = false;
  String? _error;

  static int? _computeAgeFallback() => null;

  Future<int> _ageFromPrivate() async {
    // Age comes from the immutable DOB — display only, rules re-verify.
    final gate = await ref.read(gateProvider.future);
    assert(gate.consented);
    final snap = await ConsentRepo.birthDate();
    final b = snap!;
    final now = DateTime.now();
    var age = now.year - b.year;
    if (now.month < b.month || (now.month == b.month && now.day < b.day)) {
      age -= 1;
    }
    return age;
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final age = _age ?? await _ageFromPrivate();
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
      final position = await Geolocator.getCurrentPosition();
      final cell = geohashEncode(position.latitude, position.longitude);
      final profile = DatingProfile(
        uid: myUid,
        name: _name.text.trim(),
        age: age,
        gender: _gender,
        seeking: _seeking.toList()..sort(),
        bio: _bio.text.trim(),
        prompts: [
          for (final p in _prompts)
            if (p.a.text.trim().isNotEmpty) {'q': p.q, 'a': p.a.text.trim()},
        ],
        interests: _interests.toList()..sort(),
        intention: _intention,
        cell: cell,
        radiusKm: _radiusKm,
        hideDistance: widget.existing?.hideDistance ?? false,
        active: widget.existing?.active ?? true,
        // Every save from this screen is a content edit: it goes back
        // into the review queue. Rules enforce the same.
        status: 'PENDING',
        work: _work.text.trim(),
        education: _education.text.trim(),
        primaryPhoto: widget.existing?.primaryPhoto,
      );
      await ProfileRepo.save(profile);
      ref.invalidate(gateProvider);
      ref.invalidate(myProfileProvider);
      if (mounted && widget.existing != null) Navigator.of(context).pop();
    } on Exception catch (e) {
      setState(
        () => _error = e.toString().contains('location')
            ? 'Humble needs your coarse location to show people nearby.'
            : 'Could not save — check the fields and try again.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Your profile' : 'Edit profile'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(H.s4),
        children: [
          TextField(
            controller: _name,
            // Identity fields must never be "corrected" by the keyboard.
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.words,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'First name',
              counterText: '',
            ),
          ),
          const SizedBox(height: H.s3),
          Text('I am', style: text.labelSmall),
          const SizedBox(height: H.s1),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'W', label: Text('Woman')),
              ButtonSegment(value: 'M', label: Text('Man')),
              ButtonSegment(value: 'NB', label: Text('Nonbinary')),
            ],
            selected: {_gender},
            onSelectionChanged: (s) => setState(() => _gender = s.first),
          ),
          const SizedBox(height: H.s3),
          Text('Show me', style: text.labelSmall),
          const SizedBox(height: H.s1),
          Wrap(
            spacing: H.s2,
            children: [
              for (final (code, label) in [
                ('W', 'Women'),
                ('M', 'Men'),
                ('NB', 'Nonbinary people'),
              ])
                FilterChip(
                  label: Text(label),
                  selected: _seeking.contains(code),
                  onSelected: (on) => setState(() {
                    if (on) {
                      _seeking.add(code);
                    } else if (_seeking.length > 1) {
                      _seeking.remove(code);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: H.s3),
          Text('Looking for', style: text.labelSmall),
          const SizedBox(height: H.s1),
          Wrap(
            spacing: H.s2,
            children: [
              for (final e in DatingProfile.intentions.entries)
                ChoiceChip(
                  label: Text(e.value),
                  selected: _intention == e.key,
                  onSelected: (_) => setState(() => _intention = e.key),
                ),
            ],
          ),
          const SizedBox(height: H.s3),
          TextField(
            controller: _bio,
            maxLines: 3,
            maxLength: 400,
            decoration: const InputDecoration(
              labelText: 'About you',
              counterText: '',
            ),
          ),
          const SizedBox(height: H.s3),
          Text('Interests (up to 8)', style: text.labelSmall),
          const SizedBox(height: H.s1),
          Wrap(
            spacing: H.s2,
            runSpacing: H.s1,
            children: [
              for (final tag in kInterests)
                FilterChip(
                  label: Text(tag),
                  selected: _interests.contains(tag),
                  onSelected: (on) => setState(() {
                    if (on && _interests.length < 8) {
                      _interests.add(tag);
                    } else {
                      _interests.remove(tag);
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: H.s3),
          Text('Prompts (up to 3)', style: text.labelSmall),
          const SizedBox(height: H.s1),
          for (final p in _prompts) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(H.s3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(p.q, style: text.titleMedium)),
                        IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => setState(() => _prompts.remove(p)),
                        ),
                      ],
                    ),
                    TextField(
                      controller: p.a,
                      maxLength: 160,
                      decoration: const InputDecoration(
                        counterText: '',
                        hintText: 'Your answer',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: H.s2),
          ],
          if (_prompts.length < 3)
            OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add a prompt'),
              onPressed: () async {
                final available = kPromptQuestions
                    .where((q) => !_prompts.any((p) => p.q == q))
                    .toList();
                final q = await showModalBottomSheet<String>(
                  context: context,
                  builder: (_) => ListView(
                    padding: const EdgeInsets.all(H.s3),
                    children: [
                      for (final question in available)
                        ListTile(
                          title: Text(question),
                          onTap: () => Navigator.of(context).pop(question),
                        ),
                    ],
                  ),
                );
                if (q != null) {
                  setState(
                    () => _prompts.add((q: q, a: TextEditingController())),
                  );
                }
              },
            ),
          const SizedBox(height: H.s3),
          TextField(
            controller: _work,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'Work (optional)',
              counterText: '',
            ),
          ),
          const SizedBox(height: H.s2),
          TextField(
            controller: _education,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'Education (optional)',
              counterText: '',
            ),
          ),
          const SizedBox(height: H.s3),
          Text('Discovery radius: $_radiusKm km', style: text.labelSmall),
          Slider(
            value: [10, 25, 50].indexOf(_radiusKm).toDouble(),
            max: 2,
            divisions: 2,
            onChanged: (v) =>
                setState(() => _radiusKm = [10, 25, 50][v.round()]),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: H.s2),
              child: Text(
                _error!,
                style: text.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          FilledButton(
            onPressed: _name.text.trim().isEmpty || _seeking.isEmpty || _busy
                ? null
                : _save,
            child: Text(widget.existing == null ? "I'm ready" : 'Save'),
          ),
          const SizedBox(height: H.s5),
        ],
      ),
    );
  }
}
