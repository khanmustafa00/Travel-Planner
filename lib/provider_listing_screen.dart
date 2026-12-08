import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_theme.dart';
import 'auth_header.dart';
import 'autocomplete_search_field.dart';
import 'glass_card.dart';
import 'glass_text_field.dart';
import 'listing_type.dart';
import 'mock_data.dart';
import 'mountain_backdrop.dart';
import 'primary_button.dart';
import 'supabase_service.dart';



class ProviderListingScreen extends StatefulWidget {
  const ProviderListingScreen({
    super.key,
    required this.phone,
    this.editListing,
  });

  final String phone;
  final MockListing? editListing;

  @override
  State<ProviderListingScreen> createState() => _ProviderListingScreenState();
}

class _ProviderListingScreenState extends State<ProviderListingScreen> {
  ListingType? _type;
  int _step = 0;
  bool _confirm = false;
  bool _submitted = false;
  bool _submitting = false;
  bool _saved = false;
  String? _editingId;

  final _listingName = TextEditingController();
  final _destination = TextEditingController();
  final _area = TextEditingController();
  final _address = TextEditingController();
  late final _phone = TextEditingController(text: widget.phone);
  final _description = TextEditingController();
  final _mapUrl = TextEditingController();
  final _serviceType = TextEditingController();
  final _operatorName = TextEditingController();
  final _baseLocation = TextEditingController();

  final List<String> _photos = <String>[];
  int _coverPhoto = 0;
  bool _uploadingPhotos = false;
  final List<_RoomDraft> _rooms = <_RoomDraft>[_RoomDraft()];
  final List<_SeasonDraft> _seasons = <_SeasonDraft>[];
  final List<_VehicleDraft> _vehicles = <_VehicleDraft>[_VehicleDraft()];
  final List<_RouteDraft> _routes = <_RouteDraft>[_RouteDraft()];
  final _cuisine = TextEditingController();
  String _priceRange = kRestaurantPriceRanges[1];
  final List<_MenuItemDraft> _menu = <_MenuItemDraft>[_MenuItemDraft()];

  bool get _guesthouse => _type == ListingType.guesthouse;
  bool get _transport => _type == ListingType.transport;
  bool get _restaurant => _type == ListingType.restaurant;
  bool get _isReview => _step == 4;
  int get _totalCapacity => _rooms.fold(
        0,
        (total, room) => total + room.rooms * room.capacity,
      );

  @override
  void initState() {
    super.initState();
    if (widget.editListing != null) {
      _prefillFromListing(widget.editListing!);
    } else {
      // Never auto-open a draft: the type picker shows it as a card instead.
      _loadSavedDraft();
    }
  }

  /// A draft saved earlier, shown on the type picker. Null when there is none.
  Map<String, dynamic>? _savedDraft;

  static const _draftKey = 'provider_listing_draft';

