src=open('gen.py').read()
src=src[:src.index("import os\nos.makedirs")]
exec(src)
FONT_LINK='<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Archivo:ital,wdth,wght@0,62..125,400..900;1,62..125,400..900&amp;display=swap">'
TEXT="'Archivo', -apple-system, system-ui, sans-serif"
D=f"font-family: {TEXT}; font-stretch: 75%; font-style: italic; font-weight: 800; word-spacing: 0.14em"
P=dict(PAL['dark'])
P.update(id='h',bgcss='radial-gradient(90% 34% at 50% 44%, rgba(255,90,31,0.16) 0%, rgba(255,90,31,0) 100%), radial-gradient(130% 55% at 50% -5%, #26211F 0%, #100F0F 55%, #090909 100%)',
 ink='#FFFFFF',sub='#A6A4A2',acc='#FF5A1F',accglow='0 0 12px rgba(255,90,31,0.85), 0 0 2px rgba(255,90,31,1)',tapeglow='drop-shadow(0 0 6px rgba(255,90,31,0.6))',
 numgrad='linear-gradient(180deg, #FFFFFF 30%, #C9C5C2 100%)',
 cta='linear-gradient(180deg, #FF7A3D 0%, #F0420C 100%)',ctash='inset 0 1px 0 rgba(255,255,255,0.45), inset 0 -3px 0 rgba(90,20,0,0.25), 0 14px 36px rgba(255,90,31,0.35), 0 2px 6px rgba(0,0,0,0.5)',oncta='#160700',
 ring='#FF5A1F',tick='rgba(255,255,255,0.32)',tickM='rgba(255,255,255,0.8)',
 raised='linear-gradient(180deg, #2A2827 0%, #1B1A19 100%)',knob='linear-gradient(180deg, #FFFFFF 0%, #DCD8D4 100%)',knobsh='inset 0 1px 0 rgba(255,255,255,1), 0 2px 4px rgba(0,0,0,0.6), 0 8px 20px rgba(0,0,0,0.6)')
p=P
def hdr(time):
    return f"""<header style="position: relative; display: flex; align-items: center; justify-content: space-between; padding: 0 20px; height: 44px">
<div style="display: flex; align-items: baseline; gap: 10px"><span style="{D}; font-size: 20px; text-transform: uppercase; letter-spacing: 0.01em">Leg day</span><span style="font-size: 14px; font-weight: 600; color: {p['sub']}; font-variant-numeric: tabular-nums">{time}</span></div>
<button style="height: 34px; padding: 0 16px; border: 0; border-radius: 17px; background: {p['raised']}; box-shadow: {p['raisedsh']}; font-family: inherit; font-size: 14px; font-weight: 700; color: {p['ink']}">Finish</button>
</header>"""
def tabs2():
    def t(n,on):
        if on: return f'<button style="flex: none; height: 44px; padding: 0; border: 0; border-bottom: 3px solid {p["acc"]}; background: none; font-family: inherit; font-size: 15px; font-weight: 700; color: {p["ink"]}; white-space: nowrap">{n}</button>'
        return f'<button style="flex: none; height: 44px; padding: 0; border: 0; border-bottom: 3px solid transparent; background: none; font-family: inherit; font-size: 15px; font-weight: 500; color: {p["sub"]}; white-space: nowrap">{n}</button>'
    return f'<nav aria-label="Exercises" style="position: relative; display: flex; align-items: center; gap: 22px; padding: 0 20px; margin-top: 2px; overflow: hidden">{t("Squat",1)}{t("Romanian deadlift",0)}{t("Calf raise",0)}<button aria-label="Add exercise" style="flex: none; width: 44px; height: 44px; margin-left: -12px; border: 0; background: none; color: {p["sub"]}; padding: 0; display: flex; align-items: center; justify-content: center"><svg aria-hidden="true" width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"><path d="M12 5v14M5 12h14"></path></svg></button></nav>'
