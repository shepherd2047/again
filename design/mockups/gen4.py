import re
src=open('gen.py').read()
src=src[:src.index("import os\nos.makedirs")]
exec(src)
g3=open('gen3.py').read()
exec(g3[g3.index("def plates():"):g3.index("def ruler2():")])
W=dict(PAL['dark']); W.update(id='w',bgcss='radial-gradient(130% 55% at 50% -5%, #2B2723 0%, #151312 55%, #0E0D0C 100%)',ink='#F7F3EC',sub='#A59F96',
 numgrad='linear-gradient(180deg, #FFFFFF 25%, #CFC7BB 100%)',tick='rgba(247,243,236,0.30)',tickM='rgba(247,243,236,0.72)',
 well='linear-gradient(180deg, #080707 0%, #141211 100%)',welledge='rgba(9,8,8,0.96)',
 raised='linear-gradient(180deg, #2B2825 0%, #1D1B19 100%)',
 knob='linear-gradient(180deg, #FFFCF6 0%, #DED6CA 100%)',knobink='#151312',knobsh='inset 0 1px 0 rgba(255,255,255,1), 0 2px 4px rgba(0,0,0,0.6), 0 8px 18px rgba(0,0,0,0.5)',
 acc='#FF4B2B',accglow='0 0 8px rgba(255,75,43,0.5)',tapeglow='drop-shadow(0 0 4px rgba(255,75,43,0.4))',ring='#FF4B2B',
 cta='linear-gradient(180deg, #FFFDF8 0%, #E4DCCF 100%)',ctash='inset 0 1px 0 rgba(255,255,255,1), inset 0 -2px 0 rgba(60,40,10,0.12), 0 10px 28px rgba(0,0,0,0.5), 0 2px 5px rgba(0,0,0,0.4)',oncta='#151312')
L=dict(PAL['light']); L.update(id='v',bgcss='radial-gradient(130% 55% at 50% -5%, #FFFFFF 0%, #F6F1E8 55%, #EEE8DD 100%)',ink='#1A1715',sub='#6B655E',
 numgrad='linear-gradient(180deg, #3D3833 0%, #14110F 70%)',tick='rgba(26,23,21,0.30)',tickM='rgba(26,23,21,0.72)',
 well='linear-gradient(180deg, #DED6C9 0%, #EAE3D8 100%)',welledge='rgba(223,215,203,0.97)',knobink='#1A1715',
 acc='#E63B1C',accglow='0 0 6px rgba(230,59,28,0.3)',ring='#E63B1C',
 cta='linear-gradient(180deg, #3A3531 0%, #151210 100%)',oncta='#FBF7F0')
def up(c): return f'<svg aria-hidden="true" width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"><path d="M12 20V5M5.5 11.5L12 5l6.5 6.5"></path></svg>'
def chips4(p,now=True,pr=False):
    def done(v,star=False):
        lead=f'<span style="display: flex; align-items: center; gap: 5px; font-size: 12px; font-weight: 700; letter-spacing: 0.04em; color: {p["acc"]}">PR</span>' if star else check(p["sub"])
        return f'<div style="display: flex; align-items: center; gap: 8px; height: 38px; padding: 0 14px 0 12px; border-radius: 19px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; font-size: 15px; font-weight: 600; font-variant-numeric: tabular-nums; white-space: nowrap">{lead}<span>{v}</span></div>'
    cur=f'<div style="display: flex; align-items: center; height: 38px; padding: 0 16px; border-radius: 19px; box-shadow: inset 0 0 0 1.5px {p["ring"]}; font-size: 15px; font-weight: 600; color: {p["ink"]}; white-space: nowrap">Set 3</div>' if now else f'<div style="display: flex; align-items: center; height: 38px; padding: 0 16px; border-radius: 19px; background: {p["well"]}; box-shadow: {p["wellsh"]}; font-size: 15px; font-weight: 500; color: {p["sub"]}; white-space: nowrap">Set 3</div>'
    return f'<div aria-label="Sets" style="position: relative; display: flex; gap: 8px; padding: 0 24px; margin-top: 18px">{done("95 × 8")}{done("95 × 8",pr)}{cur}</div>'
def title4(p): return f'<h1 style="position: relative; margin: 18px 0 0; padding: 0 24px; font-family: {DISP}; font-size: 44px; line-height: 1; font-weight: 700; letter-spacing: -0.035em">Squat</h1>'
def reps4(p):
    r=reps(p)
    return r.replace(f'color: {p["ink"]}; padding: 0">8</button>',f'color: {p["knobink"]}; padding: 0">8</button>').replace('font-size: 26px; font-weight: 600','font-size: 27px; font-weight: 700')
