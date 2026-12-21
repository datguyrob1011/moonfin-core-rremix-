import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get_it/get_it.dart';
import 'package:moonfin_design/moonfin_design.dart';
import 'package:server_core/server_core.dart' hide ImageType;

import '../holiday/holiday_hub_data.dart';
import '../holiday/holiday_hub_screen.dart';
import 'movies_home_data.dart';
import 'movies_home_screen.dart';

/// Which page a library opens on.
enum LibraryLanding { grid, holidayHub, moviesHome, showsHome }

/// Fork: a seasonal library opens the holiday hub, a movie library the Movies
/// home and a TV library the Shows home. Everything else opens the grid.
LibraryLanding landingFor({required String name, String? collectionType}) {
  if (isHolidayLibraryName(name)) return LibraryLanding.holidayHub;
  if (collectionType?.toLowerCase() == 'movies') {
    return LibraryLanding.moviesHome;
  }
  if (collectionType?.toLowerCase() == 'tvshows') {
    return LibraryLanding.showsHome;
  }
  return LibraryLanding.grid;
}

/// Looks up a library's name and type once per session and opens its landing
/// page, or [fallback] (the grid) when it has none or the lookup fails.
class LibraryLandingGate extends StatefulWidget {
  final String libraryId;
  final String? serverId;
  final Widget fallback;

  const LibraryLandingGate({
    super.key,
    required this.libraryId,
    required this.fallback,
    this.serverId,
  });

  static final _cache = <String, ({String name, String? type})>{};

  @override
  State<LibraryLandingGate> createState() => _LibraryLandingGateState();
}

class _LibraryLandingGateState extends State<LibraryLandingGate> {
  ({String name, String? type})? _meta;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _meta = LibraryLandingGate._cache[widget.libraryId];
    if (_meta == null) unawaited(_lookUp());
  }

  Future<void> _lookUp() async {
    try {
      final client = GetIt.instance<MediaServerClient>();
      final data = await client.itemsApi.getItem(widget.libraryId, fields: '');
      final meta = (
        name: data['Name'] as String? ?? '',
        type: data['CollectionType'] as String?,
      );
      LibraryLandingGate._cache[widget.libraryId] = meta;
      if (mounted) setState(() => _meta = meta);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final meta = _meta;
    if (_failed) return widget.fallback;
    if (meta == null) {
      return Scaffold(backgroundColor: AppColorScheme.background);
    }
    return switch (landingFor(name: meta.name, collectionType: meta.type)) {
      LibraryLanding.grid => widget.fallback,
      LibraryLanding.holidayHub => HolidayHubScreen(
        libraryId: widget.libraryId,
        libraryName: meta.name,
        serverId: widget.serverId,
      ),
      LibraryLanding.moviesHome => MoviesHomeScreen(
        libraryId: widget.libraryId,
        libraryName: meta.name,
        serverId: widget.serverId,
      ),
      LibraryLanding.showsHome => MoviesHomeScreen(
        libraryId: widget.libraryId,
        libraryName: meta.name,
        serverId: widget.serverId,
        kind: LandingKind.shows,
      ),
    };
  }
}
