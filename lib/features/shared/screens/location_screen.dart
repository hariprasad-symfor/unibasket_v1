// lib/features/shared/screens/location_screen.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:milkman/app/routes.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/services/google_maps.dart';
import '../../../core/services/firebase_service.dart';
import '../../../core/utils/helpers.dart';
import '../../../widgets/common/custom_button.dart';

class LocationScreen extends StatefulWidget {
  final bool isVendor; // if true, you can route to vendor flow after saving

  const LocationScreen({super.key, this.isVendor = false});

  @override
  State<LocationScreen> createState() => _LocationScreenState();
}

class _LocationScreenState extends State<LocationScreen> {
  // Services
  late final GoogleMapsService _maps;
  final Completer<GoogleMapController> _mapCtrl = Completer<GoogleMapController>();

  // Map state
  CameraPosition? _initialCamera;
  bool _mapReady = false;
  bool _gettingLocation = false;

  LatLng? _pickedLatLng;
  Marker? _marker;

  // Search
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  List<PlacePrediction> _predictions = [];
  String? _sessionToken;

  // Selection
  bool _showSelectedSection = false;

  // Save sheet controllers
  final _contactNameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController(); // no +91 here
  final _flatCtrl = TextEditingController();
  final _landmarkCtrl = TextEditingController();
  String _addressType = 'home'; // home/work/other
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _maps = GoogleMapsService(apiKey: ApiConstants.googleMapsApiKey);
    _searchCtrl.addListener(_onSearchChanged);
    _bootstrap();
  }

  @override
  void dispose() {
    _maps.dispose();
    _searchCtrl.removeListener(_onSearchChanged);
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _contactNameCtrl.dispose();
    _phoneCtrl.dispose();
    _flatCtrl.dispose();
    _landmarkCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() => _gettingLocation = true);
    try {
      final pos = await _maps.getCurrentLocation();
      final latlng = LatLng(pos.latitude, pos.longitude);

      _initialCamera = CameraPosition(target: latlng, zoom: 16);
      _pickedLatLng = latlng;
      _marker = Marker(
        markerId: const MarkerId('picked'),
        position: latlng,
        draggable: true,
        onDragEnd: (p) => _onMarkerDragEnd(p),
      );

      setState(() {
        _mapReady = true;
        _showSelectedSection = false;
      });
    } catch (e) {
      // fallback (India bounds)
      setState(() {
        _mapReady = true;
        _initialCamera = const CameraPosition(target: LatLng(20.5937, 78.9629), zoom: 4.5);
      });
      Helpers.showErrorSnackBar(context, 'Location permission denied or unavailable.');
    } finally {
      if (mounted) setState(() => _gettingLocation = false);
    }
  }

  // ---------- Search ----------

  void _onSearchChanged() {
    final q = _searchCtrl.text.trim();
    if (q.length < 2) {
      if (mounted) setState(() => _predictions = []);
      return;
    }
    _fetchPredictions(q);
  }

  Future<void> _fetchPredictions(String input) async {
    _sessionToken ??= DateTime.now().millisecondsSinceEpoch.toString();
    try {
      final preds = await _maps.fetchPlacePredictions(input, sessionToken: _sessionToken, region: 'IN');
      if (mounted) setState(() => _predictions = preds);
    } catch (_) {
      if (mounted) setState(() => _predictions = []);
    }
  }

  Future<void> _handlePredictionTap(PlacePrediction p) async {
    try {
      FocusScope.of(context).unfocus();
      setState(() => _predictions = []);

      final details = await _maps.getPlaceDetails(p.placeId, sessionToken: _sessionToken);
      if (details.lat != null && details.lng != null) {
        final latlng = LatLng(details.lat!, details.lng!);
        await _moveCamera(latlng);
        _updateMarker(latlng);

        _searchCtrl.text = details.formattedAddress ?? p.description;
        // IMPORTANT: show Selected Location section and (by design) hide bottom overlay
        setState(() => _showSelectedSection = true);
      } else {
        Helpers.showErrorSnackBar(context, 'No coordinates available for selected place.');
      }
    } catch (e) {
      Helpers.showErrorSnackBar(context, 'Failed to fetch place details.');
    }
  }

  void _handleEnterManually() {
    _searchCtrl.text = '';
    _searchCtrl.selection = const TextSelection.collapsed(offset: 0);
    setState(() {
      _predictions = [];
      _showSelectedSection = false; // don’t show Selected until user picks
    });
    FocusScope.of(context).requestFocus(_searchFocus);
  }

  // ---------- Map helpers ----------

  Future<void> _moveCamera(LatLng latlng) async {
    if (!_mapCtrl.isCompleted) {
      _initialCamera = CameraPosition(target: latlng, zoom: 16);
      return;
    }
    final c = await _mapCtrl.future;
    await c.animateCamera(CameraUpdate.newCameraPosition(CameraPosition(target: latlng, zoom: 16)));
  }

  void _updateMarker(LatLng latLng) {
    setState(() {
      _pickedLatLng = latLng;
      _marker = Marker(
        markerId: const MarkerId('picked'),
        position: latLng,
        draggable: true,
        onDragEnd: (p) => _onMarkerDragEnd(p),
      );
    });
  }

  Future<void> _onMarkerDragEnd(LatLng p) async {
    _pickedLatLng = p;
    try {
      final geos = await _maps.reverseGeocode(p.latitude, p.longitude);
      _searchCtrl.text = geos.isNotEmpty
          ? (geos.first.formattedAddress ?? '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}')
          : '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
    } catch (_) {
      _searchCtrl.text = '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}';
    } finally {
      if (mounted) setState(() => _showSelectedSection = true);
    }
  }

  Future<void> _handleCurrentLocation() async {
    setState(() => _gettingLocation = true);
    try {
      final pos = await _maps.getCurrentLocation();
      final latlng = LatLng(pos.latitude, pos.longitude);
      await _moveCamera(latlng);
      _updateMarker(latlng);

      final geos = await _maps.reverseGeocode(latlng.latitude, latlng.longitude);
      if (geos.isNotEmpty) _searchCtrl.text = geos.first.formattedAddress ?? '';
      setState(() => _showSelectedSection = true);
    } catch (e) {
      Helpers.showErrorSnackBar(context, 'Unable to fetch current location.');
    } finally {
      if (mounted) setState(() => _gettingLocation = false);
    }
  }

  // ---------- Save address ----------

  Future<void> _openSaveAddressSheet() async {
    if (_pickedLatLng == null) {
      Helpers.showErrorSnackBar(context, 'Pick a location on map first');
      return;
    }

    _landmarkCtrl.text = _searchCtrl.text;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: StatefulBuilder(
            builder: (context, setSheet) {
              OutlineInputBorder _border([Color? c]) => OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: c ?? Colors.grey.shade300),
              );

              Widget _typeChip(String key, String label, IconData icon) {
                final selected = _addressType == key;
                return ChoiceChip(
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 16, color: selected ? Colors.white : AppColors.textSecondary),
                      const SizedBox(width: 6),
                      Text(label),
                    ],
                  ),
                  selected: selected,
                  onSelected: (_) => setSheet(() => _addressType = key),
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(color: selected ? Colors.white : null),
                  backgroundColor: Colors.grey.shade100,
                );
              }

              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        height: 4,
                        width: 40,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(4)),
                      ),
                    ),
                    Text('Save delivery address',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 12),

                    Text('Address type', style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        _typeChip('home', 'Home', Icons.home_outlined),
                        _typeChip('work', 'Work', Icons.work_outline),
                        _typeChip('other', 'Other', Icons.place_outlined),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Contact name (NOT shop name)
                    TextFormField(
                      controller: _contactNameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Contact name',
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: _border(),
                        enabledBorder: _border(),
                        focusedBorder: _border(AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Phone (no +91)

                    const SizedBox(height: 12),

                    // Flat/House/Shop
                    TextFormField(
                      controller: _flatCtrl,
                      decoration: InputDecoration(
                        labelText: 'Flat / House No. / Shop',
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: _border(),
                        enabledBorder: _border(),
                        focusedBorder: _border(AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Area / Landmark
                    TextFormField(
                      controller: _landmarkCtrl,
                      decoration: InputDecoration(
                        labelText: 'Area / Landmark',
                        filled: true,
                        fillColor: Colors.grey.shade50,
                        border: _border(),
                        enabledBorder: _border(),
                        focusedBorder: _border(AppColors.primary),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Selected summary (last)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withOpacity(0.06),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.location_on_outlined, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _searchCtrl.text.isNotEmpty
                                  ? _searchCtrl.text
                                  : (_pickedLatLng != null
                                  ? '${_pickedLatLng!.latitude.toStringAsFixed(5)}, ${_pickedLatLng!.longitude.toStringAsFixed(5)}'
                                  : 'Location selected'),
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    SizedBox(
                      width: double.infinity,
                      child: CustomButton(
                        text: 'Save address',
                        isLoading: _saving,
                        onPressed: () => _saveAddress(setSheet),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _saveAddress(void Function(void Function()) setSheet) async {
    if (_pickedLatLng == null) {
      Helpers.showErrorSnackBar(context, 'Pick a location on the map first');
      return;
    }
    if (_flatCtrl.text.trim().isEmpty || _landmarkCtrl.text.trim().isEmpty) {
      Helpers.showErrorSnackBar(context, 'Please fill flat/shop and area/landmark');
      return;
    }

    setSheet(() => _saving = true);

    try {
      final user = FirebaseService.getCurrentUser();
      if (user == null) {
        Helpers.showErrorSnackBar(context, 'Not signed in');
        setSheet(() => _saving = false);
        return;
      }

      final payload = {

        'type': _addressType, // home/work/other
        'addressLine': _flatCtrl.text.trim(),
        'area': _landmarkCtrl.text.trim(),
        'latitude': _pickedLatLng!.latitude,
        'longitude': _pickedLatLng!.longitude,
        'formatted': _searchCtrl.text.trim(),
        'updatedAt': DateTime.now().toIso8601String(),
      };

      await FirebaseService.updateUser(
        user.uid,
        {
          'address': payload,
          'name': _contactNameCtrl.text.trim(),
          'updatedAt': DateTime.now().toIso8601String(),
        },
      );

      if (!mounted) return;
      Navigator.of(context).pop(); // close sheet
      context.push('${AppRoutes.customerDashboard}');
      Helpers.showSuccessSnackBar(context, 'Address saved');
    } catch (_) {
      Helpers.showErrorSnackBar(context, 'Failed to save address');
    } finally {
      setSheet(() => _saving = false);
    }
  }

  // ---------- UI ----------

  // IMPORTANT: hide the bottom overlay whenever we’re showing the Selected Location section.
  bool get _showBottomOverlay =>
      _predictions.isEmpty && !_gettingLocation && _mapReady && !_showSelectedSection;

  @override
  Widget build(BuildContext context) {
    if (!_mapReady || _initialCamera == null) {
      return Scaffold(
        backgroundColor: AppColors.background,
        body: const SafeArea(child: Center(child: CircularProgressIndicator())),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            // Map
            Expanded(
              flex: 6,
              child: Stack(
                children: [
                  GoogleMap(
                    initialCameraPosition: _initialCamera!,
                    myLocationEnabled: true,
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false,
                    markers: _marker != null ? {_marker!} : {},
                    onMapCreated: (c) async {
                      if (!_mapCtrl.isCompleted) _mapCtrl.complete(c);
                    },
                    onTap: (latlng) {
                      _updateMarker(latlng);
                      setState(() => _showSelectedSection = true);
                    },
                  ),

                  // Top row: Back + Search (same line)
                  Positioned(
                    left: 12,
                    right: 12,
                    top: 12,
                    child: Row(
                      children: [
                        Material(
                          color: Colors.white.withOpacity(0.95),
                          shape: const CircleBorder(),
                          child: IconButton(
                            icon: const Icon(Icons.arrow_back),
                            onPressed: () => Navigator.of(context).maybePop(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Material(
                            elevation: 4,
                            borderRadius: BorderRadius.circular(8),
                            child: TextField(
                              controller: _searchCtrl,
                              focusNode: _searchFocus,
                              decoration: InputDecoration(
                                hintText: 'Search location, landmark or area',
                                prefixIcon: const Icon(Icons.search),
                                suffixIcon: _searchCtrl.text.isNotEmpty
                                    ? IconButton(
                                  splashRadius: 20,
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    setState(() {
                                      _searchCtrl.clear();
                                      _predictions = [];
                                      _showSelectedSection = false;
                                    });
                                    FocusScope.of(context).requestFocus(_searchFocus);
                                  },
                                )
                                    : null,
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                              ),
                              textInputAction: TextInputAction.search,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Predictions dropdown
                  if (_predictions.isNotEmpty)
                    Positioned(
                      left: 68, // align under search field (considering back button width)
                      right: 12,
                      top: 70,
                      child: Material(
                        elevation: 6,
                        borderRadius: BorderRadius.circular(8),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 260),
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemBuilder: (context, i) {
                              final p = _predictions[i];
                              return ListTile(
                                dense: true,
                                title: Text(p.mainText ?? p.description),
                                subtitle: p.secondaryText != null && p.secondaryText!.isNotEmpty
                                    ? Text(p.secondaryText!)
                                    : null,
                                onTap: () => _handlePredictionTap(p),
                              );
                            },
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemCount: _predictions.length,
                          ),
                        ),
                      ),
                    ),

                  // My Location FAB (kept a bit higher)
                  Positioned(
                    right: 12,
                    top: 120,
                    child: FloatingActionButton(
                      mini: true,
                      onPressed: _gettingLocation ? null : _handleCurrentLocation,
                      backgroundColor: Colors.white,
                      child: Icon(Icons.my_location, color: _gettingLocation ? Colors.grey : AppColors.primary),
                    ),
                  ),

                  // Bottom overlay (hidden once selection is shown)
                  if (_showBottomOverlay)
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 18,
                      child: Column(
                        children: [
                          SizedBox(
                            width: double.infinity,
                            child: CustomButton(
                              text: _pickedLatLng == null ? 'Use my current location' : 'Deliver to this location',
                              onPressed: _pickedLatLng == null ? _handleCurrentLocation : _openSaveAddressSheet,
                            ),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _handleEnterManually,
                            child: const Text("I'll enter location manually"),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            // Selected location summary (last; only when selected)
            if (_showSelectedSection)
              Expanded(
                flex: 4,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Selected location',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 6),
                      Text(
                        _searchCtrl.text.isNotEmpty
                            ? _searchCtrl.text
                            : (_pickedLatLng != null
                            ? '${_pickedLatLng!.latitude.toStringAsFixed(5)}, ${_pickedLatLng!.longitude.toStringAsFixed(5)}'
                            : '—'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: double.infinity,
                        child: CustomButton(
                          text: 'Save & continue',
                          onPressed: _openSaveAddressSheet,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}