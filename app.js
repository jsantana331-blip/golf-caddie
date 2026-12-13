let round,idx=0,key,state,exactScoreHole=null;
let player,courses=[],catalog,memory,lastStored=null,locked=false,unavailable=false,preview=false,historical=false,screenMode='library',saveError='';
const app=document.querySelector('#app');
let scoreSheet=null,scoreHole=null,layouts=null;
const icons={
 home:'M3 10 12 3l9 7M5 9v12h5v-7h4v7h5V9',
 play:'M6 21V3l13 4-13 5M3 21h7',
 rounds:'M5 3h14v18H5zM8 8h8M8 12h8M8 16h5',
 left:'m14 6-6 6 6 6',right:'m10 6 6 6-6 6',
 grid:'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z',
 more:'M5 12h1m5.5 0h1m5.5 0h1',close:'m6 6 12 12M18 6 6 18',
 edit:'m14 6 4 4M4 20l4.5-1 12-12-4-4-12 12L4 20Z',
 target:'M12 2v4m0 12v4M2 12h4m12 0h4M18 12a6 6 0 1 1-12 0 6 6 0 0 1 12 0Z',
 hazard:'M12 3 2 20h20L12 3Zm0 6v4m0 3v.1',
 expand:'M14 4h6v6m0-6-6 6m-4 10H4v-6m0 6 6-6'
};
function icon(name){
 return `<svg class="ui-icon" viewBox="0 0 24 24" aria-hidden="true" focusable="false"><path d="${icons[name]}"/></svg>`;
}
const esc=s=>String(s).replace(/[&<>"']/g,m=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[m]));
const fact=v=>v===null||v===undefined||v===''?'Unknown':typeof v==='boolean'?(v?'Yes':'No'):v;
let storageOK=true;
function saveMemory(next=memory){
 try{
  if(locked)throw Error('Saved data could not be read. It has been left untouched.');
  if(localStorage.getItem(key)!==lastStored)throw Error('Round memory changed in another tab. Reload before making more changes.');
  const text=JSON.stringify(next);localStorage.setItem(key,text);lastStored=text;memory=next;storageOK=true;saveError='';return true;
 }catch(e){storageOK=false;saveError=e.message||'Unable to save on this device.';return false}
 finally{updateStatus()}
}
function persist(){if(!preview&&!historical)saveMemory();updateStatus()}
function updateStatus(){
 const el=document.querySelector('#save-status');if(el)el.textContent=storageOK?'Saved on this device':'Unable to save on this device. Keep this page open.';
 const warning=document.querySelector('#storage-warning');if(warning){warning.hidden=storageOK;warning.textContent=saveError||'Unable to save on this device. Keep this page open; results are not durable.'}
}
async function loadJSON(file){const r=await fetch(file,{cache:'no-store'});if(!r.ok)throw Error('Data unavailable: '+file);return r.json()}
async function loadLayouts(){
 const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),2000);
 try{const r=await fetch('./data/layouts/index.json',{cache:'no-store',signal:controller.signal});return r.ok?await r.json():null}catch{return null}finally{clearTimeout(timer)}
}
async function init(){
 try{
  [player,catalog]=await Promise.all([loadJSON('./data/player.json'),loadJSON('./data/courses/index.json')]);
  courses=await Promise.all(catalog.courses.map(c=>loadJSON('./data/courses/'+c.file)));
  // Optional geography must never prevent scoring or loading a saved round.
  layouts=await loadLayouts();
  key='caddie:'+location.pathname+':memory:v1.3';memory=CaddieMemory.empty();
  let raw;
  try{raw=localStorage.getItem(key);lastStored=raw}catch{unavailable=true;storageOK=false}
  if(!unavailable){
   try{
    if(raw)memory=CaddieMemory.validate(JSON.parse(raw));
    else{
     for(const entry of catalog.courses.filter(c=>c.legacyRoundId)){
      const legacyKey='caddie:'+location.pathname+':results:v1.1:'+entry.legacyRoundId;
      const legacy=localStorage.getItem(legacyKey);
      if(legacy){memory=CaddieMemory.migrate(JSON.parse(legacy),CaddieMemory.courseRound(courses.find(c=>c.id===entry.id),entry.legacyTeeId,player),player,legacyKey);saveMemory();break}
     }
    }
   }catch(e){locked=true;storageOK=false;saveError=e.message}
  }
  showLibrary();
 }catch(e){app.innerHTML='<section class="loading"><div class="mark">C</div><h1>Caddie</h1><p>Course library unavailable. Reconnect once, then reopen.</p></section>';console.error(e)}
}
function pages(){return historical?[{type:'summary'}]:[{type:'course'},{type:'game'},...round.holes.map(h=>({type:'hole',h})),{type:'summary'}]}
function appFooter(h){
 const selected=historical||screenMode==='history'?'rounds':screenMode==='round'||screenMode==='empty-play'?'play':'home';
 return `<footer class="app-footer"><nav class="app-tabs" aria-label="App navigation"><div class="tab-track">${[['home','Home'],['play','Play'],['rounds','Rounds']].map(([id,label])=>`<button data-tab="${id}" ${selected===id?'aria-current="page"':''}>${icon(id)}<span>${label}</span></button>`).join('')}</div></nav>${h?recordScoreButton(h):''}</footer>`;
}
function bindTabs(){document.querySelectorAll('[data-tab]').forEach(b=>b.onclick=()=>{
 if(memory.active&&!saveMemory())return;
 if(b.dataset.tab==='home')showLibrary();else if(b.dataset.tab==='rounds')showHistory();else showPlay();
})}
function showPlay(){
 if(memory.active)return resumeRound();
 historical=false;preview=false;screenMode='empty-play';
 shell('<h1>Start a round</h1><p class="intro">Choose a course and tee to get your game plan.</p><button id="choose-course" class="primary flow-action">Start Round</button>');
 document.querySelector('#choose-course').onclick=showLibrary;
}
function shell(body){app.innerHTML=`<section class="screen environment-${screenMode==='history'?'journal':screenMode==='empty-play'?'caddie':'clubhouse'}"><div class="content"><p id="storage-warning" class="storage-warning" role="status" hidden></p>${body}</div>${appFooter()}</section>`;bindTabs();updateStatus()}

