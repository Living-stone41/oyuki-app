import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/launch.dart';
import '../../core/theme.dart';

/// Map inside the app showing where the rider is, plus the customer's own
/// position (blue dot) when the phone allows it. The parent re-fetches the
/// order every ~20 seconds; when [rider] changes the pin moves.
///
/// Map pictures come from OpenStreetMap, which is free for an app this size.
/// Before heavy use, switch [tileUrl] to a paid tile service (MapTiler,
/// Stadia Maps, Mapbox...) — they all have free tiers.
class RiderTrackingMap extends StatefulWidget {
  const RiderTrackingMap({
    super.key,
    required this.rider,
    required this.updatedAt,
    this.height = 300,
  });

  final LatLng rider;
  final DateTime? updatedAt;
  final double height;

  static const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  @override
  State<RiderTrackingMap> createState() => _RiderTrackingMapState();
}

class _RiderTrackingMapState extends State<RiderTrackingMap> {
  final _map = MapController();
  LatLng? _me;
  bool _ready = false;

  /// True once the customer drags or zooms the map; we then stop moving
  /// the camera on every update until they tap "re-centre".
  bool _userMoved = false;

  @override
  void initState() {
    super.initState();
    _findMe();
  }

  @override
  void didUpdateWidget(covariant RiderTrackingMap old) {
    super.didUpdateWidget(old);
    if (old.rider != widget.rider && _ready && !_userMoved) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  /// The customer's own position. Quietly skipped if location is off or
  /// not allowed — the rider's pin is what matters.
  Future<void> _findMe() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
      ).timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() => _me = LatLng(pos.latitude, pos.longitude));
      if (_ready && !_userMoved) _fit();
    } catch (_) {
      // No position: the map still shows the rider.
    }
  }

  /// Shows the rider and, if known and not too far away, the customer.
  void _fit() {
    final me = _me;
    const tooFarKm = 80.0;
    final both = me != null &&
        const Distance().as(LengthUnit.Kilometer, me, widget.rider) < tooFarKm;
    if (both) {
      _map.fitCamera(CameraFit.coordinates(
        coordinates: [widget.rider, me],
        padding: const EdgeInsets.all(56),
        maxZoom: 16,
      ));
    } else {
      _map.move(widget.rider, 15);
    }
  }

  void _recentre() {
    setState(() => _userMoved = false);
    _fit();
  }

  @override
  Widget build(BuildContext context) {
    final me = _me;
    return ClipRRect(
      borderRadius: BorderRadius.circular(kRadius),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: widget.rider,
                initialZoom: 15,
                minZoom: 4,
                maxZoom: 18,
                onMapReady: () {
                  _ready = true;
                  _fit();
                },
                onPositionChanged: (camera, hasGesture) {
                  if (hasGesture && !_userMoved) setState(() => _userMoved = true);
                },
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: RiderTrackingMap.tileUrl,
                  userAgentPackageName: 'com.oyuki.oyuki',
                ),
                MarkerLayer(
                  markers: [
                    if (me != null)
                      Marker(point: me, width: 22, height: 22, child: const _MeDot()),
                    Marker(
                      point: widget.rider,
                      width: 48,
                      height: 48,
                      child: const _RiderPin(),
                    ),
                  ],
                ),
                RichAttributionWidget(
                  alignment: AttributionAlignment.bottomLeft,
                  attributions: [
                    TextSourceAttribution(
                      'OpenStreetMap contributors',
                      onTap: () => launchUrl(
                        Uri.parse('https://openstreetmap.org/copyright'),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            // "Updated 30s ago" chip.
            Positioned(
              left: 10,
              top: 10,
              child: _Chip(
                icon: Icons.delivery_dining_rounded,
                text: widget.updatedAt == null
                    ? 'Rider location'
                    : 'Updated ${timeAgo(widget.updatedAt!)}',
              ),
            ),
            Positioned(
              right: 10,
              top: 10,
              child: Column(
                children: [
                  _RoundButton(
                    icon: Icons.my_location_rounded,
                    tooltip: 'Show rider',
                    onTap: _recentre,
                  ),
                  const SizedBox(height: 8),
                  _RoundButton(
                    icon: Icons.open_in_new_rounded,
                    tooltip: 'Open in Maps',
                    onTap: () => openMap(context, widget.rider.latitude, widget.rider.longitude),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RiderPin extends StatelessWidget {
  const _RiderPin();

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.green,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: const Icon(Icons.delivery_dining_rounded, color: Colors.white, size: 24),
      );
}

class _MeDot extends StatelessWidget {
  const _MeDot();

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: const Color(0xFF2563EB),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 4)],
        ),
      );
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: AppColors.green),
            const SizedBox(width: 6),
            Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        shape: const CircleBorder(),
        elevation: 2,
        child: IconButton(
          tooltip: tooltip,
          icon: Icon(icon, size: 20, color: AppColors.ink),
          onPressed: onTap,
        ),
      );
}
