// Official SWL only; no public invocation. Scheduler credential is not the receipt key.
const endpoint = 'https://epqyabaegmyjtwqezvbc.supabase.co/functions/v1/swl-fcm-dispatch';
export default {
  async fetch() { return new Response(null, {status: 404}); },
  async scheduled(controller, env, ctx) {
    const secret = env.SWL_OFICIAL_PUSH_SCHEDULER_SECRET;
    if (env.SWL_OFICIAL_SCHEDULER_ENABLED !== 'true') return;
    if (typeof secret !== 'string' || !/^[0-9a-f]{64}$/.test(secret)) {
      console.error('swl_oficial_scheduler_config_error');
      throw new Error('scheduler_config');
    }
    let response;
    try {
      response = await fetch(endpoint, {
        method: 'POST', redirect: 'error',
        headers: {Authorization: 'Bearer ' + secret, 'Content-Type': 'application/json'},
        body: '{}', signal: AbortSignal.timeout(55000)
      });
    } catch (_) {
      console.error('swl_oficial_scheduler_transport_error');
      throw new Error('scheduler_transport');
    }
    if (response.status !== 200) {
      console.error('swl_oficial_scheduler_http_status', response.status);
      throw new Error('scheduler_http');
    }
    // Never copy remote response to logs; allow exactly the aggregate contract.
    let count;
    try { count = (await response.json()).processed; } catch (_) {}
    if (!Number.isSafeInteger(count) || count < 0) throw new Error('scheduler_response');
    console.info('swl_oficial_scheduler_ok', count);
  }
};