function libraryLink(){return `<button id="library" class="text-control">${icon('left')} Home</button>`}
function activeRoundDetails(){
 const r=memory.active;if(!r)return '';
 return `<p class="intro">${esc(r.config.course)} · ${esc(r.config.tee)} · Hole ${r.activeHole}</p>${roundPulse(r)}`;
}
// Presentation only: derive progress from scored holes, never the viewed hole.
function roundPulse(record){
 const stats=RoundResults.stats(record.config.holes,record.results),total=record.config.holes.length;
 return `<div class="round-pulse"><div><span>${stats.played} of ${total} scored</span><strong>${stats.played?esc(RoundResults.relativeLabel(stats))+' · '+stats.score+' strokes':'No scores recorded'}</strong></div><progress value="${stats.played}" max="${total}" aria-label="Scored holes">${stats.played}/${total}</progress></div>`;
}
function bindPlayPresentation(){
 const content=document.querySelector('.screen-hole .content');if(!content)return;
 const sync=()=>{const compact=content.classList.contains('header-compact');if(content.scrollTop>64&&!compact)content.classList.add('header-compact');else if(content.scrollTop<12&&compact)content.classList.remove('header-compact')};
 content.addEventListener('scroll',sync,{passive:true});sync();
 bindHoleSwipe(content);
 document.querySelector('#expand-layout')?.addEventListener('click',()=>{
  const h=pages()[idx].h,geometry=HoleLayout.find(layouts,round.courseId,round.teeId,h.n);
  if(!geometry)return;
  const dialog=document.createElement('dialog');dialog.id='layout-sheet';dialog.className='bottom-sheet';dialog.setAttribute('aria-labelledby','layout-title');
  dialog.innerHTML=`<header class="sheet-heading"><h2 id="layout-title">Hole ${h.n} · Layout</h2><button id="close-layout" aria-label="Close hole layout">${icon('close')}</button></header><div class="sheet-body">${HoleLayout.render(geometry)}</div>`;
  const close=()=>{dialog.close();dialog.remove();document.querySelector('#expand-layout')?.focus({preventScroll:true})};
  document.body.append(dialog);dialog.showModal();dialog.querySelector('#close-layout').onclick=close;dialog.addEventListener('cancel',e=>{e.preventDefault();close()});
 });
}
function exitHome(){if(saveMemory())showLibrary()}
function showLibrary(){
 screenMode='library';preview=false;historical=false;
 const library=[...courses,...CaddieMemory.personalCourses(memory)];
 shell(`<header class="clubhouse-welcome"><div class="brand"><span class="brand-mark" aria-hidden="true">C</span><span>Caddie</span></div><h1>Where are we playing?</h1></header>
 ${memory.active?`<section class="resume-section" aria-label="Active round">${activeRoundDetails()}<button id="resume-round" class="primary library-resume">Resume Round ${icon('right')}</button></section>`:''}
 <section aria-labelledby="course-library-title"><h2 id="course-library-title" class="library-heading">Course Library</h2>${library.length>2?'<input id="course-search" type="search" aria-label="Search courses" placeholder="Search courses">':''}<div class="library-list">${library.map(c=>{
  const t=c.tees.find(t=>t.id===memory.preferences.tees[c.id])||c.tees[0];
  return `<button class="course-choice library-course" data-course="${esc(c.id)}"><span class="course-emblem">${icon('play')}</span><span class="course-description"><strong>${esc(c.course)}</strong><span>${esc(c.location)}</span><small>${esc(t.name)} · ${t.totalYards.toLocaleString()} yd · ${esc(t.rating??'Unknown')} / ${esc(t.slope??'Unknown')}</small></span>${icon('right')}</button>`;
 }).join('')}</div><p id="no-courses" hidden>No matching courses.</p><button class="secondary" id="add-course">Add a course</button></section>`);
 document.querySelector('#resume-round')?.addEventListener('click',resumeRound);
 const choices=[...document.querySelectorAll('[data-course]')];
 choices.forEach(b=>b.onclick=()=>showTees(library.find(c=>c.id===b.dataset.course)));
 document.querySelector('#add-course').onclick=()=>showPersonalCard();
 document.querySelector('#course-search')?.addEventListener('input',e=>{
  const query=e.target.value.trim().toLowerCase();
  choices.forEach((b,i)=>{b.hidden=!library[i].course.toLowerCase().includes(query)});
  document.querySelector('#no-courses').hidden=choices.some(b=>!b.hidden);
 });

}
function showPersonalCard(course){
 screenMode='course-entry';
 const row=(n)=>`<div class="card-hole"><b>${n}</b><input aria-label="Hole ${n} par" name="par${n}" type="number" inputmode="numeric" min="3" max="6" required><input aria-label="Hole ${n} yards" name="yards${n}" type="number" inputmode="numeric" min="1" max="999" required></div>`;
 const nine=(start)=>`<fieldset><legend>${start===1?'Front':'Back'} nine</legend><div class="card-hole" aria-hidden="true"><span>Hole</span><span>Par</span><span>Yards</span></div>${Array.from({length:9},(_,i)=>row(start+i)).join('')}</fieldset>`;
 shell(`${libraryLink()}<h1>${course?'Add a tee':'Add a course'}</h1><p>Copy the par and yardage for one tee from your 18-hole scorecard. It will be saved on this device.</p><form id="personal-card"><label>Course name<input name="courseName" maxlength="80" value="${esc(course?.course??'')}" ${course?'readonly':''} required></label><label>Tee name<input name="teeName" maxlength="40" required></label>${nine(1)}${nine(10)}<p role="alert" id="card-error"></p><button class="primary" type="submit">Save tee to library</button></form>`);
 document.querySelector('#library').onclick=showLibrary;
 document.querySelector('#personal-card').onsubmit=e=>{
  e.preventDefault();
  const data=new FormData(e.currentTarget);
  const holes=Array.from({length:18},(_,i)=>[Number(data.get('par'+(i+1))),Number(data.get('yards'+(i+1)))]);
  try{
   const result=CaddieMemory.addPersonalTee(memory,{courseId:course?.id,courseName:data.get('courseName'),teeName:data.get('teeName'),holes});
   if(!saveMemory(result.store))throw Error(saveError);
   showTees(CaddieMemory.personalCourses(memory).find(c=>c.id===result.courseId));
  }catch(error){document.querySelector('#card-error').textContent=error.message}
 };
}
function showTees(course){
 screenMode='tees';shell(`${libraryLink()}<div class="eyebrow">SELECT TEE</div><h1>${esc(course.course)}</h1><p class="intro">Choose the tee for this round.</p><div class="library-list">${course.tees.map(t=>`<button class="course-choice" data-tee="${esc(t.id)}" ${t.playable===false?'disabled':''}><strong>${esc(t.name)}${memory.preferences.tees[course.id]===t.id?' · Last played':''}</strong><span>${t.totalYards.toLocaleString()} yd · ${t.ratings?.length?t.ratings.map(r=>esc(r.basis)+' '+r.rating+' / '+r.slope).join(' · '):'Rating '+esc(t.rating??'Unknown')+' · Slope '+esc(t.slope??'Unknown')}</span>${t.playable===false?`<span class="tee-warning">${esc(t.unavailableReason)}</span>`:''}</button>`).join('')}</div>`);
 if(course.id.startsWith('personal-')){
  const add=document.createElement('button');
  add.className='secondary';add.textContent='Add another tee';add.onclick=()=>showPersonalCard(course);
  document.querySelector('.library-list').after(add);
 }
 document.querySelector('#library').onclick=showLibrary;
 document.querySelectorAll('[data-tee]').forEach(b=>b.onclick=()=>{
  if(course.tees.find(t=>t.id===b.dataset.tee)?.playable===false)return;
  round=CaddieMemory.courseRound(course,b.dataset.tee,player);state=CaddieMemory.create(round,player,'preview');preview=true;historical=false;screenMode='setup';idx=0;
  memory.preferences.tees[course.id]=b.dataset.tee;saveMemory();showStart();
 });
}
function showStart(){
 shell(`${libraryLink()}<div class="eyebrow">ROUND SETUP</div><h1>${esc(round.course)}</h1><p class="intro">${esc(round.tee)} · ${round.totalYards.toLocaleString()} yd · Rating ${esc(round.rating??'Unknown')} · Slope ${esc(round.slope??'Unknown')}</p><div class="start-actions">${memory.active?`<h2>Active round</h2>${activeRoundDetails()}<button id="resume-round" class="primary">Resume Round</button><p>Starting a new round requires confirmation before replacing this round.</p>`:''}<button id="start-round" class="${memory.active?'secondary':'primary'}">${memory.active?'Start New Round':'Start Round'}</button></div>`);
 document.querySelector('#library').onclick=showLibrary;
 document.querySelector('#resume-round')?.addEventListener('click',resumeRound);
 document.querySelector('#start-round').onclick=startRound;
}
function resumeRound(){
 if(!memory.active)return showLibrary();state=memory.active;round=state.config;preview=false;historical=false;screenMode='round';exactScoreHole=null;idx=round.holes.findIndex(h=>h.n===state.activeHole)+2;render();
}
function startRound(){
 if(locked){alert('Saved round memory cannot be read. No data has been replaced.');return}
 const scored=memory.active&&RoundResults.stats(memory.active.config.holes,memory.active.results).played===memory.active.config.holes.length;
 if(memory.active&&!confirm(scored?'Save the completed scorecard in Round History and start a new round?':'Start a new round? This will replace the incomplete active round. Cancel to keep it. Completed Round History is kept.'))return;
 const next=scored?CaddieMemory.complete(memory):CaddieMemory.clone(memory);next.active=CaddieMemory.create(round,player,crypto.randomUUID());next.active.page=0;
 if(saveMemory(next)||(unavailable&&!memory.active)){memory=next;state=memory.active;round=state.config;preview=false;historical=false;screenMode='round';exactScoreHole=null;idx=0;render()}
 else alert('The new round could not be saved. Your current round has been kept.');
}
function showHistory(){
 screenMode='history';historical=false;preview=false;shell(`<header class="journal-heading"><h1>Round history</h1></header><div class="library-list">${memory.history.length?memory.history.map(r=>`<button class="course-choice history-entry" data-history="${esc(r.id)}"><strong>${esc(r.config.course)}</strong><span class="history-score">${r.totals.played?r.totals.score:'—'}<small>${RoundResults.relativeLabel(r.totals)}</small></span><span class="history-meta">${esc(r.config.tee)} tees · <em class="round-badge ${r.status==='partial'?'partial':'complete'}">${r.status==='partial'?'Partial':'Complete'}</em> · ${r.totals.played}/${r.config.holes.length} holes · ${esc(new Date(r.startedAt).toLocaleDateString())}</span></button>`).join(''):'<p class="intro">No saved rounds yet. Finished rounds appear here.</p>'}</div>`);
 document.querySelectorAll('[data-history]').forEach(b=>b.onclick=()=>openHistory(b.dataset.history));
}
function openHistory(id){state=memory.history.find(r=>r.id===id);if(!state)return;round=state.config;historical=true;preview=false;screenMode='round';idx=0;render()}
function finishRound(){
 try{
  const next=CaddieMemory.complete(memory);
  const count=RoundResults.stats(state.config.holes,state.results).played;
  if(!confirm(`Finish & save ${count}/${state.config.holes.length} holes? Unscored holes stay blank. The saved scorecard will be read-only.`))return;
  if(!saveMemory(next))throw Error('Could not save Round History. Your active round is still available; keep this page open and try again.');
  showLibrary();
 }catch(e){alert(e.message)}
}
function cancelRound(){
 if(!confirm('Cancel this active round? Its active scorecard will be removed. Previously saved rounds will stay in History.'))return;
 try{if(!saveMemory(CaddieMemory.cancel(memory)))throw Error('Could not cancel the round. Your active round has been kept.');showLibrary()}catch(e){alert(e.message)}
}
function metric(label,value){return `<div class="metric"><b>${esc(value)}</b><span>${esc(label)}</span></div>`}
function choices(field,label,values,r){return `<fieldset><legend>${label}</legend><div class="choices">${values.map(([v,text])=>`<button type="button" data-field="${field}" data-value="${v}" ${field==='score'&&String(text).endsWith('+')?'data-score-plus="true"':''} aria-pressed="${r[field]===v}" class="${r[field]===v?'active':''}">${text}</button>`).join('')}</div></fieldset>`}
function counter(field,label,r,min){return `<div class="exact"><label for="${field}">${label}</label><button type="button" data-step="-1" data-field="${field}" aria-label="Decrease ${label}">−</button><input id="${field}" data-number="${field}" type="number" inputmode="numeric" min="${min}" step="1" value="${r[field]??''}" placeholder="—"><button type="button" data-step="1" data-field="${field}" aria-label="Increase ${label}">+</button></div>`}
function tracker(h){const r=state.results[h.n]||{},max=h.par+3;
 const exact=exactScoreHole===h.n||(r.score!==undefined&&(r.score<h.par-1||r.score>=max));
 return `<div class="tracker">${choices('score','Score',Array.from({length:5},(_,i)=>h.par-1+i).map(v=>[v,v===max?v+'+':String(v)]),{...r,score:r.score>=max?max:r.score})}${exact?counter('score','Score (any total)',r,1):''}${h.par===3?'<p class="na">Tee shot · N/A (par 3)</p>':choices('tee','Tee shot',['Fairway','Left','Right','Trouble'].map(v=>[v,v]),r)}${choices('gir','Green in regulation',[[true,'Yes'],[false,'No']],r)}${choices('putts','Putts',[[0,'0'],[1,'1'],[2,'2'],[3,'3+']],{...r,putts:r.putts>=3?3:r.putts})}${r.putts>=3?counter('putts','Exact putts',r,3):''}${choices('penalties','Penalty strokes',[[0,'0'],[1,'1'],[2,'2+']],{...r,penalties:r.penalties>=2?2:r.penalties})}${r.penalties>=2?counter('penalties','Exact penalties',r,2):''}<label for="note">Note <span class="muted">(optional)</span></label><textarea id="note" maxlength="240" rows="2" placeholder="Anything to remember?">${esc(r.note||'')}</textarea><p id="save-status" role="status"></p><p class="muted">Valid entries save immediately. Blank fields stay unrecorded.</p></div>`;
}
function totalLabel(holes){return RoundResults.totalLabel(holes,state.results)}
// Presentation copy only: preserve the complete strategy in snapshots and exports.
function recommendation(h){
 const original='Driver toward center-left. A good one may leave around 175 yards. Go for it only from a clean lie with a clear line; otherwise set up a wedge. 3H can finish among the staggered bunkers.';
 return h.advice===original?'A good driver toward center-left may leave around 175 yards. Go for it only from a clean lie with a clear line; otherwise set up a wedge. 3H can finish among the staggered bunkers.':h.advice||h.plan;
}
function askEntry(h,activeHole){
 const prompt=h.n===activeHole?'Need help with your next shot?':'ChatGPT · playing Hole '+activeHole;
 return `<button id="ask-caddie" class="ask-control" aria-haspopup="dialog">${CaddieHandoff.mark}<span><strong>Ask Caddie</strong><small>${prompt}</small></span>${icon('right')}</button>`;
}
function holeBrief(h,activeHole){
 const geometry=HoleLayout.find(layouts,round.courseId,round.teeId,h.n);
 const hazard=h.danger&&!h.danger.startsWith('Specific hazards unverified;')?h.danger:'';
 return `<section class="hero recommendation" aria-label="Caddie recommendation">
 <p class="eyebrow">Tee shot</p><h2 class="recommended-club">${esc(h.teeClub)}</h2>
 <p class="target">${icon('target')}<span><span class="target-label">Target</span> <span class="target-value">${esc(h.target)}</span></span></p>
 <p class="strategy">${esc(recommendation(h))}</p>
 ${hazard?`<p class="hazard">${icon('hazard')}<span><strong>Hazard</strong> ${esc(hazard)}</span></p>`:''}
 </section>${geometry?`<section class="layout-stage" aria-label="Hole layout">${HoleLayout.render(geometry)}<button id="expand-layout" class="layout-expand" aria-haspopup="dialog">Expand layout ${icon('expand')}</button></section>`:HoleLayout.render(geometry)}
 <div class="hole-actions">${askEntry(h,activeHole)}</div>`;
}
function recordScoreButton(h){
 const score=state.results[h.n]?.score;
 return `<button id="record-score" class="primary" aria-haspopup="dialog">${icon('edit')}${score===undefined?'Record Score':'Score '+score+' · Edit'}</button>`;
}
function summary(){const s=RoundResults.stats(round.holes,state.results),rel=RoundResults.relativeLabel(s);
 return `<h1>Round summary</h1><p>${esc(round.course)} · ${esc(round.tee)} tees</p><section class="round-totals"><p class="eyebrow">${s.played}/${round.holes.length} holes scored${historical?(state.status==='partial'?' · Saved partial round':' · Saved complete round'):''}</p><div class="totals">${metric(s.played===round.holes.length?'Total score':historical?'Recorded strokes':'Score so far',s.played?s.score:'—')}${metric('Relative to par · scored holes',s.played?rel:'—')}${metric('Front nine',totalLabel(round.holes.slice(0,9)))}${metric('Back nine',totalLabel(round.holes.slice(9)))}</div></section><div class="summary-actions">${!historical?`<button id="back-active" class="primary">Back to Hole ${state.activeHole}</button>`:''}<button id="copy-coach" class="secondary">Copy for Golf Coach</button><p id="copy-status" role="status" aria-live="polite"></p><div id="copy-fallback" hidden><label for="coach-text">Golf Coach report</label><textarea id="coach-text" readonly rows="8"></textarea><button id="select-report" class="secondary">Select report text</button><p>Touch and hold the selected text, choose Copy, then paste into your Golf Coach project.</p></div></div><section class="round-stats"><div class="stat"><div class="summaryrow"><span>Fairways hit / eligible</span><b>${s.fairways} / ${s.eligible}</b></div><p class="muted">${s.teeRecorded}/${s.eligible} tee results recorded</p></div><div class="stat"><div class="summaryrow"><span>GIR</span><b>${s.gir} / ${round.holes.length}</b></div><p class="muted">${s.girRecorded}/${round.holes.length} GIR results recorded</p></div><div class="stat"><div class="summaryrow"><span>Putts recorded</span><b>${s.putts}</b></div><p class="muted">${s.puttsRecorded}/${round.holes.length} holes recorded</p></div><div class="stat"><div class="summaryrow"><span>Penalty strokes recorded</span><b>${s.penalties}</b></div><p class="muted">${s.penaltiesRecorded}/${round.holes.length} holes recorded</p></div></section><section class="scorecard-section"><h2>Scorecard</h2><p>${historical?'Saved round · read-only.':'Tap a hole to edit.'} Use this for manual entry into TheGrint. Swipe the table sideways for all columns. — means not recorded.</p><div class="scorecard" tabindex="0" role="region" aria-label="${round.holes.length}-hole scorecard"><table><thead><tr>${['Hole','Par','Score','Tee','GIR','Putts','Pen.','Note'].map(v=>`<th scope="col">${v}</th>`).join('')}</tr></thead><tbody>${round.holes.map(h=>{const r=state.results[h.n]||{};return `<tr><th scope="row">${historical?h.n:`<button data-hole="${h.n}">${h.n}</button>`}</th><td>${h.par}</td><td>${r.score??'—'}</td><td>${h.par===3?'N/A':r.tee??'—'}</td><td>${r.gir===undefined?'—':r.gir?'Yes':'No'}</td><td>${r.putts??'—'}</td><td>${r.penalties??'—'}</td><td class="note-cell">${esc(r.note||'—')}</td></tr>`}).join('')}</tbody></table></div></section><section class="new-round-section">${historical?'<button id="history-list" class="secondary">Back to Round History</button>':`<button id="complete-round" class="primary">Finish &amp; Save</button><p class="muted">Save all or part of your round. Unscored holes stay blank.</p><button id="cancel-round" class="destructive">Cancel Round</button>`}${!historical?'<button id="exit-home" class="secondary">Exit to Home</button>':''}<p class="muted">Round History stays on this device. Clearing browser data removes it.</p></section>`;
}
function holeContext(h,activeHole=state.activeHole){
 return h.n===activeHole?round.course+' · '+round.tee+' tees':'Preview · playing Hole '+activeHole;
}
function roundToolbar(h,activeHole=state.activeHole){
 return historical?'':`<div class="round-toolbar"><span class="active-context">${h?esc(holeContext(h,activeHole)):'Playing Hole '+activeHole}</span><button id="open-summary" class="text-control summary-control">${icon('rounds')}<span>Summary</span></button><button id="round-menu" class="text-control round-menu-control" aria-label="Round menu" aria-haspopup="dialog">${icon('more')}</button></div>`;
}
function holePanel(h,page,activeHole=state.activeHole){
 const holes=`<nav class="hole-nav" aria-label="Hole navigation"><h1><button id="jump" class="hole-picker-trigger" data-page="${page}" aria-keyshortcuts="ArrowLeft ArrowRight" aria-haspopup="dialog" aria-label="Choose hole, viewing Hole ${h.n}">Hole ${h.n}${icon('grid')}</button></h1><div class="hole-distance"><b>${h.yards}<small> yd</small></b><span>Par ${h.par}${h.hcp?' · HCP '+h.hcp:''}</span></div></nav>`;
 return `<header class="play-header">${roundToolbar(h,activeHole)}${holes}${roundPulse(state)}</header><p id="storage-warning" class="storage-warning" role="status" hidden></p>${holeBrief(h,activeHole)}`;
}
function render(){const ps=pages(),p=ps[idx];let body='';
 if(p.type==='course'){
 const par=round.holes.reduce((n,h)=>n+h.par,0);
 body=`<div class="eyebrow">Course overview</div><header class="course-heading"><h1>${esc(round.course)}</h1><p class="location">${esc(fact(round.location))}</p></header><div class="course-primary">${metric('Tee',fact(round.tee))}${metric('Yards',fact(round.totalYards))}${metric('Par',par)}</div><div class="course-secondary">${metric('Rating',fact(round.rating))}${metric('Slope',fact(round.slope))}${metric('Par 3 / 4 / 5',[3,4,5].map(p=>round.holes.filter(h=>h.par===p).length).join(' / '))}</div>${round.ratings?.length?`<p class="rating-note muted">${round.ratings.map(r=>esc(r.basis)+': '+r.rating+' / '+r.slope).join(' · ')}</p>`:''}<section class="course-facts" aria-label="Course information">${[['Course style / type',round.courseStyle],['Grass type',round.grassType],['Driving range',round.drivingRange],['Practice green',round.practiceGreen],['Weather / forecast',round.weather]].map(([l,v])=>`<div class="summaryrow"><span>${l}</span><b>${esc(fact(v))}</b></div>`).join('')}</section>`;
 }else if(p.type==='game')body=`<h1>Game plan</h1><section class="mission"><h2>Scoring Mission</h2><p class="strategy">${esc(round.mission)}</p></section><div class="briefing">${round.gamePlan.map(([title,text])=>`<section><h2>${esc(title)}</h2><p>${esc(text)}</p></section>`).join('')}</div><section class="club-distances"><h2>Your club distances</h2><div class="clubgrid">${state.player.clubs.map(([c,y])=>`<div class="club"><b>${esc(c)}</b><span>${y} yd</span></div>`).join('')}</div></section>`;
 else if(p.type==='summary')body=summary();
 if(p.type==='course')body+='<button id="to-game" class="primary flow-action">Game Plan →</button>';
 if(p.type==='game')body+=`<button id="to-hole" class="primary flow-action">Go to Hole ${state.activeHole} →</button>`;
 body='<p id="storage-warning" class="storage-warning" role="status" hidden></p>'+body;
 const content=p.type==='hole'?`<div class="hole-stage"><div class="content">${holePanel(p.h,idx)}</div></div>`:`<div class="content">${roundToolbar()}${body}</div>`;
 app.innerHTML=`<section class="screen screen-${p.type} environment-${historical||p.type==='summary'?'journal':'caddie'}">${content}${appFooter(p.h)}</section>`;
 const scorecard=document.querySelector('.scorecard-section'),stats=document.querySelector('.round-stats');if(scorecard&&stats)stats.before(scorecard);
 const picker=document.querySelector('#jump');
 picker?.addEventListener('click',showHolePicker);
 picker?.addEventListener('keydown',event=>{
  if(event.altKey||event.ctrlKey||event.metaKey||event.shiftKey)return;
  if(event.key!=='ArrowLeft'&&event.key!=='ArrowRight')return;
  event.preventDefault();
  go(event.key==='ArrowLeft'?-1:1);
  document.querySelector('#jump')?.focus({preventScroll:true});
 });
 document.querySelector('#round-menu')?.addEventListener('click',showRoundMenu);
 document.querySelector('#record-score')?.addEventListener('click',()=>showScore(p.h));
 bindTabs();
 document.querySelectorAll('[data-hole]').forEach(b=>b.onclick=()=>navigate(round.holes.findIndex(h=>h.n===Number(b.dataset.hole))+2));
 const openSummary=document.querySelector('#open-summary');if(openSummary)openSummary.onclick=()=>navigate(pages().length-1);
 const back=document.querySelector('#back-active');if(back)back.onclick=()=>navigate(round.holes.findIndex(h=>h.n===state.activeHole)+2);
 const copy=document.querySelector('#copy-coach');if(copy)copy.onclick=copyForCoach;
 document.querySelector('#exit-home')?.addEventListener('click',exitHome);
 document.querySelector('#library')?.addEventListener('click',showLibrary);
 document.querySelector('#to-game')?.addEventListener('click',()=>navigate(1));
 document.querySelector('#to-hole')?.addEventListener('click',()=>navigate(round.holes.findIndex(h=>h.n===state.activeHole)+2));
 document.querySelector('#resume-round')?.addEventListener('click',resumeRound);
 document.querySelector('#complete-round')?.addEventListener('click',finishRound);
 document.querySelector('#cancel-round')?.addEventListener('click',cancelRound);
 document.querySelector('#history-list')?.addEventListener('click',showHistory);
 document.querySelector('#ask-caddie')?.addEventListener('click',()=>CaddieHandoff.show(memory.active,event=>{const destination=[memory.active,...memory.history].find(r=>r?.id===event.roundId);if(!destination)return false;destination.events.push({...event,order:destination.events.length+1});return saveMemory()}));
 bindPlayPresentation();updateStatus();
}
async function copyForCoach(){
 const button=document.querySelector('#copy-coach'),status=document.querySelector('#copy-status');
 const text=CaddieContext.full(state);
 button.disabled=true;status.textContent='Copying…';
 try{
  if(!navigator.clipboard?.writeText)throw Error('Clipboard unavailable');
  await navigator.clipboard.writeText(text);
  if(!button.isConnected)return;
  status.textContent='Copied';document.querySelector('#copy-fallback').hidden=true;
 }catch{
  if(!button.isConnected)return;
  status.textContent='Select and copy the report below.';
  const box=document.querySelector('#copy-fallback'),input=document.querySelector('#coach-text');
  box.hidden=false;input.value=text;
  const select=()=>{input.focus();input.select();input.setSelectionRange(0,input.value.length)};
  document.querySelector('#select-report').onclick=select;select();
 }finally{button.disabled=false}
}
function redraw(){
 if(!scoreSheet)return;
 const pane=scoreSheet.querySelector('.sheet-body'),y=pane.scrollTop,focused=document.activeElement;
 const selector=focused?.dataset.value!==undefined?`[data-field="${focused.dataset.field}"][data-value="${focused.dataset.value}"]`:focused?.dataset.step?`[data-field="${focused.dataset.field}"][data-step="${focused.dataset.step}"]`:null;
 pane.innerHTML=tracker(scoreHole);bindTracker(scoreHole);updateStatus();
 if(selector)pane.querySelector(selector)?.focus({preventScroll:true});pane.scrollTop=y;
}
function closeScore(advance=false){
 if(!scoreSheet)return;scoreSheet.close();scoreSheet.remove();scoreSheet=null;scoreHole=null;
 if(advance)go(1);
 else{const content=document.querySelector('.content'),y=content.scrollTop;render();document.querySelector('.content').scrollTop=y}
 document.querySelector('#record-score')?.focus({preventScroll:true});
}
function showScore(h){
 scoreHole=h;exactScoreHole=null;scoreSheet=document.createElement('dialog');scoreSheet.id='score-sheet';scoreSheet.className='bottom-sheet';scoreSheet.setAttribute('aria-labelledby','score-title');
 scoreSheet.innerHTML=`<header class="sheet-heading"><h2 id="score-title">Hole ${h.n} · Record score</h2><button id="close-score" aria-label="Close score entry">${icon('close')}</button></header><div class="sheet-body">${tracker(h)}</div><footer class="sheet-footer"><button id="score-done" class="primary">Done</button></footer>`;
 document.body.append(scoreSheet);scoreSheet.showModal();bindTracker(h);updateStatus();
 document.querySelector('#close-score').onclick=()=>closeScore();scoreSheet.addEventListener('cancel',e=>{e.preventDefault();closeScore()});
 document.querySelector('#score-done').onclick=()=>{
  if(!validScoreInputs())return;
  const hasScore=state.results[h.n]?.score!==undefined;
  closeScore(storageOK&&hasScore&&pages()[idx+1]?.type==='hole');
 };
}
function showHolePicker(){
 const dialog=document.createElement('dialog');dialog.className='bottom-sheet';dialog.id='hole-picker';dialog.setAttribute('aria-labelledby','picker-title');
 const viewed=pages()[idx].h.n;
 dialog.innerHTML=`<header class="sheet-heading"><h2 id="picker-title">Choose a hole</h2><button id="close-picker" aria-label="Close hole selection">${icon('close')}</button></header><p class="muted">Tap a hole to jump, or swipe across the hole view to browse.</p><div class="sheet-body">${[0,9].map(start=>`<section class="nine"><h3>${start===0?'Front nine':'Back nine'}</h3><div class="hole-grid">${round.holes.slice(start,start+9).map(h=>`<button data-view-hole="${h.n}" aria-pressed="${h.n===viewed}" aria-label="Hole ${h.n}, par ${h.par}${h.n===state.activeHole?', playing':''}"><b>${h.n}</b><small>${state.results[h.n]?.score??'—'}</small>${h.n===state.activeHole?'<span class="playing-dot" aria-hidden="true"></span>':''}</button>`).join('')}</div></section>`).join('')}</div><p class="muted">Dot = playing hole · lower number = recorded score</p>`;
 const close=()=>{dialog.close();dialog.remove();document.querySelector('#jump')?.focus({preventScroll:true})};
 document.body.append(dialog);dialog.showModal();dialog.querySelector('#close-picker').onclick=close;dialog.addEventListener('cancel',e=>{e.preventDefault();close()});
 dialog.querySelectorAll('[data-view-hole]').forEach(b=>b.onclick=()=>{const n=Number(b.dataset.viewHole);close();navigate(round.holes.findIndex(h=>h.n===n)+2);document.querySelector('#jump')?.focus({preventScroll:true})});
}
function showRoundMenu(){
 const dialog=document.createElement('dialog');dialog.className='bottom-sheet';dialog.id='round-sheet';dialog.setAttribute('aria-labelledby','round-title');
 dialog.innerHTML=`<header class="sheet-heading"><h2 id="round-title">Your round</h2><button id="close-round-menu" aria-label="Close round menu">${icon('close')}</button></header><div class="sheet-body menu-items"><button data-section="0">Course Overview</button><button data-section="1">Game Plan</button><button data-section="${round.holes.findIndex(h=>h.n===state.activeHole)+2}">Current Hole ${state.activeHole}</button><button data-section="${pages().length-1}">Round Summary</button><button id="menu-home">Exit to Home</button></div>`;
 const close=()=>{dialog.close();dialog.remove();document.querySelector('#round-menu')?.focus({preventScroll:true})};document.body.append(dialog);dialog.showModal();
 dialog.querySelector('#close-round-menu').onclick=close;dialog.addEventListener('cancel',e=>{e.preventDefault();close()});
 dialog.querySelectorAll('[data-section]').forEach(b=>b.onclick=()=>{close();navigate(Number(b.dataset.section))});dialog.querySelector('#menu-home').onclick=()=>{close();exitHome()};
}

