// LAB-only client bootstrap; credentials are public browser keys, never service keys.
export const LAB_URL='https://wgeziptdoabyicufnrfk.supabase.co';
export function validateConfig(config) {
 if(config?.url!==LAB_URL) throw Error('Proyecto LAB requerido');
 const key=config.publishableKey;
 if(typeof key!=='string'||!/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) throw Error('Clave publicable requerida');
 return {url:LAB_URL,key};
}
export function initializeClient(createClient,config) {
 const {url,key}=validateConfig(config);
 let storage;
 try{storage=globalThis.sessionStorage;}catch{}
 return createClient(url,key,{auth:{
  persistSession:Boolean(storage),storage,autoRefreshToken:true,
  detectSessionInUrl:false,storageKey:'swl-backoffice-lab',
 }});
}
