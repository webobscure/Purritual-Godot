#!/usr/bin/env python3
"""Synthetic historical save fixtures. No player saves or historical runtime claims.
D23 contract: public a6ed705 scripts/bestiary/profile.gd, catalog.gd,
scripts/i18n/language.gd, scripts/ui/first_run_guide.gd, project.godot.
Later V1 settings contract: archived 144b368 scripts/core/{input_setup,accessibility}.gd.
Modern mixed sidecars use the corresponding 071–078 V1 production contracts.
"""
import json, pathlib, sys
base, port, case = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3]
assert (base / '.disposable-journey').is_file(), 'disposable profile required'
port.mkdir(parents=True, exist_ok=True)
def js(data): return json.dumps(data, ensure_ascii=False, separators=(',', ':'))+'\n'
paths = dict(accessibility='accessibility_v1.json', controls='controls_v1.json',language='language.cfg',guide='first_run_guide.cfg',archive='field_bestiary.json',reading='field_bestiary.json.reading.json',regions='field_bestiary.json.regions.json',history='run_history.json',trials='personal_trials.json',cover='grimoire_cover.json',outbox='achievement_delivery.json',local_sink='achievement_local_sink.json')
v1 = ['FIELD_ARCHIVIST_V1','FIELD_FIVE_OFFERINGS_V1','FIELD_FOUR_ADVERSARIES_V1','FIELD_GODFALL_V1']
stamps={f'cat/{name}_cat':7 for name in ['normal','fat','black','ghost','golden']}
stamps.update({'enemy/'+name:9 for name in ['shadow_creature','fast_shadow','skeleton_cultist','tiny_demon']})
stamps.update({'boss/great_one':9,'boss/veiled_oracle':9,'future/opaque':1})
legacy={
 'archive':js(dict(version=1,stamps=stamps)),
 'language':'[interface]\nlanguage="ru"\n\n[legacy]\nopaque="сохранить язык"\n',
 'guide':'[guide]\nseen=true\n\n[legacy]\nopaque="сохранить книгу"\n',
}
controls=dict(version=1, keys=dict(move_up=73,move_down=83,move_left=65,move_right=68,interact=69,attack=32,ritual_cast=67,dash=4194325,spectral_leash=81,spectral_decoy=70,pause=4194305),mouse=dict(attack=3,ritual_cast=2))
access=dict(version=1,large_text=True,large_cursor=False,reduced=True,volume_master=39,opaque={'nested':'старый V1','n':7})
if case != 'd23': legacy.update(accessibility=js(access),controls=js(controls))
# D23 never had these files. Mixed fault cases represent a later device which
# has kept the D23 facts while explicitly acquiring the modern separate saves.
if case in ['recovery','force','interrupted']:
    legacy.update(
        reading=js(dict(version=1,read=['cat/normal_cat','future/opaque'])),
        regions=js(dict(version=1,visited=['region/forest','region/unknown_future'],opaque='регион')),
        history=js(dict(version=1,next_ordinal=2,results=[dict(ordinal=1,outcome='DEFEAT',elapsed_ms=1000,district_id='forest',offerings=1,manual_deliveries=1,boss_id='',run_seed='9007199254740993',run_mode=1,last_attacker='',last_wound='',report_line='PURRITUAL version=compat-fixture')])),
        trials=js(dict(version=1,selected=dict(no_dash=False,three_hand_offerings=False,no_wounds=False),last={})),
        cover=js(dict(version=1,unlocked=False,selected='original',opaque='книга')),
        outbox=js(dict(version=1,backend='local_preview_v1',pending=[],acknowledged=v1)),
        local_sink=js(dict(version=1,backend='local_preview_v1',accepted=v1)),
    )
for key,data in legacy.items(): (base/paths[key]).write_text(data,encoding='utf-8')
if case in ['force','interrupted']:
    (base/(paths['accessibility']+'.bak')).write_text(js(dict(version=1,large_text=False,volume_master=18)),encoding='utf-8')
    (base/(paths['archive']+'.tmp')).write_text(legacy['archive'],encoding='utf-8')
    (base/(paths['archive']+'.bak')).write_text(js(dict(version=1,stamps={'cat/normal_cat':1,'future/opaque':1})),encoding='utf-8')
if case=='recovery':
    # Genuine preexisting interrupted file rotation: missing accessibility
    # primary with valid staged donor; malformed controls primary with valid
    # previous primary; history latest ordinal staged, older backup intact.
    (base/(paths['accessibility']+'.new')).write_text(legacy['accessibility'],encoding='utf-8')
    (base/paths['accessibility']).unlink()
    (base/(paths['controls']+'.bak')).write_text(legacy['controls'],encoding='utf-8')
    (base/paths['controls']).write_text('{"interrupted":',encoding='utf-8')
    (base/(paths['history']+'.new')).write_text(legacy['history'],encoding='utf-8')
    (base/(paths['history']+'.bak')).write_text(js(dict(version=1,next_ordinal=1,results=[])),encoding='utf-8')
    (base/paths['history']).unlink()
if case=='future':
    future=js(dict(version=2,stamps={'future/opaque':7},metadata={'never':'downgrade'}))
    (base/(paths['archive']+'.bak')).write_text(future,encoding='utf-8')
    (base/'bestiary_test_080_compat.json.bak').write_text(future,encoding='utf-8')
(base/'unrelated-local.json').write_text(js({'untouched':'личное тестовое поле'}),encoding='utf-8')
# Explicitly named headless recorder copy, never allow the actual F5 recorder
# to use default player paths. Storage migration authority checked on originals.
(base/'bestiary_test_080_compat.json').write_text(legacy['archive'],encoding='utf-8')
# Imported snapshot changes old locale/settings and preserves all old archive bits.
# A distinct supported Briar seen fact is a storage fixture, not a played defeat.
incoming=dict(
    accessibility=js(dict(access,volume_master=72,large_text=False,reduced=False)),
    controls=js(controls),
    language=legacy['language'].replace('language="ru"','language="en"'),
    archive=js(dict(version=1,stamps=dict(stamps,**{'boss/briar_regent':1}))),
)
if case in ['force','interrupted']:
    incoming['history']=js(dict(version=1,next_ordinal=1,results=[]))
# Note archive remains original four fixed milestone facts, only extra seen.
bundle=dict(version=1,format='purritual-local-profile',files=[dict(id=k,text=v) for k,v in incoming.items()])
(port/'incoming.json').write_text(js(bundle),encoding='utf-8')

def tracked():return {p.name:p.read_bytes().hex() for p in base.iterdir() if p.is_file() and p.name!='.disposable-journey' and not p.name.startswith('bestiary_test_080_compat')}
(port/'old-bytes.json').write_text(js(tracked()),encoding='utf-8')
if case=='recovery':
    expected=tracked()
    expected[paths['accessibility']]=expected[paths['accessibility']+'.new']
    expected[paths['controls']+'.corrupt']=expected[paths['controls']]
    expected[paths['controls']]=expected[paths['controls']+'.bak']
    expected[paths['history']]=expected[paths['history']+'.new']
    (port/'healed-bytes.json').write_text(js(expected),encoding='utf-8')
(port/'incoming-bytes.json').write_text(js({paths[k]:v.encode().hex() for k,v in incoming.items()}),encoding='utf-8')
