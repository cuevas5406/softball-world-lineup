import 'swl_backoffice_mfa.dart';
import 'swl_stadium_review.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_ad_banner.dart';
import 'swl_agenda_date.dart';

class SwlSponsorBackoffice extends StatelessWidget {
  const SwlSponsorBackoffice({super.key});

  @override
  Widget build(BuildContext context) => const SwlBackofficeGate(
    scope: 'sponsors', child: _SponsorCampaigns(),
  );
}

class _SponsorCampaigns extends StatefulWidget {
  const _SponsorCampaigns();

  @override
  State<_SponsorCampaigns> createState() => _SwlSponsorBackofficeState();
}

class _SwlSponsorBackofficeState extends State<_SponsorCampaigns> {
  final _client = Supabase.instance.client;
  List<Map<String, dynamic>>? _campaigns;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _load(); });
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() { _loading = true; _error = null; _campaigns = null; });
    try {
      final account = _client.auth.currentUser?.id;
      final rows = await _client.rpc('swl_pf_backoffice_sponsors')
          .timeout(const Duration(seconds: 12));
      if (mounted && account == _client.auth.currentUser?.id) setState(() => _campaigns = List<Map<String, dynamic>>.from(rows as List));
    } on PostgrestException catch (error) {
      if (mounted) setState(() => _error = switch (error.code) {
        '42501' => 'Acceso administrativo no confirmado. Verifica MFA en el Backoffice web.',
        'PGRST202' || '42883' => 'La administración de campañas aún no está habilitada en Oficial.',
        _ => 'No se pudieron consultar las campañas.',
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudieron consultar las campañas.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? campaign]) async {
    final saved = await showDialog<bool>(context: context,
      builder: (_) => SwlBackofficeGate(
        scope: 'sponsors', requestMfa: false,
        child: _CampaignEditor(campaign: campaign),
      ));
    if (saved == true && mounted) {
      SwlSponsor.invalidateRemoteCampaigns();
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Campañas publicitarias'),
      actions: [
        IconButton(tooltip: 'Revisar estadios',
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => const SwlStadiumReview())),
          icon: const Icon(Icons.place_outlined)),
        IconButton(tooltip: 'Actualizar', onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh)),
      ],
    ),
    floatingActionButton: _campaigns == null || _error != null ? null
        : FloatingActionButton(
            tooltip: 'Nueva campaña',
            onPressed: _loading ? null : _edit,
            child: const Icon(Icons.add),
          ),
    body: ListView(padding: const EdgeInsets.all(12), children: [
      if (_error != null) ListTile(title: Text(_error!)),
      if (_campaigns == null && _loading) const ListTile(subtitle: Text('Consultando campañas…')),
      if (_campaigns?.isEmpty == true) const ListTile(title: Text('Sin campañas registradas.')),
      for (final row in _campaigns ?? const <Map<String, dynamic>>[])
        Card(child: ListTile(
          leading: const Icon(Icons.campaign_outlined),
          title: Text(row['name']?.toString() ?? 'Patrocinador'),
          subtitle: Text([
            row['enabled'] == true ? 'Activada' : 'Desactivada',
            if (DateTime.tryParse('${row['starts_at']}') case final DateTime start)
              swlAgendaDate(start),
            if (DateTime.tryParse('${row['ends_at']}') case final DateTime end)
              'hasta ${swlAgendaDate(end)}',
          ].join(' · ')),
          trailing: const Icon(Icons.edit_outlined),
          onTap: _loading || _error != null ? null : () => _edit(row),
        )),
    ]),
  );
}

class _CampaignEditor extends StatefulWidget {
  const _CampaignEditor({this.campaign});

  final Map<String, dynamic>? campaign;

  @override
  State<_CampaignEditor> createState() => _CampaignEditorState();
}

