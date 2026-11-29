import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

typedef SwlPreparationDetails = ({String? pin, String? knockout});

const swlKnockoutLabels = {
  'AUTO': 'Knockout automático',
  'CONSULT': 'Consultar a ambos mánagers',
  'DISABLED': 'Sin knockout',
};

SwlPreparationDetails? swlPreparationDetails(
  Map<String, dynamic> game,
  String? managerTeam,
) {
  if (managerTeam == null ||
      (game['home_team_id'] != managerTeam &&
          game['away_team_id'] != managerTeam)) {
    return null;
  }
  final pin = game['game_pin'];
  final knockout = game['swl_knockout_mode'];
  return (
    pin: pin is String && RegExp(r'^SWL-\d{6}$').hasMatch(pin) ? pin : null,
    knockout: knockout is String && swlKnockoutLabels.containsKey(knockout)
        ? knockout
        : null,
  );
}

bool swlCanChangeKnockout(Map<String, dynamic> game, String? managerTeam) =>
    managerTeam != null &&
    managerTeam == game['home_team_id'] &&
    game['status'] == 'SCHEDULED' &&
    swlPreparationDetails(game, managerTeam)?.knockout != null;

Uri swlMatchPinWhatsApp(String pin) => Uri.https('wa.me', '/', {
  'text': 'Softball World Lineup · PIN del partido: $pin',
});

class SwlMatchPreparation extends StatelessWidget {
  const SwlMatchPreparation({
    super.key,
    required this.details,
    this.onKnockoutChanged,
  });

  final SwlPreparationDetails details;
  final ValueChanged<String>? onKnockoutChanged;

  Future<void> _copy(BuildContext context, String pin) async {
    try {
      await Clipboard.setData(ClipboardData(text: pin));
      if (context.mounted) _notice(context, 'PIN copiado.');
    } catch (_) {
      if (context.mounted) _notice(context, 'No se pudo copiar el PIN.');
    }
  }

  Future<void> _share(BuildContext context, String pin) async {
    try {
      if (await launchUrl(
        swlMatchPinWhatsApp(pin),
        mode: LaunchMode.externalApplication,
      )) {
        return;
      }
    } catch (_) {
      // The PIN remains available through the copy action.
    }
    if (context.mounted) _notice(context, 'No se pudo abrir WhatsApp.');
  }

  void _notice(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final knockout = details.knockout;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (details.pin case final String pin)
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'PIN · $pin',
                style: const TextStyle(
                  color: Colors.amber,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                tooltip: 'Copiar PIN',
                onPressed: () => _copy(context, pin),
                icon: const Icon(Icons.copy, size: 18),
              ),
              IconButton(
                tooltip: 'Compartir PIN por WhatsApp',
                onPressed: () => _share(context, pin),
                icon: const Icon(Icons.chat_outlined, size: 18),
              ),
            ],
          ),
        if (knockout != null && onKnockoutChanged != null)
          DropdownButton<String>(
            isExpanded: true,
            value: knockout,
            items: [
              for (final option in swlKnockoutLabels.entries)
                DropdownMenuItem(value: option.key, child: Text(option.value)),
            ],
            onChanged: (value) {
              if (value != null && value != knockout) onKnockoutChanged!(value);
            },
          )
        else
          Text(
            swlKnockoutLabels[knockout] ?? 'Modalidad de knockout no disponible',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
