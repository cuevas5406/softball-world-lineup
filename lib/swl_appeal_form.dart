import 'package:flutter/material.dart';
import 'swl_history_events.dart';
import 'swl_live_scoreboard_snapshot.dart';

/// Off until the separate authenticated RPC/SQL installation is authorized.
const swlAppealEnabled = bool.fromEnvironment('SWL_APPEAL_ENABLED', defaultValue:false);

/// Requires PF106-E separately installed; keep off for existing APKs.
const swlAppealSfEnabled = bool.fromEnvironment('SWL_APPEAL_SF_ENABLED', defaultValue:false);

/// Requires PF106-G; separate build gate for confirmed force appeals.
const swlAppealForceEnabled = bool.fromEnvironment('SWL_APPEAL_FORCE_ENABLED', defaultValue:false);

/// Requires PF106-I; hit correction and exclusive undo stay disabled by default.
const swlAppealHitEnabled = bool.fromEnvironment('SWL_APPEAL_HIT_ENABLED', defaultValue:false);

/// Requires PF106-J, restricted to zero-run corrected halves.
const swlAppealClEnabled = bool.fromEnvironment('SWL_APPEAL_CL_ENABLED', defaultValue:false);

class SwlAppealChoice {
  final int source, base, removedRuns, removedRbi;
  final String kind;
  final bool reclassifySf, forced, reclassifyHit;
  const SwlAppealChoice(this.source,this.base,this.kind,this.removedRuns,this.removedRbi,
      {this.reclassifySf=false,this.forced=false,this.reclassifyHit=false});
  String get description => forced ? 'Omitió ${base == 4 ? 'home' : '${base}B'} (forzada) · corredor de ${source}B' : kind == 'EARLY_RETOUCH'
      ? 'Salió antes del fly · corredor de ${source}B'
      : 'Omitió ${base == 4 ? 'home' : '${base}B'} (no forzada) · corredor de ${source}B';
  String get result => '$removedRuns ${removedRuns==1?'carrera anulada':'carreras anuladas'}';
  Map<String,dynamic> rpcParams(String gameId,int version) => {
    'p_game_id':gameId, 'p_expected_version':version, 'p_source':source,
    'p_base':base, if (!forced) 'p_kind':kind, 'p_window_confirmed':true,
    if (forced) 'p_base_force_confirmed':true,
    if (!reclassifySf && !forced) 'p_review_unchanged':true,
    if (reclassifySf) 'p_review_sf_to_ab':true,
    if (reclassifyHit) 'p_review_hit_to_fc':true,
    if (reclassifySf || forced) 'p_review_other_unchanged':true,
  };
}

