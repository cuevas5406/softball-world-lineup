import 'package:flutter/material.dart';
import 'swl_compound_play.dart';
import 'swl_mixed_batted_play.dart';
import 'swl_dropped_strike_play.dart';
import 'swl_play_rules.dart';

/// Exceptional plays require the scorer to confirm who was retired and who
/// reached a base. Ordinary OUT and conventional DP retain their quick menus.
Future<Map<String, dynamic>?> showSwlCompoundPlayForm(
  BuildContext context, SwlPlayState state, {bool mixed = false, bool droppedStrike = false, bool sacrificeOnly = false}
) => showModalBottomSheet<Map<String, dynamic>>(
  context: context, isScrollControlled: true,
  builder: (_) => _CompoundForm(state: state, mixed: mixed, droppedStrike: droppedStrike, sacrificeOnly: sacrificeOnly),
);

class _CompoundForm extends StatefulWidget {
  const _CompoundForm({required this.state, required this.mixed, required this.droppedStrike, required this.sacrificeOnly});
  final bool sacrificeOnly;
  final bool droppedStrike;
  final bool mixed;
  final SwlPlayState state;
  @override
  State<_CompoundForm> createState() => _CompoundFormState();
}
class _CompoundFormState extends State<_CompoundForm> {
  late final List<int> sources;
  late final Map<int, int> outcomes;
  final order = <int>[];
  final before = <int>{};
  var rbi = 0;
  var sacrifice = false;
  var advanceCause = 'UNCATCHED';
  var hitBases = 1;
  var hasError = true;
  var wouldForce = false;
  final rbiSources = <int>{};
  final errorSources = <int>{};
  String? error;
  SwlPlayState get prior => widget.state;

  @override
  void initState() {
    super.initState();
    sources = [0, if (prior.first) 1, if (prior.second) 2, if (prior.third) 3];
    outcomes = {
      0: 1,
      for (final source in sources.skip(1))
        source: List.generate(source, (i)=>i+1).every(sources.contains) ? source+1 : source,
    };
    if (widget.sacrificeOnly) {
      outcomes[0] = 10;
      order.add(0);
      for (final source in sources.skip(1)) { outcomes[source] = source == 3 ? 4 : source; }
      rbi = 1;
    }
  }

  bool isOut(int value) => value>=10;
  String sourceName(int source) => source==0?'Bateador':'Corredor de ${source}B';
  String baseName(int dest) => dest==4?'Home':'${dest}B';
  String kind(int value) => switch(value) {
    10 => 'CATCH', 11 => 'BEFORE_FIRST',
    >=20 && <30 => 'FORCE', _ => 'TAG',
  };
  int outBase(int value) => value==10?0:value==11?1:value%10;
  bool get timing => prior.outs+order.length==3 && order.isNotEmpty &&
      kind(outcomes[order.last]!)=='TAG';
  bool get caught => order.isNotEmpty && outcomes[order.first]==10;

  int get confirmedRuns => prior.outs + order.length == 3 && !timing ? 0 :
      sources.where((s) => outcomes[s] == 4 && (!timing || before.contains(s))).length;

  Map<String,dynamic> payload() => {
    'safe_destinations': {
      for(final source in sources)
        if(!isOut(outcomes[source]!)) '$source':outcomes[source]!,
    },
    'retirements': [
      for(final source in order)
        {'source':source,'at_base':outBase(outcomes[source]!), 'kind':kind(outcomes[source]!)},
    ],
    if(timing) 'runs_before_final_out': [
      for(final source in sources) if(before.contains(source)&&outcomes[source]==4) source,
    ],
    if (widget.droppedStrike) 'advance_cause': advanceCause,
    if (!widget.droppedStrike) ...{
      'rbi': widget.mixed ? rbiSources.length : widget.sacrificeOnly ? (confirmedRuns == 0 ? 0 : rbi.clamp(1, confirmedRuns).toInt()) : rbi,
      'sacrifice_fly': widget.sacrificeOnly ? confirmedRuns > 0 : sacrifice,
    },
    if (widget.mixed) ...{
      'hit_bases': hitBases,
      'rbi_sources': rbiSources.toList(),
      'error_only_run_sources': errorSources.toList(),
      'would_force_out_without_error': wouldForce,
    },
  };