def setblocks(now=True,pr=False):
    def done(n,v,star=False):
        tag=f'<span style="{D}; font-size: 13px; color: {p["acc"]}; letter-spacing: 0.04em">PR</span>' if star else check(p['acc'],13,3)
        return f'<div style="flex: 1 1 0; display: flex; align-items: center; justify-content: space-between; height: 46px; padding: 0 12px; border-radius: 14px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}, inset 0 -3px 0 {p["acc"]}"><span style="{D}; font-size: 20px; font-variant-numeric: tabular-nums">{v}</span>{tag}</div>'
    if now: cur=f'<div style="flex: 1 1 0; display: flex; align-items: center; justify-content: center; height: 46px; border-radius: 14px; box-shadow: inset 0 0 0 2px {p["acc"]}, 0 0 18px rgba(255,90,31,0.28); {D}; font-size: 18px; text-transform: uppercase; color: {p["acc"]}">Set 3</div>'
    else: cur=f'<div style="flex: 1 1 0; display: flex; align-items: center; justify-content: center; height: 46px; border-radius: 14px; background: {p["well"]}; box-shadow: {p["wellsh"]}; {D}; font-size: 18px; text-transform: uppercase; color: {p["sub"]}">Set 3</div>'
    return f'<div aria-label="Sets" style="position: relative; display: flex; gap: 6px; padding: 0 16px; margin-top: 16px">{done(1,"95 × 8")}{done(2,"95 × 8",pr)}{cur}</div>'
def plates():
    # side view of one bar sleeve, loaded 25 + 10 + 2.5
    def pl(x,w,h,c1,c2,lab=None):
        y=50-h/2
        s=f'<rect x="{x}" y="{y}" width="{w}" height="{h}" rx="3.5" fill="url(#{c1})"></rect><rect x="{x+1.5}" y="{y+3}" width="2" height="{h-6}" rx="1" fill="rgba(255,255,255,0.28)"></rect>'
        return s
    defs='''<defs>
<linearGradient id="pst" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#8E8D8B"></stop><stop offset="0.45" stop-color="#E9E7E4"></stop><stop offset="1" stop-color="#5E5D5B"></stop></linearGradient>
<linearGradient id="pr" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#FF5A3A"></stop><stop offset="1" stop-color="#C21F12"></stop></linearGradient>
<linearGradient id="pg" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#4FD071"></stop><stop offset="1" stop-color="#1E8A3D"></stop></linearGradient>
<linearGradient id="pk" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#F4F2EF"></stop><stop offset="1" stop-color="#A9A6A2"></stop></linearGradient>
<linearGradient id="pfade" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#8E8D8B" stop-opacity="0"></stop><stop offset="1" stop-color="#8E8D8B" stop-opacity="1"></stop></linearGradient>
</defs>'''
    g=defs
    g+='<rect x="0" y="46.5" width="44" height="7" fill="url(#pfade)"></rect>'  # bar shaft fading in
    g+='<rect x="44" y="40" width="9" height="20" rx="2" fill="url(#pst)"></rect>'  # shoulder
    g+='<rect x="53" y="44" width="96" height="12" rx="2" fill="url(#pst)"></rect>'  # sleeve
    g+=pl(56,22,98,'pr','')
    g+=pl(81,16,66,'pg','')
    g+=pl(100,9,38,'pk','')
    g+='<rect x="112" y="37" width="12" height="26" rx="3" fill="url(#pst)"></rect>'  # collar
    return f'<svg role="img" aria-label="Plates per side: 25, 10 and 2.5 kilograms" width="150" height="100" viewBox="0 0 150 100" style="display: block; filter: drop-shadow(0 8px 14px rgba(0,0,0,0.55))">{g}</svg>'
def ruler2():
    W=358;cx=179;step=13
    out=[]
    for k in range(-15,16):
        x=cx+k*step; v=95+2.5*k
        major=(v%5==0)
        h=24 if major else 13
        if k!=0: out.append(f'<rect x="{x-1}" y="12" width="2" height="{h}" rx="1" fill="{p["tickM"] if major else p["tick"]}"></rect>')
        if v%10==0 and abs(k)<=11:
            out.append(f'<text x="{x}" y="58" text-anchor="middle" font-size="13" font-weight="700" fill="{p["sub"]}" style="font-family: {TEXT}; font-stretch: 75%; font-style: italic">{int(v)}</text>')
    out.append(f'<circle cx="{cx-step}" cy="45" r="2.5" fill="none" stroke="{p["sub"]}" stroke-width="1.5"></circle>')
    svg=f'<svg role="img" aria-label="Weight dial, 95 kilograms. Drag to change" width="{W}" height="72" viewBox="0 0 {W} 72" style="display: block">{"".join(out)}</svg>'
    shade=f'<span aria-hidden="true" style="position: absolute; inset: 0; border-radius: 22px; background: linear-gradient(90deg, {p["welledge"]} 0%, transparent 30%, transparent 70%, {p["welledge"]} 100%); pointer-events: none"></span>'
    needle=f'<span aria-hidden="true" style="position: absolute; left: 177.5px; top: 6px; width: 3px; height: 40px; border-radius: 1.5px; background: {p["acc"]}; box-shadow: {p["accglow"]}"></span>'
    notch=f'<svg aria-hidden="true" width="14" height="8" viewBox="0 0 14 8" style="position: absolute; left: 172px; top: -1px"><path d="M0 0h14L7 8z" fill="{p["acc"]}"></path></svg>'
    return f'<div style="position: relative; height: 72px; margin: 22px 16px 0; border-radius: 22px; background: {p["well"]}; box-shadow: {p["wellsh"]}; overflow: hidden">{svg}{shade}{needle}{notch}</div>'