/// Local options for tested non-force and original FC force subsets.
/// Hit correction requires explicit separate review, never inferred automatically.
List<SwlAppealChoice> swlAppealChoices(Map data,
    {bool includeSfReclassification=swlAppealSfEnabled,
    bool includeForce=swlAppealForceEnabled,
    bool includeHitReclassification=swlAppealHitEnabled}) {
  final safe=data['safe_destinations'], retired=data['retirements'],
    scoring=data['runs_before_final_out'], ids=data['scoring_player_ids'],
    runs=data['runs'], rbi=data['rbi'];
  if(safe is! Map || retired is! List || scoring is! List || ids is! List ||
      runs is! int || runs<1 || runs>4 || rbi is! int || rbi<0 || rbi>runs ||
      runs!=scoring.length || runs!=ids.length ||
      scoring.any((v)=>v is! int || v<0 || v>3 || safe['$v']!=4) ||
      scoring.toSet().length!=runs || ids.toSet().length!=runs ||
      ids.any((v)=>v is! String || v.isEmpty)) return const [];
  final rawRbi=data['rbi_sources'];
  final Set<int> rbiSources;
  if(rawRbi is List && rawRbi.length==rbi && rawRbi.toSet().length==rbi &&
      rawRbi.every((v)=>v is int && scoring.contains(v))) {
    rbiSources=rawRbi.cast<int>().toSet();
  } else if(data.containsKey('rbi_sources')) {
    return const [];
  } else if(rbi==0) {
    rbiSources={};
  } else if(rbi==runs) {
    rbiSources=scoring.cast<int>().toSet();
  } else {
    return const [];
  }
  final caught=retired.any((r)=>r is Map && r['source']==0 && r['kind']=='CATCH');
  final result=<SwlAppealChoice>[];
  for(var source=3;source>=1;source--){
    final dest=safe['$source'];
    if(dest is! int || dest<source || dest>4 ||
        retired.any((r)=>r is Map && r['source']==source)) continue;
    final removed=scoring.cast<int>().where((v)=>v<=source).toSet();
    final lostRbi=removed.intersection(rbiSources).length;
    // Force is a separate explicit ruling, never inferred merely from a route.
    final forceChain=List.generate(source,(i)=>i).every((i)=>
      safe['$i'] is int && !retired.any((r)=>r is Map && r['source']==i));
    if(includeForce && !caught && forceChain && dest>=source+1 &&
        data['play_kind']=='FIELDER_CHOICE' && data['ab']==1 && data['sf']==0 &&
        (data['batter_base']==null || data['batter_base']==0) &&
        (data['errors_added']==null || data['errors_added']==0) &&
        data['plate_appearance_completed']==true) {
      result.add(SwlAppealChoice(source,source+1,'MISSED_BASE',runs,rbi,forced:true));
    }
    if(includeHitReclassification && !caught && forceChain && dest>=source+1 &&
        data['play_kind']=='MIXED_BATTED' && data['ab']==1 && data['sf']==0 &&
        const [1,2,3].contains(data['batter_base']) && data['errors_added']==0 &&
        data['outs_added']==1 && data['plate_appearance_completed']==true &&
        retired.length==1 && retired.first is Map && retired.first['kind']=='TAG') {
      result.add(SwlAppealChoice(source,source+1,'MISSED_BASE',runs,rbi,
        forced:true,reclassifyHit:true));
    }
    if(removed.isEmpty) continue;
    final needsSfReview=data['sf']==1 && (runs==removed.length || rbi==lostRbi);
    final reclassifySf=needsSfReview && includeSfReclassification &&
        data['ab']==0 && data['plate_appearance_completed']==true &&
        retired.isNotEmpty && retired.first is Map &&
        retired.first['source']==0 && retired.first['kind']=='CATCH' &&
        runs==removed.length && rbi==lostRbi;
    if(needsSfReview && !reclassifySf) continue;
    if(caught) result.add(SwlAppealChoice(source,source,'EARLY_RETOUCH',removed.length,lostRbi,reclassifySf:reclassifySf));
    for(var base=source+1;base<=dest;base++){
      result.add(SwlAppealChoice(source,base,'MISSED_BASE',removed.length,lostRbi,reclassifySf:reclassifySf));
    }
  }
  return result;
}

/// Do not expose an active-CL appeal unless the official inning score proves
/// that the entire half becomes scoreless. Server rechecks the saved snapshot.
List<SwlAppealChoice> swlAppealChoicesForGame(
    SwlLiveScoreboardSnapshot game, Map<String,dynamic> event,
    {bool includeCl=swlAppealClEnabled}) {
  final data=event['event_data'];
  if(data is! Map) return const [];
  final choices=swlAppealChoices(data);
  if(game.clCaptureEnabled==false) return choices;
  if(game.clCaptureEnabled!=true || !includeCl || event['is_top'] is! bool ||
      data['runs'] is! int) return const [];
  final inning=swlHistoryVersion(event['inning']);
  final top=event['is_top']==true;
  final innings=top?game.awayInnings:game.homeInnings;
  final total=top?game.awayRuns:game.homeRuns;
  if(inning==null || inning<1 || inning>innings.length ||
      innings.any((v)=>v==null || v<0) ||
      innings.fold<int>(0,(sum,v)=>sum+(v??0))!=total ||
      innings[inning-1]!=data['runs']) return const [];
  return choices.where((c)=>c.removedRuns==data['runs']).toList();
}

