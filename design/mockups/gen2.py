import re
src=open('gen.py').read()
src=src[:src.index("import os\nos.makedirs")]
exec(src)
def well(p,inner,extra='',r=24):
    return f'<div style="position: relative; border-radius: {r}px; background: {p["well"]}; box-shadow: {p["wellsh"]}; {extra}">{inner}</div>'
def card(p,inner,extra=''):
    return f'<div style="position: relative; border-radius: 24px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; {extra}">{inner}</div>'
def line(p): return 'rgba(244,243,239,0.07)' if p['id']=='d' else 'rgba(20,21,23,0.08)'
def caps(p,t,extra=''): return f'<span style="font-size: 12px; font-weight: 600; letter-spacing: 0.08em; color: {p["sub"]}; {extra}">{t}</span>'
def big(p,t,size=40):
    return f'<h1 style="position: relative; margin: 0; font-family: {DISP}; font-size: {size}px; line-height: 1; font-weight: 600; letter-spacing: -0.03em">{t}</h1>'
ICONS={'Workout':'<path d="M4 9v6M7 6.5v11M17 6.5v11M20 9v6M7 12h10"></path>','History':'<rect x="4" y="5.5" width="16" height="14" rx="3"></rect><path d="M4 10h16M8.5 3.5v3M15.5 3.5v3"></path>','Progress':'<path d="M4 17l5-5 3.5 3L20 7.5"></path><path d="M15 7.5h5v5"></path>'}
def tabbar(p,active):
    items=[]
    for n in ['Workout','History','Progress']:
        on=n==active
        col=p['ink'] if on else p['sub']
        dot=f'<span aria-hidden="true" style="width: 4px; height: 4px; border-radius: 2px; background: {p["acc"] if on else "transparent"}; box-shadow: {p["accglow"] if on else "none"}"></span>'
        items.append(f'<button {"aria-current=\"page\"" if on else ""} style="flex: 1 1 0; height: 56px; border: 0; background: none; padding: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; font-family: inherit; font-size: 11px; font-weight: {600 if on else 500}; color: {col}"><svg aria-hidden="true" width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{ICONS[n]}</svg>{n}{dot}</button>')
    return f'<nav aria-label="Tabs" style="position: relative; display: flex; margin-top: 10px; padding: 0 24px; border-top: 1px solid {line(p)}; padding-top: 6px">{"".join(items)}</nav>'
def root2(p,inner):
    return f'<div style="position: relative; width: 390px; height: 844px; box-sizing: border-box; overflow: hidden; background: {p["bgcss"]}; font-family: {TEXT}; color: {p["ink"]}; padding: 56px 0 14px; display: flex; flex-direction: column">{grain(p)}{inner}</div>'
def iconbtn(p,label,path):
    return f'<button aria-label="{label}" style="width: 44px; height: 44px; border: 0; border-radius: 22px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; color: {p["ink"]}; padding: 0; display: flex; align-items: center; justify-content: center"><svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">{path}</svg></button>'
GEAR='<path d="M4 7h10M18 7h2M4 17h2M10 17h10"></path><circle cx="16" cy="7" r="2"></circle><circle cx="8" cy="17" r="2"></circle>'
def chev(p): return f'<svg aria-hidden="true" width="8" height="14" viewBox="0 0 8 14" fill="none" stroke="{p["sub"]}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M1 1l6 6-6 6"></path></svg>'