  void change(int source,int value) {
    setState(() {
      outcomes[source]=value;
      if(isOut(value)) {
        if(!order.contains(source)) order.add(source);
      } else {
        order.remove(source);
      }
      before.clear(); rbi=widget.sacrificeOnly ? 1 : 0; rbiSources.clear(); errorSources.clear();
      if(!caught) sacrifice=false;
      error=null;
    });
  }

  List<DropdownMenuItem<int>> options(int source) => [
    for(var dest=source==0?1:source;dest<=4;dest++)
      DropdownMenuItem(value:dest,child:Text(dest==4?'Anota':'A ${baseName(dest)}')),
    if(source==0 && !widget.mixed && !widget.droppedStrike) const DropdownMenuItem(value:10,child:Text('Out · atrapada')),
    if(source==0) const DropdownMenuItem(value:11,child:Text('Out · antes de 1B')),
    if(!widget.sacrificeOnly && source>0 && List.generate(source,(i)=>i).every(sources.contains))
      DropdownMenuItem(value:20+source+1,child:Text('Out forzado en ${baseName(source+1)}')),
    for(var dest=source==0?1:source;dest<=4;dest++)
      DropdownMenuItem(value:30+dest,child:Text('Out por toque en ${baseName(dest)}')),
  ];

  void submit() {
    if (widget.sacrificeOnly && order.length > 2) {
      setState(() => error = 'Solo un out adicional al elevado.');
      return;
    }
    final data=payload();
    try {
      if (widget.droppedStrike) {
        swlPreviewDroppedStrikePayload(prior,data);
        Navigator.pop(context,data);
      } else if (widget.mixed) {
        // Placeholder validates the intended error before opening defense;
        // only the actual selected fielder is sent to the server.
        swlPreviewMixedPayload(prior, data, expectedError: hasError, credits: [
          if (hasError) {'player_id': 'preview', 'errors': 1, 'putouts': 0, 'assist': false},
        ]);
        Navigator.pop(context,{...data, swlExpectedMixedErrorKey: hasError});
      } else {
        swlPreviewCompoundPayload(prior,data);
        Navigator.pop(context,data);
      }
    } catch(e) {
      setState(()=>error=e.toString().replaceFirst('Bad state: ',''));
    }
  }