/// The original scorer may act after the half changes, even though the
/// opponent now bats. Server independently verifies roster, actor and version.
bool swlCanReviewAppeal(SwlLiveScoreboardSnapshot game,String? uid,
    Map<String,dynamic>? latest,{required bool undo}) {
  if(uid==null || latest==null || game.status!='IN_PROGRESS' ||
      game.homeSigned || game.awaySigned || game.knockoutPending!=null ||
      game.cancelRequestedBy!=null || game.finishRequestedBy!=null ||
      !game.hasKnownHalf || game.homeManagerId==game.awayManagerId ||
      game.homeTeamId==game.awayTeamId ||
      game.homeManagerId==null || game.awayManagerId==null ||
      latest['actor_id']!=uid || latest['is_top'] is! bool ||
      swlHistoryVersion(latest['version'])!=game.version) return false;
  final top=latest['is_top'] as bool;
  if(uid!=(top?game.awayManagerId:game.homeManagerId) ||
      latest['batting_team_id']!=(top?game.awayTeamId:game.homeTeamId)) return false;
  if(undo) return latest['event_type']=='BASE_APPEAL' &&
      latest['event_data'] is Map &&
      (latest['event_data']['appeal_classification']!='HIT_TO_FC' || swlAppealHitEnabled);
  if(game.outs!=0 || game.balls!=0 || game.strikes!=0 ||
      game.isTop==top || game.inning!=(swlHistoryVersion(latest['inning'])??-1)+(top?0:1) ||
      latest['event_type']!='COMPOUND_OUT' || latest['event_data'] is! Map) return false;
  return swlAppealChoicesForGame(game,latest).isNotEmpty;
}

/// One option selection, explicit confirmation(s), one register action. No
/// automatically awarded defensive credit or guessed umpire decision.
Future<SwlAppealChoice?> showSwlAppealForm(BuildContext context,List<SwlAppealChoice> choices) {
  if(choices.isEmpty) return Future.value(null);
  return showModalBottomSheet<SwlAppealChoice>(context:context,
    isScrollControlled:true,useSafeArea:true,
    builder: (context){
      SwlAppealChoice? selected;
      var confirmed=false;
      var classificationConfirmed=false;
      var hitConfirmed=false;
      return StatefulBuilder(builder:(context,change)=>Padding(
        padding:const EdgeInsets.all(16),
        child:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,
          crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          Text('Apelación defensiva',style:Theme.of(context).textTheme.titleLarge),
          const SizedBox(height:4),
          const Text('Cuarto out · selecciona la decisión del árbitro.'),
          const SizedBox(height:10),
          for(final choice in choices)
            Padding(padding:const EdgeInsets.only(bottom:6),child:OutlinedButton(
              style:OutlinedButton.styleFrom(backgroundColor:selected==choice
                ? Theme.of(context).colorScheme.primaryContainer:null),
              onPressed:()=>change((){selected=choice;confirmed=false;classificationConfirmed=false;hitConfirmed=false;}),
              child:Padding(padding:const EdgeInsets.symmetric(vertical:8),
                child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
                  Text(choice.description),
                  Text('${choice.result} · CE −${choice.removedRbi}'),
                  if(choice.reclassifySf) const Text('SF −1 · VB +1'),
                  if(choice.reclassifyHit) const Text('H −1 · elección defensiva · se anulan todas las carreras'),
                  if(choice.forced && !choice.reclassifyHit) const Text('Se anulan todas las carreras · elección defensiva sin hit'),
                ])))),
          CheckboxListTile(contentPadding:EdgeInsets.zero,value:confirmed,
            onChanged:selected==null?null:(value)=>change(()=>confirmed=value==true),
            title:const Text('El árbitro confirmó la apelación a tiempo y no cambian las demás estadísticas.')),
          if(selected?.reclassifySf==true || selected?.forced==true)
            CheckboxListTile(contentPadding:EdgeInsets.zero,value:classificationConfirmed,
              onChanged:(value)=>change(()=>classificationConfirmed=value==true),
              title:Text(selected?.forced==true
                ? 'Confirmo que el árbitro declaró la omisión de una base forzada.'
                : 'Confirmo que se elimina el fly de sacrificio y se registra una vez al bate.')),
          if(selected?.reclassifyHit==true)
            CheckboxListTile(contentPadding:EdgeInsets.zero,value:hitConfirmed,
              onChanged:(value)=>change(()=>hitConfirmed=value==true),
              title:const Text('Confirmo que el hit se corrige a elección defensiva, sin cambiar los créditos de defensa.')),
          const SizedBox(height:8),
          FilledButton(onPressed:selected!=null&&confirmed&&(!(selected!.reclassifySf||selected!.forced)||classificationConfirmed)&&(!selected!.reclassifyHit||hitConfirmed)?()=>Navigator.pop(context,selected):null,
            child:const Text('REGISTRAR APELACIÓN')),
          TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancelar')),
        ])),
      ));
    });
}
