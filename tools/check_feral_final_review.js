// Offline UI logic only: no browser rendering/perceptual motion claim.
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const root = path.resolve(__dirname, '..', 'assets/models/feral_final_review/review');
const html = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
const defaults = {phase:'0.18',view:'arena',res:'800x600',speed:'1',lane:'clear'};
const elements = new Map(), targets = new Set();
function el(id) {
 if(elements.has(id)) return elements.get(id);
 const attrs = {};
 const value = {value:defaults[id]||'',currentTime:0,duration:120,readyState:1,paused:true,playbackRate:1,
  classList:{toggle(){}},getAttribute(k){return attrs[k];},
  pause(){this.paused=true;},play(){this.paused=false;return Promise.resolve();},addEventListener(){},
  set src(name){if(!fs.existsSync(path.join(root,name)))throw new Error('Missing '+name);targets.add(name);attrs.src=name;},
  set href(name){if(!fs.existsSync(path.join(root,name)))throw new Error('Missing link '+name);attrs.href=name;}
 };
 elements.set(id,value);return value;
}
const context=vm.createContext({document:{getElementById:el}});
vm.runInContext(html.split('<script>')[1].split('</script>')[0],context);
function check(v,message){if(!v)throw new Error(message);}
function select(id,value){el(id).value=String(value);el(id).onchange();}
check(el('main').playbackRate===1&&el('reelVideo').playbackRate===1,'Initial playback must be 1x');
for(const res of ['800x600','1280x720']){
 select('res',res);
 for(const phase of [.02,.18,.36,.54,.72,.90]){
  select('phase',phase);
  check(el('main').currentTime===0,'Phase selection must start clean');
  for(const view of ['side','threequarter','arena','arena_clear']){
   el('main').currentTime=2.7;select('view',view);check(el('main').currentTime===2.7,'View switching loses time');
   el('stride').onclick();check(el('main').currentTime===2.5&&!el('main').paused,'Stride jump/play');
  }
 }
}
for(const lane of ['clear','original'])select('lane',lane);
select('speed',.5);check(el('main').playbackRate===.5&&el('reelVideo').playbackRate===.5,'Half speed toggle');
select('speed',1);el('start').onclick();check(el('main').currentTime===0&&el('main').playbackRate===1,'Normal restart');
check(targets.size===50,`Expected 48 clips + 2 reels, got ${targets.size}`);
console.log('FINAL_OFFLINE_CONTROLS_PASS · 48 clips + 2 reels · source links · speed/time controls');
