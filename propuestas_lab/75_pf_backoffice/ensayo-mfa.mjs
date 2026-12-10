import assert from 'node:assert/strict';
import {createHmac, randomUUID} from 'node:crypto';
import {execFileSync} from 'node:child_process';
import {pathToFileURL} from 'node:url';
import {createAccess} from '../../backoffice/access.mjs';

// Fixed loopback endpoints and a dedicated database keep this test off LAB.
const [sdkPath, python] = process.argv.slice(2);
assert.ok(sdkPath && python, 'Se requieren la ruta al SDK JS y Python con psycopg');
const {AuthClient} = await import(pathToFileURL(sdkPath));

function totp(secret) {
  const alphabet='ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  let accumulator=0, bits=0;
  const decoded=[];
  for (const letter of secret.replace(/=+$/, '')) {
    accumulator=(accumulator << 5) | alphabet.indexOf(letter);
    bits+=5;
    if(bits>=8) decoded.push((accumulator >> (bits-=8)) & 255);
  }
  const count=Buffer.alloc(8);
  count.writeBigUInt64BE(BigInt(Math.floor(Date.now()/30000)));
  const digest=createHmac('sha1',Buffer.from(decoded)).update(count).digest();
  return String((digest.readUInt32BE(digest[19]&15) & 0x7fffffff)%1000000).padStart(6,'0');
}

const auth = new AuthClient({url:'http://127.0.0.1:21802', storageKey:'swl-pf19-local', persistSession:false,autoRefreshToken:false, detectSessionInUrl:false});
const email = randomUUID()+'@example.test', password=randomUUID();
const requireData = ({data, error}) => {if(error) throw error;return data;};
requireData(await auth.signUp({email,password}));
let capabilityCalls=0;
const access=createAccess({auth,rpc:async()=>{capabilityCalls++;return {data:{sponsors:true,stadiums:false}};}});
assert.equal((await access.inspect()).stage,'enroll');
assert.equal(capabilityCalls,0);
const enrolled=requireData(await auth.mfa.enroll({factorType:'totp'}));
const factorId=enrolled.id;
const secret=enrolled.totp.secret;
requireData(await auth.mfa.challengeAndVerify({factorId,code:totp(secret)}));

await access.logout();
assert.equal((await access.login(email,password)).stage,'mfa');
const wrong = totp(secret) === '000000' ? '111111' : '000000';
await assert.rejects(()=>access.verify(wrong));
assert.equal(requireData(await auth.mfa.getAuthenticatorAssuranceLevel()).currentLevel,'aal1');
assert.equal(capabilityCalls,0);

const challenge=requireData(await auth.mfa.challenge({factorId}));
execFileSync(python, ['-c', `
import psycopg,sys
with psycopg.connect(host='127.0.0.1',port=21801,dbname='swl_auth_isolated',user='postgres') as db:
    db.execute("UPDATE auth.mfa_challenges SET created_at = now() - interval '1 day' WHERE id = %s", (sys.argv[1],))
`,challenge.id]);
const expiry=await auth.mfa.verify({factorId,challengeId:challenge.id,code:totp(secret)});
assert.ok(expiry.error);
assert.equal(expiry.error.code,'mfa_challenge_expired');

let finishChallenge;
let verificationCalls = 0;
const cancellable = createAccess({
  auth: {
    getSession: () => auth.getSession(),
    mfa: {
      getAuthenticatorAssuranceLevel: () => auth.mfa.getAuthenticatorAssuranceLevel(),
      listFactors: () => auth.mfa.listFactors(),
      challenge: async params => {
        const result = await auth.mfa.challenge(params);
        return new Promise(resolve => { finishChallenge = () => resolve(result); });
      },
      verify: params => {
        verificationCalls++;
        return auth.mfa.verify(params);
      },
    },
  },
  rpc: async () => { throw Error('El desafío cancelado no debe consultar RPC'); },
});
assert.equal((await cancellable.inspect()).stage, 'mfa');
const cancelled = cancellable.verify(totp(secret));
while (!finishChallenge) await new Promise(resolve => setTimeout(resolve, 10));
cancellable.clear();
finishChallenge();
await assert.rejects(cancelled);
assert.equal(verificationCalls, 0);

const ready=await access.verify(totp(secret));
assert.equal(ready.stage,'ready');
assert.equal(ready.capabilities.sponsors,true);
assert.equal(requireData(await auth.mfa.getAuthenticatorAssuranceLevel()).currentLevel,'aal2');
assert.equal(capabilityCalls,1);
await access.logout();
assert.equal((await access.inspect()).stage,'login');
console.log('GoTrue v2.185.0 + SDK JS 2.120.0: sin factor, OTP incorrecto, desafío expirado/cancelado, OTP válido, AAL2 y cierre de sesión.');
