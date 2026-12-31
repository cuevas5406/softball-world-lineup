"""Extract ONLY public, committed PF91 transform blocks needed by the synthetic trial."""
from pathlib import Path
import re,sys
s=Path(sys.argv[1]).read_text()
prefix,rest=s.split('DO $patch$',1)
head=rest.split("  target := ",1)[0]
names=('public.swl_pf_stadiums(uuid,text)','public.swl_pf_stadium_submit(uuid,text,text,text,text,text,numeric,numeric)','public.swl_pf_send_challenge_at_stadium(uuid,uuid,text,timestamptz,uuid)')
blocks=[]
for name in names:
    anchor=f"  target := '{name}'::regprocedure;"
    assert rest.count(anchor)==1,name
    _,after=rest.split(anchor,1)
    body=after.split("  target := ",1)[0]
    assert 'EXECUTE replace(definition,' in body and 'PF91_PERMISOS_DIFERENTES' in body,name
    blocks.append(anchor+body)
print(prefix+'DO $patch$'+head+''.join(blocks)+'END;\n$patch$;\nCOMMIT;')
