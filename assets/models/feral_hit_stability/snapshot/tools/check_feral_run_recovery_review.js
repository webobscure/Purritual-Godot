// Offline control/target checks. No browser, network, or DOM rendering claim.
const fs = require('fs');
const path = require('path');
const vm = require('vm');
const root = path.resolve(__dirname, '..', 'assets/models/feral_run_recovery/review');
const html = fs.readFileSync(path.join(root, 'index.html'), 'utf8');
const targets = new Set();
const defaults = {res: '800x600', view: 'side', kind: 'clean', experiment: 'control', phaseView: 'side', gridView: 'grid'};
const elements = new Map();
function element(id) {
  if (elements.has(id)) return elements.get(id);
  const attrs = {};
  const el = {
    value: defaults[id] || '', currentTime: 0, duration: 120, readyState: 1, paused: true,
    children: [], classList: {toggle() {}},
    getAttribute(key) { return attrs[key]; }, setAttribute(key, value) { attrs[key] = value; },
    pause() { this.paused = true; }, play() { this.paused = false; return Promise.resolve(); },
    addEventListener() {}, appendChild(child) { this.children.push(child); },
    set src(filename) {
      if (!fs.existsSync(path.join(root, filename))) throw new Error(`Missing video: ${filename}`);
      targets.add(filename); attrs.src = filename;
    },
  };
  elements.set(id, el);
  return el;
}
const context = vm.createContext({document: {getElementById: element, createElement: () => element(Symbol()), addEventListener() {}}});
vm.runInContext(html.split('<script>')[1].split('</script>')[0], context);
function select(id, value) { const el = element(id); el.value = value; el.onchange(); }
function assert(value, message) { if (!value) throw new Error(message); }
for (const res of ['800x600', '1280x720']) {
  select('res', res);
  for (const kind of ['clean', 'marked', 'slow']) {
    select('kind', kind);
    for (const view of ['side', 'threequarter', 'arena', 'grid']) {
      select('view', view);
      element('main').currentTime = 3;
      element('control').onclick();
      assert(element('main').currentTime === 3, 'Control toggle loses review time');
      element('fixed').onclick();
      assert(element('main').currentTime === 3, 'Fixed toggle loses review time');
    }
    for (const rev of ['control', 'no_search', 'no_holds', 'neither', 'fixed', 'raw_run']) select('experiment', rev);
    for (const view of ['side', 'arena']) select('phaseView', view);
    for (const view of ['grid', 'overview']) select('gridView', view);
    for (const button of element('phaseButtons').children) button.onclick();
    assert(element('phaseVideo').currentTime > 34, 'Last phase jump is wrong');
  }
}
select('kind', 'clean'); element('main').currentTime = 2.7;
select('kind', 'slow'); assert(Math.abs(element('main').currentTime - 5.4) < 1e-9, 'Half speed changes source time');
select('kind', 'marked'); assert(Math.abs(element('main').currentTime - 2.7) < 1e-9, 'Normal speed changes source time');
element('jump').onclick(); assert(element('main').currentTime === 1.7 && !element('main').paused, 'Event jump/play is wrong');
assert(targets.size === 90, `Expected 90 targets, got ${targets.size}`);
console.log('OFFLINE_REVIEW_CONTROLS_PASS · 90 video targets · time/speed/phase controls');
