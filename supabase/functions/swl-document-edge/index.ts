import postgres from 'npm:postgres@3.4.7';
import {handleDocument,importKey} from './handler.mjs';

const url = Deno.env.get('SUPABASE_URL');
const anon = Deno.env.get('SUPABASE_ANON_KEY');
const dsn = Deno.env.get('SWL_DOCUMENT_EDGE_DB_URL');
const lab = 'wgeziptdoabyicufnrfk';
function labConnection() {
  if (!dsn) return null;
  const address = new URL(dsn);
  const direct = address.hostname === `db.${lab}.supabase.co` && address.username === 'swl_pf99_edge';
  const pooler = address.hostname.endsWith('.pooler.supabase.com') &&
    address.username === `swl_pf99_edge.${lab}`;
  if (address.protocol !== 'postgresql:' || (!direct && !pooler) || address.pathname !== '/postgres' ||
      address.search || address.hash || !address.password) return null;
  return postgres(dsn,{ssl:{rejectUnauthorized:true},prepare:false,max:1,connect_timeout:5,idle_timeout:10});
}
const sql = labConnection();
let activeKey: Promise<CryptoKey> | undefined;

Deno.serve(request => handleDocument(request,{
  key:()=> activeKey ??= importKey(Deno.env.get('SWL_DOCUMENT_EDGE_KEY')),
  getActor:async (authorization:string) => {
    if(url !== 'https://wgeziptdoabyicufnrfk.supabase.co'||!anon)throw Error();
    const res=await fetch(url+'/auth/v1/user',{headers:{apikey:anon,authorization}});
    return res.ok?(await res.json()).id:null;
  },
  rpc:async (args:Record<string,string|undefined>) => {
    if(!sql)throw Error();
    try {
      const rows=await sql`select public.swl_pf99_edge_document(
        ${args.p_actor??null}::uuid,${args.p_action??null}::text,${args.p_team??null}::uuid,
        ${args.p_player??null}::uuid,${args.p_kind??null}::text,${args.p_envelope??null}::text
      ) data`;
      return {data:rows[0]?.data};
    } catch(error) {
      const e=error as {code?:string,message?:string};
      return {error:{code:e.code,message:e.message}};
    }
  },
}));
