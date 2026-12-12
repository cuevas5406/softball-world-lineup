import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:image_picker/image_picker.dart';
import 'swl_stadium_map_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

Uri swlStadiumMap(num latitude, num longitude) => Uri.https(
  'www.google.com', '/maps/search/', {'api': '1', 'query': '$latitude,$longitude'},
);

Uri swlStadiumWaze(num latitude, num longitude) => Uri.https(
  'waze.com', '/ul', {'ll': '$latitude,$longitude', 'navigate': 'yes'},
);

typedef SwlStadiumSelection = ({String id, String name});

Future<SwlStadiumSelection?> swlChooseStadium(BuildContext context, SupabaseClient client, String team,
    {bool selectForGame = true}) => showDialog<SwlStadiumSelection>(
      context: context, builder: (_) => _StadiumDirectory(client, team, selectForGame));

class _StadiumDirectory extends StatefulWidget {
  const _StadiumDirectory(this.client, this.team, this.selectForGame);
  final SupabaseClient client;
  final String team;
  final bool selectForGame;

  @override
  State<_StadiumDirectory> createState() => _StadiumDirectoryState();
}

class _StadiumDirectoryState extends State<_StadiumDirectory> {
  final _search = TextEditingController();
  late Future<List<dynamic>> _result = _searchStadiums();

  Future<List<dynamic>> _searchStadiums() async => (await widget.client.rpc(
    'swl_pf_stadiums', params: {'p_team': widget.team, 'p_term': _search.text.trim()},
  ).timeout(const Duration(seconds: 12))) as List<dynamic>;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _refresh() => setState(() => _result = _searchStadiums());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Directorio de estadios'),
    content: SizedBox(width: 420, height: 340, child: Column(children: [
      TextField(controller: _search, textInputAction: TextInputAction.search,
        onSubmitted: (_) => _refresh(),
        decoration: InputDecoration(labelText: 'Nombre, provincia o municipio',
          suffixIcon: IconButton(onPressed: _refresh, icon: const Icon(Icons.search)))),
      Expanded(child: FutureBuilder<List<dynamic>>(future: _result, builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(
          child: Text('Directorio no disponible. Puedes escribir el estadio en Agenda.'));
        final rows = snapshot.data;
        if (rows == null) return const SizedBox.shrink();
        if (rows.isEmpty) return const Center(child: Text('Sin coincidencias'));
        return ListView(children: [
          for (final row in rows.whereType<Map>())
            ListTile(
              title: Text('${row['name']}'),
              subtitle: Text('${row['municipality']}, ${row['province']}'
                '${row['approved'] == true ? '' : ' · Pendiente de revisión'}'),
              onTap: widget.selectForGame && row['approved'] == true ? () => Navigator.pop(context,
                (id: row['id'] as String, name: row['name'] as String)) : null,
              trailing: IconButton(icon: const Icon(Icons.location_on_outlined),
                tooltip: 'Ubicación', onPressed: () => swlShowStadiumLocation(context, row)),
            ),
        ]);
      })),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
      FilledButton(onPressed: () async {
        final saved = await showDialog<bool>(context: context,
          builder: (_) => _StadiumForm(widget.client, widget.team));
        if (mounted && saved == true) _refresh();
      }, child: const Text('Registrar')),
    ],
  );

}

Future<void> swlShowStadiumLocation(BuildContext context, Map row, {Uint8List? picture}) async {
  final url = swlStadiumMap(row['latitude'] as num, row['longitude'] as num);
  await showDialog<void>(context: context, builder: (dialog) => AlertDialog(
    title: Text('${row['name']}'),
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      if (picture != null)
        Image.memory(picture, height: 112, fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink())
      else if (row['photo_url'] case final String photo)
        Image.network(photo, height: 112, width: double.infinity, fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox.shrink()),
      Text('${row['address']}\n${row['latitude']}, ${row['longitude']}'),
    ]),
    actions: [
      TextButton(onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
        child: const Text('Google Maps')),
      TextButton(onPressed: () => launchUrl(
        swlStadiumWaze(row['latitude'] as num, row['longitude'] as num),
        mode: LaunchMode.externalApplication), child: const Text('Waze')),
      TextButton(onPressed: () => SharePlus.instance.share(
        ShareParams(text: '${row['name']}\n$url')), child: const Text('Compartir')),
    ],
  ));
}

Future<void> swlShowGameStadium(BuildContext context, SupabaseClient client, String gameId) async {
  try {
    final result = await client.rpc('swl_pf_game_stadium', params: {'p_game_id': gameId})
        .timeout(const Duration(seconds: 10));
    if (!context.mounted) return;
    if (result is Map && result['latitude'] is num && result['longitude'] is num) {
      final picture = await swlReadStadiumPicture(client, game: gameId);
      if (context.mounted) await swlShowStadiumLocation(context, result, picture: picture);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Este partido no tiene un estadio confirmado.')));
    }
  } catch (_) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No se pudo consultar la ubicación del partido.')));
  }
}

Future<Uint8List?> swlReadStadiumPicture(SupabaseClient client, {String? game, String? stadium}) async {
  try {
    final result = await client.rpc('swl_pf_stadium_picture', params: {
      if (game != null) 'p_game': game,
      if (stadium != null) 'p_stadium': stadium,
    }).timeout(const Duration(seconds: 5));
    return result is String && result.length <= 336000 ? base64Decode(result) : null;
  } catch (_) {
    return null;
  }
}