class _CampaignEditorState extends State<_CampaignEditor> {
  static const _fields = {
    'name': 'Nombre comercial',
    'image_url': 'Enlace HTTPS de la imagen',
    'whatsapp': 'WhatsApp con código de país',
    'phone': 'Teléfono con código de país',
    'website': 'Página web (opcional)',
    'contact_url': 'Enlace de contacto (opcional)',
  };

  final _form = GlobalKey<FormState>();
  late final _inputs = {
    for (final field in _fields.keys)
      field: TextEditingController(text: widget.campaign?[field]?.toString() ?? ''),
  };
  late bool _enabled = widget.campaign?['enabled'] == true;
  late DateTime _start = DateTime.tryParse('${widget.campaign?['starts_at']}')?.toLocal() ?? DateTime.now();
  late DateTime _end = DateTime.tryParse('${widget.campaign?['ends_at']}')?.toLocal() ?? _start.add(const Duration(days: 7));
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in _inputs.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDate(bool start) async {
    final current = start ? _start : _end;
    final day = await showDatePicker(context: context, initialDate: current,
      firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (day == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(current));
    if (time == null || !mounted) return;
    final next = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    setState(() {
      if (start) {
        _start = next;
      } else {
        _end = next;
      }
    });
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final data = <String, dynamic>{
      for (final field in _inputs.entries) field.key: field.value.text.trim(),
      'starts_at': _start.toUtc().toIso8601String(),
      'ends_at': _end.toUtc().toIso8601String(),
      'enabled': _enabled,
      'team_id': widget.campaign?['team_id'],
    };
    if (!_end.isAfter(_start) || SwlSponsor.contactDestination(data) == null) {
      setState(() => _error = 'Indica un contacto válido y una fecha de fin posterior al inicio.');
      return;
    }
    for (final contact in ['whatsapp', 'phone']) {
      data[contact] = (data[contact] as String).replaceAll(RegExp(r'[^0-9]'), '');
    }
    setState(() { _saving = true; _error = null; });
    try {
      await Supabase.instance.client.rpc('swl_pf_backoffice_sponsors', params: {
        if (widget.campaign != null) 'p_id': widget.campaign!['id'],
        if (widget.campaign != null) 'p_revision': widget.campaign!['revision'],
        'p_data': data,
      }).timeout(const Duration(seconds: 12));
      if (mounted) {
        setState(() => _saving = false);
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) setState(() {
        _saving = false;
        _error = 'No se confirmó el guardado. Actualiza las campañas antes de reintentar.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(widget.campaign == null ? 'Nueva campaña' : 'Editar campaña'),
      scrollable: true,
      content: Form(key: _form, child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final (field, label) in _fields.entries.map((entry) => (entry.key, entry.value)))
          TextFormField(
            controller: _inputs[field],
            enabled: !_saving,
            decoration: InputDecoration(labelText: label),
            validator: (input) {
              final value = input?.trim() ?? '';
              if (field == 'name' && (value.isEmpty || value.length > 120)) return 'Indica el nombre comercial.';
              if (field == 'image_url' || (value.isNotEmpty && (field == 'website' || field == 'contact_url'))) {
                final uri = Uri.tryParse(value);
                if (uri == null || uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
                  return 'Indica una dirección HTTPS válida.';
                }
              }
              if ((field == 'whatsapp' || field == 'phone') && value.isNotEmpty &&
                  SwlSponsor.contactDestination({field: value}) == null) {
                return 'Indica un número con código de país.';
              }
              return null;
            },
          ),
        ListTile(title: const Text('Inicio'), subtitle: Text(swlAgendaDate(_start)),
          onTap: _saving ? null : () => _pickDate(true)),
        ListTile(title: const Text('Vencimiento'), subtitle: Text(swlAgendaDate(_end)),
          onTap: _saving ? null : () => _pickDate(false)),
        SwitchListTile(value: _enabled, title: const Text('Activar campaña'),
          onChanged: _saving ? null : (value) => setState(() => _enabled = value)),
        if (_error != null) Text(_error!),
      ])),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: const Text('Volver')),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Guardando…' : 'Guardar')),
      ],
    ),
  );
}
