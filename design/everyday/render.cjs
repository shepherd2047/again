// Run with Node 22, playwright-core and Google Chrome. No server required.
const {chromium}=require('playwright-core'),fs=require('node:fs'),{pathToFileURL}=require('node:url')
process.chdir(__dirname)
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true})
 try{
 const page=await browser.newPage({viewport:{width:1716,height:1060}})
 page.on('pageerror',e=>console.error(e))
 await page.goto(pathToFileURL(process.cwd()+'/atlas.html').href+'#all')
 await page.addStyleTag({content:'header{display:none}main{grid-template-columns:repeat(4,var(--w));gap:20px;padding:20px;width:max-content}article{scroll-margin:0}'})
 const output=[],issues=[],tables=[]
 fs.mkdirSync('boards',{recursive:true})
 for(let size=0;size<3;size++)for(let night=0;night<2;night++)for(let large=0;large<2;large++){
 const base=!(size||night||large)
 const result=await page.evaluate(async({size,night,large,base})=>{
 $('#size').selectedIndex=size
 $('#night').checked=night
 $('#large').checked=large
 group.value='all'
 render()
 await document.fonts.ready
 const issues=[],layers=[],ids=[],scrolls=[]
 const ctx=document.createElement('canvas').getContext('2d')
 const rnd=x=>Math.round(x*100)/100
 for(const article of document.querySelectorAll('article')){
 const id=article.id,phone=article.querySelector('.phone'),r=phone.getBoundingClientRect()
 ids.push([id,screens[id].label])
 if(id==='F09'&&!phone.querySelector('.pinned small').textContent.includes('–20 of 20'))issues.push([id,'range'])
 if(/^R0[1-4]$/.test(id)){
 const box=phone.querySelector('.scroll').getBoundingClientRect(),row=phone.querySelector('.current').getBoundingClientRect()
 if(row.top<box.top||row.bottom>box.bottom-12)issues.push([id,'next set obscured'])
 }
 for(const [i,e] of [phone,...phone.querySelectorAll('*')].entries()){
 if(e instanceof SVGElement&&e.tagName!=='svg')continue
 let a=e.getBoundingClientRect(),c=getComputedStyle(e),name=e.localName+(typeof e.className==='string'&&e.className?'.'+e.className.replaceAll(' ','.'):'')
 if(e.scrollWidth>e.clientWidth+1&&e.clientWidth&&c.display!=='inline')issues.push([id,name,'overflow',e.scrollWidth-e.clientWidth,e.textContent.slice(0,20)])
 if(e.tagName==='BUTTON'&&(a.width<43.99||a.height<43.99))issues.push([id,'hit',e.textContent,a.width,a.height])
 if(e.matches('.scroll,.sheet')&&e.scrollHeight>e.clientHeight+1)scrolls.push([id,name,e.scrollHeight-e.clientHeight])
 if(e.matches('.phone,.bottom,.shade')&&e.scrollHeight>e.clientHeight+1)issues.push([id,name,'clip'])
 if(e.matches('.scroll,.sheet')&&a.height<65)issues.push([id,name,'space',a.height])
 if(base){
 const text=[...e.childNodes].filter(t=>t.nodeType===3).map(t=>t.textContent).join(' ')
 const rects=[]
 for(const t of e.childNodes)if(t.nodeType===3&&t.textContent.trim()){
 const range=document.createRange();range.selectNodeContents(t)
 for(const b of range.getClientRects())rects.push([b.x-r.x,b.y-r.y,b.width,b.height].map(rnd).join(' '))
 }
 ctx.font=c.font
 const met=ctx.measureText(text)
 const baseline=text?rnd((parseFloat(c.lineHeight)+met.fontBoundingBoxAscent-met.fontBoundingBoxDescent)/2):''
 layers.push([id,i,name,...[a.x-r.x,a.y-r.y,a.width,a.height].map(rnd),text,c.fontSize,c.fontWeight,c.lineHeight,c.letterSpacing,c.color,c.backgroundColor,c.borderRadius,c.padding,c.gap,c.borderTop,e.closest('.sheet')?'sheet':e.closest('.scroll')?'scroll':'fixed',e.scrollHeight,baseline,rects.join('|')])
 }
 }
 }
 const list=$('#H07 .scroll')
 list.scrollTop=list.scrollHeight
 const last=list.querySelector('.set:last-child').getBoundingClientRect()
 if(last.bottom>list.getBoundingClientRect().bottom+1||last.top<list.querySelector('.pinned').getBoundingClientRect().bottom)issues.push(['H07','last set hidden'])
 list.scrollTop=0
 return {issues,layers,ids,scrolls}
 },{size,night,large,base})
 const tag=[[402,390,320][size],night?'dark':'light',large?'large':'regular'].join('-')
 console.log(tag,result.ids.length,result.issues.length,JSON.stringify(result.issues.slice(0,4)))
 if(!result.ids.length)throw Error('Empty atlas')
 issues.push(...result.issues.map(x=>[tag,...x]))
 tables.push([tag,result.ids.length,result.issues.length,result.scrolls.length])
 if(!process.env.CHECK_ONLY&&((size===2&&night&&large)||(size===0&&night&&!large)||(size===1&&!night&&large))){
 await page.evaluate(()=>{const main=$('main');main.replaceChildren(...['T01','W04','H02','P07'].map(id=>document.getElementById(id)))})
 await page.screenshot({path:'boards/'+tag+'.png',fullPage:true,clip:{x:0,y:0,width:[1708,1660,1380][size],height:[954,924,648][size]}})
 }
 if(base){
 const csv=(file,rows)=>fs.writeFileSync(file,rows.map(row=>row.map(v=>'"'+String(v).replaceAll('"','""')+'"').join(',')).join('\n')+'\n')
 csv('atlas-frames.csv',[['screen','layer','element','x','y','width','height','text','size','weight','lineHeight','tracking','ink','fill','radius','padding','gap','borderTop','region','scrollHeight','baselineInLine','textRects'],...result.layers])
 const index=['# 全流程索引','', '编号链接定位到可滚动静态稿。每行末尾为四屏一组的浅色预览。','']
 if(!process.env.CHECK_ONLY){
 await page.evaluate(()=>Promise.all(['art-4.png','history-progress.png'].map(src=>{const im=new Image();im.src=src;return im.decode()})))
 for(let i=0;i<result.ids.length;i+=4){
 const set=result.ids.slice(i,i+4),name='boards/'+set[0][0].toLowerCase()+'.png'
 index.push('- '+set.map(([id,label])=>'['+id+' '+label+'](atlas.html#'+id+')').join(' · ')+'　[看图]('+name+')')
 await page.screenshot({path:name,clip:{x:0,y:i/4*934,width:1708,height:934},captureBeyondViewport:true,fullPage:true})
 }
 fs.writeFileSync('index.md',index.join('\n')+'\n')
 }
 }
 }
 fs.writeFileSync('checks.md','# 画板布局检查\n\n检查 R01–04 当前组与底栏间距，另检查 H07 滚到底时第 20 组可见。逐屏检查横向溢出、固定容器裁切、滚动区剩余高度和 button 的 44 pt 最小尺寸。最后一列为需滚动的容器数，含浮层下方的背景。未模拟 iOS 键盘、读屏及数据行为。\n\n|模式|屏数|告警|滚动区|\n|---|---:|---:|---:|\n'+tables.map(x=>'|'+x.join('|')+'|').join('\n')+'\n')
 if(issues.length){console.log(JSON.stringify(issues.slice(-12)));process.exitCode=1}
 }finally{await browser.close()}
})()
