import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { fileURLToPath, pathToFileURL } from 'node:url';
const { PGlite } = await import(pathToFileURL(process.argv[2]).href);
const db = await PGlite.create();
try {
  const engine = execFileSync('python3', [fileURLToPath(new URL('../54_v59_privada/armar_ensayo.py', import.meta.url))],
    {encoding:'utf8',maxBuffer:10_000_000});
  const transaction = await readFile(new URL('SWL-V59-Notificaciones-transaccion-LAB.sql', import.meta.url),'utf8');
  const notice = transaction.replace(/^BEGIN;\s*/, '').replace(/COMMIT;\s*$/, '');
  const dependencies = `
    CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid,not_after timestamptz);
    CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql AS $$ SELECT '{}'::jsonb $$;
    CREATE FUNCTION swl_private.v59_fan_can_list(uuid) RETURNS boolean LANGUAGE sql AS $$ SELECT false $$;
    ALTER TABLE public.swl_live_games ADD COLUMN swl_cancel_requested_by uuid;
    CREATE TABLE public.swl_v56_challenges(id uuid PRIMARY KEY,home_team_id uuid,away_team_id uuid,
      game_id uuid,scheduled_at timestamptz,stadium text,status text);
     CREATE TABLE public.swl_push_outbox(recipient_user_id uuid,challenge_id uuid,event_type text,delivered_at timestamptz);
 CREATE TABLE public.swl_v57_cancel_decisions(game_id uuid,actor_id uuid,version bigint,action text);
  `;
  const marker = 'SAVEPOINT swl_real_runner;';
  if (!engine.includes(marker)) throw new Error('No se encontró el punto de instalación de los triggers');
  const input = engine.replace(/^\\set.*\n/m,'').replaceAll("'swl_v59_isolated'","'postgres'")
    .replace(marker, () => dependencies + notice + '\n' + marker);
  const start = input.indexOf('\nBEGIN;');
  if (start < 0) throw new Error('Falta el límite de la transacción del motor');
  await db.exec(input.slice(0, start));
  const results = await db.exec(input.slice(start));
  console.log(results.flatMap(x=>x.rows).map(row=>Object.values(row).join(' ')).filter(x=>x.includes('VERIFIED')).join('\n'));
} finally {
  await db.close();
}
