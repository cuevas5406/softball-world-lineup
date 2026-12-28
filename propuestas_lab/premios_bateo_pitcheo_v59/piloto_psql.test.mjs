import { test } from 'node:test';
import assert from 'node:assert/strict';
import { labConnection,verifiedClaims,transactionAdapter } from './piloto_psql.mjs';
const env={PGHOST:'db.wgeziptdoabyicufnrfk.supabase.co',PGUSER:'swl_awards_pilot',PGPORT:'5432',PGDATABASE:'postgres',PGPASSWORD:'fixture',PGSSLROOTCERT:'/fixture',PGSSLMODE:'disable',PATH:'/fixture'};
test('Connection refuses production, postgres and non-session port',()=>{
  assert.equal(labConnection(env).PGSSLMODE,'verify-full');
  for(const changed of [{PGHOST:'db.other.supabase.co'},{PGUSER:'postgres'},{PGPORT:'6543'}])assert.throws(()=>labConnection({...env,...changed}),/LAB/);
});
test('JWT is rejected unless Auth verifies it and AAL2 matches user',async()=>{
  const sub='12345678-1234-1234-1234-123456789abc';
  const claims={sub,role:'authenticated',aal:'aal2',iss:'https://wgeziptdoabyicufnrfk.supabase.co/auth/v1',session_id:sub,exp:Date.now()/1000+100};
  const make=c=>({...env,SWL_LAB_PUBLISHABLE_KEY:'fixture',SWL_AWARDS_OPERATOR_JWT:'x.'+Buffer.from(JSON.stringify(c)).toString('base64url')+'.x'});
  const auth=async()=>({ok:true,json:async()=>({id:sub})});
  assert.equal((await verifiedClaims(make(claims),auth)).aal,'aal2');
  await assert.rejects(verifiedClaims(make({...claims,aal:'aal1'}),auth),/AAL2/);
  await assert.rejects(verifiedClaims(make(claims),async()=>({ok:false})),/verificada/);
});
test('Read-only transaction rolls back and prevents writes; failure also rolls back',async()=>{
  const queries=[];let closed=false;
  const adapter=transactionAdapter({}, {},()=>({query:async s=>{queries.push(s);return '{}';},close(){closed=true;}}));
  await adapter({readOnly:true,isolation:'repeatable read'},async session=>{
    await session.readPage({});await assert.rejects(session.publishProvisional({}),/permitida/);
  });
  assert.equal(queries[0],'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');assert.equal(queries.at(-1),'ROLLBACK');assert.equal(closed,true);
  await assert.rejects(adapter({readOnly:false,isolation:'repeatable read'},async()=>{throw new Error('fixture');}),/fixture/);
  assert.equal(queries.at(-1),'ROLLBACK');
});