def reps2():
    items=[]
    for n in range(4,13):
        if n==8: items.append(f'<button aria-label="8 reps, selected" style="flex: none; width: 54px; height: 54px; border-radius: 27px; border: 0; background: {p["knob"]}; box-shadow: {p["knobsh"]}; {D}; font-size: 32px; color: #0B0B0B; padding: 0 3px 0 0">8</button>')
        else:
            op={1:0.85,2:0.55,3:0.32,4:0.14}[abs(n-8)]
            items.append(f'<button aria-label="{n} reps" style="flex: none; width: 36px; height: 54px; border: 0; background: none; {D}; font-size: 22px; color: {p["ink"]}; opacity: {op}; padding: 0">{n}</button>')
    return f'<div style="display: flex; align-items: center; justify-content: center; gap: 2px; height: 66px; margin: 8px 16px 0; align-self: stretch; border-radius: 33px; background: {p["well"]}; box-shadow: {p["wellsh"]}; overflow: hidden">{"".join(items)}</div>'
def bolt(c,s=14): return f'<svg aria-hidden="true" width="{s}" height="{s}" viewBox="0 0 24 24" fill="{c}"><path d="M13.5 2L4 13.5h6.5L9.5 22 20 9.5h-7z"></path></svg>'
def cta2(label,primary=True):
    if primary: return f'<button style="height: 64px; border: 0; border-radius: 20px; background: {p["cta"]}; box-shadow: {p["ctash"]}; color: {p["oncta"]}; {D}; font-size: 26px; text-transform: uppercase; letter-spacing: 0.01em">{label}</button>'
    return f'<button style="height: 64px; border: 0; border-radius: 20px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; color: {p["ink"]}; {D}; font-size: 26px; text-transform: uppercase; letter-spacing: 0.01em">{label}</button>'
def ttl(): return f'<h1 style="position: relative; margin: 18px 0 0; padding: 0 20px; {D}; font-size: 54px; line-height: 0.95; text-transform: uppercase; letter-spacing: -0.01em">Squat</h1>'
def txtbtn(t): return f'<button style="height: 44px; padding: 0 0 0 16px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 600; color: {p["sub"]}">{t}</button>'
def log():
    inner=f"""
{hdr('24:18')}
{tabs2()}
{ttl()}
{setblocks()}
<section aria-label="Weight" style="position: relative; margin-top: 38px; display: flex; flex-direction: column">
<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 20px">
<div style="display: flex; flex-direction: column; gap: 6px">
<div style="display: flex; align-items: baseline; gap: 6px">
<button aria-label="95 kilograms. Tap to type" style="border: 0; padding: 0 8px 0 0; margin-left: -4px; {D}; font-size: 136px; line-height: 0.82; letter-spacing: -0.02em; background: {p['numgrad']}; -webkit-background-clip: text; background-clip: text; color: transparent">95</button>
<span style="{D}; font-size: 24px; color: {p['sub']}">KG</span>
</div>
<span style="display: flex; align-items: center; gap: 5px; {D}; font-size: 15px; text-transform: uppercase; letter-spacing: 0.03em; color: {p['acc']}">{bolt(p['acc'])}+2.5 kg on last time</span>
</div>
<div style="display: flex; flex-direction: column; align-items: center; gap: 2px">{plates()}<span style="font-size: 12px; font-weight: 600; color: {p['sub']}; font-variant-numeric: tabular-nums">25 + 10 + 2.5 per side</span></div>
</div>
{ruler2()}
</section>
<section aria-label="Reps" style="position: relative; margin-top: 20px; display: flex; flex-direction: column">
<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 24px; height: 36px"><span style="{D}; font-size: 15px; letter-spacing: 0.06em; color: {p['sub']}">REPS</span><span style="display: flex">{txtbtn('Note')}{txtbtn('RPE')}</span></div>
{reps2().replace('margin: 8px 16px 0','margin: 0 16px 0')}
</section>
<div style="position: relative; margin-top: auto; padding: 0 16px; display: flex; flex-direction: column">{cta2('Log set 3')}</div>"""
    return page('Dial Heat: logging a set',root(p,inner))