def start(p,name):
    days=[('M',1),('T',0),('W',1),('T',0),('F',1),('S',0),('S',2)]
    bars=[]
    for d,s in days:
        if s==1: bar=f'<span style="width: 6px; height: 34px; border-radius: 3px; background: {p["ink"]}"></span>'
        elif s==2: bar=f'<span style="width: 6px; height: 34px; border-radius: 3px; background: {p["acc"]}; box-shadow: {p["accglow"]}"></span>'
        else: bar=f'<span style="width: 6px; height: 12px; border-radius: 3px; background: {p["tick"]}"></span>'
        bars.append(f'<div style="flex: 1 1 0; display: flex; flex-direction: column; align-items: center; justify-content: flex-end; gap: 10px; height: 64px">{bar}<span style="font-size: 12px; font-weight: {600 if s==2 else 500}; color: {p["ink"] if s==2 else p["sub"]}">{d}</span></div>')
    def tpl(n,ex,last,first=False):
        return f'<button style="display: flex; align-items: center; gap: 12px; width: 100%; height: 72px; padding: 0 20px; border: 0; border-top: {"0" if first else "1px solid "+line(p)}; background: none; font-family: inherit; color: {p["ink"]}; text-align: left"><span style="flex: 1 1 0; min-width: 0; display: flex; flex-direction: column; gap: 4px"><span style="font-family: {DISP}; font-size: 18px; font-weight: 600; letter-spacing: -0.01em">{n}</span><span style="font-size: 13px; color: {p["sub"]}; white-space: nowrap; overflow: hidden; text-overflow: ellipsis">{ex}</span></span><span style="font-size: 13px; color: {p["sub"]}; white-space: nowrap">{last}</span>{chev(p)}</button>'
    inner=f"""
<header style="position: relative; display: flex; align-items: center; justify-content: space-between; padding: 0 24px; height: 44px">
<span style="font-size: 14px; font-weight: 500; color: {p['sub']}">Sunday, 6 December</span>
{iconbtn(p,'Settings',GEAR)}
</header>
<div style="padding: 0 24px; margin-top: 14px">{big(p,'Workout')}</div>
<section aria-label="This week" style="position: relative; margin: 24px 16px 0">
{well(p,f'<div style="display: flex; align-items: flex-end; padding: 18px 12px 16px">{"".join(bars)}</div>')}
<div style="display: flex; justify-content: space-between; padding: 12px 8px 0; font-size: 14px; color: {p['sub']}"><span><span style="color: {p['ink']}; font-weight: 600">3 workouts</span> this week</span><span>Today is a training day</span></div>
</section>
<section aria-label="Templates" style="position: relative; margin: 28px 16px 0; display: flex; flex-direction: column; gap: 10px">
<div style="display: flex; justify-content: space-between; align-items: center; padding: 0 8px">{caps(p,'TEMPLATES')}<button style="height: 44px; margin: -14px 0; padding: 0; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p['sub']}">New</button></div>
{card(p,tpl('Leg day','Squat, Romanian deadlift, Calf raise','4 days ago',True)+tpl('Push','Bench press, Overhead press, Dips','2 days ago')+tpl('Pull','Deadlift, Pull-up, Barbell row','Yesterday'),'overflow: hidden')}
</section>
<div style="position: relative; margin-top: auto; padding: 0 16px; display: flex; flex-direction: column">{cta(p,'Start empty workout')}</div>
{tabbar(p,'Workout')}"""
    return page(name,root2(p,inner))