  Future<void> _loadSavedDraft() async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = preferences.getString(_draftKey);
    if (encoded == null) return;
    Object? data;
    try {
      data = jsonDecode(encoded);
    } catch (_) {
      data = null;
    }
    if (data is! Map<String, dynamic> ||
        ListingType.fromName(data['type'] as String?) == null) {
      await preferences.remove(_draftKey); // unreadable draft
      return;
    }
    if (mounted) setState(() => _savedDraft = data as Map<String, dynamic>);
  }

  void _resumeDraft() {
    final data = _savedDraft;
    if (data == null) return;
    _applyDraft(data);
  }

  Future<void> _discardDraft() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_draftKey);
    if (mounted) setState(() => _savedDraft = null);
  }

  /// Starts a brand-new, empty listing of [type]. Any saved draft is
  /// replaced: it is deleted now and the new form autosaves over it.
  Future<void> _startFresh(ListingType type) async {
    setState(() {
      _resetForm();
      _type = type;
      _step = 1;
      _savedDraft = null;
    });
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_draftKey);
  }

  /// Puts every field back to its initial, empty value.
  void _resetForm() {
    for (final controller in [
      _listingName,
      _destination,
      _area,
      _address,
      _description,
      _mapUrl,
      _serviceType,
      _operatorName,
      _baseLocation,
      _cuisine,
    ]) {
      controller.clear();
    }
    _phone.text = widget.phone;
    _photos.clear();
    _coverPhoto = 0;
    _priceRange = kRestaurantPriceRanges[1];
    _confirm = false;
    _saved = false;
    for (final item in _menu) {
      item.dispose();
    }
    _menu
      ..clear()
      ..add(_MenuItemDraft());
    for (final room in _rooms) {
      room.dispose();
    }
    _rooms
      ..clear()
      ..add(_RoomDraft());
    for (final season in _seasons) {
      season.dispose();
    }
    _seasons.clear();
    for (final vehicle in _vehicles) {
      vehicle.dispose();
    }
    _vehicles
      ..clear()
      ..add(_VehicleDraft());
    for (final route in _routes) {
      route.dispose();
    }
    _routes
      ..clear()
      ..add(_RouteDraft());
  }

  void _prefillFromListing(MockListing listing) {
    _editingId = listing.id;
    _type = ListingType.fromName(listing.type) ?? ListingType.guesthouse;
    _step = 1;
    _listingName.text = listing.businessName;
    _destination.text = listing.destination;
    _area.text = listing.details['area'] as String? ?? '';
    _address.text = '';
    _phone.text = listing.details['phone'] as String? ?? widget.phone;
    _description.text = listing.details['description'] as String? ?? '';
    _mapUrl.text = listing.details['mapUrl'] as String? ?? '';
    final storedPhotos = listing.details['photos'] as List<dynamic>? ?? [];
    _photos
      ..clear()
      ..addAll(storedPhotos.cast<String>());
    _coverPhoto = (listing.details['coverPhoto'] as num?)?.toInt() ?? 0;

    if (listing.isGuesthouse) {
      final rooms = listing.details['rooms'] as List<dynamic>? ?? [];
      if (rooms.isNotEmpty) {
        _rooms.clear();
        for (final r in rooms) {
          final draft = _RoomDraft();
          draft.type = r['type'] as String? ?? 'Double';
          draft.capacity = (r['capacity'] as num?)?.toInt() ?? 2;
          draft.rooms = (r['rooms'] as num?)?.toInt() ?? 1;
          draft.offSeason = r['offSeason'] as String? ?? '';
          draft.peak = r['peak'] as String? ?? '';
          _rooms.add(draft);
        }
      }
    } else if (listing.isRestaurant) {
      _cuisine.text = listing.details['cuisine'] as String? ?? '';
      final range = listing.details['priceRange'] as String?;
      _priceRange = normalizePriceRange(range) ?? _priceRange;
      _restoreMenu(listing.menuItems);
    } else {
      _serviceType.text = listing.details['serviceType'] as String? ?? '';
      _operatorName.text = listing.businessName;
      _baseLocation.text = listing.destination;
      final vehicles = listing.details['vehicles'] as List<dynamic>? ?? [];
      if (vehicles.isNotEmpty) {
        _vehicles.clear();
        for (final v in vehicles) {
          final draft = _VehicleDraft();
          draft.name.text = v['name'] as String? ?? '';
          draft.capacity = (v['capacity'] as num?)?.toInt() ?? 4;
          draft.quantity = (v['quantity'] as num?)?.toInt() ?? 1;
          draft.photo = v['photo'] as String?;
          _vehicles.add(draft);
        }
      }
      final routes = listing.details['routes'] as List<dynamic>? ?? [];
      if (routes.isNotEmpty) {
        _routes.clear();
        for (final r in routes) {
          final draft = _RouteDraft();
          draft.from = r['from'] as String? ?? '';
          draft.to = r['to'] as String? ?? '';
          draft.stops.addAll(_RouteDraft.stopsFrom(r['stops']));
          draft.price = r['price'] as String? ?? '';
          draft.basis = r['basis'] as String? ?? 'per vehicle';
          draft.duration.text = r['duration'] as String? ?? '';
          _routes.add(draft);
        }
      }
    }
  }

  @override
  void dispose() {
    for (final controller in [
      _listingName,
      _destination,
      _area,
      _address,
      _phone,
      _description,
      _mapUrl,
      _serviceType,
      _operatorName,
      _baseLocation,
      _cuisine,
    ]) {
      controller.dispose();
    }
    for (final item in _menu) {
      item.dispose();
    }
    for (final room in _rooms) {
      room.dispose();
    }
    for (final season in _seasons) {
      season.dispose();
    }
    for (final vehicle in _vehicles) {
      vehicle.dispose();
    }
    for (final route in _routes) {
      route.dispose();
    }
    super.dispose();
  }

  void _continue() {
    FocusScope.of(context).unfocus();
    if (!_validateStep()) return;
    if (_step < 4) {
      setState(() {
        _step++;
        _saved = false;
      });
      _autosave();
    }
  }

  bool _validateStep() {
    if (_type == null) {
      _toast('Choose a listing type to continue');
      return false;
    }
    if ((_guesthouse || _restaurant) && _step == 1) {
      if (_listingName.text.trim().length < 3 ||
          _listingName.text.trim().length > 60) {
        _toast('Listing name must be 3 to 60 characters');
        return false;
      }
      if (_destination.text.isEmpty || _area.text.trim().isEmpty) {
        _toast('Please add a destination and area');
        return false;
      }
      if (_restaurant && _cuisine.text.trim().isEmpty) {
        _toast('Please add the type of cuisine you serve');
        return false;
      }
      if (_description.text.length > 300) {
        _toast('Short description must be 300 characters or fewer');
        return false;
      }
      if (_mapUrl.text.trim().isEmpty) {
        _toast('Please add a Google Maps pin link for your location');
        return false;
      }
    } else if ((_guesthouse || _restaurant) && _step == 2 &&
        !_checkPhotos()) {
      return false;
    } else if (_guesthouse && _step == 2) {
      if (_rooms.any((room) => room.rooms < 1 || room.capacity < 1)) {
        _toast('Each room must have at least one room and one guest');
        return false;
      }
    } else if (_guesthouse && _step == 3) {
      if (_seasons.any((season) => season.start == null || season.end == null)) {
        _toast('Choose a start and end date for every peak period');
        return false;
      }
      for (final season in _seasons) {
        if (season.end!.isBefore(season.start!)) {
          _toast('A peak period end date must be after its start date');
          return false;
        }
      }
      for (var i = 0; i < _seasons.length; i++) {
        for (var j = i + 1; j < _seasons.length; j++) {
          if (_overlaps(_seasons[i], _seasons[j])) {
            _toast('Peak periods cannot overlap');
            return false;
          }
        }
      }
      if (_rooms.any((room) => _price(room.offSeason) <= 0 ||
          _price(room.peak) <= 0)) {
        _toast('Every room price must be above 0');
        return false;
      }
    } else if (_restaurant && _step == 3) {
      final error = validateMenuItems(_menuData());
      if (error != null) {
        _toast(error);
        return false;
      }
    } else if (_transport && _step == 1) {
      if (_serviceType.text.isEmpty ||
          _operatorName.text.trim().isEmpty ||
          _baseLocation.text.isEmpty) {
        _toast('Please complete the service details');
        return false;
      }
    } else if (_transport && _step == 2) {
      if (_vehicles.any((v) => v.uploading)) {
        _toast('Please wait for the photos to finish uploading');
        return false;
      }
      if (!_checkPhotos()) return false;
      if (_vehicles.any((vehicle) =>
          vehicle.name.text.trim().isEmpty ||
          vehicle.capacity < 1 ||
          vehicle.quantity < 1)) {
        _toast('Complete every vehicle (name, seats and quantity)');
        return false;
      }
    } else if (_transport && _step == 3) {
      // Routes are entered on step 3, so they are checked here (they used to
      // be checked on step 2, which made the Vehicles step impossible to pass).
      // Stops must be filled in, distinct and differ from both ends; a route
      // that is another one reversed is rejected (routes run both ways).
      final routes = _routes
          .map((r) => TransportRoute(
                from: r.from.trim(),
                to: r.to.trim(),
                stops: r.stops.map((s) => s.trim()).toList(),
                price: _price(r.price),
                basis: r.basis,
              ))
          .toList();
      for (var i = 0; i < routes.length; i++) {
        final problem = validateRoute(routes[i], i, routes);
        if (problem != null) {
          _toast(problem);
          return false;
        }
      }
    }
    return true;
  }

  /// Every listing type (Stays, Food, Transport) needs at least one uploaded
  /// photo: the app never substitutes a stock picture.
  bool _checkPhotos() {
    if (_uploadingPhotos) {
      _toast('Please wait for the photos to finish uploading');
      return false;
    }
    if (_photos.isEmpty) {
      _toast('Add at least one photo of your service');
      return false;
    }
    return true;
  }

  bool _overlaps(_SeasonDraft a, _SeasonDraft b) {
    return !a.end!.isBefore(b.start!) && !b.end!.isBefore(a.start!);
  }

  int _price(String value) => int.tryParse(value.trim()) ?? 0;

  Future<void> _submit() async {
    if (!_confirm || _submitting) return;
    // Covers old drafts and edits of listings saved before photos were
    // required: they cannot be submitted without one.
    if (!_checkPhotos()) return;
    setState(() => _submitting = true);
    try {
      final listing = MockListing(
        id: _editingId ?? MockStore.nextListingId(),
        providerId: MockStore.currentProviderId,
        type: _type!.name,
        businessName: _listingBusinessName,
        destination: _listingDestination,
        details: _listingDetails(),
      );
      if (_editingId != null) {
        await MockStore.updateListing(listing);
      } else {
        await MockStore.addListing(listing);
      }
      // Clear saved draft so the next new-listing session starts clean.
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
      if (mounted) setState(() => _submitted = true);
    } catch (e) {
      if (mounted) {
        _toast('Save failed: $e');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _autosave() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(
      _draftKey,
      jsonEncode(_draftData()),
    );
    if (mounted) setState(() => _saved = true);
  }

  /// What is saved to `listings.details`: the draft minus other types' fields.
  Map<String, Object?> _listingDetails() {
    final data = _draftData();
    final type = _type;
    if (type != null) {
      data.removeWhere((key, _) => type.foreignDetailKeys.contains(key));
    }
    return data;
  }

  List<Map<String, dynamic>> _menuData() => _menu
      .map((item) => <String, dynamic>{
            'name': item.name.text.trim(),
            'description': item.description.text.trim(),
            'price': _price(item.price.text),
            'category': item.category,
          })
      .toList();

  void _restoreMenu(List<Map<String, dynamic>> items) {
    if (items.isEmpty) return;
    for (final item in _menu) {
      item.dispose();
    }
    _menu
      ..clear()
      ..addAll(items.map((m) {
        final draft = _MenuItemDraft();
        draft.name.text = m['name'] as String? ?? '';
        draft.description.text = m['description'] as String? ?? '';
        final price = (m['price'] as num?)?.toInt() ?? 0;
        draft.price.text = price > 0 ? '$price' : '';
        final category = m['category'] as String?;
        if (kMenuCategories.contains(category)) draft.category = category!;
        return draft;
      }));
  }

  Map<String, Object?> _draftData() {
    return {
      'type': _type?.name,
      'cuisine': _cuisine.text.trim(),
      'priceRange': _priceRange,
      'menu': _menuData(),
      'step': _step,
      'listingName': _listingName.text,
      'destination': _destination.text,
      'area': _area.text,
      'address': _address.text,
      'phone': _phone.text,
      'description': _description.text,
      'mapUrl': _mapUrl.text,
      'serviceType': _serviceType.text,
      'operatorName': _operatorName.text,
      'baseLocation': _baseLocation.text,
      'photos': _photos,
      'coverPhoto': _coverPhoto,
      'rooms': _rooms
          .map((room) => {
                'type': room.type,
                'rooms': room.rooms,
                'capacity': room.capacity,
                'offSeason': room.offSeason,
                'peak': room.peak,
              })
          .toList(),
      'seasons': _seasons
          .map((season) => {
                'name': season.name.text,
                'start': season.start?.toIso8601String(),
                'end': season.end?.toIso8601String(),
              })
          .toList(),
      'vehicles': _vehicles
          .map((vehicle) => {
                'name': vehicle.name.text,
                'registration': vehicle.registration.text,
                'capacity': vehicle.capacity,
                'quantity': vehicle.quantity,
                'photo': vehicle.photo,
              })
          .toList(),
      'routes': _routes
          .map((route) => {
                'from': route.from,
                'to': route.to,
                'stops': List<String>.of(route.stops),
                'price': route.price,
                'basis': route.basis,
                'duration': route.duration.text,
              })
          .toList(),
    };
  }

  void _applyDraft(Map<String, dynamic> data) {
    final type = data['type'] as String?;
    setState(() {
      _resetForm();
      _savedDraft = null;
      _type = ListingType.fromName(type);
      _cuisine.text = data['cuisine'] as String? ?? '';
      final range = data['priceRange'] as String?;
      _priceRange = normalizePriceRange(range) ?? _priceRange;
      _restoreMenu((data['menu'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList());
      _step = (data['step'] as num?)?.toInt() ?? 1;
      _listingName.text = data['listingName'] as String? ?? '';
      _destination.text = data['destination'] as String? ?? '';
      _area.text = data['area'] as String? ?? '';
      _address.text = data['address'] as String? ?? '';
      _phone.text = data['phone'] as String? ?? widget.phone;
      _description.text = data['description'] as String? ?? '';
      _mapUrl.text = data['mapUrl'] as String? ?? '';
      _serviceType.text = data['serviceType'] as String? ?? '';
      _operatorName.text = data['operatorName'] as String? ?? '';
      _baseLocation.text = data['baseLocation'] as String? ?? '';
      _photos
        ..clear()
        ..addAll((data['photos'] as List<dynamic>? ?? []).cast<String>());
      _coverPhoto = (data['coverPhoto'] as num?)?.toInt() ?? 0;
      _restoreRooms(data['rooms']);
      _restoreSeasons(data['seasons']);
      _restoreVehicles(data['vehicles']);
      _restoreRoutes(data['routes']);
      _saved = true;
    });
  }

  void _restoreRooms(Object? raw) {
    if (raw is! List || raw.isEmpty) return;
    for (final room in _rooms) {
      room.dispose();
    }
    _rooms
      ..clear()
      ..addAll(raw.whereType<Map>().map((data) {
        final value = _RoomDraft()
          ..type = data['type'] as String? ?? 'Single'
          ..rooms = (data['rooms'] as num?)?.toInt() ?? 1
          ..capacity = (data['capacity'] as num?)?.toInt() ?? 1
          ..offSeason = data['offSeason'] as String? ?? ''
          ..peak = data['peak'] as String? ?? '';
        return value;
      }));
  }

  void _restoreSeasons(Object? raw) {
    if (raw is! List) return;
    for (final season in _seasons) {
      season.dispose();
    }
    _seasons
      ..clear()
      ..addAll(raw.whereType<Map>().map((data) {
        return _SeasonDraft()
          ..name.text = data['name'] as String? ?? ''
          ..start = _parseDate(data['start'])
          ..end = _parseDate(data['end']);
      }));
  }

  void _restoreVehicles(Object? raw) {
    if (raw is! List || raw.isEmpty) return;
    for (final vehicle in _vehicles) {
      vehicle.dispose();
    }
    _vehicles
      ..clear()
      ..addAll(raw.whereType<Map>().map((data) {
        return _VehicleDraft()
          ..name.text = data['name'] as String? ?? ''
          ..registration.text = data['registration'] as String? ?? ''
          ..capacity = (data['capacity'] as num?)?.toInt() ?? 1
          ..quantity = (data['quantity'] as num?)?.toInt() ?? 1
          ..photo = data['photo'] as String?;
      }));
  }

  void _restoreRoutes(Object? raw) {
    if (raw is! List || raw.isEmpty) return;
    for (final route in _routes) {
      route.dispose();
    }
    _routes
      ..clear()
      ..addAll(raw.whereType<Map>().map((data) {
        return _RouteDraft()
          ..from = data['from'] as String? ?? ''
          ..to = data['to'] as String? ?? ''
          ..stops.addAll(_RouteDraft.stopsFrom(data['stops']))
          ..price = data['price'] as String? ?? ''
          ..basis = data['basis'] as String? ?? 'per seat'
          ..duration.text = data['duration'] as String? ?? '';
      }));
  }

  DateTime? _parseDate(Object? value) {
    final text = value as String?;
    return text == null ? null : DateTime.tryParse(text);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(backgroundColor: AppColors.midnight, content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_submitted) {
      return _SubmittedScreen(
        businessName: _listingBusinessName,
        isEdit: _editingId != null,
      );
    }
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return MountainBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(20, 16, 20, 28 + bottomInset),
            child: _type == null ? _typePicker() : _wizard(),
          ),
        ),
      ),
    );
  }

  String get _listingBusinessName =>
      _transport ? _operatorName.text.trim() : _listingName.text.trim();

  String get _listingDestination =>
      _transport ? _baseLocation.text.trim() : _destination.text.trim();

  Widget _typePicker() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AuthHeader(
          eyebrow: 'Provider workspace',
          title: 'What are you listing?',
          subtitle:
              'Choose one now. You can add another kind of listing later.',
        ),
        const SizedBox(height: 28),
        if (_savedDraft != null) ...[
          _SavedDraftCard(
            key: const ValueKey('saved_draft'),
            draft: _savedDraft!,
            onResume: _resumeDraft,
            onDiscard: _discardDraft,
          ),
          const SizedBox(height: 22),
          const Text('OR START A NEW LISTING', style: AppTheme.label),
          const SizedBox(height: 12),
        ],
        for (final type in ListingType.values) ...[
          _TypeCard(
            key: ValueKey('type_${type.name}'),
            icon: type.icon,
            title: type.label,
            subtitle: type.pickerSubtitle,
            onTap: () => _startFresh(type),
          ),
          if (type != ListingType.values.last) const SizedBox(height: 14),
        ],
      ],
    );
  }

  Widget _wizard() {
    final title = _type!.stepTitles;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AuthHeader(
          eyebrow: 'Step $_step of 4',
          title: title[(_step - 1).clamp(0, title.length - 1)],
          subtitle: _isReview
              ? 'Check everything before sending this listing to the admin team.'
              : 'Your progress is kept as a draft while you complete the form.',
        ),
        const SizedBox(height: 18),
        _ProgressBar(step: _step),
        const SizedBox(height: 20),
        if (_step == 1 && (_guesthouse || _restaurant)) _guestBasicInfo(),
        if (_step == 2 && _guesthouse) _guestPhotosAndRooms(),
        if (_step == 3 && _guesthouse) _guestPricing(),
        if (_step == 2 && _restaurant) _photosPanel(),
        if (_step == 3 && _restaurant) _restaurantMenu(),
        if (_step == 1 && _transport) _transportDetails(),
        if (_step == 2 && _transport) _transportVehicles(),
        if (_step == 3 && _transport) _transportReview(),
        _wizardActions(),
      ],
    );
  }

  Widget _guestBasicInfo() {
    return _Panel(
      child: Column(
        children: [
          GlassTextField(
            label: _restaurant ? 'Restaurant name' : 'Listing name',
            icon: Icons.badge_outlined,
            controller: _listingName,
            hint: _restaurant
                ? 'e.g. Café de Hunza'
                : 'e.g. Hunza View Guesthouse',
          ),
          if (_restaurant) ...[
            const SizedBox(height: 16),
            GlassTextField(
              label: 'Cuisine',
              icon: Icons.ramen_dining_outlined,
              controller: _cuisine,
              hint: 'e.g. Hunzai, Pakistani & BBQ',
            ),
            const SizedBox(height: 16),
            _PickerField(
              label: 'Price range',
              value: priceRangeLabel(_priceRange),
              icon: Icons.payments_outlined,
              hint: 'Typical spend per person',
              options: [
                for (final range in kRestaurantPriceRanges)
                  priceRangeLabel(range),
              ],
              onChanged: (value) => setState(() =>
                  _priceRange = normalizePriceRange(value) ?? _priceRange),
            ),
          ],
          const SizedBox(height: 16),
          _PickerField(
            label: 'Destination',
            value: _destination.text,
            icon: Icons.place_outlined,
            hint: 'Choose a destination',
            options: MockStore.allDestinations,
            onChanged: (value) => setState(() => _destination.text = value),
            allowRequest: true,
          ),
          const SizedBox(height: 16),
          GlassTextField(
            label: 'Area / town',
            icon: Icons.location_city_outlined,
            controller: _area,
            hint: 'e.g. Karimabad',
          ),
          const SizedBox(height: 16),
          GlassTextField(
            label: 'Landmark or address (optional)',
            icon: Icons.map_outlined,
            controller: _address,
          ),
          const SizedBox(height: 16),
          GlassTextField(
            label: 'Contact phone',
            icon: Icons.phone_outlined,
            controller: _phone,
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 16),
          GlassTextField(
            label: 'Short description',
            icon: Icons.notes_outlined,
            controller: _description,
            hint: 'Tell travelers what makes this place special',
            keyboardType: TextInputType.multiline,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _description,
              builder: (_, value, __) => Text(
                '${value.text.length}/300',
                style: AppTheme.label,
              ),
            ),
          ),
          const SizedBox(height: 16),
          GlassTextField(
            label: 'Google Maps pin link',
            icon: Icons.pin_drop_outlined,
            controller: _mapUrl,
            hint: 'Paste your Google Maps location link here',
            keyboardType: TextInputType.url,
          ),
        ],
      ),
    );
  }

  Widget _guestPhotosAndRooms() {
    return Column(
      children: [
        _photosPanel(),
        const SizedBox(height: 14),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('ROOM TYPES', style: AppTheme.label),
              const SizedBox(height: 6),
              for (var i = 0; i < _rooms.length; i++) ...[
                _RoomRow(
                  room: _rooms[i],
                  canRemove: _rooms.length > 1,
                  onChanged: () => setState(() {}),
                  onRemove: () => setState(() {
                    _rooms[i].dispose();
                    _rooms.removeAt(i);
                  }),
                ),
                if (i < _rooms.length - 1) const Divider(height: 28),
              ],
              TextButton.icon(
                onPressed: () => setState(() => _rooms.add(_RoomDraft())),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add another room type'),
              ),
              const SizedBox(height: 8),
              _Metric(label: 'Total guest capacity', value: '$_totalCapacity guests'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _restaurantMenu() {
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('MENU · PRICES IN PKR', style: AppTheme.label),
          const SizedBox(height: 6),
          const Text(
            'Travelers see these items. Their average price is used as the '
            'estimated cost per person when planning trips.',
            style: AppTheme.body,
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _menu.length; i++) ...[
            _MenuItemRow(
              key: ObjectKey(_menu[i]),
              item: _menu[i],
              canRemove: _menu.length > 1,
              onChanged: () => setState(() {}),
              onRemove: () => setState(() {
                _menu[i].dispose();
                _menu.removeAt(i);
              }),
            ),
            if (i < _menu.length - 1) const Divider(height: 28),
          ],
          TextButton.icon(
            onPressed: () => setState(() => _menu.add(_MenuItemDraft())),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add menu item'),
          ),
        ],
      ),
    );
  }

  Widget _photosPanel() {
    return _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('PHOTOS', style: AppTheme.label),
              const SizedBox(height: 6),
              const Text(
                  'At least 1 photo is required (up to 8 JPG or PNG, max 5 MB '
                  'each). Travelers see only the photos you upload.',
                  style: AppTheme.body),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (var i = 0; i < _photos.length; i++)
                    _PhotoTile(
                      name: _photos[i],
                      cover: i == _coverPhoto,
                      onCover: () => setState(() => _coverPhoto = i),
                      onRemove: () => setState(() {
                        _photos.removeAt(i);
                        if (_photos.isEmpty) {
                          _coverPhoto = 0;
                        } else if (_coverPhoto >= _photos.length) {
                          _coverPhoto = _photos.length - 1;
                        }
                      }),
                    ),
                  if (_uploadingPhotos)
                    const SizedBox(
                      width: 120,
                      height: 92,
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.summitGold)),
                    )
                  else if (_photos.length < 8)
                    _AddTile(onTap: _pickPhotos, label: 'Add photos'),
                ],
              ),
            ],
          ),
        );
  }

  Widget _guestPricing() {
    return Column(
      children: [
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('PEAK PERIODS', style: AppTheme.label),
              const SizedBox(height: 6),
              const Text('Dates outside these periods use off-season prices.',
                  style: AppTheme.body),
              const SizedBox(height: 12),
              for (var i = 0; i < _seasons.length; i++) ...[
                _SeasonRow(
                  season: _seasons[i],
                  onChanged: () => setState(() {}),
                  onRemove: () => setState(() {
                    _seasons[i].dispose();
                    _seasons.removeAt(i);
                  }),
                ),
                const SizedBox(height: 10),
              ],
              TextButton.icon(
                onPressed: () => setState(() => _seasons.add(_SeasonDraft())),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add peak period'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('PRICE TABLE · PKR PER ROOM / NIGHT',
                  style: AppTheme.label),
              const SizedBox(height: 12),
              for (final room in _rooms) ...[
                Text(room.type, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _NumberField(
                        label: 'Off-season',
                        value: room.offSeason,
                        onChanged: (value) => room.offSeason = value,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _NumberField(
                        label: 'Peak',
                        value: room.peak,
                        onChanged: (value) => room.peak = value,
                      ),
                    ),
                  ],
                ),
                if (_price(room.peak) > 0 &&
                    _price(room.offSeason) > 0 &&
                    _price(room.peak) < _price(room.offSeason))
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Peak price is lower than off-season price. This is allowed.',
                      style: TextStyle(color: AppColors.summitGold, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 16),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _transportDetails() {
    return _Panel(
      child: Column(
        children: [
          _PickerField(
            label: 'Service type',
            value: _serviceType.text,
            icon: Icons.alt_route_outlined,
            hint: 'Choose a service',
            options: const ['Private jeep hire', 'Shared ride', 'Coach'],
            onChanged: (value) => setState(() {
              _serviceType.text = value;
              final basis =
                  value == 'Private jeep hire' ? 'per vehicle' : 'per seat';
              for (final route in _routes) {
                route.basis = basis;
              }
            }),
          ),
          const SizedBox(height: 16),
          GlassTextField(
            label: 'Business or operator name',
            icon: Icons.storefront_outlined,
            controller: _operatorName,
            hint: 'e.g. Karakoram Transport',
          ),
          const SizedBox(height: 16),
          _PickerField(
            label: 'Base location',
            value: _baseLocation.text,
            icon: Icons.place_outlined,
            hint: 'Choose a base location',
            options: MockStore.allDestinations,
            onChanged: (value) => setState(() => _baseLocation.text = value),
          ),
          const SizedBox(height: 16),
          GlassTextField(
            label: 'Contact phone',
            icon: Icons.phone_outlined,
            controller: _phone,
            keyboardType: TextInputType.phone,
          ),
          const SizedBox(height: 16),
          GlassTextField(
            label: 'Google Maps link (optional)',
            icon: Icons.pin_drop_outlined,
            controller: _mapUrl,
            hint: 'Paste your Google Maps location link here',
            keyboardType: TextInputType.url,
          ),
        ],
      ),
    );
  }

  Widget _transportVehicles() {
    return Column(
      children: [
        _photosPanel(),
        _Panel(
          child: Column(
            children: [
              for (var i = 0; i < _vehicles.length; i++) ...[
                _VehicleRow(
                  vehicle: _vehicles[i],
                  canRemove: _vehicles.length > 1,
                  onChanged: () => setState(() {}),
                  onPhoto: () => _pickVehiclePhoto(_vehicles[i]),
                  onRemovePhoto: () =>
                      setState(() => _vehicles[i].photo = null),
                  onRemove: () => setState(() {
                    _vehicles[i].dispose();
                    _vehicles.removeAt(i);
                  }),
                ),
                if (i < _vehicles.length - 1) const Divider(height: 28),
              ],
              TextButton.icon(
                onPressed: () => setState(() => _vehicles.add(_VehicleDraft())),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add another vehicle'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _transportReview() {
    return Column(
      children: [
        _Panel(
          child: Column(
            children: [
              for (final vehicle in _vehicles)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.directions_car_outlined,
                      color: AppColors.summitGold),
                  title: Text(vehicle.name.text.isEmpty
                      ? 'Vehicle name pending'
                      : vehicle.name.text),
                  subtitle: Text(
                    '${vehicle.capacity} seats · quantity ${vehicle.quantity}',
                  ),
                ),
              const Divider(),
              for (final route in _routes) ...[
                _RouteRow(
                  route: route,
                  onChanged: () => setState(() {}),
                  onRemove: _routes.length > 1
                      ? () => setState(() => _routes.remove(route))
                      : null,
                ),
                const SizedBox(height: 10),
              ],
              TextButton.icon(
                onPressed: () => setState(() => _routes.add(_RouteDraft())),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add another route'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _wizardActions() {
    return Column(
      children: [
        const SizedBox(height: 18),
        if (_isReview)
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Summary(
                  title: 'Basic details',
                  value: _transport
                      ? '${_operatorName.text} · ${_serviceType.text}'
                      : _restaurant
                          ? '${_listingName.text} · ${_destination.text} · ${_cuisine.text} · $_priceRange'
                          : '${_listingName.text} · ${_destination.text}',
                  onEdit: () => setState(() => _step = 1),
                ),
                _Summary(
                    title: _type!.stepTitles[1],
                    value: _guesthouse
                        ? '${_photos.length} photos · ${_rooms.length} room types'
                        : _restaurant
                            ? '${_photos.length} photos'
                            : '${_photos.length} photos · ${_vehicles.length} vehicle(s)',
                    onEdit: () => setState(() => _step = 2)),
                _Summary(
                    title: _type!.stepTitles[2],
                    value: _guesthouse
                        ? '$_totalCapacity total guest capacity'
                        : _restaurant
                            ? '${_menu.length} menu item(s)'
                            : '${_routes.length} route(s) configured',
                    onEdit: () => setState(() => _step = 3)),
                const SizedBox(height: 8),
                const Text(
                  'Your listing will stay hidden from travelers until an admin approves it.',
                  style: AppTheme.body,
                ),
                const SizedBox(height: 12),
                _CheckRow(
                  value: _confirm,
                  label: 'I confirm the information is accurate.',
                  onChanged: (value) => setState(() => _confirm = value),
                ),
              ],
            ),
          ),
        Row(
          children: [
            if (_step > 1)
              Expanded(
                child: SecondaryButton(
                  label: 'Back',
                  icon: Icons.arrow_back_rounded,
                  onPressed: () => setState(() => _step--),
                ),
              ),
            if (_step > 1) const SizedBox(width: 10),
            Expanded(
              child: PrimaryButton(
                label: _isReview
                    ? (_submitting ? 'Saving…' : 'Submit for review')
                    : 'Next',
                icon: _isReview
                    ? Icons.send_outlined
                    : Icons.arrow_forward_rounded,
                onPressed: _isReview
                    ? ((_confirm && !_submitting) ? _submit : null)
                    : _continue,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextButton.icon(
          onPressed: _autosave,
          icon: Icon(_saved ? Icons.check_rounded : Icons.save_outlined),
          label: Text(_saved ? 'Draft saved' : 'Save as draft'),
        ),
      ],
    );
  }

  /// Uploads one picked file and returns its public URL, or null on failure.
  /// On web `PlatformFile.path` throws, so only the bytes are used there.
  Future<String?> _uploadPicked(PlatformFile file) async {
    String? url;
    if (!kIsWeb && file.path != null) {
      url = await SupabaseDB.uploadPhoto(file.path!);
    }
    if (url == null && file.bytes != null) {
      final ext = file.name.contains('.')
          ? file.name.split('.').last.toLowerCase()
          : 'jpg';
      url = await SupabaseDB.uploadPhotoBytes(file.bytes!, ext);
    }
    return url;
  }

  /// "Add vehicle photo": picks and uploads one photo for [vehicle].
  Future<void> _pickVehiclePhoto(_VehicleDraft vehicle) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final file = result.files.first;
    if (file.size > 5 * 1024 * 1024) {
      _toast('Photos over 5 MB are not allowed');
      return;
    }
    setState(() => vehicle.uploading = true);
    final url = await _uploadPicked(file);
    if (!mounted) return;
    setState(() {
      vehicle.uploading = false;
      if (url != null) vehicle.photo = url;
    });
    if (url == null) {
      _toast('Photo failed to upload — check Supabase storage setup');
    }
  }

  Future<void> _pickPhotos() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png'],
      allowMultiple: true,
      withData: true, // needed for web; path used on mobile
    );
    if (result == null) return;

    final toUpload = result.files
        .where((f) => f.size <= 5 * 1024 * 1024)
        .take(8 - _photos.length)
        .toList();
    final skipped = result.files.any((f) => f.size > 5 * 1024 * 1024);

    if (toUpload.isEmpty) {
      if (skipped) _toast('Photos over 5 MB were skipped');
      return;
    }

    setState(() => _uploadingPhotos = true);

    int failCount = 0;
    for (final file in toUpload) {
      if (_photos.length >= 8) break;
      final url = await _uploadPicked(file);
      if (!mounted) return;
      if (url != null) {
        if (!_photos.contains(url)) setState(() => _photos.add(url));
      } else {
        failCount++;
      }
    }

    if (!mounted) return;
    setState(() => _uploadingPhotos = false);

    if (skipped) _toast('Photos over 5 MB were skipped');
    if (failCount > 0) {
      _toast('$failCount photo(s) failed to upload — check Supabase storage setup');
    }
  }
}

/// Shown above the type cards when a draft was saved earlier.
class _SavedDraftCard extends StatelessWidget {
  const _SavedDraftCard({
    super.key,
    required this.draft,
    required this.onResume,
    required this.onDiscard,
  });

  final Map<String, dynamic> draft;
  final VoidCallback onResume;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final type = ListingType.fromName(draft['type'] as String?);
    final name = ((type == ListingType.transport
                ? draft['operatorName']
                : draft['listingName']) as String? ??
            '')
        .trim();
    final step = ((draft['step'] as num?)?.toInt() ?? 1).clamp(1, 4);
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(type?.icon ?? Icons.edit_note_outlined,
                  color: AppColors.summitGold, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('SAVED DRAFT', style: AppTheme.label),
                    const SizedBox(height: 4),
                    Text(
                      name.isEmpty ? 'Untitled listing' : name,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${type?.shortLabel ?? 'Listing'} · step $step of 4',
                      style: AppTheme.body,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('discard_draft'),
                  onPressed: onDiscard,
                  icon: const Icon(Icons.delete_outline,
                      color: AppColors.danger),
                  label: const Text('Discard',
                      style: TextStyle(color: AppColors.danger)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('resume_draft'),
                  onPressed: onResume,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.summitGold,
                    foregroundColor: AppColors.deepNight,
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Resume draft'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TypeCard extends StatelessWidget {
  const _TypeCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Icon(icon, size: 34, color: AppColors.summitGold),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(subtitle, style: AppTheme.body),
              ],
            ),
          ),
          const Icon(Icons.arrow_forward_ios_rounded,
              size: 16, color: AppColors.textFaint),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      strong: true,
      child: child,
    );
  }
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.step});
  final int step;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(
        4,
        (index) => Expanded(
          child: Container(
            height: 5,
            margin: EdgeInsets.only(right: index == 3 ? 0 : 6),
            decoration: BoxDecoration(
              color: index <= step
                  ? AppColors.summitGold
                  : AppColors.glassBorder,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ),
    );
  }
}

class _PickerField extends StatefulWidget {
  const _PickerField({
    required this.label,
    required this.value,
    required this.icon,
    required this.hint,
    required this.options,
    required this.onChanged,
    this.allowRequest = false,
  });

  final String label;
  final String value;
  final IconData icon;
  final String hint;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final bool allowRequest;

  @override
  State<_PickerField> createState() => _PickerFieldState();
}

class _PickerFieldState extends State<_PickerField> {
  /// Long lists (destinations) are a type-to-search field with an inline
  /// dropdown; short ones (basis, room type, …) keep the bottom sheet.
  late final bool _searchable = widget.options.length > 8;
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.value);
  late final FocusNode _focus = FocusNode()..addListener(_onFocusChange);

  @override
  void didUpdateWidget(covariant _PickerField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_searchable && !_focus.hasFocus && _ctrl.text != widget.value) {
      _ctrl.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  /// Leaving the field: an exact (any-case) match counts as a pick; any
  /// other half-typed text goes back to the current value.
  void _onFocusChange() {
    if (_focus.hasFocus) return;
    final text = _ctrl.text.trim();
    if (text.isEmpty) return;
    final exact = widget.options
        .where((o) => o.toLowerCase() == text.toLowerCase())
        .firstOrNull;
    if (exact != null) {
      if (exact != widget.value) widget.onChanged(exact);
      _ctrl.text = exact;
    } else {
      _ctrl.text = widget.value;
    }
  }

  Future<void> _requestNew(String name) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await MockStore.addDestinationRequest(name, MockStore.currentProviderId);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
        backgroundColor: Colors.red.shade900,
        duration: const Duration(seconds: 8),
        content: Text('Destination request not sent to admin: $e'),
      ));
    }
    widget.onChanged(name);
    messenger.showSnackBar(SnackBar(
      content: Text(
          '"$name" added to your listing. It will appear globally once an admin approves it.'),
      duration: const Duration(seconds: 4),
    ));
  }

  Widget _searchField() => AutocompleteSearchField(
        controller: _ctrl,
        focusNode: _focus,
        label: widget.label,
        hint: widget.hint,
        icon: widget.icon,
        radius: 16,
        suggestions: () => widget.options.map((o) => SearchSuggestion(o,
            icon: o == widget.value ? Icons.check_rounded : Icons.place_outlined)),
        extraSuggestion: widget.allowRequest
            ? (query, matches) => widget.options
                    .any((o) => o.toLowerCase() == query.toLowerCase())
                ? null
                : SearchSuggestion.request(query)
            : null,
        onSelected: (s) {
          if (s.kind == SuggestionKind.request) {
            _requestNew(s.label);
          } else {
            widget.onChanged(s.label);
          }
        },
        onCleared: () => widget.onChanged(''),
      );

  void _openSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => _PickerSheet(
        label: widget.label,
        value: widget.value,
        options: widget.options,
        allowRequest: widget.allowRequest,
        onChanged: (val) {
          widget.onChanged(val);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_searchable) return _searchField();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label.toUpperCase(), style: AppTheme.label),
        const SizedBox(height: 7),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _openSheet,
          child: InputDecorator(
            decoration: InputDecoration(
              filled: true,
              fillColor: AppColors.glassFill,
              prefixIcon: Icon(widget.icon, color: AppColors.textFaint),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: AppColors.glassBorder),
              ),
            ),
            child: Text(
              widget.value.isEmpty ? widget.hint : widget.value,
              style: TextStyle(
                color: widget.value.isEmpty
                    ? AppColors.textFaint
                    : AppColors.textOnDark,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.allowRequest = false,
  });

  final String label;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final bool allowRequest;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  final _searchCtrl = TextEditingController();
  List<String> _filtered = [];

  @override
  void initState() {
    super.initState();
    _filtered = widget.options;
    _searchCtrl.addListener(_onSearch);
  }

  void _onSearch() {
    final q = _searchCtrl.text.trim().toLowerCase();
    setState(() {
      _filtered = q.isEmpty
          ? widget.options
          : widget.options
              .where((o) => o.toLowerCase().contains(q))
              .toList();
    });
  }

  @override
  void dispose() {
    _searchCtrl.removeListener(_onSearch);
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _requestNew(String name) async {
    try {
      await MockStore.addDestinationRequest(
          name, MockStore.currentProviderId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: Colors.red.shade900,
        duration: const Duration(seconds: 8),
        content: Text('Destination request not sent to admin: $e'),
      ));
    }
    if (!mounted) return;
    Navigator.pop(context);
    widget.onChanged(name);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
            '"$name" added to your listing. It will appear globally once an admin approves it.'),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final kb = MediaQuery.of(context).viewInsets.bottom;
    final query = _searchCtrl.text.trim();
    final showRequest = widget.allowRequest &&
        query.isNotEmpty &&
        !widget.options.any((o) => o.toLowerCase() == query.toLowerCase());

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (_, scrollCtrl) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 24 + kb),
        child: _Panel(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(widget.label, style: AppTheme.title),
              ),
              // Search field
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _searchCtrl,
                  autofocus: false,
                  style: const TextStyle(color: AppColors.textOnDark),
                  decoration: InputDecoration(
                    hintText: 'Search…',
                    hintStyle: const TextStyle(color: AppColors.textFaint),
                    prefixIcon: const Icon(Icons.search_rounded,
                        color: AppColors.textFaint),
                    filled: true,
                    fillColor: AppColors.glassFill,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:
                          const BorderSide(color: AppColors.glassBorder),
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  itemCount: _filtered.length + (showRequest ? 1 : 0),
                  itemBuilder: (_, i) {
                    if (showRequest && i == _filtered.length) {
                      final name = _searchCtrl.text.trim();
                      return ListTile(
                        leading: const Icon(Icons.add_location_alt_outlined,
                            color: AppColors.summitGold),
                        title: Text(
                          'Request to add "$name"',
                          style: const TextStyle(
                              color: AppColors.summitGold,
                              fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Added to your listing now. Visible globally after admin approval.',
                          style: TextStyle(
                              fontSize: 11, color: AppColors.textMuted),
                        ),
                        onTap: () => _requestNew(name),
                      );
                    }
                    final option = _filtered[i];
                    return ListTile(
                      title: Text(option,
                          style: const TextStyle(
                              color: AppColors.textOnDark)),
                      trailing: widget.value == option
                          ? const Icon(Icons.check_rounded,
                              color: AppColors.summitGold)
                          : null,
                      onTap: () {
                        Navigator.pop(context);
                        widget.onChanged(option);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoomDraft {
  String type = 'Single';
  int rooms = 1;
  int capacity = 1;
  String offSeason = '';
  String peak = '';
  void dispose() {}
}

class _RoomRow extends StatelessWidget {
  const _RoomRow({
    required this.room,
    required this.canRemove,
    required this.onChanged,
    required this.onRemove,
  });

  final _RoomDraft room;
  final bool canRemove;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _PickerField(
                label: 'Room type',
                value: room.type,
                icon: Icons.bed_outlined,
                hint: 'Select type',
                options: const ['Single', 'Double', 'Family', 'Dorm'],
                onChanged: (value) {
                  room.type = value;
                  onChanged();
                },
              ),
            ),
            if (canRemove)
              IconButton(
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline, color: AppColors.danger),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _Stepper(
                label: 'Number of rooms',
                value: room.rooms,
                onChanged: (value) {
                  room.rooms = value;
                  onChanged();
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Stepper(
                label: 'Capacity per room',
                value: room.capacity,
                onChanged: (value) {
                  room.capacity = value;
                  onChanged();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.onChanged,
    this.max,
  });

  final String label;
  final int value;
  final int? max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: AppTheme.label),
        const SizedBox(height: 5),
        Container(
          decoration: BoxDecoration(
            color: AppColors.glassFill,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.glassBorder),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: value > 1 ? () => onChanged(value - 1) : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              Text('$value',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(
                onPressed: max != null && value >= max!
                    ? null
                    : () => onChanged(value + 1),
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SeasonDraft {
  final name = TextEditingController();
  DateTime? start;
  DateTime? end;
  void dispose() => name.dispose();
}

class _SeasonRow extends StatelessWidget {
  const _SeasonRow({
    required this.season,
    required this.onChanged,
    required this.onRemove,
  });

  final _SeasonDraft season;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: GlassTextField(
            label: 'Period name',
            icon: Icons.label_outline,
            controller: season.name,
            hint: 'Summer peak',
          ),
        ),
        const SizedBox(width: 8),
        _DateButton(
          label: 'Start',
          date: season.start,
          onTap: () async {
            final date = await _chooseDate(context, season.start);
            if (date != null) {
              season.start = date;
              onChanged();
            }
          },
        ),
        const SizedBox(width: 8),
        _DateButton(
          label: 'End',
          date: season.end,
          onTap: () async {
            final date = await _chooseDate(context, season.end);
            if (date != null) {
              season.end = date;
              onChanged();
            }
          },
        ),
        IconButton(
          onPressed: onRemove,
          icon: const Icon(Icons.delete_outline, color: AppColors.danger),
        ),
      ],
    );
  }
}

class _DateButton extends StatelessWidget {
  const _DateButton({required this.label, required this.date, required this.onTap});
  final String label;
  final DateTime? date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.glassFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.glassBorder),
        ),
        child: Column(
          children: [
            Text(label.toUpperCase(), style: AppTheme.label),
            const SizedBox(height: 4),
            Text(date == null ? 'Pick' : _date(date!),
                style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

Future<DateTime?> _chooseDate(BuildContext context, DateTime? initial) {
  return showDatePicker(
    context: context,
    firstDate: DateTime.now(),
    lastDate: DateTime.now().add(const Duration(days: 3650)),
    initialDate: initial ?? DateTime.now(),
    builder: (context, child) => Theme(
      data: Theme.of(context).copyWith(colorScheme: const ColorScheme.dark(
        primary: AppColors.summitGold,
        onPrimary: AppColors.deepNight,
        surface: AppColors.midnight,
        onSurface: AppColors.textOnDark,
      )),
      child: child!,
    ),
  );
}

String _date(DateTime value) => '${value.day}/${value.month}/${value.year}';

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      initialValue: value,
      onChanged: onChanged,
      keyboardType: TextInputType.number,
      style: const TextStyle(color: AppColors.textOnDark),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.textMuted),
        filled: true,
        fillColor: AppColors.glassFill,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}

class _VehicleDraft {
  final name = TextEditingController();
  final registration = TextEditingController();
  int capacity = 1;
  int quantity = 1;

  /// Public URL of the uploaded vehicle photo, saved as `vehicles[].photo`.
  String? photo;
  bool uploading = false;
  bool get hasPhoto => photo != null && photo!.isNotEmpty;

  void dispose() {
    name.dispose();
    registration.dispose();
  }
}

class _VehicleRow extends StatelessWidget {
  const _VehicleRow({
    required this.vehicle,
    required this.canRemove,
    required this.onChanged,
    required this.onPhoto,
    required this.onRemovePhoto,
    required this.onRemove,
  });
  final _VehicleDraft vehicle;
  final bool canRemove;
  final VoidCallback onChanged;
  final VoidCallback onPhoto;
  final VoidCallback onRemovePhoto;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: GlassTextField(
                label: 'Vehicle name or model',
                icon: Icons.directions_car_outlined,
                controller: vehicle.name,
                hint: 'Toyota Hilux',
              ),
            ),
            if (canRemove)
              IconButton(
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline, color: AppColors.danger),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _Stepper(
                label: 'Seating capacity',
                value: vehicle.capacity,
                max: 60,
                onChanged: (value) {
                  vehicle.capacity = value;
                  onChanged();
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Stepper(
                label: 'Quantity',
                value: vehicle.quantity,
                onChanged: (value) {
                  vehicle.quantity = value;
                  onChanged();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        GlassTextField(
          label: 'Registration (optional)',
          icon: Icons.confirmation_number_outlined,
          controller: vehicle.registration,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (vehicle.uploading)
              const SizedBox(
                width: 120,
                height: 92,
                child: Center(
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: AppColors.summitGold),
                ),
              )
            else if (vehicle.hasPhoto)
              _PhotoTile(
                name: vehicle.photo!,
                cover: false,
                coverLabel: 'Change',
                onCover: onPhoto,
                onRemove: onRemovePhoto,
              )
            else
              _AddTile(onTap: onPhoto, label: 'Add vehicle photo'),
            const SizedBox(width: 12),
            const Expanded(
              child: Text('Optional. Shown with this vehicle.',
                  style: AppTheme.body),
            ),
          ],
        ),
      ],
    );
  }
}

class _MenuItemDraft {
  final name = TextEditingController();
  final description = TextEditingController();
  final price = TextEditingController();
  String category = 'Mains';
  void dispose() {
    name.dispose();
    description.dispose();
    price.dispose();
  }
}

class _MenuItemRow extends StatelessWidget {
  const _MenuItemRow({
    super.key,
    required this.item,
    required this.canRemove,
    required this.onChanged,
    required this.onRemove,
  });
  final _MenuItemDraft item;
  final bool canRemove;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GlassTextField(
          label: 'Item name',
          icon: Icons.restaurant_menu_outlined,
          controller: item.name,
          hint: 'e.g. Chicken Karahi',
        ),
        const SizedBox(height: 12),
        GlassTextField(
          label: 'Description (optional)',
          icon: Icons.notes_outlined,
          controller: item.description,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: GlassTextField(
                label: 'Price (PKR)',
                icon: Icons.payments_outlined,
                controller: item.price,
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PickerField(
                label: 'Category',
                value: item.category,
                icon: Icons.category_outlined,
                hint: 'Category',
                options: kMenuCategories,
                onChanged: (value) {
                  item.category = value;
                  onChanged();
                },
              ),
            ),
          ],
        ),
        if (canRemove)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Remove item'),
            ),
          ),
      ],
    );
  }
}

