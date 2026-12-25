const $=q=>document.querySelector(q), groups={F:'表单与历史边界',G:'图表与指标',R:'训练中的边界状态',T:'首页与模板',W:'训练与纠错',M:'训练管理',E:'结束与总结',A:'选择与创建',L:'六种记录',H:'历史与编辑',P:'进步',S:'设置与数据'}
const button=(s,c='')=>'<button class="'+c+'" '+(c.includes('off')?'disabled':'')+'>'+s+'</button>'
const action=(s,c='')=>button(s,'action '+c), plain=s=>button(s,'plain')
const d=(c,s='')=>'<div class="'+c+'">'+s+'</div>', hint=s=>'<small>'+s+'</small>', h=s=>'<h2>'+s+'</h2>', title=s=>'<h1>'+s+'</h1>', p=s=>'<p>'+s+'</p>'
const row=(name,detail='',v='›',c='')=>button('<span>'+name+(detail?hint(detail):'')+'</span><span>'+v+'</span>','row '+c)
const rows=opts=>opts.map(x=>Array.isArray(x)?row(...x):row(x)).join('')
const pair=(x,y)=>d('pair',x+y), field=(name,val,c='')=>button(hint(name)+val,'field '+c)
const nav=(left,mid,right)=>'<nav>'+button(left)+'<b>'+mid+'</b>'+button(right)+'</nav>'
const seg=(list,on=0)=>d('seg',list.split('|').map((x,i)=>button(x,i===on?'on':'')).join(''))
const svg=(path)=>'<svg viewBox="0 0 24 24" stroke="currentColor" stroke-width="2" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="'+path+'"/></svg>'
const tabs=n=>d('tabs',['Train','History','Progress'].map((s,i)=>button(svg(['M3 9v6m3-9v12m12-12v12m3-9v6M6 12h12','M4 6h16v15H4zM8 3v5m8-5v5M4 11h16M8 15h2m4 0h2','M3 18l6-7 4 3 8-10m-6 0h6v6'][i])+s,i===n?'on':'')).join(''))
const statusBar=d('status','9:41<svg viewBox="0 0 69 16" fill="currentColor"><path d="M1 13h3V9H1zm5 0h3V6H6zm5 0h3V3h-3zm5 0h3V1h-3zM24 6q7-7 14 0l-2 2q-5-5-10 0zm4 4q3-3 6 0l-3 3z"/><rect x="42" y="3" width="22" height="10" rx="3"/><rect x="66" y="6" width="2" height="4" rx="1"/></svg>')
const page=(body,top='',bottom='')=>statusBar+top+d('scroll',body)+bottom
const foot=x=>d('bottom',x), sheet=(base,content)=>base+d('shade',d('sheet',content))
const dialog=(base,name,desc,yes,no='Cancel',danger=true)=>sheet(base,h(name)+p(desc)+action(yes,danger?'destructive':'')+plain(no))
const add=(id,label,html)=>{screens[id]={label,html}}
const pad=(dot=true)=>d('pad',[1,2,3,4,5,6,7,8,9,dot?'.':'',0,'⌫'].map(x=>button(x)).join(''))
const set=(value,last,state='',number='')=>d('set '+state,(number?'<b class="index">'+number+'</b>':button('<i>'+(state==='done'?'✓':'')+'</i>'))+button(value,'value')+hint(last))
const exercise=name=>pair(h('<span class="lift">'+svg('M3 9v6m3-9v12m12-12v12m3-9v6M6 12h12')+'</span>'+name),button('•••'))+d('end',hint('Last time'))
const screens={}
function build(compact){
const templateRow=(name,info)=>d('split',button(name+hint(info),'info')+button('▶'))
const templates=templateRow('Upper Body','2 exercises')+templateRow('Lower Body','5 exercises')+templateRow('Full Body','8 exercises')
const home=(empty=false,live=false)=>page(pair(d('art logo'),button('⚙ Settings'))+d('art hero')+action(live?'Resume · Upper Body':'▶　Start empty workout')+pair(h('Templates'),button('＋ New'))+(empty?p('Save a routine to repeat it next time.')+plain('Create template'):templates),'',tabs(0))
add('T01','Train',home())
add('T02','First launch',home(true))
add('T03','Workout in progress',home(false,true))
const routine=rows([['Bench Press','Barbell · Chest','3 sets'],['Barbell Row','Barbell · Back','2 sets']])
add('T04','Preview',page(title('Upper Body')+hint('2 exercises · 5 planned sets')+h('Exercises')+routine,nav('‹ Train','','Edit'),foot(action('Start workout'))))
const edit=page(title('Edit template')+field('Template name','Upper Body')+pair(h('Exercises'),button('Reorder'))+routine+plain('＋ Add exercises')+button('Delete template…','danger'),nav('Cancel','','Save'))
add('T05','Edit routine',edit)
add('T06','New routine',page(title('New template')+field('Template name','Untitled','focus')+h('Exercises')+p('Add at least one exercise to start.')+plain('＋ Add exercises'),nav('Cancel','',''),foot(action('Save template','off'))))
add('T07','Planned sets',sheet(edit,h('Bench Press')+pair(button('−'),'<b>3 sets</b>'+button('＋'))+action('Done')+plain('Remove exercise')))
add('T08','Delete routine',dialog(edit,'Delete Upper Body?','Your workout history and current session will stay.','Delete template'))
add('T09','Leave editor',dialog(edit,'Discard changes?','The saved version of Upper Body will stay unchanged.','Discard changes','Keep editing'))
add('T10','Reorder routine',sheet(edit,nav('Cancel','Order','Done')+rows([['Barbell Row','','≡'],['Bench Press','','≡']])))
add('T11','Up next',page(pair(d('art logo'),button('⚙ Settings'))+d('art hero')+templateRow('Upper Body','Up next · 2 exercises')+plain('Start empty workout')+pair(h('Templates'),button('＋ New'))+templateRow('Lower Body','5 exercises')+templateRow('Full Body','8 exercises'),'',tabs(0)))
add('T12','Empty saved routine',page(title('Upper Body')+p('No exercises yet.')+plain('Edit template'),nav('‹ Train','',''),foot(action('Start workout','off'))))
const liveNav=nav('⌄','24:10','Finish'), rest=foot(d('bar',button(hint('Rest')+'<b>01:18</b>','timer')+button('+30 s')+button('Skip')))
const head=pair(title('Upper Body'),button('•••'))
function workout(n=3,reps=6){
const bench=exercise('Bench Press')+[1,2,3].map(i=>set('135 lb × '+(i===3?reps:5),'135 × 5',i<=n?'done':i===n+1?'current':'')).join('')+button('＋ Add set')
const back=exercise('Barbell Row')+[4,5].map(i=>set('95 lb × 8','95 × 8',i<=n?'done':i===n+1?'current':'')).join('')+button('＋ Add set')
return page(head+bench+back+plain('＋ Add exercises'),liveNav,n?rest:'')
}
const live=workout(),four=workout(4),zero=workout(0,5)
add('W01','Empty workout',page(pair(title('Morning workout'),button('•••'))+p('Choose your first exercise to start logging sets.')+action('＋ Add exercises'),nav('⌄','00:00','Finish')))
add('W02','Ready to log',zero)
add('W03','Rest · before correction',live)
const editor=(base,name,fields,note,invalid=false,extra='',dot=true)=>sheet(base,'<nav>'+button('Cancel')+'<b>Edit set</b>'+button('Save',invalid?'off':'')+'</nav>'+hint(name)+d('fields',fields)+(invalid?'<p class="error">'+note+'</p>':p(note))+extra+pad(dot))
for(const [id,v] of [['W04',0],['W05',5]])add(id,v?'Valid draft':'Invalid draft',editor(live.replace('24:10',v?'24:17':'24:14').replace('01:18',v?'01:11':'01:14'),'Bench Press · Set 3 of 3',field('Weight (lb)','135')+field('Reps',v,'focus '+(v?'':'error')),v?'Last time · 135 lb × 5':'Enter at least 1 rep.',!v,'',false))
add('W06','After correction',workout(3,5).replace('24:10','24:19').replace('01:18','01:09'))
const plates='<svg viewBox="0 0 320 76" width="100%"><rect x="8" y="34" width="304" height="8" rx="4" fill="var(--mute)"/><path stroke="var(--blue)" stroke-width="17" stroke-linecap="round" d="M60 11v54m200-54v54"/><text x="160" y="23" fill="var(--ink)" font-size="15" text-anchor="middle">45 lb bar</text></svg>'
for(const [id,v] of [['W07',135],['W08',136],['W09',35]])add(id,'Barbell · '+v+' lb',editor(zero,'Bench Press · Set 1 of 3',field('Weight (lb)',v,'focus')+field('Reps',5),v===135?'45 lb per side':v<45?'Below the 45 lb bar.':'No exact plate match.',false,v===135?plates:''))
add('W10','Blank field',editor(zero,'Bench Press · Set 1 of 3',field('Weight (lb)','—','focus')+field('Reps',5),'Enter a weight to save.',true))
add('W11','Rest finished',live.replace(rest,''))
add('W12','Rest controls',sheet(live,nav('','Rest','Done')+d('kpi','01:18')+pair(button('−15 s'),button('Pause')+button('+15 s'))+plain('Reset to 1:30')+action('Skip rest')))
add('M01','Session menu',sheet(live,h('Upper Body')+rows(['Rename workout','Reorder exercises',['Discard workout…','','','danger']])+plain('Cancel')))
add('M02','Rename',sheet(live,nav('Cancel','Rename','Save')+field('Workout name','Upper Body','focus')))
add('M03','Exercise menu',sheet(live,h('Bench Press')+rows(['Add set','Exercise note','Manage sets',['Remove exercise…','','','danger']])+plain('Cancel')))
add('M04','Exercise note',sheet(live,nav('Cancel','Note','Save')+field('Bench Press','Pause at the bottom.','focus')+hint('Saved with this workout.')))
add('M05','Set actions',sheet(live,h('Barbell Row · Set 1')+rows(['Edit values','RPE','Skip set',['Delete set…','','','danger']])+plain('Cancel')))
add('M06','Effort',sheet(live,h('Rate of perceived exertion')+hint('Barbell Row · Set 1')+Array.from({length:9},(_,i)=>row('RPE '+(10-i/2),'',i===4?'✓':'')).join('')+plain('Clear RPE')))
add('M07','Reorder exercises',sheet(live,nav('Cancel','Order','Done')+rows([['Barbell Row','Up next','≡'],['Bench Press','3 logged','≡']])))
add('M08','Remove exercise',dialog(live,'Remove Bench Press?','This removes 3 logged sets and the note from this workout.','Remove exercise'))
add('M09','Undo removal',page(head+exercise('Barbell Row')+set('95 lb × 8','95 × 8','current')+set('95 lb × 8','95 × 8')+button('＋ Add set')+plain('＋ Add exercises'),liveNav,foot(d('bar','Bench Press removed'+button('Undo')))))
add('M10','Delete one set',dialog(live,'Delete set 3?','135 lb × 6 will be removed from Bench Press.','Delete set'))
add('M11','Manage sets',sheet(live,h('Barbell Row')+rows([['Set 1','95 lb × 8 · Up next','•••'],['Set 2','95 lb × 8','•••']])+plain('Done')))
add('M12','Skipped set',page(head+exercise('Barbell Row')+row('Set 1','Skipped','Restore')+set('95 lb × 8','95 × 8','current')+button('＋ Add set'),liveNav,rest))
add('E01','Nothing logged',dialog(zero,'No sets logged','Log a set to save this workout.','Discard workout','Keep training'))
add('E02','Finish early',sheet(four,h('Finish workout?')+d('kpi','4 of 5 sets')+p('Only the 4 logged sets will be saved. The remaining set will be left out.')+action('Save 4 sets')+plain('Keep training')+button('Discard workout…','danger')))
add('E03','Discard session',dialog(four,'Discard Upper Body?','All 4 logged sets will be lost. This cannot be undone.','Discard workout','Keep training'))
add('E04','Write failed',dialog(four,'Couldn’t save workout','Your 4 logged sets are still here. Try again or return to your workout.','Retry','Back to workout',false))
add('E05','Recover session',dialog(home(false,true),'Resume Upper Body?','4 of 5 sets logged. Continue with Barbell Row, set 2.','Resume workout','Later',false))
add('E06','Replace session',dialog(home(false,true),'Start Lower Body?','Replacing Upper Body will discard its 4 logged sets.','Discard and start','Keep Upper Body'))
add('E07','Summary',page(title('Upper Body')+hint('Tue, Dec 15　·　28 min　·　5 sets')+d('art finish')+h('Bench Press')+d('kpi','16 reps　<mark>+1</mark>')+p('135 lb · 3 sets. Last time, 15 reps at the same weight.')+row('Bench Press','135 lb × 5, 5, 6','3 sets')+row('Barbell Row','95 lb × 8, 8','2 sets'),'',foot(action('Done'))))
add('E08','No comparison',page(title('Upper Body')+hint('Tue, Dec 15　·　24 min　·　4 sets')+d('art finish')+h('Logged exercises')+row('Bench Press','135 lb × 5, 5, 6','3 sets')+row('Barbell Row','95 lb × 8','1 set'),'',foot(action('Done'))))
add('E09','All logged',dialog(workout(5),'All 5 sets logged','Save Upper Body to your history.','Save 5 sets','Keep training',false))
add('E10','Saving',sheet(four,h('Finishing Upper Body')+action('Saving 4 sets…','off')))

add('E11','Rest paused',sheet(live,nav('','Rest paused','Done')+d('kpi','01:18')+pair(button('−15 s'),button('Resume')+button('+15 s'))+plain('Reset to 1:30')+action('Skip rest')))
add('E12','Recovery failed',dialog(statusBar,'Can’t open workouts','Your local file has been kept. Retry before making changes.','Retry','View recovery options',false))
const search=term=>field('Search exercises',term||'Name or equipment')
const pickerTop=nav('Cancel','Exercises',''),filters=pair(button('Chest ⌄'),button('Barbell ⌄'))
const pick=page(search('Bench')+filters+button('Clear filters')+h('Results')+rows([['Bench Press','Barbell · Chest','✓ 1'],['Incline Bench Press','Barbell · Chest','＋'],['Close-Grip Bench Press','Barbell · Chest','＋']])+plain('Create exercise'),pickerTop,foot(action('Add 1 exercise')))
add('A01','Recent',page(search('')+pair(button('Body part ⌄'),button('Equipment ⌄'))+pair(h('Recent'),button('By workout ›'))+rows([['Bench Press','Chest · Barbell','＋'],['Barbell Row','Back · Barbell','＋']])+h('All exercises')+rows([['Ab Wheel Rollout','Core','＋'],['Arnold Press','Shoulders · Dumbbell','＋']])+plain('Create exercise'),pickerTop,foot(action('Add exercises','off'))))
add('A02','Filtered',pick)
add('A03','No matches',page(search('Pause Press')+filters+button('Clear filters')+h('No matches')+p('Try a different search or add your own exercise.')+action('Create “Pause Press”'),pickerTop))
const create=page(title('New exercise')+field('Exercise name','Pause Press','focus')+rows([['Record as','','Weight × reps ›'],['Body part','','Chest ›'],['Equipment','','Barbell ›']])+p('This determines which values you log for each set.'),nav('‹ Back','',''),foot(action('Create exercise')))
add('A04','Custom exercise',create)
add('A05','Created & selected',page(search('Pause Press')+filters+h('Selected')+rows([['Bench Press','Barbell · Chest','✓ 1'],['Pause Press','Barbell · Chest','✓ 2']])+p('Added to your exercise library.'),pickerTop,foot(action('Add 2 exercises'))))
add('A06','Body part',sheet(pick,h('Body part')+['All','Chest','Back','Shoulders','Arms','Legs','Core','Full body','Cardio','Other'].map(x=>row(x,'',x==='Chest'?'✓':'')).join('')))
add('A07','Equipment',sheet(pick,h('Equipment')+['All','Barbell','Dumbbell','Machine','Cable','Bodyweight','Kettlebell','Smith machine','EZ bar','Trap bar','Band','Other'].map(x=>row(x,'',x==='Barbell'?'✓':'')).join('')))
const types=['Weight × reps','Reps only','Time','Distance + time','Added weight × reps','Assistance × reps']
add('A08','Log type',sheet(create,h('Record as')+types.map((x,i)=>row(x,'',i?'':'✓')).join('')))
add('A09','Duplicate name',create.replace('Pause Press','Bench Press').replace('field focus','field focus error').replace('</button><button class="row','</button><p class="error">Bench Press already exists.</p><button class="row').replace(action('Create exercise'),action('Create exercise','off')+plain('Use existing exercise')))
add('A10','Recent session',page(search('')+pair(button('Body part ⌄'),button('Equipment ⌄'))+pair(h('Upper Body'),button('Add all 2'))+hint('Tue, Dec 15 · Recent workout')+rows([['Bench Press','Chest · Barbell','＋'],['Barbell Row','Back · Barbell','＋']]),pickerTop,foot(action('Add exercises','off'))))
add('A11','Template selection',page(search('')+hint('Adding to Upper Body')+h('Selected')+rows([['Shoulder Press','Dumbbell · Shoulders','✓ 1'],['Plank','Core · Bodyweight','✓ 2']]),pickerTop,foot(action('Add 2 exercises'))))
add('A12','No recent sessions',page(search('')+pair(button('Body part ⌄'),button('Equipment ⌄'))+h('Recent')+p('Exercises from your workouts will appear here.')+h('All exercises')+rows([['Ab Wheel Rollout','Core','＋'],['Arnold Press','Shoulders · Dumbbell','＋']])+plain('Create exercise'),pickerTop,foot(action('Add exercises','off'))))
const examples=[['Bench Press','Weight (lb)','135','Reps','5','135 lb × 5'],['Push-Up','Reps','12','','','10 reps'],['Plank','Time','01:30','','','01:15'],['Run','Distance (mi)','3.1','Time','28:20','3.1 mi · 29:10'],['Weighted Dip','Added (lb)','15','Reps','8','+10 lb × 8'],['Assisted Pull-Up','Assist (lb)','30','Reps','6','35 lb assist × 6']]
examples.forEach(([name,a,b,c,e,last],i)=>add('L0'+(i+1),types[i],editor(page(head+exercise(name)+set(last,last,'current')+button('＋ Add set'),liveNav),name+' · Set 1',field(a,b,'focus')+(c?field(c,e):''),'Last time · '+last,false,'',i!==1&&i!==2)))
add('L07','Read back',page(title('Mixed session')+hint('Sun, Dec 13 · 6 sets')+rows(examples.map(([name],i)=>[name,['135 lb × 5','12 reps','01:30','3.1 mi · 28:20','+15 lb × 8','30 lb assist × 6'][i],'1 set'])),nav('‹ History','','•••')))
add('L08','Time input',editor(page(head+exercise('Run')+set('3.1 mi · 29:10','—','current'),liveNav),'Run · Set 1',field('Distance (mi)','3.1')+field('Time','28:75','focus error'),'Seconds must be 00–59.',true,'',false))
const cal=(sel)=>d('week','SMTWTFS'.split('').map(x=>hint(x)).join('')+(compact?'':'<span></span><span></span>')+Array.from({length:compact?7:31},(_,i)=>i+(compact?13:1)).map(n=>button(n+([5,9,12,13,15].includes(n)?'<i>'+(n===15?'••':'•')+'</i>':''),n===sel?'on':'')).join(''))
const month=nav('‹','December 2026','›').replace('<b>December 2026</b>',button('December 2026'))
const daily=rows([['Evening rows','36 min · 20 sets','6:15 PM ›'],['Upper Body','28 min · 5 sets','7:10 AM ›']])
const hist=(sel,active=false)=>page(title('History')+cal(sel)+(sel?pair(h(sel===15?'Tue, Dec 15':'Wed, Dec 16'),button('Show all workouts')):'')+(sel===16?p('No workouts on this day.'):sel?daily:h('December 15')+daily+h('December 13')+row('Mixed session','6 sets','4:00 PM ›')+h('December 12')+row('Upper Body','42 min · 12 sets','8:40 AM ›')),month,(active?foot(d('bar','<span>Upper Body'+hint('24:10')+'</span>'+button('Resume'))):'')+tabs(1))
add('H01','All workouts',hist(0))
add('H02','Two sessions',hist(15))
add('H03','Empty day',hist(16))
add('H04','No history',page(title('History')+d('art bag')+h('Your first workout')+p('Finish a workout to see your sets and dates here.')+plain('Go to Train'),'',tabs(1)))
add('H05','Live workout minimized',hist(15,true))
const detail=page(title('Upper Body')+hint('Tue, Dec 15 · 7:10 AM　·　28 min　·　5 sets')+h('Bench Press')+[5,5,6].map((x,i)=>set('135 lb × '+x,'135 × 5','',i+1)).join('')+h('Barbell Row')+[1,2].map(i=>set('95 lb × 8','95 × 8','',i)).join(''),nav('‹ History','','•••'))
add('H06','Session detail',detail)
add('H07','Long list · 20 sets',page(title('Evening rows')+hint('Tue, Dec 15 · 6:15 PM　·　36 min')+d('pinned',h('Incline Chest-Supported Dumbbell Row')+hint('20 sets'))+Array.from({length:20},(_,i)=>set('35 lb','8 reps','',i+1)).join(''),nav('‹ History','','•••')))
add('H08','More',sheet(detail,h('Upper Body')+rows(['Edit workout','Repeat workout','Save as template',['Delete workout…','','','danger']])+plain('Cancel')))
const historyEdit=detail.replace(nav('‹ History','','•••'),nav('Cancel','','Save')).replace(title('Upper Body'),title('Edit workout')+field('Workout name','Upper Body')).replace(h('Bench Press'),button('Edit details')+h('Bench Press')).replace(h('Barbell Row'),button('＋ Add set')+h('Barbell Row')).replace('</div></div>','</div>'+button('＋ Add set')+plain('＋ Add exercises')+'</div>')
add('H09','Edit history',historyEdit)
add('H10','Date & time',sheet(historyEdit,nav('Cancel','Details','Done')+field('Date','Dec 15, 2026')+field('Start','7:10 AM')+field('End','7:38 AM')+hint('Duration · 28 min')))
add('H11','Delete workout',dialog(detail,'Delete Upper Body?','The workout from Dec 15 at 7:10 AM and its 5 sets will be deleted.','Delete workout'))
add('H12','Template saved',sheet(detail,h('Template saved')+p('Upper Body is in Train → Templates.')+action('Done')))
add('H13','Invalid end time',sheet(historyEdit,'<nav>'+button('Cancel')+'<b>Details</b>'+button('Done','off')+'</nav>'+field('Start','Dec 15 · 7:10 AM')+field('End','Dec 15 · 6:55 AM','focus error')+'<p class="error">End must be after start.</p>'))
add('H14','Personal record',detail.replace(h('Bench Press'),h('Bench Press')+hint('Pause at the bottom.')).replace(h('Barbell Row'),d('bar','<mark>PR</mark> RPE 8 · Est. 162 lb')+h('Barbell Row')))
add('H15','Edit a set',editor(historyEdit,'Bench Press · Set 3',field('Weight (lb)','135','focus')+field('Reps','6'),'Changes apply to this workout only.',false,button('Remove set…','danger')))
add('H16','Select month',sheet(hist(15),nav('‹','2026','›')+seg('Jan|Feb|Mar',-1)+seg('Apr|May|Jun',-1)+seg('Jul|Aug|Sep',-1)+seg('Oct|Nov|Dec',2)+plain('Today')))
const progress=title('Progress'), mode=i=>seg('Exercises|Overview',i)
const graph=(index=3,one=false)=>'<svg class="chart" viewBox="0 0 350 154" role="img" aria-label="Reps by session"><path d="M32 14h306M32 64h306M32 114h306" stroke="var(--line)"/><g font-size="13" fill="var(--mute)"><text x="4" y="18">22</text><text x="4" y="68">19</text><text x="4" y="118">16</text></g>'+(one?'':'<path d="M54 97L140 64 226 47 312 31" stroke="var(--blue)" stroke-width="3" fill="none"/>')+['Nov 21','Nov 28','Dec 5','Dec 12'].map((s,i)=>one&&i!==3?'':'<g transform="translate('+(one?180:54+i*86)+' 0)"><text y="145" text-anchor="middle" font-size="13" fill="var(--mute)">'+s+'</text><circle cy="'+[97,64,47,31][i]+'" r="'+(i===index?9:4)+'" fill="'+(i===index?'var(--hot)':'var(--bg)')+'" stroke="var(--blue)" stroke-width="3"/></g>').join('')+'</svg>'
const trend=(state=0)=>page(progress+mode(0)+d('split',button('Bench Press ⌄'+hint('Total reps'),'info')+button('Metric ⌄'))+seg('1M|3M|1Y|All')+(state===3?h('No sessions in this range')+plain('Show all time'):d('kpi',state===1?'20 reps':state===2?'21 reps':'21 reps <mark>+1</mark>')+hint('135 lb · 4 sets　/　'+(state===1?'Dec 5':'Dec 12'))+graph(state===1?2:3,state===2)+row('View workout',state===1?'Dec 5 · 20 reps':'Dec 12 · 21 reps')+h('Recent sessions')+row('Dec 12','135 lb','21 reps')+(state===2?'':row('Dec 5','135 lb','20 reps'))),'',tabs(2))
;['Trend','Selected point','Single session','No data in range'].forEach((s,i)=>add('P0'+(i+1),s,trend(i)))
add('P05','Choose metric',sheet(trend(),h('Bench Press')+rows([['Total reps','','✓'],['Estimated 1RM','',''],['Heaviest weight','',''],['Volume','','']])+plain('Cancel')))
add('P06','Choose exercise',page(search('')+h('Recorded exercises')+rows([['Bench Press','4 sessions','✓'],['Barbell Row','3 sessions',''],['Plank','1 session','']]),nav('Cancel','Exercises','')))
const overview=page(progress+mode(1)+pair(h('This week'),button('Details ›'))+d('kpi','2 of 3 workouts')+hint('Weekly goal')+d('meter','').replace('class="meter"','class="meter" style="width:66.67%"')+h('Workouts per week')+d('freq',[2,3,1,3,2,2].map((n,i)=>d('',n+'<i style="height:'+n*20+'px"></i>'+hint(['11/9','11/16','11/23','11/30','12/7','12/14'][i]))).join(''))+h('Sets by body part')+hint('Last 30 days')+[['Chest',16],['Back',12],['Legs',8]].map(([s,n])=>pair(s,'<i class="meter" style="width:'+n*3+'%"></i>'+n)).join('')+row('Recent record','Bench Press · 21 reps at 135 lb'),'',tabs(2))
add('P07','Overview',overview)
add('P08','No progress yet',page(progress+mode(0)+h('Start a trend')+p('Log an exercise to see its first point here. Repeat it to compare sessions.')+plain('Go to Train'),'',tabs(2)))
add('P09','Empty overview',page(progress+mode(1)+h('This week')+d('kpi','0 of 3 workouts')+p('Finish a workout to see weekly totals, muscle groups and records.')+plain('Go to Train'),'',tabs(2)))
add('P10','Weekly detail',page(title('This week')+hint('Dec 14 – 20')+d('kpi','2 workouts')+p('25 sets · 9,280 lb')+row('Weekly goal','','3 workouts ›')+h('Last week')+p('2 workouts · 26 sets')+h('Past 8 weeks')+d('freq',[1,3,2,3,1,3,2,2].map((n,i)=>d('',n+'<i style="height:'+n*20+'px"></i>')).join(''))+p('Goal met in 3 of 7 completed weeks.'),nav('‹ Overview','','')))
add('P11','Less assistance',page(progress+mode(0)+row('Assisted Pull-Up','Least assistance','⌄')+seg('1M|3M|1Y|All')+d('kpi','30 lb assist')+p('5 lb less assistance · 6 reps each time')+h('Recent sessions')+row('Dec 13','6 reps','30 lb assist')+row('Dec 6','6 reps','35 lb assist'),'',tabs(2)))
add('P12','Progress while training',overview.replace(tabs(2),foot(d('bar','<span>Upper Body'+hint('24:10')+'</span>'+button('Resume')))+tabs(2)))
const settings=page(title('Settings')+h('You')+rows([['Name','','Optional ›'],['Weekly goal','','3 workouts ›']])+h('Workout')+rows([['Weight unit','','lb ›'],['Rest timer','','1:30 ›'],['Last time','','Any workout ›']])+h('App')+row('Appearance','','System ›')+h('Your data')+row('Export all workouts','','JSON ›')+row('Clear sample data…','','','danger')+p('Your workouts stay on this iPhone.'),nav('','','Done'))
add('S01','Settings',settings)
add('S02','Name',sheet(settings,nav('Cancel','Name','Save')+field('Optional','Alex','focus')+hint('Clear the field to remove your name.')))
;[['Weekly goal',['1 workout','2 workouts','3 workouts','4 workouts','5 workouts','6 workouts','7 workouts'],2],['Weight unit',['kg · km','lb · mi'],1],['Rest timer',['Off','1:00','1:30','2:00','3:00'],2],['Last time',['Any workout','Same-named workout'],0],['Appearance',['System','Light','Dark'],0]].forEach(([s,opts,n],i)=>add('S0'+(i+3),s,sheet(settings,h(s)+opts.map((x,j)=>row(x,'',n===j?'✓':'')).join('')+plain('Cancel'))))
add('S08','Clear samples',dialog(settings,'Clear sample workouts?','Only sample workouts will be removed. Your own workouts will stay.','Clear sample workouts'))
add('S09','Samples removed',settings.replace(row('Clear sample data…','','','danger'),row('Add sample workouts')).replace(p('Your workouts stay on this iPhone.'),d('bar','Sample workouts cleared')))
add('S10','Exporting',sheet(settings,h('Preparing export')+p('All workouts · JSON')+action('Preparing…','off')))
add('S11','Export failed',dialog(settings,'Couldn’t export','Your workouts are unchanged. Try creating the JSON file again.','Retry','Cancel',false))
add('S12','Share completed',sheet(settings,h('Export shared')+p('The share action completed.')+action('Done')))
add('S13','Write failed',dialog(settings,'Change not saved','The original setting is still in use.','Retry','Cancel',false))
add('S14','Rest reminders',dialog(live,'Rest reminders','Get a notification when rest ends while Again is in the background.','Continue','Not now',false))
add('S15','Reminders off',sheet(live,h('Notifications are off')+p('Rest still counts down in Again. Allow notifications in iPhone Settings for background reminders.')+action('Open Settings')+plain('Done')))
add('S16','Recovery options',sheet(statusBar,h('Keep a copy')+p('Save the original file before retrying. It may contain private workout data. No workouts will be changed.')+action('Share original file')+plain('Back')))
const longRows=(idx,notice='',clock=rest)=>page(head+exercise('Incline Chest-Supported Dumbbell Row')+Array.from({length:20},(_,k)=>set('35 lb × 8','35 × 8',k<idx?'done':k===idx?'current':'')).join('')+button('＋ Add set')+plain('＋ Add exercises'),liveNav,notice+clock)
const undo=foot(d('bar','<span>Set removed</span>'+button('Undo')))
add('R01','Keep next set visible',longRows(17))
add('R02','Undo during rest',longRows(17,undo))
add('R03','Rest paused',longRows(17,'',rest.replace('Rest','Paused').replace('+30 s','Resume')))
add('R04','Rest elapsed',longRows(17,'',''))
add('R05','Logged set menu',sheet(live,h('Bench Press · Set 3')+hint('135 lb × 6 · Logged')+rows(['Edit values','RPE',['Mark incomplete','',''],['Delete set…','','','danger']])+plain('Cancel')))
add('R06','Marked incomplete',page(head+exercise('Bench Press')+set('135 lb × 5','135 × 5','done').repeat(2)+set('135 lb × 6','135 × 5','current')+button('＋ Add set')+exercise('Barbell Row')+set('95 lb × 8','95 × 8').repeat(2)+button('＋ Add set'),liveNav,foot(d('bar','<span>Set marked incomplete</span>'+button('Undo')))))
add('R07','First use · no previous set',page(head+exercise('Pause Press')+set('— lb × —','—','current')+set('— lb × —','—')+button('＋ Add set')+plain('＋ Add exercises'),liveNav))
add('R08','Missing required values',editor(screens.R07.html,'Pause Press · Set 1 of 2',field('Weight (lb)','135')+field('Reps','—','focus error'),'Enter at least 1 rep.',true,'',false))
function metricChart(values,labels,low,step,pick,fmt){
 const X=i=>54+i*258/(values.length-1), Y=v=>114-(v-low)*50/step
 const axis=[2,1,0].map(i=>'<path stroke="var(--line)" d="M46 '+(114-i*50)+'h294"/><text x="0" y="'+(118-i*50)+'">'+fmt(low+i*step)+'</text>').join('')
 const points=values.map((v,i)=>X(i)+','+Y(v)).join(' ')
 return '<svg class="chart" viewBox="0 0 350 154" fill="var(--mute)" font-size="12">'+axis+'<polyline points="'+points+'" fill="none" stroke="var(--blue)" stroke-width="3"/>'+values.map((v,i)=>'<circle cx="'+X(i)+'" cy="'+Y(v)+'" r="'+(pick===i?9:4)+'" fill="'+(pick===i?'var(--hot)':'var(--bg)')+'" stroke="var(--blue)" stroke-width="3"/><text x="'+X(i)+'" y="144" text-anchor="middle">'+labels[i]+'</text>').join('')+'</svg>'
}
const dates=['Nov 21','Nov 28','Dec 5','Dec 12']
const clockText=s=>Math.floor(s/60)+':'+String(s%60).padStart(2,'0')
function metricScreen(id,name,metric,unit,values,low,step,detail,pick=3,fmt=String,labels=dates){
 const display=i=>fmt(values[i])+(unit?' '+unit:'')
 const metricName=['G09','G10'].includes(id)?'Heaviest weight':id==='G11'?'Best set':metric
 const body=progress+mode(0)+d('split',button(name+' ⌄'+hint(metricName),'info')+(['G01','G02','G03','G09','G10'].includes(id)?button('Metric ⌄'):''))+seg('1M|3M|1Y|All')+d('kpi',display(pick))+hint((labels[pick].includes('M')?'Dec 12 · ':'')+labels[pick]+' · '+detail[pick])+metricChart(values,labels,low,step,pick,fmt)+row('View workout',labels[pick]+' · '+display(pick))+h('Recent sessions')+values.map((v,i)=>row(labels[i],detail[i],display(i))).reverse().join('')
 add(id,metric,page(body,'',tabs(2)))
}
const loads=['120 lb × 5','125 lb × 5','130 lb × 5','135 lb × 5']
metricScreen('G01','Bench Press','Estimated 1RM','lb',[140,146,152,158],130,15,loads)
metricScreen('G02','Bench Press','Heaviest weight','lb',[120,125,130,135],110,15,loads)
metricScreen('G03','Bench Press','Volume','lb',[1800,1875,1950,2025],1750,150,loads.map(x=>x+' · 3 sets'))
metricScreen('G04','Push-Up','Best set','reps',[10,12,11,14],9,3,['28 total','31 total','30 total','36 total'])
metricScreen('G05','Plank','Longest time','',[60,75,70,90],50,25,['2 sets','3 sets','2 sets','3 sets'],3,clockText)
metricScreen('G06','Run','Furthest distance','mi',[2.1,2.7,2.5,3.1],2,.6,['20:10','25:35','23:20','28:20'],3,n=>String(+n.toFixed(2)))
metricScreen('G07','Weighted Dip','Heaviest added','lb added',[10,10,15,15],5,7.5,['8 reps','9 reps','7 reps','8 reps'])
metricScreen('G08','Assisted Pull-Up','Least assistance','lb assist',[45,40,35,30],20,15,['6 reps','6 reps','6 reps','6 reps'])
metricScreen('G09','Bench Press','Same day · second session','lb',[120,125,130,135],110,15,loads,3,String,['Nov 28','Dec 5','7:10 AM','6:15 PM'])
metricScreen('G10','Bench Press','Same day · first session','lb',[120,125,130,135],110,15,loads,2,String,['Nov 28','Dec 5','7:10 AM','6:15 PM'])
metricScreen('G11','Push-Up','Unchanged','reps',[10,10,10,10],9,1,['2 sets','3 sets','3 sets','2 sets'])
add('G12','No eligible sets',page(progress+mode(0)+d('split',button('Bench Press ⌄'+hint('Estimated 1RM'),'info')+button('Metric ⌄'))+seg('1M|3M|1Y|All')+h('No estimate yet')+p('This range only has sets above 10 reps. To see an estimate, log 1–10 reps with a weight.')+plain('Show heaviest weight')+h('Recent sessions')+row('Dec 12','135 lb × 12','—')+row('Dec 5','125 lb × 14','—'),'',tabs(2)))
const invalidForm=(base,old,missing,reason)=>base.replace(old,missing+'<p class="error">'+reason+'</p>').replace(button('Save'),button('Save','off'))
add('F01','Blank template name',invalidForm(edit,field('Template name','Upper Body'),field('Template name','—','focus error'),'Enter a template name.'))
add('F02','Last exercise removed',edit.replace(routine,p('Add an exercise to save this template.')+d('bar','Bench Press removed'+button('Undo'))).replace(button('Save'),button('Save','off')).replace(button('Reorder'),''))
add('F03','Save failed · keep draft',dialog(edit,'Couldn’t save template','Your edits are still here. Try again or keep editing.','Retry','Keep editing',false))
add('F04','Long name',edit.replace('Upper Body','Upper Body · Chest, Shoulders and Triceps').replace('Bench Press','Incline Neutral-Grip Dumbbell Bench Press'))
add('F05','History name required',invalidForm(historyEdit,field('Workout name','Upper Body'),field('Workout name','—','focus error'),'Enter a workout name.'))
add('F06','Overnight session',sheet(historyEdit,nav('Cancel','Details','Done')+field('Start','Dec 15 · 11:45 PM')+field('End','Dec 16 · 12:20 AM')+hint('Duration · 35 min')+p('This workout appears under December 15.')))
add('F07','Discard history edits',dialog(historyEdit,'Discard edits?','The workout saved on December 15 will stay unchanged.','Discard edits','Keep editing'))
add('F08','Last set removed',page(title('Edit workout')+field('Workout name','Upper Body')+h('No sets left')+p('Add a set to save, or delete this workout from History.')+plain('＋ Add exercises')+button('Delete workout…','danger'),nav('Cancel','', '').replace('</nav>',button('Save','off')+'</nav>'),foot(d('bar','Last set removed'+button('Undo')))))
add('F09','History · last row',screens.H07.html)
add('F10','History · scroll restored',screens.H02.html)
add('F11','History write failed',dialog(historyEdit,'Couldn’t save edits','Your original workout is unchanged. Your edits are still here.','Retry','Keep editing',false))
add('F12','Workout deleted',page(title('History')+cal(15).replace('••','•')+pair(h('Tue, Dec 15'),button('Show all workouts'))+row('Evening rows','36 min · 20 sets','6:15 PM ›'),month,foot(d('bar','Upper Body deleted'))+tabs(1)))
}
const group=$('#group')
group.innerHTML=Object.entries(groups).map(([k,v])=>'<option value="'+k+'">'+k+' · '+v+'</option>').join('')+'<option value="all">全部画板</option>'
function render(){
 const i=$('#size').selectedIndex, w=[402,390,320][i], ht=[874,844,568][i]
 document.body.className=(i===2?'compact ':'')+($('#night').checked?'night ':'')+($('#large').checked?'large':'')
 document.body.style.cssText='--w:'+w+'px;--h:'+ht+'px'
 build(i===2)
 $('main').innerHTML=Object.entries(screens).filter(([id])=>group.value==='all'||id[0]===group.value).map(([id,{label,html}])=>'<article id="'+id+'"><div><code>'+id+'</code>'+label+'</div><section class="phone">'+html+'</section></article>').join('')
 trackHistory('H07')
 trackHistory('F09',true)
 for(const el of document.querySelectorAll('article[id^="R0"] .scroll .current')){
 const list=el.closest('.scroll')
 const delta=el.getBoundingClientRect().bottom-list.getBoundingClientRect().bottom
 if(delta>0)list.scrollTop+=delta+16
 }
}
function trackHistory(id,end=false){
 const list=$('#'+id+' .scroll')
 if(!list)return
 const label=list.querySelector('.pinned small'),header=list.querySelector('.pinned')
 const update=()=>{
 const edge=header.getBoundingClientRect().bottom,bottom=list.getBoundingClientRect().bottom
 const visible=Array.from(list.querySelectorAll('.set')).filter(e=>{const a=e.getBoundingClientRect();return a.top>=edge-0.5&&a.bottom<=bottom+0.5})
 label.textContent=list.scrollTop&&visible.length?'Sets '+visible[0].querySelector('b').textContent+'–'+visible.at(-1).querySelector('b').textContent+' of 20':'20 sets'
 }
 list.addEventListener('scroll',update)
 if(end){list.scrollTop=list.scrollHeight;update()}
}
function navigate(){
 const id=location.hash.slice(1)
 group.value=id==='all'?id:groups[id[0]]?id[0]:'T'
 render()
 if(screens[id])document.getElementById(id).scrollIntoView()
 else scrollTo(0,0)
}
group.onchange=()=>location.hash=group.value
for(const el of document.querySelectorAll('input,#size'))el.onchange=render
window.onhashchange=navigate
navigate()
