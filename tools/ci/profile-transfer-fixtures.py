"""Synthetic disposable profiles only; never invoked by game."""
import json, pathlib, sys
base, port, locale = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), sys.argv[3]
base.mkdir(parents=True, exist_ok=True)
port.mkdir(parents=True, exist_ok=True)
def js(data): return json.dumps(data, ensure_ascii=False, separators=(",",":"))+"\n"
paths={
    "accessibility":"accessibility_v1.json","controls":"controls_v1.json","language":"language.cfg","guide":"first_run_guide.cfg",
    "archive":"field_bestiary.json","reading":"field_bestiary.json.reading.json","regions":"field_bestiary.json.regions.json",
    "history":"run_history.json","trials":"personal_trials.json","cover":"grimoire_cover.json",
    "outbox":"achievement_delivery.json","local_sink":"achievement_local_sink.json"}
old={
    "accessibility":js(dict(version=1,reduced=False,large_text=False,large_cursor=False,volume_master=72,opaque="старое")),
    "controls":js(dict(version=1,keys=dict(move_up=87,move_down=83,move_left=65,move_right=68,interact=69,attack=32,ritual_cast=67,dash=4194325,spectral_leash=81,spectral_decoy=70,pause=4194305),mouse=dict(attack=1,ritual_cast=2))),
    "language":f'[interface]\nlanguage="{locale}"\n',
    "guide":'[guide]\nseen=true\n',
    "archive":js(dict(version=1,stamps={"cat/normal_cat":1,"future/opaque":9})),
    "reading":js(dict(version=1,read=["cat/normal_cat"])),
    "regions":js(dict(version=1,visited=["region/forest"],opaque="keep")),
    "history":js(dict(version=1,results=[],next_ordinal=1)),
    "trials":js(dict(version=1,selected=dict(no_dash=False,three_hand_offerings=False,no_wounds=False),last={})),
    "cover":js(dict(version=1,unlocked=False,selected="original",opaque="keep")),
    "outbox":js(dict(version=1,backend="local_preview_v1",pending=[],acknowledged=["FIELD_ARCHIVIST_V1"])),
    "local_sink":js(dict(version=1,backend="local_preview_v1",accepted=["FIELD_ARCHIVIST_V1"])),
}
for key, data in old.items(): (base/paths[key]).write_text(data,encoding="utf-8")
# Existing successful prior backups + one obsolete supported staged copy.
(base/(paths["accessibility"]+".bak")).write_text(js(dict(version=1,volume_master=50)),encoding="utf-8")
(base/(paths["archive"]+".tmp")).write_text(js(dict(version=1,stamps={"cat/normal_cat":1})),encoding="utf-8")
(base/"unrelated.json").write_text('{"never":"exported or changed"}\n',encoding="utf-8")
new={
    "accessibility":js(dict(version=1,reduced=True,large_text=True,large_cursor=False,volume_master=37,opaque="новое")),
    "language":f'[interface]\nlanguage="{"ru" if locale=="en" else "en"}"\n',
    "archive":js(dict(version=1,stamps={"cat/normal_cat":7,"future/opaque":9})),
    "history":js(dict(version=1,next_ordinal=2,results=[dict(ordinal=1,outcome="DEFEAT",elapsed_ms=1000,district_id="forest",offerings=1,manual_deliveries=1,boss_id="",run_seed="9007199254740993",run_mode=1,last_attacker="",last_wound="",report_line="PURRITUAL version=fixture")]))
}
# RU exercises all twelve owner schemas through early startup, EN a
# deliberately partial bundle that must leave the other eight intact.
if locale=="ru":
    new.update({
        "controls":js(dict(version=1,keys=dict(move_up=87,move_down=83,move_left=65,move_right=68,interact=84,attack=32,ritual_cast=67,dash=4194325,spectral_leash=81,spectral_decoy=70,pause=4194305),mouse=dict(attack=1,ritual_cast=3))),
        "guide":'[profile]\nversion=1\n[guide]\nseen=true\n',
        "reading":js(dict(version=1,read=["cat/normal_cat","future/opaque"])),
        "regions":js(dict(version=1,visited=["region/forest","region/ruins"],opaque="new opaque")),
        "trials":js(dict(version=1,selected=dict(no_dash=True,three_hand_offerings=False,no_wounds=False),last={})),
        "cover":js(dict(version=1,unlocked=True,selected="moonbound",opaque="new")),
        "outbox":js(dict(version=1,backend="local_preview_v1",pending=[],acknowledged=["FIELD_ARCHIVIST_V1","FIELD_GODFALL_V1"])),
        "local_sink":js(dict(version=1,backend="local_preview_v1",accepted=["FIELD_ARCHIVIST_V1","FIELD_GODFALL_V1"])),
    })
def bundle(entries): return dict(format="purritual-local-profile",version=1,files=[dict(id=k,text=v) for k,v in entries.items()])
(port/"import.json").write_text(js(bundle(new)),encoding="utf-8")
(port/"malformed.json").write_text('{"broken":',encoding="utf-8")
(port/"future.json").write_text(js(dict(bundle(new),version=2)),encoding="utf-8")
(port/"unknown.json").write_text(js(bundle({"../field_bestiary":new["archive"]})),encoding="utf-8")
(port/"duplicate.json").write_text(js(dict(bundle(new),files=[dict(id="archive",text=new["archive"])]*2)),encoding="utf-8")
(port/"pair.json").write_text(js(bundle({"local_sink":js(dict(version=1,backend="local_preview_v1",accepted=[]))})),encoding="utf-8")
(port/"old-profile.json").write_text(js({str(p.relative_to(base)):p.read_bytes().hex() for p in base.iterdir() if p.is_file() and p.name!=".disposable-journey"}),encoding="utf-8")
(port/"new-profile.json").write_text(js({paths[k]:v.encode().hex() for k,v in new.items()}),encoding="utf-8")
