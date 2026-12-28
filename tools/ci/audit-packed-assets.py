#!/usr/bin/env python3
"""Inventory verified actual PCK asset bytes and their documented source basis.

This is a distribution-content gate, not a legal-rights guarantee. Require a
reviewed explicit basis for every distinct packed asset; generated/imported
resource paths must be attributable to their reviewed import remaps. The pinned
structural verifier still checks every entry's path, extent and MD5 first.
"""
from __future__ import annotations
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import re
import struct

HERE=Path(__file__).resolve().parent
spec=importlib.util.spec_from_file_location('archive_verifier',HERE/'verify-desktop-archives.py')
verifier=importlib.util.module_from_spec(spec);spec.loader.exec_module(verifier)
CC='CC BY 3.0 source derivative; credit Jonas Dichelle; see CREDITS_LICENSE_AUDIT.md; original LICENSE.html preservation outstanding'
PROJECT='Project-authored procedural asset; repository design/build provenance (not independent authorship certification)'
LOGO='assets/ui/purritual_mark.svg.import'
SCORE={f'assets/audio/score/{name}.ogg.import' for name in ('threshold','ashen_crown','first_breath')}
ASSETS={
 **{path:PROJECT+'; original score, additive synthesis and composed events in tools/audio/render_ritual_score.py; no external samples' for path in SCORE},
 LOGO:PROJECT+'; exact original landing-page mark, see TITLE_MENU.md',
 'assets/models/cats/c2_cat/export/c2_cat.glb.import':CC,
 'assets/models/cats/c2_cat/export/ground_footfalls.res':CC+'; four non-destructive gait takes, see FELINE_FOOTFALLS.md',
 'assets/models/cats/c2_cat/export/c2_coat_mask.png.import':CC+' (source calico-zone mask)',
 'assets/models/cats/c2_cat/export/orange_tabby_mask.png.import':PROJECT+'; adapted to C2 source UV layout',
 'assets/models/cats/c2_cat/export/ritual_feline_detail.png.import':PROJECT+'; adapted to C2 source UV layout',
 'assets/models/cats/unbinding/export/bengal_pigment.png.import':PROJECT+'; original procedural Bengal pigment adapted to documented C2 UV, build_unbinding_masks.py',
 'assets/models/cats/unbinding/export/sphynx_pigment.png.import':PROJECT+'; original procedural Sphynx skin pigment adapted to documented C2 UV, build_unbinding_masks.py',
 'assets/models/cats/common_cat/export/common_cat.glb.import':PROJECT+'; COMMON_CAT_RIG.md',
 'assets/models/cultist/export/cultist.glb.import':PROJECT+'; D12 cultist design/build reports',
 'assets/models/processional/export/actors.res':PROJECT+'; original processional_sculpt.gd geometry, baked by bake_processional_meshes.gd',
 'assets/models/feral_hit/export/feral_hit_ash.glb.import':PROJECT+'; D13 Feral refinement/build reports',
 'assets/models/feral_readability/export/feral_ash.glb.import':PROJECT+'; D13 Feral variants',
 'assets/models/feral_readability/export/feral_crowd.glb.import':PROJECT+'; D13 Feral variants',
 'assets/models/feral_readability/export/feral_current.glb.import':PROJECT+'; D13 Feral variants',
 'assets/models/feral_readability/export/feral_slate.glb.import':PROJECT+'; D13 Feral variants',
 'assets/models/great_one/export/great_one.glb.import':PROJECT+'; GREAT_ONE_MODEL.md, boss art revision',
 'assets/models/great_one/export/boss_feline_anatomy.res':PROJECT+'; original sculpt_natural_boss_breeds.py surfaces and shared species atlases',
 'assets/models/great_one/oracle/oracle_natural.glb.import':PROJECT+'; original offline Sphynx sculpt, build_natural_ritual_bosses.py',
 'assets/models/great_one/bengal/bengal_coat.png.import':PROJECT+'; BENGAL_HUNTRESS_MODEL.md',
 'assets/models/great_one/export/great_one_Original_Fold_FurMicrograin.png.import':PROJECT+'; original boss art revision',
 **{f'assets/audio/districts/{name}.res':PROJECT+'; AUDIO_MIX.md, original nonmusical generated PCM' for name in ('forest','graveyard','ruins','swamp')},
}
HISTORICAL_MISSING=SCORE|{LOGO,'assets/models/cats/c2_cat/export/ground_footfalls.res','assets/models/processional/export/actors.res','assets/models/cats/unbinding/export/bengal_pigment.png.import','assets/models/cats/unbinding/export/sphynx_pigment.png.import','assets/models/cats/c2_cat/export/ritual_feline_detail.png.import','assets/models/great_one/export/great_one_Original_Fold_FurMicrograin.png.import','assets/models/great_one/oracle/oracle_natural.glb.import','assets/models/great_one/export/boss_feline_anatomy.res'}


