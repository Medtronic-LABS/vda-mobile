import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sehat_saathi/app/theme.dart';
import 'package:sehat_saathi/features/directions/domain/directions_models.dart';
import 'package:sehat_saathi/features/directions/presentation/widgets/care_kind.dart';

/// Builds the map, so tests can put a plain box in its place (a real Google map needs the phone).
typedef ServiceMapBuilder = Widget Function({
  required List<CentreTrip> centres,
  required GeoPoint? start,
  required bool hi,
  required String youLabel,
  required String approximateLabel,
});

final serviceMapBuilderProvider = Provider<ServiceMapBuilder>(
  (ref) =>
      ({required centres, required start, required hi, required youLabel, required approximateLabel}) =>
          ServiceMap(centres: centres, start: start, hi: hi, youLabel: youLabel, approximateLabel: approximateLabel),
);

/// The Google map of "find a service": a round pin for each centre with its number in the list (1 is the nearest,
/// larger), in its kind's colour as on its card, and a blue dot for the patient's village. Dark, as the app is, and
/// without Google's own places: only our centres are on it, so a private clinic Google knows is never taken for one of
/// them. It fits all the pins in view, and opens the nearest one's name.
class ServiceMap extends StatefulWidget {
  const ServiceMap({
    super.key,
    required this.centres,
    required this.start,
    required this.hi,
    required this.youLabel,
    required this.approximateLabel,
  });

  final List<CentreTrip> centres;
  final GeoPoint? start;
  final bool hi;
  final String youLabel;
  final String approximateLabel;

  @override
  State<ServiceMap> createState() => _ServiceMapState();
}

class _ServiceMapState extends State<ServiceMap> {
  GoogleMapController? _controller;
  Map<String, BitmapDescriptor> _pins = const {};
  BitmapDescriptor? _you;
  double? _ratio;
  int _drawing = 0;

  List<String> get _ids => [for (final centre in widget.centres) centre.id];

  List<LatLng> get _points => [
    if (widget.start case final start?) LatLng(start.lat, start.lon),
    for (final centre in widget.centres)
      if (centre.point case final point?) LatLng(point.lat, point.lon),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (ratio != _ratio) {
      _ratio = ratio;
      unawaited(_draw());
    }
  }

  @override
  void didUpdateWidget(ServiceMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new list on every build of the page: drawn and fitted again only when other centres are shown.
    if (!listEquals([for (final c in oldWidget.centres) c.id], _ids)) {
      unawaited(_draw());
      unawaited(_fit());
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _draw() async {
    final ratio = _ratio ?? 2.0;
    final ticket = ++_drawing;
    final pins = <String, BitmapDescriptor>{};
    try {
      for (final (index, centre) in widget.centres.indexed) {
        pins[centre.id] = await _numberedPin(index + 1, _colour(centre), ratio, nearest: index == 0);
      }
      final you = await _youPin(ratio);
      if (!mounted || ticket != _drawing) return;
      setState(() {
        _pins = pins;
        _you = you;
      });
    } on Object {
      // The default pins stay.
    }
  }

  Future<void> _fit() async {
    final controller = _controller;
    final points = _points;
    if (controller == null || points.isEmpty) return;
    try {
      if (points.length == 1) {
        await controller.moveCamera(CameraUpdate.newLatLngZoom(points.single, 13));
      } else {
        var south = points.first.latitude, north = south, west = points.first.longitude, east = west;
        for (final p in points) {
          if (p.latitude < south) south = p.latitude;
          if (p.latitude > north) north = p.latitude;
          if (p.longitude < west) west = p.longitude;
          if (p.longitude > east) east = p.longitude;
        }
        await controller.moveCamera(
          CameraUpdate.newLatLngBounds(
            LatLngBounds(southwest: LatLng(south, west), northeast: LatLng(north, east)),
            48,
          ),
        );
      }
      // The nearest one's name, open on the map: which pin is "the one" is seen without tapping (18 Dec test).
      final nearest = widget.centres.where((centre) => centre.point != null).firstOrNull;
      if (nearest != null && mounted) await controller.showMarkerInfoWindow(MarkerId(nearest.id));
    } on Object {
      // The map is not laid out yet: it stays where it started.
    }
  }

  static Color _colour(CentreTrip centre) =>
      CareKind.of(level: centre.level, government: centre.government, name: centre.name).color;

  @override
  Widget build(BuildContext context) {
    final hi = widget.hi;
    final points = _points;
    final start = widget.start;
    final count = widget.centres.length;
    final markers = <Marker>{
      if (start != null)
        Marker(
          markerId: const MarkerId('you'),
          position: LatLng(start.lat, start.lon),
          icon: _you ?? BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
          anchor: _you == null ? const Offset(0.5, 1) : const Offset(0.5, 0.5),
          infoWindow: InfoWindow(title: widget.youLabel),
        ),
      for (final (index, centre) in widget.centres.indexed)
        if (centre.point case final point?)
          Marker(
            markerId: MarkerId(centre.id),
            position: LatLng(point.lat, point.lon),
            icon: _pins[centre.id] ?? BitmapDescriptor.defaultMarker,
            anchor: _pins.containsKey(centre.id) ? const Offset(0.5, 0.5) : const Offset(0.5, 1),
            zIndexInt: count - index + 1,
            infoWindow: InfoWindow(
              title: '${index + 1}. ${centre.label(hi: hi)}',
              snippet: [
                centre.distance(hi: hi),
                if (centre.pointApproximate && widget.approximateLabel.isNotEmpty) widget.approximateLabel,
              ].join(' · '),
            ),
          ),
    };
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: points.isEmpty ? const LatLng(28.41, 77.31) : points.first,
        zoom: 11,
      ),
      markers: markers,
      style: darkMapStyle,
      onMapCreated: (controller) {
        _controller = controller;
        // After the first frame, when the map has its size.
        WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_fit()));
      },
      // No gestures taken from the page: a finger moving up or down scrolls the page, also over the map (18 Dec test:
      // with the map taking every touch, the page could not be scrolled past it). Taps reach the pins and the + / -
      // buttons; a sideways drag moves the map.
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: true,
      compassEnabled: false,
      buildingsEnabled: false,
      indoorViewEnabled: false,
      trafficEnabled: false,
    );
  }
}

