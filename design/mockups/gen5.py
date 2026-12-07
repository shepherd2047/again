g2=open('gen2.py').read()
g2=g2[:g2.index("import os\nfor k,suf")]
g2='\n'.join(l.replace('color: {p["ink"]}','color: {p.get("knobink",p["ink"])}') if 'p["knob"]' in l else l for l in g2.split('\n'))
exec(g2)
g4=open('gen4.py').read()
exec(g4[g4.index("W=dict("):g4.index("def up(")])
_cta=cta
def cta(p,label,primary=True): return _cta(p,label,primary).replace('font-size: 19px; font-weight: 600','font-size: 20px; font-weight: 700')
_big=big
def big(p,t,size=40): return _big(p,t,size).replace('font-weight: 600','font-weight: 700')
for P,suf in [(W,''),(L,'Light')]:
    k='dark' if suf=='' else 'light'
    open(f'out/WarmStart{suf}.dc.html','w').write(start(P,f'Dial Warm {k}: start'))
    open(f'out/WarmHistory{suf}.dc.html','w').write(history(P,f'Dial Warm {k}: history'))
    open(f'out/WarmProgress{suf}.dc.html','w').write(progress(P,f'Dial Warm {k}: progress'))
    open(f'out/WarmSettings{suf}.dc.html','w').write(settings(P,f'Dial Warm {k}: settings'))
