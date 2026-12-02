import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> swlShareMessage(
  BuildContext context, {
  required String subject,
  required String message,
}) async {
  final option = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.chat_outlined),
          title: const Text('WhatsApp'),
          onTap: () => Navigator.pop(sheet, 'whatsapp'),
        ),
        ListTile(
          leading: const Icon(Icons.email_outlined),
          title: const Text('Correo electrónico'),
          onTap: () => Navigator.pop(sheet, 'email'),
        ),
      ],
    )),
  );
  if (option == null || !context.mounted) return;
  final uri = option == 'whatsapp'
      ? Uri.https('wa.me', '/', {'text': message})
      : Uri(scheme: 'mailto', query: [
          'subject=${Uri.encodeComponent(subject)}',
          'body=${Uri.encodeComponent(message)}',
        ].join('&'));
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Users may retry through the other channel.
  }
  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('No se pudo abrir el canal seleccionado.')),
  );
}
