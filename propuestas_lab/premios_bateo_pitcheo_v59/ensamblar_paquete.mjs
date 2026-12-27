import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';

const components = [
  'fuente_bateo', 'puntaje_bateo', 'fuente_pitcheo',
  'resultados_compartidos', 'publicacion_premios',
];
const expected = {
  "fuente_bateo.sql": "91e2ad7b90f553d2233cfe5bebb02d91dc212bc778526e10fd06735aab946aa9",
  "fuente_pitcheo.sql": "04a67632a0dab41f6d80ec2e88982128797423913dc9363bdc88db3b313d650b",
  "publicacion_premios.sql": "e0488fee5aa14593dd0197daa801db3d061aab49148c1bf9e96fd86afda860a6",
  "puntaje_bateo.sql": "5107b23e2a52b97c4313aa89931c615e7310bbbebde6084941117f62d0dcac3a",
  "resultados_compartidos.sql": "279cf995501f550bb4830933e371a7cb00b4c2fa5921836029a8673c04a3cbc5",
  "reversion_fuente_bateo.sql": "c19249800c39ba737671877d0b398ad935038fa78fb87aa2a7a2ba76f074eb31",
  "reversion_fuente_pitcheo.sql": "c5378e74d945f85e1303844be0bb30992168f6959b4ab8743eaf55f98526de94",
  "reversion_publicacion_premios.sql": "b1e430b95fd9c4725aef05db8c39143e5d9b6ef955ec7010fa42037e1354577f",
  "reversion_puntaje_bateo.sql": "c34e2a9abb7f98cdc2b91b401f1723e47bf39362a4417e477c294ef20a82b942",
  "reversion_resultados_compartidos.sql": "bb210107d60463b7991989d392c3c2532c4c37143790b3827bfa177467c3bccb"
};

const dependencies = `DO $award_dependencies$
BEGIN
  IF to_regprocedure('swl_private.game_batting(uuid,uuid)') IS NULL
     OR to_regprocedure('swl_private.pf_backoffice_require(text)') IS NULL
     OR to_regprocedure('swl_private.v59_fan_can_list(uuid)') IS NULL
     OR to_regprocedure('swl_private.v59_ranking_province_label(text)') IS NULL
     OR to_regprocedure('public.swl_v59_fan_players(text,uuid,uuid,integer,integer)') IS NULL
     OR to_regprocedure('public.swl_v59_spectator_box_source(uuid)') IS NULL
     OR to_regprocedure('public.swl_v57_cl_box_evidence(uuid,bigint)') IS NULL
     OR to_regclass('swl_private.v59_team_municipalities') IS NULL
     OR to_regclass('public.swl_live_games') IS NULL
     OR to_regclass('public.swl_game_lineups') IS NULL
     OR to_regclass('public.swl_v56_pitching_events') IS NULL
     OR to_regclass('public.swl_v56_pitcher_changes') IS NULL
     OR NOT EXISTS (SELECT FROM information_schema.columns
       WHERE table_schema='public' AND table_name='teams' AND column_name='municipality')
  THEN RAISE EXCEPTION 'SWL_AWARD_PACKAGE_DEPENDENCY_MISSING'; END IF;
END
$award_dependencies$;`;

const preserve = `LOCK TABLE swl_private.v59_award_revisions, swl_private.v59_award_publication_rules
  IN ACCESS EXCLUSIVE MODE;
DO $award_reversion$
BEGIN
  IF EXISTS (SELECT FROM swl_private.v59_award_revisions)
     OR EXISTS (SELECT FROM swl_private.v59_award_publication_rules)
  THEN RAISE EXCEPTION 'SWL_AWARD_KEEP_RESULTS_AND_RULES'; END IF;
END
$award_reversion$;`;

const mode = process.argv[2];
if (!['instalar','revertir'].includes(mode) || process.argv.length !== 3) {
  throw new Error('Uso: node ensamblar_paquete.mjs instalar|revertir');
}
const files = mode === 'instalar'
  ? components.map(name => name + '.sql')
  : [...components].reverse().map(name => 'reversion_' + name + '.sql');

const bodies = files.map(file => {
  const bytes = readFileSync(new URL('./' + file, import.meta.url));
  if (createHash('sha256').update(bytes).digest('hex') !== expected[file]) {
    throw new Error('El componente difiere del ensayado: ' + file);
  }
  const sql = bytes.toString('utf8');
  const body = /^BEGIN;\nSET LOCAL lock_timeout = '5s';\n([\s\S]+)\nCOMMIT;\s*$/.exec(sql)?.[1];
  if (!body) throw new Error('Transacción inesperada: ' + file);
  return '-- ' + file + '\n' + body.trim();
});

process.stdout.write([
  'BEGIN;', "SET LOCAL lock_timeout = '5s';",
  mode === 'instalar' ? dependencies : preserve,
  ...bodies, 'COMMIT;', '',
].join('\n\n'));