  @override
  Widget build(BuildContext context) {
    final scoring=sources.where((source)=>outcomes[source]==4).toList();
    final runs=prior.outs+order.length==3 && !timing ? 0 :
        timing ? scoring.where(before.contains).length : scoring.length;
    return SafeArea(child: Padding(
      padding: EdgeInsets.fromLTRB(16,16,16,16+MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(child: Column(
        crossAxisAlignment:CrossAxisAlignment.stretch,
        mainAxisSize:MainAxisSize.min,children:[
          Text(widget.droppedStrike ? 'Tercer strike no retenido' : widget.mixed ? 'Batazo mixto' : widget.sacrificeOnly ? 'Fly de sacrificio' : 'Jugada compuesta',style:Theme.of(context).textTheme.titleLarge),
          Text(widget.droppedStrike ? 'Un ponche. Confirma los destinos reales y hasta un retiro.' : widget.mixed ? 'Hit con avance por error o out; o batazo sin hit con error.'
              : widget.sacrificeOnly ? 'Bateador retirado por atrapada. Confirma los demás corredores.' : 'Sin hit ni error · ${3-prior.outs} out(s) disponibles'),
          if (widget.droppedStrike) ...[
            DropdownButton<String>(isExpanded:true,value:advanceCause,
              items:const [
                DropdownMenuItem(value:'UNCATCHED',child:Text('Sin clasificar WP/PB')),
                DropdownMenuItem(value:'WILD_PITCH',child:Text('Lanzamiento descontrolado (WP)')),
                DropdownMenuItem(value:'PASSED_BALL',child:Text('Bola pasada (PB)')),
              ],onChanged:(v)=>setState(()=>advanceCause=v??'UNCATCHED')),
          ],
          if (widget.mixed) ...[
            const Text('Hit acreditado (no destino final)'),
            DropdownButton<int>(isExpanded:true,value:hitBases,
              items:const [
                DropdownMenuItem(value:0,child:Text('Sin hit')),
                DropdownMenuItem(value:1,child:Text('Sencillo')),
                DropdownMenuItem(value:2,child:Text('Doble')),
                DropdownMenuItem(value:3,child:Text('Triple')),
              ],onChanged:(v)=>setState((){
                hitBases=v??0; if(hitBases>0) wouldForce=false; error=null;
              })),
            CheckboxListTile(title:const Text('Hubo error defensivo'),value:hasError,
              onChanged:(v)=>setState((){
                hasError=v??false; if(!hasError){errorSources.clear();wouldForce=false;} error=null;
              })),
            if (hasError && hitBases==0)
              CheckboxListTile(title:const Text('Sin el error habría habido out forzado'),
                value:wouldForce,onChanged:(v)=>setState(()=>wouldForce=v??false)),
          ],
          const SizedBox(height:12),
          for(final source in sources.where((s) => !widget.sacrificeOnly || (s != 0 && s != 3))) ...[
            Text(sourceName(source)),
            DropdownButton<int>(
              key: ValueKey('compound-source-$source'),
              isExpanded:true,value:outcomes[source],
              items:options(source),
              onChanged:(value){if(value!=null) change(source,value);},
            ),
          ],
          if(order.isNotEmpty) ...[
            Text('Orden de outs · ${order.length}',style:Theme.of(context).textTheme.titleMedium),
            for(final (index,source) in order.indexed)
              Row(children:[
                Expanded(child:Text('${index+1}. ${sourceName(source)}')),
                if (!widget.sacrificeOnly) IconButton(tooltip:'Subir out',onPressed:index==0?null:()=>setState((){
                  order.removeAt(index);order.insert(index-1,source);before.clear();rbi=0; if(!caught)sacrifice=false;
                }),icon:const Icon(Icons.arrow_upward)),
              ]),
          ],
          if(timing && scoring.isNotEmpty) ...[
            const Text('¿Quién anotó antes del tercer out?'),
            for(final source in scoring)
              CheckboxListTile(contentPadding:EdgeInsets.zero,
                title:Text(sourceName(source)),value:before.contains(source),
                onChanged:(value)=>setState((){
                  if(value==true){before.add(source);}else{before.remove(source);}
                  rbi=widget.sacrificeOnly ? 1 : 0;rbiSources.clear();errorSources.clear();error=null;
                })),
          ],
          if(!widget.sacrificeOnly && caught && runs>0)
            CheckboxListTile(contentPadding:EdgeInsets.zero,title:const Text('Fly de sacrificio'),
              value:sacrifice,onChanged:(v)=>setState(()=>sacrifice=v??false)),
          if(widget.mixed && runs>0)
            for(final source in scoring.where((s)=>!timing || before.contains(s))) ...[
              CheckboxListTile(title:Text('Impulsada · ${sourceName(source)}'),
                value:rbiSources.contains(source), onChanged:(v)=>setState((){
                  if(v==true){rbiSources.add(source);errorSources.remove(source);}else{rbiSources.remove(source);}
                })),
              if(hasError) CheckboxListTile(title:Text('Anotó solo por error · ${sourceName(source)}'),
                value:errorSources.contains(source),onChanged:(v)=>setState((){
                  if(v==true){errorSources.add(source);rbiSources.remove(source);}else{errorSources.remove(source);}
                })),
            ],
          if(!widget.mixed && !widget.droppedStrike && runs>0)
            Row(children:[
              const Expanded(child:Text('Carreras impulsadas')),
              DropdownButton<int>(value:rbi.clamp(widget.sacrificeOnly ? 1 : 0,runs).toInt(),
                items:[for(var n=widget.sacrificeOnly ? 1 : 0;n<=runs;n++)DropdownMenuItem(value:n,child:Text('$n'))],
                onChanged:(n)=>setState(()=>rbi=n??0)),
            ]),
          if(error!=null) Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
          const SizedBox(height:8),
          FilledButton(onPressed:(!widget.mixed && !widget.droppedStrike && order.isEmpty)?null:submit,child:Text(widget.droppedStrike && order.isEmpty ? 'REGISTRAR PONCHE' : 'CONTINUAR A DEFENSA')),
          TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancelar')),
        ]),
      ),
    ));
  }
}
