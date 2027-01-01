import assert from 'node:assert/strict';
import {OFICIAL_URL,initializeClient,validateConfig} from './bootstrap.mjs';
const cfg={url:OFICIAL_URL,publishableKey:'sb_publishable_fixture'};
const client=initializeClient((url,key,options)=>({url,key,options}),cfg);
assert.equal(client.url,OFICIAL_URL);
const previousStorage=Object.getOwnPropertyDescriptor(globalThis,'sessionStorage');
const tabStorage={
 getItem:()=>null,
 setItem:()=>{},
 removeItem:()=>{},
};
try {
 Object.defineProperty(globalThis,'sessionStorage',{configurable:true,value:tabStorage});
 const restored=initializeClient((url,key,options)=>options,cfg);
 assert.equal(restored.auth.persistSession,true);
 assert.equal(restored.auth.storage,tabStorage);
 Object.defineProperty(globalThis,'sessionStorage',{configurable:true,get(){throw Error('Storage disabled');}});
 const memoryOnly=initializeClient((url,key,options)=>options,cfg);
 assert.equal(memoryOnly.auth.persistSession,false);
 assert.equal(memoryOnly.auth.storage,undefined);
}finally{
 if(previousStorage)Object.defineProperty(globalThis,'sessionStorage',previousStorage);
 else delete globalThis.sessionStorage;
}
assert.equal(client.options.auth.detectSessionInUrl,false);
for(const key of ['sb_secret_fixture','eyJhbGciOiJIUzI1NiJ9','','service_role'])assert.throws(()=>validateConfig({...cfg,publishableKey:key}));
for(const url of ['https://wgeziptdoabyicufnrfk.supabase.co',OFICIAL_URL+'.evil.invalid','http://epqyabaegmyjtwqezvbc.supabase.co'])assert.throws(()=>validateConfig({...cfg,url}));
assert.throws(()=>validateConfig(null));
console.log('PF19 OFICIAL configuration fixture passed');

assert.equal(client.options.auth.storageKey,'swl-backoffice-oficial');
