import {validateConfig,initializeClient} from './bootstrap.mjs';

async function start(){
 const status=document.getElementById('status');
 let config;
 try{
  const response=await fetch('./config.json',{cache:'no-store',credentials:'same-origin'});
  if(!response.ok)throw Error('Configuración no disponible');
  config=await response.json();
  validateConfig(config);
 }catch{
  status.textContent='Portal Oficial sin configuración válida. Publicar el paquete dist completo.';
  return;
 }
 try{
  const {createClient}=await import('./vendor/supabase.mjs');
  globalThis.swlBackofficeClient=initializeClient(createClient,config);
  await import('./app.mjs');
 }catch{
  status.textContent='Portal Oficial no pudo cargar sus módulos. Revisar el paquete publicado.';
 }
}
await start();
