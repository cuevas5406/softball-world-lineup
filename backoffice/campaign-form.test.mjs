import assert from 'node:assert/strict';
import {campaignInput,commercialTerms,venueInput} from './campaign-form.mjs';
assert.equal(venueInput('2026-12-10T02:00:00Z'),'2026-12-09T22:00');
const fields={starts_at:'2026-12-09T22:00',ends_at:'2026-12-10T01:00',enabled:false};
const data=campaignInput(fields,{team_id:'team'});
assert.equal(data.starts_at,'2026-12-10T02:00:00.000Z');
assert.equal(data.ends_at,'2026-12-10T05:00:00.000Z');
assert.equal(data.team_id,'team');
assert.equal(campaignInput(fields).team_id,null);
assert.throws(()=>campaignInput({...fields,starts_at:'2026-02-30T10:00'}));
console.log('PF19 campaign form time contract passed');

const commercialFields={commercial_package:' combo-01 ',commercial_goal:'300',
 commercial_interval:'30',commercial_exposure:'4',commercial_priority:'10'};
assert.deepEqual(commercialTerms(commercialFields),{
 package_code:'COMBO-01',goal:300,interval_seconds:30,exposure_seconds:4,priority:10,
});
assert.equal(commercialTerms({}),null);
for(const fields of [
 {...commercialFields,commercial_goal:'0'},
 {...commercialFields,commercial_exposure:'0'},
 {...commercialFields,commercial_priority:'101'},
 {...commercialFields,commercial_interval:'1.5'},
 {...commercialFields,commercial_package:'<script>'},
]) assert.throws(()=>commercialTerms(fields));
