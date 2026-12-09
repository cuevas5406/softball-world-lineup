export function createAccess(client) {
  let generation=0;
  let capabilities=null;
  let factor=null;
  const clear=()=>{generation++;capabilities=null;factor=null;};
  async function inspect() {
    clear(); const epoch=generation;
    const {data,error}=await client.auth.getSession();
    if(error || !data?.session) return {stage:'login'};
    const level=await client.auth.mfa.getAuthenticatorAssuranceLevel();
    if(level.error || epoch!==generation) throw Error('Acceso no confirmado');
    if(level.data.currentLevel!=='aal2') {
      const list=await client.auth.mfa.listFactors();
      if(list.error || epoch!==generation) throw Error('MFA no confirmado');
      factor=list.data.totp.find(f=>f.status==='verified')?.id;
      return {stage:factor?'mfa':'enroll'};
    }
    const result=await client.rpc('swl_pf_backoffice_capabilities');
    if(result.error || epoch!==generation) throw Error('Permisos no confirmados');
    capabilities={sponsors:result.data?.sponsors===true,stadiums:result.data?.stadiums===true};
    return {stage:Object.values(capabilities).some(Boolean)?'ready':'denied',capabilities:{...capabilities}};
  }
  async function login(email,password) {
    clear(); const result=await client.auth.signInWithPassword({email,password});
    if(result.error) throw Error('No se confirmó el acceso');
    return inspect();
  }
  async function verify(code) {
    if(!factor || !/^\d{6}$/.test(code)) throw Error('Código inválido');
    const epoch=generation;
    const result=await client.auth.mfa.challengeAndVerify({factorId:factor,code});
    if(result.error || epoch!==generation) throw Error('No se confirmó el código');
    return inspect();
  }
  async function read(scope) {
    const state=await inspect(); const epoch=generation;
    if(state.stage!=='ready'||!capabilities?.[scope]||!['sponsors','stadiums'].includes(scope)) throw Error('Sin permiso');
    const result=await client.rpc(scope==='sponsors'?'swl_pf_backoffice_sponsors':'swl_pf_backoffice_stadiums');
    if(result.error || epoch!==generation || !Array.isArray(result.data)) throw Error('Consulta no confirmada');
    return result.data;
  }
  async function logout(){clear();const result=await client.auth.signOut();if(result.error)throw Error('Cierre no confirmado');}
  return {inspect,login,verify,read,logout,clear};
}
