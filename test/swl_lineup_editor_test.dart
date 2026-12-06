import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:softball_world_lineup/swl_lineup_draft.dart';
import 'package:softball_world_lineup/swl_lineup_editor.dart';
import 'package:softball_world_lineup/swl_lineup_templates.dart';
import 'package:softball_world_lineup/swl_match_preparation.dart';
import 'package:softball_world_lineup/swl_roster_repository.dart';

void main() {
  testWidgets('defensa incompleta y advertencia antes de descartar', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(850, 1300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final roster = {
      for (var i = 1; i <= 9; i++)
        '$i': SwlRosterPlayer(
          playerId: '$i',
          universalId: 'SWL-$i',
          name: 'Jugador $i',
          number: '$i',
          position: 'LF',
          secondaryPosition: '1B',
          isRefuerzo: false,
        ),
    };
    final draft = SwlLineupDraft(roster.keys.toList(), {});
    Map<String, dynamic>? confirmed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                final result = await showSwlLineupEditor(
                  context,
                  teamName: 'Equipo',
                  roster: roster,
                  draft: draft,
                  matchDetails: const SwlMatchPreparation(
                    details: (pin: 'SWL-012345', knockout: 'CONSULT'),
                  ),
                );
                if (result == true) {
                  confirmed = draft.saveParameters(
                    gameId: 'match',
                    teamId: 'team',
                    revision: 1,
                    extended: true,
                  );
                }
              },
              child: const Text('ABRIR'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ABRIR'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('PIN · SWL-012345'), findsOneWidget);
    expect(find.text('Consultar a ambos mánagers'), findsOneWidget);

    // The compact roster page no longer exposes defensive ChoiceChips.
    // Defense is assigned on the second page, only for selected players.
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(CheckboxListTile), findsWidgets);
    await tester.tap(find.text('CONTINUAR · 9 SELECCIONADOS'));
    await tester.pumpAndSettle();
    expect(find.byType(ReorderableListView), findsOneWidget);
    expect(find.text('PIN · SWL-012345'), findsOneWidget);
    expect(find.textContaining('Asigna un pitcher titular'), findsOneWidget);
    expect(draft.pitcherId, isNull);
    expect(confirmed, isNull);
    expect(find.text('GUARDAR ALINEACIÓN'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'GUARDAR ALINEACIÓN')).onPressed, isNull);

    await tester.pageBack();
    await tester.pumpAndSettle();
    final lastPlayer = find.byKey(const ValueKey('roster-9'));
    await tester.ensureVisible(lastPlayer);
    await tester.tap(lastPlayer);
    await tester.pumpAndSettle();
    await tester.tap(find.text('CANCELAR'));
    await tester.pumpAndSettle();
    expect(find.text('¿Descartar cambios?'), findsOneWidget);
    await tester.tap(find.text('DESCARTAR'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(draft.batting, roster.keys.toList());
    expect(draft.positions, isEmpty);
  });

  testWidgets('guardar confirma defensa completa y conserva el orden editado', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(850, 1300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final roster = {
      for (var i = 1; i <= 9; i++)
        '$i': SwlRosterPlayer(
          playerId: '$i',
          universalId: 'SWL-$i',
          name: 'Jugador $i',
          number: '$i',
          position: 'LF',
          secondaryPosition: '1B',
          isRefuerzo: false,
        ),
    };
    final positions = <String, String>{
      for (var i = 1; i <= 9; i++) '$i': swlDefensivePositions[i - 1],
    };
    final draft = SwlLineupDraft(roster.keys.toList(), positions);
    bool? confirmed;
    List<String>? savedDraft;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                confirmed = await showSwlLineupEditor(
                  context,
                  teamName: 'Equipo',
                  roster: roster,
                  draft: draft,
                  onDraftChanged: (working) => savedDraft = working.batting,
                );
              },
              child: const Text('ABRIR'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('ABRIR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('CONTINUAR · 9 SELECCIONADOS'));
    await tester.pumpAndSettle();
    final handles = find.byType(ReorderableDelayedDragStartListener);
    final first = tester.getCenter(handles.at(0));
    final third = tester.getCenter(handles.at(2));
    final drag = await tester.startGesture(first);
    await tester.pump(const Duration(milliseconds: 700));
    await drag.moveTo(third);
    await drag.up();
    await tester.pumpAndSettle();
    expect(savedDraft?.take(2), ['2', '1']);
    expect(draft.batting.take(2), ['1', '2']);
    final save = find.text('GUARDAR ALINEACIÓN');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(confirmed, isTrue);
    expect(draft.batting.take(2), ['2', '1']);
    expect(draft.pitcherId, '1');
    expect(draft.validate(), isNull);
  });
  testWidgets('Mis alineaciones usa el editor sin confirmar un partido', (tester) async {
    await tester.binding.setSurfaceSize(const Size(850, 1300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final roster = {
      for (var i = 1; i <= 9; i++)
        '$i': SwlRosterPlayer(
          playerId: '$i',
          universalId: 'SWL-$i',
          name: 'Jugador $i',
          number: '$i',
          position: 'LF',
          secondaryPosition: '1B',
          isRefuerzo: false,
        ),
    };
    final draft = SwlLineupDraft(roster.keys.toList(), {
      for (var i = 1; i <= 9; i++) '$i': swlDefensivePositions[i - 1],
    });
    final requested = <String>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => ElevatedButton(
        onPressed: () => showSwlLineupEditor(
          context,
          teamName: 'Equipo',
          roster: roster,
          draft: draft,
          templateOnly: true,
          templates: (operation, {revision, id, name, draft}) async {
            requested.add(operation);
            return {'revision': 0, 'templates': {}};
          },
        ),
        child: const Text('ABRIR'),
      ),
    ))));
    await tester.tap(find.text('ABRIR'));
    await tester.pumpAndSettle();
    expect(find.text('Mis alineaciones · Equipo'), findsOneWidget);
    await tester.tap(find.text('CONTINUAR · 9 SELECCIONADOS'));
    await tester.pumpAndSettle();
    expect(find.text('GUARDAR ALINEACIÓN'), findsNothing);
    final back = find.text('VOLVER AL EDITOR');
    await tester.ensureVisible(back);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Mis alineaciones · Equipo'), findsOneWidget);
    expect(requested, isNotEmpty);
    expect(requested, everyElement('read'));
  });

  testWidgets('Cargar y sustituir un pelotero conserva la plantilla y los turnos 12 y 13', (tester) async {
    await tester.binding.setSurfaceSize(const Size(850, 1300));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final roster = {
      for (var i = 2; i <= 15; i++)
        '$i': SwlRosterPlayer(playerId: '$i', universalId: 'SWL-$i',
          name: 'Jugador $i', number: '$i', position: 'LF',
          secondaryPosition: '1B', isRefuerzo: false),
    };
    final positions = {
      for (var i = 1; i <= 9; i++) '$i': swlDefensivePositions[i - 1],
    };
    final original = SwlLineupDraft(
      [for (var i = 2; i <= 14; i++) '$i'], positions,
      pitcherBats: false, designatedId: '10');
    final match = SwlLineupDraft([], {});
    final snapshot = {
      'revision': 3,
      'defaultId': 'starter',
      'templates': {'starter': {'name': 'Domingo', 'draft': {
        ...original.toLocalJson(), 'labels': {'1': 'Abridor retirado'},
      }}},
    };
    final requests = <String>[];
    bool? saved;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(
      builder: (context) => TextButton(
        onPressed: () async => saved = await showSwlLineupEditor(context,
          teamName: 'Equipo', roster: roster, draft: match,
          templates: (operation, {revision, id, name, draft}) async {
            requests.add(operation);
            return snapshot;
          }),
        child: const Text('Preparar partido'),
      ),
    ))));
    await tester.tap(find.text('Preparar partido'));
    await tester.pumpAndSettle();
    expect(find.text('Cargar predeterminada'), findsNothing);
    await tester.tap(find.text('Alineaciones preguardadas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cargar predeterminada'));
    await tester.pumpAndSettle();
    final continueButton = find.widgetWithText(FilledButton, 'CONTINUAR · 13 SELECCIONADOS');
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
    expect(find.textContaining('Abridor retirado'), findsOneWidget);
    expect(find.textContaining('Ya no pertenece al roster autorizado'), findsOneWidget);
    await tester.tap(find.text('Reemplazar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jugador 15 · #15 · SWL-15'));
    await tester.pumpAndSettle();
    await tester.tap(continueButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alineaciones preguardadas'));
    await tester.pumpAndSettle();
    final edit = find.widgetWithText(TextButton, 'Actualizar plantilla cargada');
    expect(tester.widget<TextButton>(edit).onPressed, isNotNull);
    expect(find.text('GUARDAR ALINEACIÓN'), findsOneWidget);
    await tester.tap(find.text('GUARDAR ALINEACIÓN'));
    await tester.pumpAndSettle();
    expect(saved, isTrue);
    expect(match.pitcherId, '15');
    expect(match.pitcherBats, false);
    expect(match.designatedId, '10');
    expect(match.batting.sublist(11), ['13', '14']);
    expect(original.pitcherId, '1');
    expect((snapshot['templates'] as Map)['starter']['draft']['positions']['1'], 'P');
    expect(requests, everyElement('read'));
    expect(tester.takeException(), isNull);
  });


  testWidgets('Guardar plantilla es explícito y conserva la revisión en una pantalla estrecha', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ids = [for (var i = 1; i <= 9; i++) '$i'];
    final draft = SwlLineupDraft(ids, {
      for (final (index, id) in ids.indexed) id: swlDefensivePositions[index],
    });
    final writes = <(String, int?, String?)>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(children: [
      SwlLineupTemplatePanel(
        request: (operation, {revision, id, name, draft}) async {
          if (operation == 'read') return {'revision': 7, 'templates': {}};
          writes.add((operation, revision, name));
          expect(draft!.pitcherId, '1');
          expect(draft.pitcherBats, true);
          return {'revision': 8, 'templates': {}};
        },
        draft: draft, available: () => true,
      ),
    ]))));
    await tester.pumpAndSettle();
    expect(find.text('Guardar como plantilla'), findsNothing);
    await tester.tap(find.text('Alineaciones preguardadas'));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    await tester.tap(find.text('Guardar como plantilla'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Titulares');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar plantilla'));
    await tester.pumpAndSettle();
    expect(writes, [('create', 7, 'Titulares')]);
    expect(find.text('Plantillas actualizadas.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });


  testWidgets('Una revisión recién leída no autoriza sobrescribir una plantilla cargada antes', (tester) async {
    final ids = [for (var i = 1; i <= 9; i++) '$i'];
    final draft = SwlLineupDraft(ids, {
      for (final (index, id) in ids.indexed) id: swlDefensivePositions[index],
    });
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SwlLineupTemplatePanel(
      request: (operation, {revision, id, name, draft}) async {
        expect(operation, 'read');
        return {'revision': 8, 'templates': {'starter': {'name': 'Titulares'}}};
      },
      editing: 'starter', editingRevision: 7,
      draft: draft, available: () => true,
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alineaciones preguardadas'));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(TextButton, 'Actualizar plantilla cargada');
    expect(tester.widget<TextButton>(button).onPressed, isNull);
    expect(find.textContaining('Vuelve a cargar la plantilla'), findsOneWidget);
  });

}
