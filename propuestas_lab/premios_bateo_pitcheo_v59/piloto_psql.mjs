import { spawn, spawnSync } from 'node:child_process';
import { createInterface } from 'node:readline';
import { randomUUID } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { runPitchingPilot } from './piloto_pitcheo.mjs';

const ref='wgeziptdoabyicufnrfk';
const url='https://'+ref+'.supabase.co';
const actor='swl_awards_pilot';
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const jsonSql=value=>"convert_from(decode('"+Buffer.from(JSON.stringify(value)).toString('base64')+"','base64'),'UTF8')::jsonb";

export function labConnection(env) {
  const direct=env.PGHOST==='db.'+ref+'.supabase.co'&&env.PGUSER===actor;
  const pooled=/^aws-\d+-us-east-1\.pooler\.supabase\.com$/.test(env.PGHOST??'')&&env.PGUSER===actor+'.'+ref;
  if(!(direct||pooled)||env.PGPORT!=='5432'||env.PGDATABASE!=='postgres'||!env.PGPASSWORD||!env.PGSSLROOTCERT) {
    throw new Error('Configuración exclusiva LAB inválida');
  }
  return {PATH:env.PATH,PGHOST:env.PGHOST,PGPORT:'5432',PGDATABASE:'postgres',PGUSER:env.PGUSER,
    PGPASSWORD:env.PGPASSWORD,PGSSLROOTCERT:env.PGSSLROOTCERT,PGSSLMODE:'verify-full',
    PGCONNECT_TIMEOUT:'15',PGAPPNAME:'swl-awards-pilot'};
}

export async function verifiedClaims(env,fetcher=fetch) {
  const token=env.SWL_AWARDS_OPERATOR_JWT;
  if(!token||!env.SWL_LAB_PUBLISHABLE_KEY)throw new Error('Sesión de operador requerida');
  const response=await fetcher(url+'/auth/v1/user',{
    headers:{Authorization:'Bearer '+token,apikey:env.SWL_LAB_PUBLISHABLE_KEY},
    redirect:'error',signal:AbortSignal.timeout(15000),
  });
  if(!response.ok)throw new Error('Sesión de operador no verificada');
  const user=await response.json();
  const parts=token.split('.');
  if(parts.length!==3)throw new Error('Sesión inválida');
  const claims=JSON.parse(Buffer.from(parts[1],'base64url').toString('utf8'));
  if(claims.iss!==url+'/auth/v1'||claims.sub!==user.id||!uuid.test(claims.sub??'')||
     claims.aal!=='aal2'||claims.role!=='authenticated'||!uuid.test(claims.session_id??'')||
     !Number.isFinite(claims.exp)||claims.exp<=Date.now()/1000)throw new Error('Se requiere AAL2 vigente de LAB');
  // Propagate only claims consumed by the existing auth.uid()/auth.jwt() guard.
  return {sub:claims.sub,role:claims.role,aal:claims.aal,session_id:claims.session_id,exp:claims.exp};
}

function openPsql(connection) {
  const child=spawn('psql',['-X','-qAt','-w','-v','ON_ERROR_STOP=1'],{env:connection,stdio:['pipe','pipe','pipe']});
  const reader=createInterface({input:child.stdout,crlfDelay:Infinity});
  let pending=null,closed=false;
  child.stderr.resume(); // Never emit server context, input payloads, or credentials.
  const fail=()=>{closed=true;if(pending){pending.reject(new Error('Conexión o consulta del piloto fallida'));pending=null;}};
  child.on('error',fail);child.on('exit',fail);child.stdin.on('error',fail);
  reader.on('line',line=>{
    if(!pending)return;
    if(line===pending.marker){const current=pending;pending=null;current.resolve(current.lines.join('\n'));}
    else pending.lines.push(line);
  });
  return {
    query(sql) {
      if(closed||pending)throw new Error('Sesión SQL no disponible');
      return new Promise((resolve,reject)=>{
        const marker='SWL_DONE_'+randomUUID();
        const timer=setTimeout(()=>{child.kill();reject(new Error('Tiempo de consulta agotado'));},90000);
        pending={marker,lines:[],resolve:value=>{clearTimeout(timer);resolve(value);},reject:error=>{clearTimeout(timer);reject(error);}};
        child.stdin.write(sql+';\n\\echo '+marker+'\n');
      });
    },
    close(){reader.close();child.stdin.end();child.kill();},
  };
}

