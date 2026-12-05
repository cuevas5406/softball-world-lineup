import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "npm:@supabase/supabase-js@2";

const json = (status: number, body: unknown) => { if (status === 503) { const reason = typeof body === "object" && body !== null && "error" in body ? String((body as {error: unknown}).error) : "unknown"; const allowed = ["Dispatcher secret not configured","Server configuration missing","FCM_SERVICE_ACCOUNT_JSON not configured","Invalid FCM service account JSON","Firebase account project or fields invalid"]; console.error("[SWL_FCM_DIAGNOSTIC] configuration_error=" + (allowed.includes(reason) ? reason : "unknown")); } return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } }); };
function b64url(bytes: Uint8Array) { return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, ""); }
const enc = (v: unknown) => b64url(new TextEncoder().encode(JSON.stringify(v)));
async function googleAccessToken(account: {client_email:string;private_key:string;token_uri?:string}) {
  const keyData = account.private_key.replace(/-----BEGIN PRIVATE KEY-----|-----END PRIVATE KEY-----|\s/g, "");
  const der = Uint8Array.from(atob(keyData), c=>c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, {name:"RSASSA-PKCS1-v1_5",hash:"SHA-256"}, false, ["sign"]);
  const now = Math.floor(Date.now()/1000);
  const audience = "https://oauth2.googleapis.com/token";
  const unsigned = enc({alg:"RS256",typ:"JWT"})+"."+enc({iss:account.client_email,scope:"https://www.googleapis.com/auth/firebase.messaging",aud:audience,iat:now,exp:now+3600});
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5",key,new TextEncoder().encode(unsigned)));
  const response = await fetch(audience,{method:"POST",headers:{"content-type":"application/x-www-form-urlencoded"},body:new URLSearchParams({grant_type:"urn:ietf:params:oauth:grant-type:jwt-bearer",assertion:unsigned+"."+b64url(sig)})});
  if(!response.ok) throw new Error("Google OAuth failed: "+response.status);
  const result = await response.json(); return result.access_token as string;
}
Deno.serve(async req => {
  if(req.method!=="POST") return json(405,{error:"POST required"});
  const dispatchKey=Deno.env.get("SWL_PUSH_DISPATCH_SECRET");
  if(!dispatchKey || dispatchKey.length<32) return json(503,{error:"Dispatcher secret not configured"});
  if(req.headers.get("authorization")!=="Bearer "+dispatchKey) return json(403,{error:"Dispatcher authorization required"});
  const serviceKey=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if(!serviceKey) return json(503,{error:"Server configuration missing"});
  const raw=Deno.env.get("FCM_SERVICE_ACCOUNT_JSON");
  if(!raw) return json(503,{error:"FCM_SERVICE_ACCOUNT_JSON not configured"});
  let account;
  try {account=JSON.parse(raw);}catch{return json(503,{error:"Invalid FCM service account JSON"});}
  if(account.project_id!=="softball-world-lineup" || !account.client_email || !account.private_key) return json(503,{error:"Firebase account project or fields invalid"});
  const url=Deno.env.get("SUPABASE_URL")!;
  const supabase=createClient(url,serviceKey,{auth:{persistSession:false}});
  const {data:events,error}=await supabase.from("swl_push_outbox").select("id,recipient_user_id,challenge_id,event_type,attempts").is("delivered_at",null).lt("attempts",5).order("created_at",{ascending:true}).limit(10);
  if(error) return json(500,{error:"Queue read failed"});
  if(!events?.length) return json(200,{processed:0,sent:0});
  let access;
  try{access=await googleAccessToken(account);}catch(e){return json(502,{error:String(e)});}
  let sent=0,failed=0;
  for(const event of events){
    const {data:claim}=await supabase.from("swl_push_outbox").update({attempts:event.attempts+1}).eq("id",event.id).eq("attempts",event.attempts).is("delivered_at",null).select("id").maybeSingle();
    if(!claim) continue;
    const {data:devices}=await supabase.from("swl_push_devices").select("id,fcm_token").eq("user_id",event.recipient_user_id);
    if(!devices?.length){failed++;continue;}
    const title=event.event_type==="CHALLENGE_RECEIVED"?"Nuevo reto de sóftbol":event.event_type==="CHALLENGE_ACCEPTED"?"Reto aceptado":"Reto rechazado";
    const body=event.event_type==="CHALLENGE_RECEIVED"?"Tu equipo recibió un nuevo reto.":event.event_type==="CHALLENGE_ACCEPTED"?"El equipo rival aceptó tu reto.":"El equipo rival rechazó tu reto.";
    let successes=0;
    for(const device of devices){
      try{
        const response=await fetch("https://fcm.googleapis.com/v1/projects/softball-world-lineup/messages:send",{method:"POST",headers:{"authorization":"Bearer "+access,"content-type":"application/json"},body:JSON.stringify({message:{token:device.fcm_token,notification:{title,body},data:{type:"challenge",challenge_id:event.challenge_id,event_type:event.event_type,event_key:event.id,route:"agenda_retos"},android:{priority:"high",notification:{channel_id:"default"}}}})});
        if(response.ok) successes++;
        else {
          const err=await response.text();
          if(response.status===404 || (response.status===400 && err.includes("UNREGISTERED"))) await supabase.from("swl_push_devices").delete().eq("id",device.id);
        }
      }catch{/* retry on later invocation */}
    }
    if(successes>0){await supabase.from("swl_push_outbox").update({delivered_at:new Date().toISOString()}).eq("id",event.id).is("delivered_at",null);sent++;}
    else failed++;
  }
  return json(200,{processed:events.length,sent,failed});
});