def history(p,name):
    trained={1:0,3:0,4:0,6:1,8:0}
    trained={2:0,4:0,6:1} ; prev={}
    cells=[]
    # Dec 2026 starts Tuesday; Monday-first grid
    seq=[None]+list(range(1,32))
    tr={2,4,6}
    for d in seq:
        if d is None: cells.append('<span></span>'); continue
        if d==6: cells.append(f'<button aria-label="6 December, trained, today" style="justify-self: center; width: 36px; height: 36px; border-radius: 18px; border: 0; background: {p["knob"]}; box-shadow: {p["knobsh"]}, 0 0 0 1.5px {p["ring"]}; font-family: inherit; font-size: 14px; font-weight: 600; color: {p["ink"]}; padding: 0">6</button>')
        elif d in tr: cells.append(f'<button aria-label="{d} December, trained" style="justify-self: center; width: 36px; height: 36px; border-radius: 18px; border: 0; background: {p["knob"]}; box-shadow: {p["knobsh"]}; font-family: inherit; font-size: 14px; font-weight: 600; color: {p["ink"]}; padding: 0">{d}</button>')
        else: cells.append(f'<span style="justify-self: center; width: 36px; height: 36px; display: flex; align-items: center; justify-content: center; font-size: 14px; font-weight: 500; color: {p["sub"]}; opacity: {1 if d<6 else 0.45}">{d}</span>')
    wk=''.join(f'<span style="text-align: center; font-size: 11px; font-weight: 600; letter-spacing: 0.06em; color: {p["sub"]}">{x}</span>' for x in 'MTWTFSS')
    cal=f'<div style="padding: 14px 10px 12px"><div style="display: grid; grid-template-columns: repeat(7, 1fr)">{wk}</div><div style="display: grid; grid-template-columns: repeat(7, 1fr); row-gap: 4px; margin-top: 8px">{"".join(cells)}</div></div>'
    def row(n,meta,pr,first=False):
        tag=f'<span style="display: flex; align-items: center; gap: 6px; font-size: 13px; font-weight: 600; color: {p["ink"]}"><span aria-hidden="true" style="width: 5px; height: 5px; border-radius: 3px; background: {p["acc"]}; box-shadow: {p["accglow"]}"></span>{pr}</span>' if pr else ''
        return f'<button style="display: flex; align-items: center; gap: 12px; width: 100%; height: 68px; padding: 0 20px; border: 0; border-top: {"0" if first else "1px solid "+line(p)}; background: none; font-family: inherit; color: {p["ink"]}; text-align: left"><span style="flex: 1 1 0; display: flex; flex-direction: column; gap: 4px"><span style="font-family: {DISP}; font-size: 17px; font-weight: 600; letter-spacing: -0.01em">{n}</span><span style="font-size: 13px; color: {p["sub"]}; font-variant-numeric: tabular-nums">{meta}</span></span>{tag}{chev(p)}</button>'
    arrow=lambda l,d: f'<button aria-label="{l}" style="width: 44px; height: 44px; border: 0; background: none; color: {p["sub"]}; padding: 0; display: flex; align-items: center; justify-content: center"><svg aria-hidden="true" width="8" height="14" viewBox="0 0 8 14" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="{d}"></path></svg></button>'
    inner=f"""
<header style="position: relative; display: flex; align-items: flex-end; justify-content: space-between; padding: 0 12px 0 24px; height: 58px">
{big(p,'History')}
<div style="display: flex; align-items: center; margin-bottom: -8px"><span style="font-size: 14px; font-weight: 500; color: {p['sub']}; margin-right: 2px">December</span>{arrow('Previous month','M7 1L1 7l6 6')}{arrow('Next month','M1 1l6 6-6 6')}</div>
</header>
<section aria-label="December 2026" style="position: relative; margin: 20px 16px 0">{well(p,cal)}</section>
<section aria-label="Workouts" style="position: relative; margin: 22px 16px 0; display: flex; flex-direction: column; gap: 10px">
<div style="display: flex; justify-content: space-between; padding: 0 8px">{caps(p,'THIS MONTH')}<span style="font-size: 13px; color: {p['sub']}">3 workouts</span></div>
{card(p,row('Leg day','Today · 52 min · 9 sets','1 PR',True)+row('Pull','Fri 4 Dec · 47 min · 12 sets','')+row('Push','Wed 2 Dec · 44 min · 11 sets','2 PR'),'overflow: hidden')}
</section>
<div style="margin-top: auto"></div>
{tabbar(p,'History')}"""
    return page(name,root2(p,inner))

