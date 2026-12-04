import 'package:supabase_flutter/supabase_flutter.dart';

import 'swl_fielding_capture.dart' show swlFieldingCaptureEnabled;

Future<List<Map<String, dynamic>>> swlReadPrivateFielding(
  SupabaseClient client, String gameId, int version, List<Map<String, dynamic>> events, {
  required void Function() onUnavailable,
}) async {
  Map<dynamic, dynamic> credits = const {};
  if (swlFieldingCaptureEnabled && client.auth.currentUser != null && events.isNotEmpty) {
    try {
      final response = await client.rpc('swl_v59_event_fielding', params: {
        'p_game_id': gameId,
        'p_version': version,
      }).timeout(const Duration(seconds: 6));
      if (response is Map) {
        credits = response;
      } else {
        onUnavailable();
      }
    } catch (_) {
      onUnavailable();
    }
  }
  return swlMergePrivateFielding(events, credits);
}

List<Map<String, dynamic>> swlMergePrivateFielding(
  List<Map<String, dynamic>> events, Map<dynamic, dynamic> credits,
) => [
    for (final event in events)
      if (event['event_data'] case final Map data)
        {
          ...event,
          'event_data': {
            for (final entry in data.entries)
              if (entry.key != 'fielding_credits') entry.key: entry.value,
            if (credits['${event['version']}'] case final List allowed)
              'fielding_credits': allowed,
          },
        }
      else
        event,
  ];
