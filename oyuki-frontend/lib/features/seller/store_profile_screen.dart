import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../shared/account_settings.dart';

/// Figma "STORE PROFILE": logo, banner, name, description, phone, hours,
/// address, preparation time and the open/closed switch.
class StoreProfileScreen extends ConsumerStatefulWidget {
  const StoreProfileScreen({super.key});

  @override
  ConsumerState<StoreProfileScreen> createState() => _StoreProfileScreenState();
}

class _StoreProfileScreenState extends ConsumerState<StoreProfileScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _phone = TextEditingController();
  final _address = TextEditingController();
  final _prep = TextEditingController();

  TimeOfDay? _opens;
  TimeOfDay? _closes;
  bool _isOpen = true;
  String? _logoUrl;
  String? _bannerUrl;
  XFile? _newLogo;
  XFile? _newBanner;

  bool _loading = true;
  bool _saving = false;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _description, _phone, _address, _prep]) {
      c.dispose();
    }
    super.dispose();
  }

  static TimeOfDay? _toTime(Clock? c) => c == null ? null : TimeOfDay(hour: c.hour, minute: c.minute);

  static String _toApi(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final s = await ref.read(apiProvider).myStore();
      _name.text = s.storeName;
      _description.text = s.description;
      _phone.text = s.phone;
      _address.text = s.address;
      _prep.text = s.preparationMinutes?.toString() ?? '';
      _opens = _toTime(s.opensAt);
      _closes = _toTime(s.closesAt);
      _isOpen = s.isOpen;
      _logoUrl = s.logo;
      _bannerUrl = s.banner;
    } catch (e) {
      _loadError = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pick({required bool logo}) async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: logo ? 800 : 1800,
    );
    if (picked == null) return;
    setState(() {
      if (logo) {
        _newLogo = picked;
      } else {
        _newBanner = picked;
      }
    });
  }

  Future<void> _pickTime({required bool opening}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: (opening ? _opens : _closes) ??
          (opening ? const TimeOfDay(hour: 8, minute: 0) : const TimeOfDay(hour: 20, minute: 0)),
    );
    if (picked == null) return;
    setState(() {
      if (opening) {
        _opens = picked;
      } else {
        _closes = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if ((_opens == null) != (_closes == null)) {
      showSnack(context, 'Set both the opening and closing time, or clear both', error: true);
      return;
    }
    final prep = _prep.text.trim();
    final body = <String, dynamic>{
      'store_name': _name.text.trim(),
      'description': _description.text.trim(),
      'phone': _phone.text.trim(),
      'address': _address.text.trim(),
      'opens_at': _opens == null ? null : _toApi(_opens!),
      'closes_at': _closes == null ? null : _toApi(_closes!),
      'preparation_time_minutes': prep.isEmpty ? null : int.parse(prep),
      'is_open': _isOpen,
    };

    setState(() => _saving = true);
    final api = ref.read(apiProvider);
    try {
      await api.updateMyStore(body);
      var photosFailed = false;
      if (_newLogo != null || _newBanner != null) {
        try {
          await api.uploadStoreImages(logoPath: _newLogo?.path, bannerPath: _newBanner?.path);
        } catch (_) {
          photosFailed = true;
        }
      }
      ref.invalidate(myStoreProvider);
      ref.invalidate(storeProvider);
      ref.invalidate(productsProvider);
      if (!mounted) return;
      showSnack(
        context,
        photosFailed ? 'Store saved, but the pictures failed to upload' : 'Store profile updated',
        error: photosFailed,
      );
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const title = 'STORE PROFILE';
    if (_loading) {
      return Scaffold(appBar: AppBar(title: const Text(title)), body: const LoadingView());
    }
    if (_loadError != null) {
      return Scaffold(
        appBar: AppBar(title: const Text(title)),
        body: ErrorView(error: _loadError!, onRetry: _load),
      );
    }

    Widget picture({required bool logo}) {
      final file = logo ? _newLogo : _newBanner;
      final url = logo ? _logoUrl : _bannerUrl;
      final width = logo ? 96.0 : double.infinity;
      final height = logo ? 96.0 : 130.0;
      final radius = logo ? 48.0 : kRadius;
      return GestureDetector(
        onTap: () => _pick(logo: logo),
        child: Stack(
          children: [
            if (file != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(radius),
                child: Image.file(File(file.path), width: width, height: height, fit: BoxFit.cover),
              )
            else
              NetImage(url, width: width, height: height, radius: radius,
                  icon: logo ? Icons.storefront_outlined : Icons.panorama_outlined),
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(color: AppColors.green, shape: BoxShape.circle),
                child: const Icon(Icons.photo_camera_outlined, size: 16, color: Colors.white),
              ),
            ),
          ],
        ),
      );
    }

    Widget timeBox(String label, TimeOfDay? value, {required bool opening}) => Expanded(
          child: InkWell(
            onTap: () => _pickTime(opening: opening),
            borderRadius: BorderRadius.circular(kRadius),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: label,
                suffixIcon: const Icon(Icons.schedule_rounded, color: AppColors.green),
              ),
              child: Text(value == null
                  ? 'Not set'
                  : formatClock((hour: value.hour, minute: value.minute))),
            ),
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text(title)),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            const FieldLabel('Banner (shown at the top of your store page)'),
            picture(logo: false),
            const SizedBox(height: 16),
            Center(child: picture(logo: true)),
            const SizedBox(height: 4),
            const Center(
              child: Text('Store logo', style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _isOpen,
              title: const Text('Store is open'),
              subtitle: Text(
                _isOpen ? 'Customers can order from you' : "Customers can't order until you open",
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              onChanged: (v) => setState(() => _isOpen = v),
            ),
            const FieldLabel('Store name'),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your store name' : null,
            ),
            const FieldLabel('Description'),
            TextFormField(
              controller: _description,
              minLines: 3,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'What do you sell?'),
            ),
            const FieldLabel('Phone number'),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(hintText: '+234 800 000 0000'),
            ),
            const FieldLabel('Opening hours'),
            Row(
              children: [
                timeBox('Opens', _opens, opening: true),
                const SizedBox(width: 12),
                timeBox('Closes', _closes, opening: false),
              ],
            ),
            if (_opens != null || _closes != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() {
                    _opens = null;
                    _closes = null;
                  }),
                  child: const Text('Clear hours'),
                ),
              ),
            const FieldLabel('Usual preparation time'),
            TextFormField(
              controller: _prep,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(hintText: 'e.g. 20', suffixText: 'minutes'),
            ),
            const FieldLabel('Address'),
            TextFormField(
              controller: _address,
              minLines: 2,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Where riders pick up your orders'),
            ),
            const SizedBox(height: 6),
            const Text(
              'Your phone number and address are only shared with Oyuki, not customers.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: PrimaryButton(label: 'Update', loading: _saving, onPressed: _save),
        ),
      ),
    );
  }
}