function syncChoices(){
 document.querySelectorAll('[data-value]').forEach(b=>{
  const input=document.querySelector('[data-number="'+b.dataset.field+'"]');if(!input)return;
  const value=Number(input.value),choice=Number(b.dataset.value);
  const selected=input.value!==''&&(b.dataset.scorePlus?value>=choice:b.dataset.field==='putts'&&choice===3?value>=3:b.dataset.field==='penalties'&&choice===2?value>=2:value===choice);
  b.setAttribute('aria-pressed',String(selected));b.classList.toggle('active',selected);
 });
}
function validScoreInputs(){for(const input of scoreSheet.querySelectorAll('input'))if(!input.reportValidity())return false;return true}
function bindTracker(h){
 const result=()=>state.results[h.n]||(state.results[h.n]={});
 let before={...(state.results[h.n]||{})};
 const saveResult=()=>{state.activeHole=RoundResults.afterEntry(round.holes,state.activeHole,h.n,before,result());CaddieMemory.trackCompletion(state,h.n,before,result());before={...result()};persist();const label=document.querySelector('.active-context');if(label)label.textContent=holeContext(h)};
 document.querySelectorAll('[data-value]').forEach(b=>b.onclick=()=>{if(!validScoreInputs())return;const f=b.dataset.field;const v=f==='tee'?b.dataset.value:f==='gir'?b.dataset.value==='true':Number(b.dataset.value);const r=result();if(b.getAttribute('aria-pressed')==='true'){delete r[f];if(f==='score')exactScoreHole=null}else{r[f]=v;if(f==='score')exactScoreHole=b.dataset.scorePlus?h.n:null}saveResult();redraw()});
 document.querySelectorAll('[data-step]').forEach(b=>b.onclick=()=>{if(!validScoreInputs())return;const f=b.dataset.field,r=result(),min=f==='score'?1:f==='putts'?3:2;r[f]=Math.max(min,(r[f]??(f==='score'?h.par:min))+Number(b.dataset.step));saveResult();redraw()});
 document.querySelectorAll('[data-number]').forEach(input=>input.oninput=()=>{const r=result(),v=Number(input.value);if(input.validity.badInput){input.setCustomValidity('Enter a whole number');input.reportValidity();return}if(input.value===''){delete r[input.dataset.number];input.setCustomValidity('')}else if(Number.isSafeInteger(v)&&v>=Number(input.min)){r[input.dataset.number]=v;input.setCustomValidity('')}else {input.setCustomValidity('Enter a whole number of at least '+input.min);input.reportValidity();return}saveResult();syncChoices()});
 document.querySelector('#note').oninput=e=>{result().note=e.target.value;saveResult()};
}
function navigate(n){if(historical)return;exactScoreHole=null;idx=n;state.page=idx;persist();render()}
function go(d){if(!round||screenMode!=='round'||historical||document.querySelector('dialog[open]'))return;
 const ps=pages(),p=ps[idx];if(p.type!=='hole')return;
 const next=idx+d;
 if(ps[next]?.type!=='hole')return;
 if(d===1)state.activeHole=RoundResults.afterAdvance(round.holes,state.results,state.activeHole,p.h.n);
 navigate(next);
}
function bindHoleSwipe(content){
 const stage=content.parentElement,motion=matchMedia('(prefers-reduced-motion: reduce)');
 const passive={passive:true};
 let touch=null,preview=null,direction=0,offset=0,settling=false;
 const transform=x=>'translate3d('+x+'px,0,0)';
 function clear(){
  preview?.remove();preview=null;direction=0;offset=0;settling=false;
  content.style.transform='';stage.classList.remove('swipe-active');
 }
 function move(dx){
  const d=dx<0?1:-1,width=stage.clientWidth;
  if(d!==direction){
   preview?.remove();preview=null;direction=d;
   const target=pages()[idx+d];
   if(target?.type==='hole'){
    const active=d===1?RoundResults.afterAdvance(round.holes,state.results,state.activeHole,pages()[idx].h.n):state.activeHole;
    preview=document.createElement('div');preview.className='content hole-preview';
    preview.inert=true;preview.setAttribute('aria-hidden','true');
    preview.innerHTML=holePanel(target.h,idx+d,active);
    preview.querySelectorAll('[id]').forEach(el=>el.removeAttribute('id'));
    stage.append(preview);
   }
  }
  offset=preview?Math.max(-width,Math.min(width,dx)):dx/(4+Math.abs(dx)/width);
  content.style.transform=transform(offset);
  if(preview)preview.style.transform=transform(offset+direction*width);
  stage.classList.add('swipe-active');
 }
 function settle(advance,speed=0){
  if(!offset&&!preview){clear();return}
  settling=true;
  const width=stage.clientWidth,d=direction,finish=advance?-d*width:0;
  const duration=Math.max(110,Math.min(245,80+Math.abs(finish-offset)/Math.max(1.65,speed*1.5)));
  const options={duration,easing:'cubic-bezier(.18,.78,.22,1)',fill:'forwards'};
  const slide=(el,from,to)=>el.animate([{transform:transform(from)},{transform:transform(to)}],options);
  const outgoing=slide(content,offset,finish);
  const incoming=preview&&slide(preview,offset+d*width,finish+d*width);
  outgoing.finished.then(()=>{if(advance&&content.isConnected)go(d)},()=>{}).finally(()=>{
   outgoing.cancel();incoming?.cancel();clear();
  });
 }
 content.addEventListener('touchstart',event=>{
  if(settling)return;
  if(event.touches.length!==1){touch=null;settle(false);return}
  if(event.target.closest('button,a,input,select,textarea,label'))return;
  const point=event.touches[0];
  // Leave the screen edges to iOS and Safari gestures.
  if(point.clientX<24||point.clientX>innerWidth-24)return;
  touch={point,x:point.clientX,time:event.timeStamp,velocity:0,dragging:false};
 },passive);
 content.addEventListener('touchmove',event=>{
  if(!touch)return;
  if(event.touches.length!==1){touch=null;settle(false);return}
  const point=event.touches[0],dx=point.clientX-touch.point.clientX,dy=point.clientY-touch.point.clientY;
  if(!touch.dragging){
   if(Math.abs(dy)>16&&Math.abs(dy)>Math.abs(dx)){touch=null;return}
   if(Math.abs(dx)<12||Math.abs(dx)<=1.5*Math.abs(dy))return;
   touch.dragging=true;
  }
  const elapsed=event.timeStamp-touch.time;
  if(elapsed>0)touch.velocity=(point.clientX-touch.x)/elapsed;
  touch.x=point.clientX;touch.time=event.timeStamp;
  if(!motion.matches&&content.animate)move(dx);
 },passive);
 content.addEventListener('touchcancel',()=>{if(touch){touch=null;settle(false)}},passive);
 content.addEventListener('touchend',event=>{
  const origin=touch;touch=null;
  const end=event.changedTouches[0];
  if(!origin)return;
  if(event.touches.length||!end||end.identifier!==origin.point.identifier){settle(false);return}
  const dx=end.clientX-origin.point.clientX,dy=end.clientY-origin.point.clientY;
  const horizontal=Math.abs(dx)>1.5*Math.abs(dy);
  if(motion.matches||!content.animate){
   clear();if(horizontal&&Math.abs(dx)>=56)go(dx<0?1:-1);return;
  }
  if(!horizontal){settle(false);return}
  const speed=event.timeStamp-origin.time<90?origin.velocity*Math.sign(dx):0;
  const flick=Math.abs(dx)>=44&&speed>.45;
  const farEnough=Math.abs(dx)>=Math.min(110,stage.clientWidth*.24);
  if(!origin.dragging&&!farEnough){settle(false);return}
  move(dx);settle(Boolean(preview)&&(farEnough||flick),speed);
 },passive);
}
function fitViewport(){
 const viewport=window.visualViewport;if(!viewport)return;
 const root=document.documentElement;
 const editing=document.activeElement?.matches('dialog input,dialog textarea');
 root.style.setProperty('--visual-height',viewport.height+'px');
 root.style.setProperty('--keyboard-bottom',Math.max(0,innerHeight-viewport.height-viewport.offsetTop)+'px');
 if(editing)document.activeElement.scrollIntoView({block:'nearest'});
}
if(navigator.standalone===true)document.documentElement.classList.add('standalone');
window.visualViewport?.addEventListener('resize',fitViewport);window.visualViewport?.addEventListener('scroll',fitViewport);fitViewport();
if('serviceWorker'in navigator)navigator.serviceWorker.register('./service-worker.js',{updateViaCache:'none'}).catch(console.error);
init();
