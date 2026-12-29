// Compile with Dart to reuse the exact Flutter projection in Backoffice.
import 'dart:convert';
import 'dart:js_interop';
import '../lib/swl_live_pitching_ranking.dart';

@JS('swlNewPitchingRanking')
external set _newRanking(JSFunction value);

void main() {
  _newRanking = (() {
    final ranking = SwlLivePitchingAccumulator();
    return ((JSString raw) {
      final request = jsonDecode(raw.toDart) as Map<String,dynamic>;
      if (request['limit'] case final int limit) {
        return jsonEncode(ranking.result(limit:limit)).toJS;
      }
      final page = request['page'] as Map;
      for (final player in (page['players'] as List).cast<Map>()) {
        ranking.addPlayer(player['id'] as String,player['name'] as String);
      }
      for (final row in (page['games'] as List).cast<Map>()) {
        ranking.addGame(Map<String,dynamic>.from(row['source'] as Map),
          (row['scope'] as List).cast<String>().toSet());
      }
      return 'OK'.toJS;
    }).toJS;
  }).toJS;
}