class _RouteDraft {
  String from = '';
  String to = '';

  /// Intermediate stops, in order from [from] to [to]. Travelers can ride
  /// the route either way; the order is reversed for them automatically.
  final List<String> stops = [];
  String price = '';
  String basis = 'per seat';
  final duration = TextEditingController();
  void dispose() => duration.dispose();

  static List<String> stopsFrom(Object? raw) =>
      raw is List ? raw.whereType<String>().toList() : <String>[];
}

class _RouteRow extends StatelessWidget {
  const _RouteRow({
    required this.route,
    required this.onChanged,
    required this.onRemove,
  });
  final _RouteDraft route;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _PickerField(
                label: 'From',
                value: route.from,
                icon: Icons.trip_origin,
                hint: 'From',
                options: MockStore.allDestinations,
                onChanged: (value) {
                  route.from = value;
                  onChanged();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PickerField(
                label: 'To',
                value: route.to,
                icon: Icons.location_on_outlined,
                hint: 'To',
                options: MockStore.allDestinations,
                onChanged: (value) {
                  route.to = value;
                  onChanged();
                },
              ),
            ),
            if (onRemove != null)
              IconButton(
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline, color: AppColors.danger),
              ),
          ],
        ),
        const SizedBox(height: 10),
        _StopsEditor(route: route, onChanged: onChanged),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _NumberField(
                label: 'Price (PKR)',
                value: route.price,
                onChanged: (value) => route.price = value,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PickerField(
                label: 'Pricing basis',
                value: route.basis,
                icon: Icons.payments_outlined,
                hint: 'Basis',
                options: const ['per vehicle', 'per seat'],
                onChanged: (value) {
                  route.basis = value;
                  onChanged();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GlassTextField(
          label: 'Approx. duration (optional)',
          icon: Icons.schedule_outlined,
          controller: route.duration,
          hint: 'e.g. 3 hours',
        ),
      ],
    );
  }
}