def progress(p,name):
    vals=[100,102.5,102.5,105,107.5,107.5,110,112.5,112.5,115,118]
    W=326;H=120;lo=96;hi=120
    pts=[(i*W/(len(vals)-1), H-(v-lo)/(hi-lo)*H) for i,v in enumerate(vals)]
    d='M'+' L'.join(f'{x:.1f} {y:.1f}' for x,y in pts)
    area=d+f' L{W} {H+18} L0 {H+18} Z'
    ticks=''.join(f'<rect x="{x-0.75:.1f}" y="{H+22}" width="1.5" height="{10 if i%2==0 else 6}" rx="0.75" fill="{p["tickM"] if i%2==0 else p["tick"]}"></rect>' for i,(x,y) in enumerate(pts))
    lx,ly=pts[-1]
    fillc='rgba(244,243,239,0.07)' if p['id']=='d' else 'rgba(20,21,23,0.06)'
    chart=f'<svg role="img" aria-label="Estimated one-rep max rising from 100 to 118 kilograms over 11 sessions" width="{W}" height="{H+52}" viewBox="0 -10 {W} {H+62}" style="display: block; overflow: visible"><defs><linearGradient id="ar{p["id"]}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{fillc}"></stop><stop offset="1" stop-color="transparent"></stop></linearGradient></defs><path d="{area}" fill="url(#ar{p["id"]})"></path><path d="{d}" fill="none" stroke="{p["ink"]}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"></path><line x1="{lx}" y1="{ly}" x2="{lx}" y2="{H+18}" stroke="{p["acc"]}" stroke-width="1.5" stroke-dasharray="2 4" stroke-linecap="round"></line><circle cx="{lx}" cy="{ly}" r="5" fill="{p["acc"]}" style="filter: {p["tapeglow"]}"></circle>{ticks}<text x="0" y="{H+50}" font-size="12" font-weight="500" fill="{p["sub"]}" style="font-family: {TEXT}">Oct</text><text x="{W/2}" y="{H+50}" text-anchor="middle" font-size="12" font-weight="500" fill="{p["sub"]}" style="font-family: {TEXT}">Nov</text><text x="{W}" y="{H+50}" text-anchor="end" font-size="12" font-weight="500" fill="{p["sub"]}" style="font-family: {TEXT}">Today</text></svg>'
    seg=''.join((f'<button aria-pressed="true" style="flex: 1 1 0; height: 40px; border: 0; border-radius: 20px; background: {p["knob"]}; box-shadow: {p["knobsh"]}; font-family: inherit; font-size: 14px; font-weight: 600; color: {p["ink"]}">{t}</button>' if on else f'<button style="flex: 1 1 0; height: 40px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p["sub"]}">{t}</button>') for t,on in [('Est. max',1),('Heaviest',0),('Volume',0)])
    def row(a,b,c,first=False):
        return f'<div style="display: flex; align-items: center; height: 52px; padding: 0 20px; border-top: {"0" if first else "1px solid "+line(p)}; font-size: 15px; font-variant-numeric: tabular-nums"><span style="width: 96px; color: {p["sub"]}">{a}</span><span style="flex: 1 1 0; font-weight: 500">{b}</span><span style="color: {p["sub"]}">{c}</span></div>'
    inner=f"""
<header style="position: relative; display: flex; align-items: flex-end; justify-content: space-between; padding: 0 24px; height: 58px">
{big(p,'Progress')}
<button style="height: 36px; padding: 0 12px 0 16px; border: 0; border-radius: 18px; background: {p['raised']}; box-shadow: {p['raisedsh']}; font-family: inherit; font-size: 14px; font-weight: 600; color: {p['ink']}; display: flex; align-items: center; gap: 8px">Squat<svg aria-hidden="true" width="12" height="8" viewBox="0 0 12 8" fill="none" stroke="{p['sub']}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M1 1.5l5 5 5-5"></path></svg></button>
</header>
<div style="position: relative; margin: 20px 16px 0">{well(p,f'<div style="display: flex; padding: 4px">{seg}</div>','',24)}</div>
<div style="position: relative; display: flex; align-items: baseline; justify-content: space-between; padding: 0 24px; margin-top: 26px">
<div style="display: flex; align-items: baseline; gap: 8px"><span style="font-family: {DISP}; font-size: 88px; line-height: 0.9; font-weight: 600; letter-spacing: -0.04em; padding-right: 3px; background: {p['numgrad']}; -webkit-background-clip: text; background-clip: text; color: transparent">118</span><span style="font-size: 17px; font-weight: 500; color: {p['sub']}">kg</span></div>
<span style="font-size: 14px; color: {p['sub']}; text-align: right"><span style="color: {p['ink']}; font-weight: 600">+18 kg</span> since October</span>
</div>
<div style="position: relative; margin: 18px 16px 0">{well(p,f'<div style="padding: 20px 16px 12px">{chart}</div>')}</div>
<section aria-label="Recent sessions" style="position: relative; margin: 22px 16px 0; display: flex; flex-direction: column; gap: 10px">
<div style="padding: 0 8px">{caps(p,'RECENT SESSIONS')}</div>
{card(p,row('Today','95 kg × 8, 8, 8','118',True)+row('2 Dec','92.5 kg × 8, 8, 7','115'),'overflow: hidden')}
</section>
<div style="margin-top: auto"></div>
{tabbar(p,'Progress')}"""
    return page(name,root2(p,inner))

