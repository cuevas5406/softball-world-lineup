import {initializeClient} from './bootstrap.mjs';
try {
 const response=await fetch('./config.json',{cache:'no-store',credentials:'same-origin'});
 if(!response.ok)throw Error('Configuración no disponible');
 const config=await response.json();
 // The locally bundled SDK must be supplied by the reviewed build, not a CDN.
 const {createClient}=await import('./vendor/supabase.mjs');
 globalThis.swlBackofficeClient=initializeClient(createClient,config);
 await import('./app.mjs');
}catch{
 document.getElementById('status').textContent='Portal LAB no configurado. Acceso bloqueado.';
}