export function transactionAdapter(connection,claims,open=openPsql) {
  return async ({readOnly,isolation},run)=>{
    if(isolation!=='repeatable read')throw new Error('Transacción incompatible');
    const db=open(connection);
    try{
      await db.query('BEGIN ISOLATION LEVEL REPEATABLE READ '+(readOnly?'READ ONLY':'READ WRITE'));
      await db.query("SET LOCAL statement_timeout='60s'");
      await db.query("SET LOCAL idle_in_transaction_session_timeout='120s'");
      await db.query("SELECT set_config('request.jwt.claims',("+jsonSql(claims)+")::text,true) IS NOT NULL");
      const result=await run({
        async readPage(params){
          const data=await db.query('SELECT swl_private.v59_award_pilot_page(p.p_start,p.p_period,p.p_before_date,p.p_before_id) FROM jsonb_to_record('+jsonSql(params)+') AS p(p_start date,p_period text,p_before_date timestamptz,p_before_id uuid)');
          return JSON.parse(data);
        },
        async publishProvisional(params){
          if(readOnly||params.p_state!=='PROVISIONAL'||params.p_award!=='PITCHING'||params.p_province!==null||params.p_municipality!==null)throw new Error('Publicación no permitida');
          const data=await db.query('SELECT swl_private.v59_award_pilot_provisional(p.p_publication_id,p.p_start,p.p_period,p.p_rules_version,p.p_pending_count,p.p_positions) FROM jsonb_to_record('+jsonSql(params)+') AS p(p_publication_id uuid,p_start date,p_period text,p_rules_version text,p_pending_count integer,p_positions jsonb)');
          return Number(data);
        },
      });
      await db.query(readOnly?'ROLLBACK':'COMMIT');
      return result;
    }catch(error){try{await db.query('ROLLBACK');}catch{}throw error;}
    finally{db.close();}
  };
}

async function main(){
  const env=process.env;
  const mode=process.argv[2]??'preview';
  if(!['preview','publish-provisional'].includes(mode)||process.argv.length>3)throw new Error('Modo inválido');
  if(mode==='publish-provisional'&&env.SWL_AWARDS_PROVISIONAL_AUTHORIZED!=='yes')throw new Error('Publicación no autorizada');
  const connection=labConnection(env),claims=await verifiedClaims(env);
  const script=fileURLToPath(new URL('./proyectar_pitcheo.dart',import.meta.url));
  const result=await runPitchingPilot({
    year:Number(env.SWL_AWARDS_YEAR),month:env.SWL_AWARDS_MONTH?Number(env.SWL_AWARDS_MONTH):null,
    publicationId:env.SWL_AWARDS_PUBLICATION_ID,rulesVersion:env.SWL_AWARDS_RULES_VERSION,
    mode,authorization:env.SWL_AWARDS_PROVISIONAL_AUTHORIZED==='yes',
    transaction:transactionAdapter(connection,claims),
    projectPage(page){
      const projected=spawnSync('dart',[script],{input:JSON.stringify(page),encoding:'utf8',timeout:60000,maxBuffer:16*1024*1024,env:{PATH:env.PATH,HOME:env.HOME}});
      if(projected.status!==0)throw new Error('Proyección Dart fallida');
      return JSON.parse(projected.stdout);
    },
  });
  console.log(JSON.stringify(result));
}
if(process.argv[1]&&fileURLToPath(import.meta.url)===process.argv[1]){
  main().catch(()=>{console.error('SWL_AWARDS_PILOT_FAILED');process.exitCode=1;});
}