def settings(p,name):
    def seg(opts,w):
        b=''.join((f'<button aria-pressed="true" style="flex: 1 1 0; height: 32px; border: 0; border-radius: 16px; background: {p["knob"]}; box-shadow: {p["knobsh"]}; font-family: inherit; font-size: 14px; font-weight: 600; color: {p["ink"]}; padding: 0">{t}</button>' if on else f'<button style="flex: 1 1 0; height: 32px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p["sub"]}; padding: 0">{t}</button>') for t,on in opts)
        return f'<div style="display: flex; width: {w}px; padding: 4px; border-radius: 20px; background: {p["well"]}; box-shadow: {p["wellsh"]}">{b}</div>'
    def row(label,right,first=False):
        return f'<div style="display: flex; align-items: center; justify-content: space-between; height: 60px; padding: 0 12px 0 20px; border-top: {"0" if first else "1px solid "+line(p)}; font-size: 16px; font-weight: 500">{label}{right}</div>'
    def val(v): return f'<button style="display: flex; align-items: center; gap: 10px; height: 44px; padding: 0 8px; border: 0; background: none; font-family: inherit; font-size: 16px; color: {p["sub"]}; font-variant-numeric: tabular-nums">{v}{chev(p)}</button>'
    inner=f"""
<header style="position: relative; display: flex; align-items: flex-end; justify-content: space-between; padding: 0 24px; height: 58px">
{big(p,'Settings')}
<button style="height: 34px; padding: 0 16px; border: 0; border-radius: 17px; background: {p['raised']}; box-shadow: {p['raisedsh']}; font-family: inherit; font-size: 14px; font-weight: 600; color: {p['ink']}">Done</button>
</header>
<section style="position: relative; margin: 26px 16px 0; display: flex; flex-direction: column; gap: 10px">
<div style="padding: 0 8px">{caps(p,'WEIGHTS')}</div>
{card(p,row('Unit',seg([('kg',1),('lb',0)],120),True)+row('Dial step',val('2.5 kg')),'overflow: hidden')}
</section>
<section style="position: relative; margin: 24px 16px 0; display: flex; flex-direction: column; gap: 10px">
<div style="padding: 0 8px">{caps(p,'WORKOUT')}</div>
{card(p,row('Rest timer',val('1:30'),True)+row('Last time shows',val('Same exercise')),'overflow: hidden')}
</section>
<section style="position: relative; margin: 24px 16px 0; display: flex; flex-direction: column; gap: 10px">
<div style="padding: 0 8px">{caps(p,'APP')}</div>
{card(p,row('Appearance',seg([('Auto',0),('Light',0),('Dark',1)],200),True)+row('Export data',val('JSON')),'overflow: hidden')}
</section>
<p style="position: relative; margin: auto 24px 12px; font-size: 13px; color: {p['sub']}; text-align: center">Your workouts stay on this iPhone.</p>"""
    return page(name,root2(p,inner))
import os
for k,suf in [('dark',''),('light','Light')]:
    P=PAL[k]
    open(f'out/DialStart{suf}.dc.html','w').write(start(P,f'Dial {k}: start'))
    open(f'out/DialHistory{suf}.dc.html','w').write(history(P,f'Dial {k}: history'))
    open(f'out/DialProgress{suf}.dc.html','w').write(progress(P,f'Dial {k}: progress'))
    open(f'out/DialSettings{suf}.dc.html','w').write(settings(P,f'Dial {k}: settings'))