def entries(data):
    # Already validated by the pinned structural verifier. This second read
    # intentionally exposes no entry payload to the output, except path remaps.
    _,_,_,_,_,_,base,at=struct.unpack_from('<4s5I2Q',data)
    count,=struct.unpack_from('<I',data,at);at+=4
    result={}
    for _ in range(count):
        n,=struct.unpack_from('<I',data,at);at+=4
        key=data[at:at+n].rstrip(b'\0').decode('utf-8');at+=n
        off,size,_,_=struct.unpack_from('<QQ16sI',data,at);at+=36
        result[key]=data[base+off:base+off+size]
    return result


def audit(pck, historical=False):
    data=pck.read_bytes();structural=verifier.check_pck(data);files=entries(data)
    actual={x for x in files if x.startswith('assets/')}
    expected=set(ASSETS)-(HISTORICAL_MISSING if historical else set())
    verifier.require(actual==expected, 'unreviewed/missing packed asset: new='+str(sorted(actual-expected))+' missing='+str(sorted(expected-actual)))
    assets=[];import_targets=set()
    for name in sorted(actual):
        paths=[]
        if name.endswith('.import'):
            paths=[s.decode('utf-8') for s in re.findall(rb'^path(?:\.[A-Za-z0-9_]+)?="res://([^"\r\n]+)"',files[name],flags=re.MULTILINE)]
            verifier.require(bool(paths) and all(t in files and t.startswith('.godot/imported/') for t in paths),'unreviewed asset target: '+name)
            import_targets.update(paths)
        assets.append({'logical_path':name,'basis':ASSETS[name], 'sha256':hashlib.sha256(files[name]).hexdigest(),
                       'imported':[{'path':t,'sha256':hashlib.sha256(files[t]).hexdigest()} for t in paths]})
    verifier.require(import_targets=={x for x in files if x.startswith('.godot/imported/')},'orphan/unreviewed imported resource')
    allowed_top={'.godot','assets','project.binary','scenes','scripts','shaders'}
    verifier.require(all(x.split('/')[0] in allowed_top for x in files),'unexpected packed top-level contents')
    # Only a path inventory, not a claim that arbitrary code has no secrets.
    forbidden_names={'.env','.disposable-journey','language.cfg','accessibility_v1.json','controls_v1.json','bestiary_v1.json','run_history.json','personal_trials.json','grimoire_cover.json','profile_transfer.json'}
    verifier.require(not any(Path(x).name.lower() in forbidden_names or x.lower().endswith(('.pem','.p12','.key','.kdbx','.env','.log','.zip','.tar.gz')) for x in files),'unexpected credential/profile/archive/log path')
    if not historical:
        verifier.require({'scripts/ui/credits_page.gd.remap','scripts/ui/credits_page.gdc','scripts/ui/pause_menu.gdc','scripts/ui/title_menu.gdc','scenes/ui/title_menu.tscn.remap','scenes/presentation/intro_cinematic.tscn.remap',
                          'scripts/weapons/ash_katana.gdc','scripts/presentation/ash_katana_mesh.gdc',
                          'scripts/presentation/unbinding/unbinding.gdc','scripts/presentation/unbinding/ordinary_feline.gdc',
                          'scripts/presentation/unbinding/breed_pose.gdc','scripts/presentation/unbinding/stage_floor.gdshader',
                          'scripts/presentation/unbinding/sphynx_skin.gdshader'}<=files.keys(),'credits, title, prologue, katana or breed epilogue not packaged')
    return {'historical_reference':historical,'pck_sha256':structural['sha256'],'entries':structural['entries'],'compiled_scripts':structural['compiled_scripts'],'compiled_scenes':structural['compiled_scenes'],
            'credits_present':'scripts/ui/credits_page.gdc' in files,'logical_assets':len(assets),'import_targets':len(import_targets),'assets':assets,
            'other_resources':'Project gameplay, UI, shader, translations and scene data; Godot generated imports and compiled code. System fonts selected at runtime, no font files shipped. Engine executable and platform template notices are available via runtime Engine APIs.',
            'scope':'Actual PCK path, digest and declared provenance inventory only; no source/review/tests/profiles/credential-named files. Missing original license HTML is an unresolved provenance retention task, not legal clearance.'}

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('pck',type=Path);parser.add_argument('--historical-092',action='store_true');parser.add_argument('--report',type=Path)
    args=parser.parse_args();report=audit(args.pck,args.historical_092)
    if args.report:args.report.write_text(json.dumps(report,indent=2,ensure_ascii=False)+'\n')
    print(f"PACKED ASSET AUDIT PASS: {report['logical_assets']} reviewed assets, {report['import_targets']} imported resources, {report['entries']} entries, credits={report['credits_present']}, pck={report['pck_sha256']}")