class _StadiumForm extends StatefulWidget {
  const _StadiumForm(this.client, this.team);
  final SupabaseClient client;
  final String team;

  @override
  State<_StadiumForm> createState() => _StadiumFormState();
}

class _StadiumFormState extends State<_StadiumForm> {
  final _fields = List.generate(7, (_) => TextEditingController());
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    for (final field in _fields) { field.dispose(); }
    super.dispose();
  }

  Future<void> _gps() async {
    setState(() { _busy = true; _message = null; });
    try {
      final point = await const MethodChannel('swl/stadium_gps').invokeListMethod<double>('locate');
      if (!mounted) return;
      if (point == null || point.length != 2) throw StateError('GPS unavailable');
      _fields[5].text = point[0].toStringAsFixed(5);
      _fields[6].text = point[1].toStringAsFixed(5);
    } catch (_) {
      if (mounted) setState(() => _message = 'Ubicación no disponible. Puedes escribir las coordenadas.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Uint8List? _picture;

  Future<void> _pickPicture() async {
    setState(() { _busy = true; _message = null; });
    try {
      final file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 640, maxHeight: 640);
      if (file == null) return;
      if (await file.length() > 6 * 1024 * 1024) throw const FormatException();
      final buffer = await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          final scale = math.min(1.0, 480 / math.max(descriptor.width, descriptor.height));
          final codec = await descriptor.instantiateCodec(
            targetWidth: math.max(1, (descriptor.width * scale).round()),
            targetHeight: math.max(1, (descriptor.height * scale).round()),
          );
          try {
            final image = (await codec.getNextFrame()).image;
            try {
              final png = await image.toByteData(format: ui.ImageByteFormat.png);
              if (png == null || png.lengthInBytes > 245760) throw const FormatException();
              if (mounted) setState(() => _picture =
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
            } finally { image.dispose(); }
          } finally { codec.dispose(); }
        } finally { descriptor.dispose(); }
      } finally { buffer.dispose(); }
    } catch (_) {
      if (mounted) setState(() => _message = 'No se pudo preparar la foto. Elige una imagen más pequeña.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final values = _fields.map((field) => field.text.trim()).toList();
    final latitude = double.tryParse(values[5].replaceAll(',', '.'));
    final longitude = double.tryParse(values[6].replaceAll(',', '.'));
    if (latitude == null || longitude == null || !latitude.isFinite || !longitude.isFinite ||
        latitude.abs() > 90 || longitude.abs() > 180 || values.take(3).any((value) => value.length < 2)) {
      setState(() => _message = 'Completa nombre, provincia, municipio y coordenadas válidas.');
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      final picture = _picture;
      await widget.client.rpc(
        picture == null ? 'swl_pf_stadium_submit' : 'swl_pf_stadium_submit_with_photo', params: {
        if (picture != null) 'p_photo': base64Encode(picture),
        'p_team': widget.team, 'p_name': values[0], 'p_province': values[1],
        'p_municipality': values[2], 'p_sector': values[3], 'p_address': values[4],
        'p_latitude': latitude, 'p_longitude': longitude,
      }).timeout(const Duration(seconds: 12));
      if (mounted) Navigator.pop(context, true);
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _message = error.code == '23505'
        ? 'Ya existe un estadio con ese nombre o coordenadas.'
        : 'No se pudo guardar el estadio.');
    } catch (_) {
      if (mounted) setState(() => _message = 'No se pudo confirmar el registro.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Registrar estadio'),
    scrollable: true,
    content: Column(mainAxisSize: MainAxisSize.min, children: [
      for (final (index, label) in [
        'Nombre', 'Provincia', 'Municipio', 'Sector', 'Dirección', 'Latitud', 'Longitud',
      ].indexed)
        TextField(controller: _fields[index], enabled: !_busy,
          keyboardType: index >= 5 ? const TextInputType.numberWithOptions(signed: true, decimal: true) : null,
          decoration: InputDecoration(labelText: label)),
      TextButton.icon(onPressed: _busy ? null : () async {
        final point = await swlPickStadiumPoint(context, (
          latitude: double.tryParse(_fields[5].text) ?? 18.4861,
          longitude: double.tryParse(_fields[6].text) ?? -69.9312,
        ));
        if (point == null || !mounted) return;
        _fields[5].text = point.latitude.toStringAsFixed(5);
        _fields[6].text = point.longitude.toStringAsFixed(5);
      }, icon: const Icon(Icons.map_outlined), label: const Text('Elegir en mapa')),
      TextButton.icon(onPressed: _busy ? null : _gps,
        icon: const Icon(Icons.my_location), label: const Text('Usar GPS')),
      if (_picture case final picture?)
        Image.memory(picture, height: 90, fit: BoxFit.contain),
      TextButton.icon(onPressed: _busy ? null : _pickPicture,
        icon: const Icon(Icons.add_a_photo_outlined), label: const Text('Foto opcional')),
      if (_picture != null)
        TextButton(onPressed: _busy ? null : () => setState(() => _picture = null),
          child: const Text('Quitar foto')),
      if (_message != null) Text(_message!),
    ]),
    actions: [
      TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancelar')),
      FilledButton(onPressed: _busy ? null : _save, child: const Text('Guardar')),
    ],
  );
}