def rest():
    n=44; W=326; lit=[]; dim=[]
    for i in range(n):
        x=i*(W-3)/(n-1)
        if i < round(n*72/90): lit.append(f'<rect x="{x:.1f}" y="0" width="3" height="30" rx="1.5" fill="{p["acc"]}"></rect>')
        else: dim.append(f'<rect x="{x:.1f}" y="9" width="3" height="12" rx="1.5" fill="{p["tick"]}"></rect>')
    tape=f'<svg role="img" aria-label="1 minute 12 seconds left of 1:30" width="{W}" height="30" viewBox="0 0 {W} 30" style="display: block; overflow: visible"><g style="filter: {p["tapeglow"]}">{"".join(lit)}</g>{"".join(dim)}</svg>'
    def b(t): return f'<button style="flex: 1 1 0; height: 50px; border: 0; border-radius: 16px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; {D}; font-size: 19px; text-transform: uppercase; color: {p["ink"]}">{t}</button>'
    inner=f"""
{hdr('24:36')}
{tabs2()}
{ttl()}
{setblocks(False,True)}
<div style="position: relative; margin: 14px 16px 0; padding: 0 16px; height: 52px; border-radius: 16px; background: linear-gradient(90deg, rgba(255,90,31,0.24), rgba(255,90,31,0.06)); box-shadow: inset 0 0 0 1px rgba(255,90,31,0.45); display: flex; align-items: center; gap: 10px">{bolt(p['acc'],20)}<span style="{D}; font-size: 20px; text-transform: uppercase; color: {p['ink']}">New PR</span><span style="margin-left: auto; font-size: 14px; font-weight: 600; color: {p['ink']}; font-variant-numeric: tabular-nums">95 × 8 <span style="color: {p['sub']}; font-weight: 500">beats 92.5 × 8</span></span></div>
<section aria-label="Rest timer" style="position: relative; margin-top: 30px; display: flex; flex-direction: column">
<div style="display: flex; align-items: baseline; justify-content: space-between; padding: 0 20px">
<span style="{D}; font-size: 156px; line-height: 0.8; letter-spacing: -0.02em; padding: 0 10px 0 6px; margin-left: -4px; background: {p['numgrad']}; -webkit-background-clip: text; background-clip: text; color: transparent">1:12</span>
<span style="display: flex; flex-direction: column; align-items: flex-end; gap: 4px"><span style="{D}; font-size: 18px; letter-spacing: 0.06em; color: {p['acc']}">REST</span><span style="font-size: 14px; font-weight: 600; color: {p['sub']}">of 1:30</span></span>
</div>
<div style="margin: 22px 16px 0; padding: 18px 16px; border-radius: 22px; background: {p['well']}; box-shadow: {p['wellsh']}">{tape}</div>
<div style="display: flex; gap: 8px; margin-top: 14px; padding: 0 16px">{b('−15 s')}{b('Pause')}{b('+15 s')}</div>
</section>
<div style="position: relative; margin-top: auto; padding: 0 16px; display: flex; flex-direction: column; gap: 8px">
<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 8px; height: 40px">
<span style="font-size: 14px; font-weight: 500; color: {p['sub']}">Up next <span style="color: {p['ink']}; font-weight: 700; margin-left: 4px">Set 3 · 95 × 8</span></span>
<button style="height: 44px; padding: 0 0 0 10px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 600; color: {p['sub']}">Edit set 2</button>
</div>
{cta2('Skip rest',False)}
</div>"""
    return page('Dial Heat: rest after a PR',root(p,inner))
open('out/HeatLog.dc.html','w').write(log())
open('out/HeatRest.dc.html','w').write(rest())
