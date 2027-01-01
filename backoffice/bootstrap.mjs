// Official-only client bootstrap; credentials are public browser keys, never service keys.
export const OFICIAL_URL='https://epqyabaegmyjtwqezvbc.supabase.co';
export function validateConfig(config) {
 if(config?.url!==OFICIAL_URL) throw Error('Proyecto Oficial requerido');
 const key=config.publishableKey;
 if(typeof key!=='string'||!/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) throw Error('Clave publicable requerida');
 return {url:OFICIAL_URL,key};
}
export function initializeClient(createClient,config) {
 const {url,key}=validateConfig(config);
 let storage;
 try{storage=globalThis.sessionStorage;}catch{}
 return createClient(url,key,{auth:{
  persistSession:Boolean(storage),storage,autoRefreshToken:true,
  detectSessionInUrl:false,storageKey:'swl-backoffice-oficial',
 }});
}