/// Ordered intermediate stops of one route: add, remove, move up / down.
class _StopsEditor extends StatelessWidget {
  const _StopsEditor({required this.route, required this.onChanged});

  final _RouteDraft route;
  final VoidCallback onChanged;

  void _move(int from, int to) {
    final s = route.stops.removeAt(from);
    route.stops.insert(to, s);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final stops = route.stops;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            stops.isEmpty
                ? 'STOPS ON THE WAY (OPTIONAL)'
                : 'STOPS ON THE WAY · ${route.from.isEmpty ? 'Start' : route.from} → … → ${route.to.isEmpty ? 'End' : route.to}',
            style: AppTheme.label,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < stops.length; i++) ...[
            Row(
              key: ValueKey('stop_row_$i'),
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: _PickerField(
                    label: 'Stop ${i + 1}',
                    value: stops[i],
                    icon: Icons.more_vert_rounded,
                    hint: 'Type a place',
                    options: MockStore.allDestinations,
                    onChanged: (value) {
                      stops[i] = value;
                      onChanged();
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'Move up',
                  visualDensity: VisualDensity.compact,
                  onPressed: i == 0 ? null : () => _move(i, i - 1),
                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                ),
                IconButton(
                  tooltip: 'Move down',
                  visualDensity: VisualDensity.compact,
                  onPressed:
                      i == stops.length - 1 ? null : () => _move(i, i + 1),
                  icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                ),
                IconButton(
                  tooltip: 'Remove stop',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    stops.removeAt(i);
                    onChanged();
                  },
                  icon: const Icon(Icons.close_rounded,
                      size: 18, color: AppColors.danger),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          TextButton.icon(
            key: const ValueKey('add_stop'),
            onPressed: () {
              stops.add('');
              onChanged();
            },
            icon: const Icon(Icons.add_location_alt_outlined, size: 18),
            label: const Text('Add stop'),
          ),
        ],
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({
    required this.name,
    required this.cover,
    required this.onCover,
    required this.onRemove,
    this.coverLabel,
  });
  final String name;
  final bool cover;
  final VoidCallback onCover;
  final VoidCallback onRemove;

  /// Replaces the "Cover" / "Set cover" text (vehicle photos use "Change").
  final String? coverLabel;

  @override
  Widget build(BuildContext context) {
    final isUrl = name.startsWith('http');
    return Container(
      width: 120,
      height: 92,
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: cover ? AppColors.summitGold : AppColors.glassBorder,
        ),
      ),
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
              child: isUrl
                  ? Image.network(
                      name,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (_, __, ___) => const Center(
                        child: Icon(Icons.broken_image_outlined,
                            color: AppColors.textFaint, size: 28),
                      ),
                    )
                  : Center(
                      child: Text(name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11)),
                    ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: onCover,
                    child: Text(coverLabel ?? (cover ? 'Cover' : 'Set cover'),
                        style: const TextStyle(
                            color: AppColors.summitGold, fontSize: 10)),
                  ),
                ),
                GestureDetector(
                  onTap: onRemove,
                  child: const Icon(Icons.close, size: 16, color: AppColors.danger),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap, required this.label});
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 120,
        height: 92,
        decoration: BoxDecoration(
          color: AppColors.glassFill,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.glassBorderBright),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add_photo_alternate_outlined,
                color: AppColors.summitGold),
            const SizedBox(height: 5),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.glassFill,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: AppTheme.body)),
          const SizedBox(width: 8),
          Text(value,
              style: const TextStyle(
                  color: AppColors.summitGold, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.title,
    required this.value,
    required this.onEdit,
  });
  final String title;
  final String value;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(value, style: AppTheme.body),
      trailing: TextButton(onPressed: onEdit, child: const Text('Edit')),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.value,
    required this.label,
    required this.onChanged,
  });
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: value,
      onChanged: (next) => onChanged(next ?? false),
      title: Text(label, style: AppTheme.body),
      activeColor: AppColors.summitGold,
      checkColor: AppColors.deepNight,
    );
  }
}

