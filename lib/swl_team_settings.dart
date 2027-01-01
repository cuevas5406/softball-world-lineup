import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_team_logo_editor.dart';
import 'swl_award_standings.dart';

class SwlTeamSettings extends StatefulWidget {
  const SwlTeamSettings({
    super.key,
    required this.teamId,
    required this.name,
    required this.province,
  });

  final String teamId;
  final String name;
  final String province;

  @override
  State<SwlTeamSettings> createState() => _SwlTeamSettingsState();
}

class _SwlTeamSettingsState extends State<SwlTeamSettings> {
  static const _fields = <String, (String, int)>{
    'name': ('Nombre del equipo', 100),
    'province': ('Localidad', 100),
    'primary_color': ('Color principal', 7),
    'secondary_color': ('Color secundario', 7),
    'delegate': ('Delegado o representante', 100),
    'contact': ('Contacto administrativo', 150),
  };
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _controllers;
  int? _revision;
  bool _loading = false;
  bool _saving = false;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _controllers = {
      for (final field in _fields.keys)
        field: TextEditingController(
          text: switch (field) {
            'name' => widget.name,
            'province' => widget.province,
            _ => '',
          },
        ),
    };
    _read();
  }

  Future<void> _read() async {
    setState(() {
      _loading = true;
      _notice = null;
    });
    try {
      final result = await Supabase.instance.client
          .rpc('swl_v57_team_settings', params: {'p_team_id': widget.teamId})
          .timeout(const Duration(seconds: 12));
      if (!mounted) return;
      for (final entry in _controllers.entries) {
        entry.value.text = result[entry.key]?.toString() ?? '';
      }
      setState(() => _revision = (result['revision'] as num).toInt());
    } catch (error) {
      if (mounted)
        setState(
          () =>
              _notice = error is PostgrestException && error.code == 'PGRST202'
              ? 'La edición de datos y colores requiere habilitar la función en Oficial.'
              : 'No se pudo consultar la configuración del equipo.',
        );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_revision == null || !_form.currentState!.validate() || _saving) return;
    setState(() {
      _saving = true;
      _notice = null;
    });
    final values = {
      for (final entry in _controllers.entries)
        entry.key: entry.key.endsWith('_color')
            ? entry.value.text.trim().toUpperCase()
            : entry.value.text.trim(),
    };
    try {
      await Supabase.instance.client
          .rpc(
            'swl_v57_update_team_settings',
            params: {
              'p_team_id': widget.teamId,
              'p_expected_revision': _revision,
              'p_data': values,
            },
          )
          .timeout(const Duration(seconds: 12));
      if (mounted) Navigator.pop(context, values);
    } catch (error) {
      if (mounted)
        setState(
          () => _notice = error is PostgrestException ? error.message : 'No se confirmó el guardado. Comprueba la configuración antes de reintentar.',
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editRankingSector() async {
    final client = Supabase.instance.client;
    try {
      final previous = await client.rpc('swl_v59_team_ranking_sector',
        params: {'p_team_id':widget.teamId}).timeout(const Duration(seconds:12)) as String?;
      if (!mounted) return;
      var value = previous ?? '';
      final result = await showDialog<String>(
        context:context,
        builder: (dialog) => AlertDialog(
          title: const Text('Sector deportivo del equipo'),
          content: TextFormField(
            initialValue:value, maxLength:80,
            decoration: const InputDecoration(
              labelText:'Sector', helperText:'Solo localidad deportiva; no dirección personal.',
              helperMaxLines:2,
            ),
            onChanged:(text) => value=text,
          ),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(dialog),child:const Text('Cancelar')),
            FilledButton(onPressed:()=>Navigator.pop(dialog,value.trim()),child:const Text('Guardar sector')),
          ],
        ),
      );
      if (result == null || !mounted) return;
      await client.rpc('swl_v59_set_team_ranking_sector',params:{
        'p_team_id':widget.teamId,'p_expected':previous,'p_sector':result,
      }).timeout(const Duration(seconds:12));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('Sector deportivo actualizado.')));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('No se confirmó el sector. Verifica el municipio y vuelve a consultar.')));
    }
  }

  static const _colors = {
    '#FACC15': 'Amarillo',
    '#F97316': 'Naranja',
    '#DC2626': 'Rojo',
    '#DB2777': 'Rosa',
    '#9333EA': 'Morado',
    '#2563EB': 'Azul',
    '#0891B2': 'Turquesa',
    '#16A34A': 'Verde',
    '#FFFFFF': 'Blanco',
    '#111827': 'Azul noche',
  };

  static String _colorName(String code) =>
      code.isEmpty ? 'Sin color' : _colors[code.toUpperCase()] ?? 'Color personalizado';

  Future<String?> _customColor() async {
    var value = '';
    final form = GlobalKey<FormState>();
    return showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Color personalizado'),
        content: Form(
          key: form,
          child: TextFormField(
            maxLength: 7,
            decoration: const InputDecoration(labelText: 'Código de color'),
            onChanged: (input) => value = input.trim().toUpperCase(),
            validator: (_) => RegExp(r'^#[0-9A-F]{6}$').hasMatch(value)
                ? null : 'Indica un color válido, por ejemplo #FACC15.',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Volver')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(dialog, value);
            },
            child: const Text('Aplicar color'),
          ),
        ],
      ),
    );
  }

  Future<void> _pickColor(String field) async {
    var selected = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: Text(_fields[field]!.$1),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 8,
              children: [
                for (final color in _colors.keys)
                  IconButton(
                    tooltip: _colors[color],
                    color: Color(int.parse('FF${color.substring(1)}', radix: 16)),
                    icon: const Icon(Icons.circle, size: 32),
                    onPressed: () => Navigator.pop(dialog, color),
                  ),
              ],
            ),
          ),
          SimpleDialogOption(onPressed: () => Navigator.pop(dialog, ''), child: const Text('Sin color')),
          SimpleDialogOption(onPressed: () => Navigator.pop(dialog, 'custom'), child: const Text('Elegir color personalizado')),
        ],
      ),
    );
    if (mounted && selected == 'custom') selected = await _customColor();
    if (mounted && selected != null) setState(() => _controllers[field]!.text = selected!);
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      backgroundColor: const Color(0xFF080D14),
      appBar: AppBar(
        title: const Text('Configuración del equipo'),
        backgroundColor: const Color(0xFF0F1722),
        actions: [
          if (!_loading && !_saving && _revision == null)
            IconButton(
              onPressed: _read,
              icon: const Icon(Icons.refresh),
              tooltip: 'Actualizar',
            ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SwlTeamLogoEditor(teamId: widget.teamId),
              if (swlLiveBattingRankingEnabled || swlLivePitchingRankingEnabled)
                ListTile(
                  title: const Text('Sector deportivo'),
                  subtitle: const Text('Localidad pública del equipo para el ranking'),
                  trailing: const Icon(Icons.place_outlined),
                  onTap: _saving || _loading ? null : _editRankingSector,
                ),
              const SizedBox(height: 16),
              for (final entry in _fields.entries)
                if (entry.key.endsWith('_color'))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.value.$1),
                    subtitle: Text(_colorName(_controllers[entry.key]!.text)),
                    trailing: const Icon(Icons.palette_outlined),
                    enabled: _revision != null && !_saving,
                    onTap: () => _pickColor(entry.key),
                  )
                else
                TextFormField(
                  controller: _controllers[entry.key],
                  enabled: _revision != null && !_saving,
                  maxLength: entry.value.$2,
                  decoration: InputDecoration(
                    labelText: entry.value.$1,
                  ),
                  validator: (raw) {
                    final value = raw?.trim() ?? '';
                    if (entry.key == 'name' && value.isEmpty)
                      return 'Indica el nombre del equipo.';
                    return null;
                  },
                ),
              if (_notice != null)
                Text(
                  _notice!,
                  style: const TextStyle(color: Colors.orangeAccent),
                ),
              if (_revision != null)
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'GUARDANDO…' : 'GUARDAR CONFIGURACIÓN'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
