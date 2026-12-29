import {copyFile,mkdir,readFile,writeFile} from 'node:fs/promises';
import {resolve,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {validateConfig} from './bootstrap.mjs';
const root=dirname(fileURLToPath(import.meta.url));
const output=resolve(root,'dist');
// A vetted local ESM bundle is required. No remote imports or automatic deployment.
const source=process.env.SWL_SDK_BUNDLE;
if(!source)throw Error('Se requiere SWL_SDK_BUNDLE revisado');
const sdk=await readFile(resolve(source));
if(!sdk.length)throw Error('SDK vacío');
const config={url:'https://wgeziptdoabyicufnrfk.supabase.co',publishableKey:process.env.SWL_PORTAL_PUBLISHABLE_KEY};
validateConfig(config);
await mkdir(resolve(output,'vendor'),{recursive:true});
for(const name of ['index.html','style.css','logo.png','startup.mjs','bootstrap.mjs','app.mjs','access.mjs','campaign-form.mjs','ad-preview.mjs','sports-photo.mjs'])await copyFile(resolve(root,name),resolve(output,name));
await writeFile(resolve(output,'vendor/supabase.mjs'),sdk);
await writeFile(resolve(output,'config.json'),JSON.stringify(config));
console.log('Portal LAB empaquetado localmente; no desplegado.');