class _SubmittedScreen extends StatelessWidget {
  const _SubmittedScreen({required this.businessName, this.isEdit = false});
  final String businessName;
  final bool isEdit;

  @override
  Widget build(BuildContext context) {
    return MountainBackdrop(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _Panel(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check_circle_outline,
                    size: 62, color: AppColors.summitGold),
                const SizedBox(height: 18),
                Text(
                  isEdit ? "Updated!" : "Submitted!",
                  style: AppTheme.title,
                ),
                const SizedBox(height: 8),
                Text(
                  isEdit
                      ? "Your listing has been updated and is pending re-review."
                      : "We will notify you once it is reviewed.",
                  textAlign: TextAlign.center,
                  style: AppTheme.body,
                ),
                const SizedBox(height: 8),
                Text(
                  "$businessName - Pending review",
                  style: const TextStyle(color: AppColors.summitGold),
                ),
                const SizedBox(height: 22),
                PrimaryButton(
                  label: 'View provider dashboard',
                  onPressed: () => Navigator.of(context).pushReplacement(
                    SmoothPageRoute<void>(
                      builder: (_) => ProviderDashboardScreen(
                        businessName: businessName,
                        phone: '',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ProviderDashboardScreen extends StatefulWidget {
  const ProviderDashboardScreen({
    super.key,
    this.businessName,
    this.phone = '',
  });

  final String? businessName;
  final String phone;

  @override
  State<ProviderDashboardScreen> createState() =>
      _ProviderDashboardScreenState();
}

class _ProviderDashboardScreenState extends State<ProviderDashboardScreen> {
  List<MockListing> get _myListings => MockStore.listings
      .where((l) => l.providerId == MockStore.currentProviderId)
      .toList();

  Future<void> _resubmit(MockListing listing) async {
    await MockStore.resubmitListing(listing.id);
    if (!mounted) return;
    setState(() {});
    Navigator.of(context).push(
      SmoothPageRoute<void>(
        builder: (_) => ProviderListingScreen(
          phone: widget.phone,
          editListing: listing,
        ),
      ),
    ).then((_) => setState(() {}));
  }

  void _editListing(MockListing listing) {
    Navigator.of(context).push(
      SmoothPageRoute<void>(
        builder: (_) => ProviderListingScreen(
          phone: widget.phone,
          editListing: listing,
        ),
      ),
    ).then((_) => setState(() {}));
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return const Color(0xFF4CAF50);
      case 'rejected':
        return AppColors.danger;
      default:
        return AppColors.summitGold;
    }
  }

  @override
  Widget build(BuildContext context) {
    final listings = _myListings;

    return MountainBackdrop(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AuthHeader(
                  eyebrow: 'Provider dashboard',
                  title: 'Your listings',
                  subtitle:
                      'Track review status and keep your travel services up to date.',
                ),
                const SizedBox(height: 22),
                if (listings.isEmpty)
                  _Panel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.add_business_outlined,
                            size: 34, color: AppColors.summitGold),
                        const SizedBox(height: 12),
                        const Text('Add your first listing',
                            style: AppTheme.title),
                        const SizedBox(height: 6),
                        const Text(
                          'Create a guesthouse, hotel, jeep, shared ride or coach listing for travelers.',
                          style: AppTheme.body,
                        ),
                      ],
                    ),
                  )
                else
                  for (final listing in listings) ...[
                    _Panel(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(listing.icon,
                                  size: 28, color: AppColors.summitGold),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(listing.businessName,
                                        style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700)),
                                    Text(
                                        '${listing.destination} · '
                                        '${ListingType.fromName(listing.type)?.shortLabel ?? listing.type}',
                                        style: AppTheme.body),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: _statusColor(listing.status)
                                      .withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: _statusColor(listing.status)),
                                ),
                                child: Text(
                                  listing.status.toUpperCase(),
                                  style: TextStyle(
                                      color: _statusColor(listing.status),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                          if (listing.status == 'pending') ...[
                            const SizedBox(height: 8),
                            const Text(
                              'Hidden from travelers until an admin approves it.',
                              style: AppTheme.body,
                            ),
                          ],
                          if (listing.status != 'rejected') ...[
                            const SizedBox(height: 10),
                            SecondaryButton(
                              label: 'Edit Listing',
                              icon: Icons.edit_outlined,
                              onPressed: () => _editListing(listing),
                            ),
                          ],
                          if (listing.rejectionReason != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0x33B71C1C),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: const Color(0xAAB71C1C)),
                              ),
                              child: Text(
                                'Admin note: ${listing.rejectionReason}',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Color(0xFFFF5252),
                                    height: 1.4),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SecondaryButton(
                              label: 'Edit & Resubmit',
                              icon: Icons.edit_outlined,
                              onPressed: () => _resubmit(listing),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                const SizedBox(height: 4),
                SecondaryButton(
                  label: listings.isEmpty
                      ? 'Create a listing'
                      : 'Add another listing',
                  icon: Icons.add_rounded,
                  onPressed: () => Navigator.of(context)
                      .push(
                        SmoothPageRoute<void>(
                          builder: (_) =>
                              ProviderListingScreen(phone: widget.phone),
                        ),
                      )
                      .then((_) => setState(() {})),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