def log4(p,name):
    pl=plates().replace('id="p','id="'+p['id']+'p').replace('url(#p','url(#'+p['id']+'p')
    if p['id']=='v': pl=pl.replace('drop-shadow(0 8px 14px rgba(0,0,0,0.55))','drop-shadow(0 8px 12px rgba(60,40,10,0.28))').replace('#F4F2EF','#4A4541').replace('#A9A6A2','#1F1C1A')
    inner=f"""
{header(p,'24:18')}
{tabs(p)}
{title4(p)}
{chips4(p)}
<section aria-label="Weight" style="position: relative; margin-top: 40px; display: flex; flex-direction: column">
<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 24px">
<div style="display: flex; flex-direction: column; gap: 10px">
<div style="display: flex; align-items: baseline; gap: 8px">
<button aria-label="95 kilograms. Tap to type" style="border: 0; padding: 0 4px 0 0; margin-left: -4px; font-family: {DISP}; font-size: 124px; line-height: 0.82; font-weight: 700; letter-spacing: -0.05em; background: {p['numgrad']}; -webkit-background-clip: text; background-clip: text; color: transparent">95</button>
<span style="font-size: 18px; font-weight: 600; color: {p['sub']}">kg</span>
</div>
<span style="display: flex; align-items: center; gap: 6px; font-size: 14px; font-weight: 600; color: {p['ink']}">{up(p['acc'])}2.5 kg <span style="font-weight: 500; color: {p['sub']}">more than last time</span></span>
</div>
<div style="display: flex; flex-direction: column; align-items: center; gap: 4px; margin-right: -8px">{pl}<span style="font-size: 12px; font-weight: 500; color: {p['sub']}; font-variant-numeric: tabular-nums">25 + 10 + 2.5 per side</span></div>
</div>
{ruler(p).replace('margin: 18px 16px 0','margin: 22px 16px 0')}
</section>
<section aria-label="Reps" style="position: relative; margin-top: 18px; display: flex; flex-direction: column">
<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 24px; height: 36px"><span style="font-size: 12px; font-weight: 600; letter-spacing: 0.08em; color: {p['sub']}">REPS</span><span style="display: flex"><button style="height: 44px; padding: 0 0 0 16px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p['sub']}">Note</button><button style="height: 44px; padding: 0 0 0 16px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p['sub']}">RPE</button></span></div>
{reps4(p).replace('margin: 10px 16px 0','margin: 0 16px 0')}
</section>
<div style="position: relative; margin-top: auto; padding: 0 16px; display: flex; flex-direction: column">{cta(p,'Log set 3').replace('font-size: 19px; font-weight: 600','font-size: 20px; font-weight: 700')}</div>"""
    return page(name,root(p,inner))
def rest4(p,name):
    n=44; Wd=326; lit=[]; dim=[]
    for i in range(n):
        x=i*(Wd-2)/(n-1)
        if i < round(n*72/90): lit.append(f'<rect x="{x:.1f}" y="0" width="2.5" height="28" rx="1.25" fill="{p["acc"]}"></rect>')
        else: dim.append(f'<rect x="{x:.1f}" y="8" width="2.5" height="12" rx="1.25" fill="{p["tick"]}"></rect>')
    tape=f'<svg role="img" aria-label="1 minute 12 seconds left of 1:30" width="{Wd}" height="28" viewBox="0 0 {Wd} 28" style="display: block; overflow: visible"><g style="filter: {p["tapeglow"]}">{"".join(lit)}</g>{"".join(dim)}</svg>'
    def b(t): return f'<button style="flex: 1 1 0; height: 50px; border: 0; border-radius: 25px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; font-family: inherit; font-size: 16px; font-weight: 600; color: {p["ink"]}">{t}</button>'
    inner=f"""
{header(p,'24:36')}
{tabs(p)}
{title4(p)}
{chips4(p,False,True)}
<p style="position: relative; margin: 16px 24px 0; display: flex; align-items: center; gap: 8px; font-size: 15px; font-weight: 600; color: {p['ink']}">{up(p['acc'])}New best <span style="font-weight: 500; color: {p['sub']}">95 × 8 beats 92.5 × 8</span></p>
<section aria-label="Rest timer" style="position: relative; margin-top: 40px; display: flex; flex-direction: column">
<div style="display: flex; align-items: baseline; justify-content: space-between; padding: 0 24px">
<span style="font-family: {DISP}; font-size: 148px; line-height: 0.82; font-weight: 700; letter-spacing: -0.05em; margin-left: -6px; padding: 0 6px; background: {p['numgrad']}; -webkit-background-clip: text; background-clip: text; color: transparent">1:12</span>
<span style="display: flex; flex-direction: column; align-items: flex-end; gap: 4px"><span style="font-size: 12px; font-weight: 700; letter-spacing: 0.08em; color: {p['acc']}">REST</span><span style="font-size: 14px; font-weight: 500; color: {p['sub']}">of 1:30</span></span>
</div>
<div style="margin: 26px 16px 0; padding: 18px 16px; border-radius: 24px; background: {p['well']}; box-shadow: {p['wellsh']}">{tape}</div>
<div style="display: flex; gap: 8px; margin-top: 16px; padding: 0 16px">{b('−15 s')}{b('Pause')}{b('+15 s')}</div>
</section>
<div style="position: relative; margin-top: auto; padding: 0 16px; display: flex; flex-direction: column; gap: 10px">
<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 8px; height: 44px">
<span style="font-size: 14px; color: {p['sub']}">Up next <span style="color: {p['ink']}; font-weight: 600; margin-left: 4px">Set 3 · 95 × 8</span></span>
<button style="height: 44px; padding: 0 0 0 10px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p['sub']}">Edit set 2</button>
</div>
{cta(p,'Skip rest',False).replace('font-size: 19px; font-weight: 600','font-size: 20px; font-weight: 700')}
</div>"""
    return page(name,root(p,inner))
open('out/WarmLog.dc.html','w').write(log4(W,'Dial Warm: logging a set'))
open('out/WarmRest.dc.html','w').write(rest4(W,'Dial Warm: rest'))
open('out/WarmLogLight.dc.html','w').write(log4(L,'Dial Warm light: logging a set'))