/// A round pin with [number] on it, in [colour]; the nearest one larger, with a white ring.
Future<BitmapDescriptor> _numberedPin(int number, Color colour, double ratio, {required bool nearest}) async {
  final size = ((nearest ? 36.0 : 28.0) * ratio).ceil();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final centre = Offset(size / 2, size / 2);
  canvas.drawCircle(centre, size / 2, Paint()..color = nearest ? Colors.white : VdaColors.slate950);
  canvas.drawCircle(centre, size / 2 - (nearest ? 3 : 2) * ratio, Paint()..color = colour);
  final label = TextPainter(
    text: TextSpan(
      text: '$number',
      style: TextStyle(fontSize: (nearest ? 17 : 13) * ratio, fontWeight: FontWeight.w800, color: VdaColors.slate950),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  label.paint(canvas, centre - Offset(label.width / 2, label.height / 2));
  return _bitmap(recorder, size, ratio);
}

/// The patient's village: a blue dot with a white ring and a soft halo.
Future<BitmapDescriptor> _youPin(double ratio) async {
  final size = (30 * ratio).ceil();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final centre = Offset(size / 2, size / 2);
  canvas.drawCircle(centre, size / 2, Paint()..color = VdaColors.sky400.withValues(alpha: 0.25));
  canvas.drawCircle(centre, 9 * ratio, Paint()..color = Colors.white);
  canvas.drawCircle(centre, 6.5 * ratio, Paint()..color = VdaColors.blue400);
  return _bitmap(recorder, size, ratio);
}

Future<BitmapDescriptor> _bitmap(ui.PictureRecorder recorder, int size, double ratio) async {
  final image = await recorder.endRecording().toImage(size, size);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(data!.buffer.asUint8List(), imagePixelRatio: ratio);
  } finally {
    image.dispose();
  }
}

/// The app's dark slate, for the map: roads and place names readable, Google's own places and transit hidden.
const darkMapStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#111827"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#94a3b8"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#0b1220"}]},
  {"featureType": "administrative", "elementType": "geometry.stroke", "stylers": [{"color": "#334155"}]},
  {"featureType": "administrative.locality", "elementType": "labels.text.fill", "stylers": [{"color": "#cbd5e1"}]},
  {"featureType": "landscape.natural", "elementType": "geometry", "stylers": [{"color": "#131c2e"}]},
  {"featureType": "poi", "stylers": [{"visibility": "off"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#263449"}]},
  {"featureType": "road", "elementType": "labels.icon", "stylers": [{"visibility": "off"}]},
  {"featureType": "road.arterial", "elementType": "geometry", "stylers": [{"color": "#2f3e55"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#3b4c66"}]},
  {"featureType": "road.highway", "elementType": "labels.text.fill", "stylers": [{"color": "#a5b4c8"}]},
  {"featureType": "transit", "stylers": [{"visibility": "off"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0c2a45"}]},
  {"featureType": "water", "elementType": "labels.text.fill", "stylers": [{"color": "#4b6584"}]}
]
''';
