import sys
FONT_LINK='<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Funnel+Display:wght@400;500;600;700&amp;family=Funnel+Sans:wght@400;500;600&amp;display=swap">'
DISP="'Funnel Display', -apple-system, system-ui, sans-serif"
TEXT="'Funnel Sans', -apple-system, system-ui, sans-serif"
PAL={
 'dark':dict(id='d',bgcss='radial-gradient(130% 55% at 50% -5%, #22252B 0%, #111215 55%, #0B0C0E 100%)',ink='#F4F3EF',sub='#9A9CA3',
  numgrad='linear-gradient(180deg, #FFFFFF 25%, #A9AAA6 100%)',
  tick='rgba(244,243,239,0.30)',tickM='rgba(244,243,239,0.70)',
  well='linear-gradient(180deg, #060607 0%, #101114 100%)',wellsh='inset 0 2px 8px rgba(0,0,0,0.85), inset 0 0 0 1px rgba(255,255,255,0.035), 0 1px 0 rgba(255,255,255,0.07)',welledge='rgba(7,7,8,0.96)',
  raised='linear-gradient(180deg, #24272C 0%, #191B1F 100%)',raisedsh='inset 0 1px 0 rgba(255,255,255,0.09), 0 1px 2px rgba(0,0,0,0.5), 0 6px 16px rgba(0,0,0,0.25)',
  knob='linear-gradient(180deg, #3B3F46 0%, #23262B 100%)',knobsh='inset 0 1px 0 rgba(255,255,255,0.18), 0 2px 4px rgba(0,0,0,0.6), 0 8px 18px rgba(0,0,0,0.5)',
  acc='#D6F34A',accglow='0 0 10px rgba(214,243,74,0.75), 0 0 2px rgba(214,243,74,0.9)',tapeglow='drop-shadow(0 0 5px rgba(214,243,74,0.55))',
  cta='linear-gradient(180deg, #E6FA78 0%, #CBE83C 100%)',ctash='inset 0 1px 0 rgba(255,255,255,0.6), inset 0 -2px 0 rgba(60,80,0,0.14), 0 12px 32px rgba(214,243,74,0.20), 0 2px 6px rgba(0,0,0,0.5)',oncta='#12140A',
  ring='rgba(214,243,74,0.9)',grain=0.10,blend='overlay'),
 'light':dict(id='l',bgcss='radial-gradient(130% 55% at 50% -5%, #FFFFFF 0%, #F4F2ED 55%, #ECEAE4 100%)',ink='#141517',sub='#63656B',
  numgrad='linear-gradient(180deg, #3A3C41 0%, #0E0F11 70%)',
  tick='rgba(20,21,23,0.30)',tickM='rgba(20,21,23,0.70)',
  well='linear-gradient(180deg, #DDDAD3 0%, #E9E7E1 100%)',wellsh='inset 0 2px 6px rgba(40,35,20,0.22), inset 0 0 0 1px rgba(40,35,20,0.05), 0 1px 0 rgba(255,255,255,0.9)',welledge='rgba(222,219,212,0.97)',
  raised='linear-gradient(180deg, #FFFFFF 0%, #F8F7F4 100%)',raisedsh='inset 0 1px 0 rgba(255,255,255,1), 0 0 0 1px rgba(40,35,20,0.05), 0 1px 2px rgba(40,35,20,0.08), 0 6px 16px rgba(40,35,20,0.06)',
  knob='linear-gradient(180deg, #FFFFFF 0%, #F3F2EE 100%)',knobsh='inset 0 1px 0 rgba(255,255,255,1), 0 0 0 1px rgba(40,35,20,0.06), 0 2px 4px rgba(40,35,20,0.14), 0 8px 18px rgba(40,35,20,0.14)',
  acc='#E0470B',accglow='0 0 8px rgba(224,71,11,0.35)',tapeglow='none',
  cta='linear-gradient(180deg, #34373C 0%, #111214 100%)',ctash='inset 0 1px 0 rgba(255,255,255,0.22), 0 12px 28px rgba(20,21,23,0.22), 0 2px 5px rgba(20,21,23,0.3)',oncta='#F6F5F1',
  ring='rgba(224,71,11,0.9)',grain=0.05,blend='multiply'),
}
def page(title,body):
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
{FONT_LINK}
<style>
body{{margin:0}}
button{{cursor:pointer}}
</style>
</helmet>
{body}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":390,"height":844}}}}'>
class Component extends DCLogic {{
renderVals() {{
return {{}};
}}
}}
</script>
</body>
</html>
'''
def check(c,s=12,w=2.4):
    return f'<svg aria-hidden="true" width="{s}" height="{s}" viewBox="0 0 24 24" fill="none" stroke="{c}" stroke-width="{w}" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"></path></svg>'
def grain(p):
    i=p['id']
    return f'<svg aria-hidden="true" width="390" height="844" style="position: absolute; left: 0; top: 0; opacity: {p["grain"]}; mix-blend-mode: {p["blend"]}; pointer-events: none"><filter id="gr{i}"><feTurbulence type="fractalNoise" baseFrequency="0.85" numOctaves="2" stitchTiles="stitch"></feTurbulence><feColorMatrix type="saturate" values="0"></feColorMatrix></filter><rect width="390" height="844" filter="url(#gr{i})"></rect></svg>'
def root(p,inner):
    return f'<div style="position: relative; width: 390px; height: 844px; box-sizing: border-box; overflow: hidden; background: {p["bgcss"]}; font-family: {TEXT}; color: {p["ink"]}; padding: 56px 0 26px; display: flex; flex-direction: column">{grain(p)}{inner}</div>'
def header(p,time):
    return f"""<header style="position: relative; display: flex; align-items: center; justify-content: space-between; padding: 0 24px; height: 44px">
<div style="display: flex; align-items: baseline; gap: 10px"><span style="font-family: {DISP}; font-size: 17px; font-weight: 600; letter-spacing: -0.01em">Leg day</span><span style="font-size: 14px; font-weight: 500; color: {p['sub']}; font-variant-numeric: tabular-nums">{time}</span></div>
<button style="height: 34px; padding: 0 16px; border: 0; border-radius: 17px; background: {p['raised']}; box-shadow: {p['raisedsh']}; font-family: inherit; font-size: 14px; font-weight: 600; color: {p['ink']}">Finish</button>
</header>"""
def tabs(p):
    def t(name,on):
        if on: return f'<button style="flex: none; height: 44px; padding: 0; border: 0; background: none; font-family: inherit; font-size: 15px; font-weight: 600; color: {p["ink"]}; display: flex; align-items: center; gap: 8px; white-space: nowrap"><span aria-hidden="true" style="width: 6px; height: 6px; border-radius: 3px; background: {p["acc"]}; box-shadow: {p["accglow"]}"></span>{name}</button>'
        return f'<button style="flex: none; height: 44px; padding: 0; border: 0; background: none; font-family: inherit; font-size: 15px; font-weight: 500; color: {p["sub"]}; white-space: nowrap">{name}</button>'
    return f"""<nav aria-label="Exercises" style="position: relative; display: flex; align-items: center; gap: 22px; padding: 0 24px; margin-top: 6px; overflow: hidden">{t('Squat',1)}{t('Romanian deadlift',0)}{t('Calf raise',0)}<button aria-label="Add exercise" style="flex: none; width: 44px; height: 44px; margin-left: -12px; border: 0; background: none; color: {p['sub']}; padding: 0; display: flex; align-items: center; justify-content: center"><svg aria-hidden="true" width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 5v14M5 12h14"></path></svg></button></nav>"""
def title(p):
    return f'<h1 style="position: relative; margin: 20px 0 0; padding: 0 24px; font-family: {DISP}; font-size: 40px; line-height: 1; font-weight: 600; letter-spacing: -0.03em">Squat</h1>'
def chips(p,now=True):
    def done(v):
        return f'<div style="display: flex; align-items: center; gap: 8px; height: 36px; padding: 0 14px 0 12px; border-radius: 18px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; font-size: 14px; font-weight: 500; font-variant-numeric: tabular-nums; white-space: nowrap">{check(p["sub"])}<span>{v}</span></div>'
    cur=f'<div style="display: flex; align-items: center; gap: 8px; height: 36px; padding: 0 14px; border-radius: 18px; box-shadow: inset 0 0 0 1.5px {p["ring"]}; font-size: 14px; font-weight: 600; color: {p["ink"]}; white-space: nowrap">Set 3</div>' if now else f'<div style="display: flex; align-items: center; height: 36px; padding: 0 14px; border-radius: 18px; background: {p["well"]}; box-shadow: {p["wellsh"]}; font-size: 14px; font-weight: 500; color: {p["sub"]}; white-space: nowrap">Set 3</div>'
    return f'<div aria-label="Sets" style="position: relative; display: flex; gap: 8px; padding: 0 24px; margin-top: 18px">{done("95 × 8")}{done("95 × 8")}{cur}</div>'
def ruler(p):
    W=358;cx=179;step=13
    out=[]
    for k in range(-15,16):
        x=cx+k*step; v=95+2.5*k
        major=(v%5==0)
        h=26 if major else 14
        col=p['tickM'] if major else p['tick']
        if k!=0: out.append(f'<rect x="{x-0.75}" y="14" width="1.5" height="{h}" rx="0.75" fill="{col}"></rect>')
        if v%10==0 and abs(k)<=11:
            out.append(f'<text x="{x}" y="64" text-anchor="middle" font-size="12" font-weight="500" fill="{p["sub"]}" style="font-family: {TEXT}">{int(v)}</text>')
    out.append(f'<circle cx="{cx-step}" cy="50" r="2.5" fill="none" stroke="{p["sub"]}" stroke-width="1.5"></circle>')
    svg=f'<svg role="img" aria-label="Weight dial, 95 kilograms. Drag to change" width="{W}" height="80" viewBox="0 0 {W} 80" style="display: block">{"".join(out)}</svg>'
    shade=f'<span aria-hidden="true" style="position: absolute; inset: 0; border-radius: 24px; background: linear-gradient(90deg, {p["welledge"]} 0%, transparent 30%, transparent 70%, {p["welledge"]} 100%); pointer-events: none"></span>'
    needle=f'<span aria-hidden="true" style="position: absolute; left: 178px; top: 8px; width: 2px; height: 40px; border-radius: 1px; background: {p["acc"]}; box-shadow: {p["accglow"]}"></span>'
    notch=f'<svg aria-hidden="true" width="12" height="7" viewBox="0 0 12 7" style="position: absolute; left: 173px; top: -1px"><path d="M0 0h12L6 7z" fill="{p["acc"]}"></path></svg>'
    return f'<div style="position: relative; height: 80px; margin: 18px 16px 0; border-radius: 24px; background: {p["well"]}; box-shadow: {p["wellsh"]}; overflow: hidden">{svg}{shade}{needle}{notch}</div>'
def reps(p):
    items=[]
    for n in range(4,13):
        if n==8:
            items.append(f'<button aria-label="8 reps, selected" style="flex: none; width: 52px; height: 52px; border-radius: 26px; border: 0; background: {p["knob"]}; box-shadow: {p["knobsh"]}; font-family: {DISP}; font-size: 26px; font-weight: 600; color: {p["ink"]}; padding: 0">8</button>')
        else:
            d=abs(n-8); op={1:0.8,2:0.55,3:0.32,4:0.14}[d]
            items.append(f'<button aria-label="{n} reps" style="flex: none; width: 36px; height: 52px; border: 0; background: none; font-family: {DISP}; font-size: 19px; font-weight: 500; color: {p["ink"]}; opacity: {op}; padding: 0">{n}</button>')
    return f'<div style="display: flex; align-items: center; justify-content: center; gap: 2px; height: 64px; margin: 10px 16px 0; align-self: stretch; border-radius: 32px; background: {p["well"]}; box-shadow: {p["wellsh"]}; overflow: hidden">{"".join(items)}</div>'
def cta(p,label,primary=True):
    if primary: return f'<button style="height: 62px; border: 0; border-radius: 31px; background: {p["cta"]}; box-shadow: {p["ctash"]}; color: {p["oncta"]}; font-family: {DISP}; font-size: 19px; font-weight: 600; letter-spacing: -0.01em">{label}</button>'
    return f'<button style="height: 62px; border: 0; border-radius: 31px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; color: {p["ink"]}; font-family: {DISP}; font-size: 19px; font-weight: 600; letter-spacing: -0.01em">{label}</button>'
def log(p,name):
    inner=f"""
{header(p,'24:18')}
{tabs(p)}
{title(p)}
{chips(p)}
<section aria-label="Weight" style="position: relative; margin-top: 44px; display: flex; flex-direction: column">
<div style="display: flex; align-items: baseline; justify-content: center; gap: 8px; padding-left: 30px">
<button aria-label="95 kilograms. Tap to type" style="border: 0; padding: 0 4px; font-family: {DISP}; font-size: 112px; line-height: 0.9; font-weight: 600; letter-spacing: -0.04em; background: {p['numgrad']}; -webkit-background-clip: text; background-clip: text; color: transparent">95</button>
<span style="font-size: 17px; font-weight: 500; color: {p['sub']}; width: 22px">kg</span>
</div>
{ruler(p)}
</section>
<section aria-label="Reps" style="position: relative; margin-top: 26px; display: flex; flex-direction: column; align-items: center">
<span style="font-size: 12px; font-weight: 600; letter-spacing: 0.08em; color: {p['sub']}">REPS</span>
{reps(p)}
</section>
<div style="position: relative; margin-top: auto; padding: 0 16px; display: flex; flex-direction: column; gap: 12px">
<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 8px">
<span style="display: flex; align-items: center; gap: 8px; font-size: 14px; color: {p['sub']}; font-variant-numeric: tabular-nums"><svg aria-hidden="true" width="9" height="9" viewBox="0 0 9 9"><circle cx="4.5" cy="4.5" r="3.25" fill="none" stroke="{p['sub']}" stroke-width="1.5"></circle></svg>Last time <span style="color: {p['ink']}; font-weight: 500">92.5 × 8</span></span>
<span style="display: flex; gap: 4px"><button style="height: 44px; padding: 0 10px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p['sub']}">Note</button><button style="height: 44px; padding: 0 0 0 10px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p['sub']}">RPE</button></span>
</div>
{cta(p,'Log set')}
</div>"""
    return page(name,root(p,inner))
def rest(p,name):
    n=44; W=326; lit=[]; dim=[]
    for i in range(n):
        x=i*(W-2)/(n-1)
        if i < round(n*72/90): lit.append(f'<rect x="{x:.1f}" y="0" width="2" height="28" rx="1" fill="{p["acc"]}"></rect>')
        else: dim.append(f'<rect x="{x:.1f}" y="8" width="2" height="12" rx="1" fill="{p["tick"]}"></rect>')
    tape=f'<svg role="img" aria-label="1 minute 12 seconds left of 1:30" width="{W}" height="28" viewBox="0 0 {W} 28" style="display: block; overflow: visible"><g style="filter: {p["tapeglow"]}">{"".join(lit)}</g>{"".join(dim)}</svg>'
    def b(t): return f'<button style="flex: 1 1 0; height: 48px; border: 0; border-radius: 24px; background: {p["raised"]}; box-shadow: {p["raisedsh"]}; font-family: inherit; font-size: 15px; font-weight: 600; color: {p["ink"]}">{t}</button>'
    inner=f"""
{header(p,'24:36')}
{tabs(p)}
{title(p)}
{chips(p,False)}
<section aria-label="Rest timer" style="position: relative; margin-top: 56px; display: flex; flex-direction: column">
<span style="padding: 0 24px; font-size: 12px; font-weight: 600; letter-spacing: 0.08em; color: {p['acc']}">REST</span>
<div style="display: flex; align-items: baseline; justify-content: space-between; margin-top: 6px; padding: 0 24px">
<span style="font-family: {DISP}; font-size: 128px; line-height: 0.9; font-weight: 600; letter-spacing: -0.04em; margin-left: -4px; padding-right: 4px; background: {p['numgrad']}; -webkit-background-clip: text; background-clip: text; color: transparent">1:12</span>
<span style="font-size: 15px; font-weight: 500; color: {p['sub']}">of 1:30</span>
</div>
<div style="margin: 24px 16px 0; padding: 18px 16px; border-radius: 24px; background: {p['well']}; box-shadow: {p['wellsh']}">{tape}</div>
<div style="display: flex; gap: 8px; margin-top: 20px; padding: 0 16px">{b('−15 s')}{b('Pause')}{b('+15 s')}</div>
</section>
<div style="position: relative; margin-top: auto; padding: 0 16px; display: flex; flex-direction: column; gap: 12px">
<div style="display: flex; align-items: center; justify-content: space-between; padding: 0 8px; height: 44px">
<span style="font-size: 14px; color: {p['sub']}">Up next <span style="color: {p['ink']}; font-weight: 500; margin-left: 4px">Set 3 · 95 × 8</span></span>
<button style="height: 44px; padding: 0 0 0 10px; border: 0; background: none; font-family: inherit; font-size: 14px; font-weight: 500; color: {p['sub']}">Edit set 2</button>
</div>
{cta(p,'Skip rest',False)}
</div>"""
    return page(name,root(p,inner))
import os
os.makedirs('out',exist_ok=True)
open('out/DialLog.dc.html','w').write(log(PAL['dark'],'Dial: logging a set'))
open('out/DialRest.dc.html','w').write(rest(PAL['dark'],'Dial: rest'))
open('out/DialLogLight.dc.html','w').write(log(PAL['light'],'Dial light: logging a set'))
open('out/DialRestLight.dc.html','w').write(rest(PAL['light'],'Dial light: rest'))
