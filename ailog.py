"""Squad Tactics AI log: build.py packs the ZScript this makes (zscript/squad_ailog.zs). Off until the player turns on
sqai_log (Squad Tactics AI > Miscellaneous). Every tic it compares each living marine's Squad Tactics fields with the
last tic and writes a line per change, only to the engine log file (nothing on screen or in the console).
New behaviour worth tracking = one row in FIELDS."""
import os, re, glob

# kind: state = log every change (names), stamp = level.time field newly set, count = went up, flag = bool on/off, actor = who,
# burst = level.time stamp logged only after BURST_GAP tics without one (first launch of a burst)
BURST_GAP = 17  # tics (~0.5 s): shorter gaps are the same burst
FIELDS = [
    ("squadqr", "state", "first sight", {1: "attacks first", 2: "normal AI"}),
    ("squadspotted", "stamp", "first saw you"),
    ("squadforcehp", "stamp", "forced first attack"),
    ("squadlogshot", "burst", "shot fired"),
    ("squadurgeat", "stamp", "fired: seen too long without a shot"),
    ("squadrlsafeat", "stamp", "fired: rocket the moment it was past 8 m"),
    ("squadrlpistol", "flag", "rocket marine stuck 6-8 m 2 s: pistol"),
    ("squadholdtil", "stamp", "holds on hearing"),
    ("squadrushtil", "stamp", "RUSH"),
    ("squadhunttil", "stamp", "hurt-door hunt"),
    ("squadexecgo", "stamp", "rushes in on you downed"),
    ("squadtellat", "stamp", "passed your spot to teammates"),
    ("squadpinfleetil", "stamp", "flees a grenade"),
    ("squadfleefrag", "actor", "runs from a frag near it"),
    ("squadnadesafeg", "actor", "stays in cover from a frag"),
    ("squadsidetil", "stamp", "crossfire sidestep"),
    ("squaddodgecd", "stamp", "dodged your aim"),
    ("squadboomat", "stamp", "explosive follow-up due"),
    ("=(HDOperator(m)?HDOperator(m).squadnoboomat:0)", "stamp", "pistol: teammate near your spot"),
    ("=(HDOperator(m)&&HDOperator(m).SquadRL()?HDOperator(m).wep<0:0)", "flag", "pistol out (rocket marine)"),
    ("squadwndstate", "state", "wounded", {0: "done", 1: "fleeing", 2: "Second Flesh", 3: "stim", 4: "stim injected", 5: "Second Flesh (quiet)", 6: "building distance", 7: "waiting it out before healing"}),
    ("squadwndstims", "count", "stims used"),
    ("=(m.squadwndnext>level.time?m.squadwndout:0)|SquadQuickReact", "state", "wound roll", {0: "ready", 1: "flees to cover", 2: "would flee, no hidden spot far enough: stays", 3: "stims", 4: "fights on", 5: "hit, not hurt enough", 6: "falls back to cover (morale)"}),
    ("=(m.squadwndnext>level.time?m.squadwndfrom:null)|SquadQuickReact", "actor", "hurt by"),
    ("squadtc", "state", "cover fight", {0: "left cover", 1: "running to cover", 2: "at cover", 3: "peeking"}),
    ("squadtacdone", "count", "tactical reload"),
    ("squadrlgive", "stamp", "reload run out of sight"),
    ("squadfl", "state", "flank", {0: "stopped", 1: "to the corner", 2: "to the flank spot", 3: "round corners to the flank spot"}),
    ("squadflend", "state", "flank ended", {1: "arrived", 2: "too late", 3: "teammate down", 4: "saw you / clear shot at you", 5: "route walk gave up"}),
    ("squadhelp", "actor", "goes to help"),
    ("squadhelpby", "actor", "helped by"),
    ("squadcfby", "actor", "covering fire from"),
    ("squadcfby2", "actor", "second covering fire from"),
    ("squadfb", "state", "fall back (morale)", {0: "stopped", 1: "wounded", 2: "you close", 3: "teammate killed near", 4: "panic"}),
    ("squadfbend", "state", "fall back ended", {1: "at cover", 2: "blocked", 3: "too late", 4: "interrupted"}),
    ("=(m.squadbev>0)|SquadCover", "flag", "blast evacuation"),
    ("=m.squadhvactive", "flag", "heavy-weapon stance"),
    ("=m.squadhvmoving", "flag", "moving to separated firing spot"),
    ("squadrg", "state", "regroup (morale)", {0: "stopped", 1: "walking to a teammate in view", 2: "looking for a way to a teammate", 3: "walking a route to a teammate"}),
    ("squadsrph", "state", "search", {0: "stopped", 1: "guards your last spot", 2: "searches rooms", 3: "stays put after the search", 4: "walks back to where it lost you", 5: "waits where it lost you", 6: "time up, waits for the others"}),
    ("squadsrend", "state", "search ended", {1: "sees you", 2: "new clue where you are", 3: "hit by you", 4: "morale broken", 5: "other plan", 6: "search off", 7: "you're gone", 8: "can't walk to any room near your last spot", 9: "fighting something else"}),
    ("squadbloodat", "stamp", "follows your blood"),
    ("squadwph", "state", "tripwire", {0: "none", 1: "to the first wall", 2: "sticks the gum on", 3: "crosses with the string", 4: "sets the frag"}),
    ("squadwend", "state", "tripwire ended", {1: "set", 2: "saw you", 3: "string broken", 4: "stuck", 5: "interrupted"}),
    ("squadlone", "state", "hiding alone", {0: "stopped", 1: "in cover, no teammate near"}),
    ("squadloneend", "state", "hiding alone ended", {1: "found its courage", 2: "time up", 3: "teammate near", 4: "interrupted"}),
    ("squadsupon", "state", "pinned down", {0: "over", 1: "by your fire"}),
    ("squadlofon", "state", "waits out of your view", {0: "goes on", 1: "you are firing, its next steps were in your view"}),
    ("squadlofend", "state", "out-of-view wait ended", {1: "you stopped firing or looked away", 2: "time up", 3: "interrupted", 4: "you have it in view"}),
    ("squadzerkend", "stamp", "LAST STAND BERSERK"),
    ("squadshoveat", "stamp", "shoved a teammate"),
    ("=m.squadhose&&m.squadhoseval<m.SquadMoodV(sqai_hose,\"sqai_mrhose\")|SquadCover", "flag", "hoser (stands and fires full-auto at its morale)"),
    ("squadkamiroll", "stamp", "kamikaze roll"),
    ("squadheld", "flag", "holding a live frag"),
    ("=m.InStateSequence(m.curstate,m.ResolveState(\"squadnadekick\"))|SquadNades", "flag", "kicking your frag"),
    ("=m.InStateSequence(m.curstate,m.ResolveState(\"squadgrab\"))|SquadNades", "flag", "picking up and throwing your frag"),
    ("=((m.squadderpgo is \"HDFragGrenadeRoller\"||m.squadderpgo is \"HDFragGrenade\")&&m.vel.xy.length()<1&&m.distance3d(m.squadderpgo)>HDCONST_ONEMETRE*1.6)|SquadNades", "flag", "STUCK: running at your frag but not moving"),
    ("squadnadeknew", "stamp", "knows you are camping (saw or heard you there)"),
    ("squadblurthrew", "stamp", "frag at its guess of blurred you"),
    ("squadbankthrew", "stamp", "banks a frag off a wall"),
    ("squadfpon", "state", "firing position", {1: "walks to a spot with a line on you", 2: "fights from it"}),
    ("squadnadeat", "stamp", "winding up a grenade"),
    ("squadfragthrew", "stamp", "threw a frag"),
    ("squadnadecut", "stamp", "frag wind-up dropped (chase stopped)"),
    ("squadsmokeat", "stamp", "winds up a smoke grenade"),
    ("squadsmokenext", "stamp", "sniper smoke cooldown starts (next can after it)"),
    ("squadsmokedfor", "stamp", "a teammate throws smoke to cover its flight"),
    ("squadsmkwalk", "state", "walks through smoke after you", {0: "stopped", 1: "morale roll", 2: "you are wounded"}),
    ("squadsmkwalkend", "state", "smoke walk ended", {1: "sees you", 2: "at your last spot", 3: "time up (20 s)", 4: "interrupted"}),
    ("squadsmkshy", "flag", "won't step into the smoke (shaken/broken)"),
    ("squadherpkind", "state", "vs HERP", {0: "done", 1: "frag", 2: "GL/rocket", 3: "detonator"}),
    ("squadherpfleeat", "stamp", "runs from a HERP"),
    ("squadherpgaveup", "flag", "gave up on the HERP"),
    ("squadkickd", "actor", "DERP kick target"),
    ("squadkickat", "stamp", "catches a kicked DERP"),
    ("squadderpgo", "actor", "DERP rush at"),
    ("squadgapcd", "stamp", "gap jump"),
    ("=(ChainsawMarine(m)?ChainsawMarine(m).sawup:0)", "state", "jump up", {0: "done", 1: "walking to its take-off spot"}),
    ("squadladph", "state", "ladder", {0: "done", 1: "going to the ladder's near end", 2: "setting it up", 3: "climbing", 4: "off at the far end (owner)", 5: "walking back for its spot ladder", 6: "to an edge to jump down"}),
    ("=m.squadladclaim||m.squadlad", "flag", "holds the ladder claim (one claimant, no queue)"),
    ("=m.squadcrowdtil>level.time", "flag", "forgets a full/busy platform for now (retry cooldown)"),
    # "=expr|Mixin": a ZScript expression on the marine m (only classes with that mixin; none = all), logged like a field
    ("=(level.time<m.squadleashfree?(m.threat?1:m.reactiontime>0?2:m.firefatigue>=HDCONST_MAXFIREFATIGUE?4:!SquadAILog.ShotClear(m)?3:5):0)|SquadQuickReact", "state", "sees you, no shot from its spot, leash off", {0: "leash back on", 1: "why: spooked", 2: "why: reaction time", 3: "why: shot line blocked", 4: "why: fire fatigue", 5: "why: other (gun/chance)"}),
    ("=(!m.squadladph&&m.target&&m.CheckSight(m.target,SF_IGNOREVISIBILITY)&&m.squadanchorsaw>=level.time-1&&level.time-max(m.squadsawsince,m.squadtacfired)>10*TICRATE)|SquadQuickReact", "flag", "STARING: sees you 10 s+ without firing"),
    ("=m.threat", "actor", "spooked by"),
    ("=m.bfrightened", "flag", "frightened (HD)"),
    ("=m.target", "actor", "targets"),
    ("=(m.target&&m.CheckSight(m.target,SF_IGNOREVISIBILITY)?m.squadblocker:null)|SquadQuickReact", "actor", "ally in its shot line"),  # sight-gated: cover/covering-fire probes set squadblocker without sight
    ("squadwallno", "stamp", "close wall blocks its gun, no spot clears it"),
    ("=m.InStateSequence(m.curstate,m.ResolveState(\"squadresupply\"))", "flag", "walking out for ammo"),
    ("=m.squadgoal", "actor", "picking up"),
    ("=m.squaddried", "flag", "ran dry, scavenging"),
    ("=m.squadhurry", "flag", "dry in your view: grabs the nearest ammo/gun"),
    ("=min(HDOperator(m)?HDOperator(m).squadsaves:ZombieShotgunner(m)?ZombieShotgunner(m).squadsaves:0,sqai_saves)", "count", "death save used"),  # squadsaves also counts hits after the last save
    ("squadfumgone", "flag", "lost its gun"),
    ("squadladchase", "flag", "went down a ladder after you"),
    ("squadladreg", "flag", "ladder trip to join teammates up high"),
    ("=(m.squadladph>=4&&m.squadladsaw&&level.time-m.squadladsaw<15*TICRATE)|SquadQuickReact", "flag", "leaves its ladder up: saw you near its height (back for it after 15 s unseen)"),
    ("=(m.squadladph==5&&m.squadladscan>level.time&&!(m.squadladsaw&&level.time-m.squadladsaw<15*TICRATE))|SquadQuickReact", "flag", "fights before walking back for its ladder"),
    ("=(m.squadladcool>level.time)|SquadQuickReact", "flag", "ladder cooldown (no new ladder yet)"),
    ("=m.bNOFEAR|SquadQuickReact", "flag", "fearless"),
    ("=(m.squadwndnext>level.time&&m.squadwndout>=3&&m.SquadBrave())|SquadQuickReact", "flag", "brave: teammates close, no flee roll"),
    ("squadkickfrom", "actor", "DERP passed by"),
    ("squadhoseon", "flag", "firing full-auto standing"),
    ("squadfumbled", "flag", "dropped its gun (fall)"),
    ("squaddiedreload", "flag", "went down mid-reload"),
    ("=(m.squadnobackat&&level.time-m.squadnobackat<TICRATE)", "flag", "turned side-on: you were looking at its back"),
    ("=(m.squadfleeat&&level.time-m.squadfleeat<TICRATE)", "flag", "running away (HD's flee)"),
    ("=(m.squadwndgaveup&&level.time-m.squadwndgaveup<TICRATE)|SquadQuickReact", "flag", "gave up running (time limit)"),
    ("=(m.squadwndcorner&&level.time-m.squadwndcorner<TICRATE)|SquadQuickReact", "flag", "cornered: no headway, stopped running"),
    ("=(m.squadwndtfat&&level.time-m.squadwndtfat<TICRATE)|SquadQuickReact", "flag", "fleeing: turned and fired back"),
    ("=(m.squadwndheardstop&&level.time-m.squadwndheardstop<TICRATE)|SquadQuickReact", "flag", "heard you close while healing: stopped"),
    ("squadselfish", "flag", "selfish (no teamwork)"),
    ("squadwndquiet", "flag", "backing off out of your sight to heal"),
    ("squadwndnopain", "stamp", "stim: no flinching"),
    ("=m.squadtchasvia|SquadQuickReact", "flag", "cover run: rounds a corner first"),
    ("squadtcshot", "flag", "peek: shooting"),
    ("squadtcpeekleft", "flag", "peek: left hand (mirrored)"),
    ("squadflblind", "flag", "flanking your last known spot"),
    ("squadflpin", "actor", "flanking while pinned for by"),
    ("squadflmate", "actor", "pincer with"),
    ("squadcffor", "actor", "covering fire for"),
    ("squadzerkgo", "stamp", "berserk: injecting, run starts"),
    ("=(m.squadkami!=null)|SquadQuickReact", "flag", "kamikaze run with a frag"),
    ("=m.squadherp|SquadQuickReact", "actor", "knows of your HERP"),
    ("squadherpat", "stamp", "explosive at your HERP due"),
    ("=(ThunderMarine(m)?ThunderMarine(m).tbkamikaze:0)", "flag", "Thunder KAMIKAZE"),
    ("=(ThunderMarine(m)?ThunderMarine(m).tbpistol:0)", "flag", "pistol out (too close for the Thunder Buster)"),
    ("=(ThunderMarine(m)?ThunderMarine(m).tbscatter:0)", "flag", "Thunder Buster on scattershot (off = detonator)"),
    ("=(BFGMarine(m)?BFGMarine(m).bfgfleetil>level.time:0)", "flag", "teammates in the BFG ball's line: runs for cover"),
    ("=(BFGMarine(m)?BFGMarine(m).lastshove:ThunderMarine(m)?ThunderMarine(m).lastshove:0)", "stamp", "shoved you"),
    ("=(BFGMarine(m)?BFGMarine(m).shovepunch:ThunderMarine(m)?ThunderMarine(m).shovepunch:0)", "flag", "no room to shove: punching"),
    ("=(SniperMarine(m)?SniperMarine(m).snlaser:0)", "flag", "sniper laser on you"),
    ("=(SniperMarine(m)?SniperMarine(m).snlocked:0)", "flag", "sniper laser locked: shot after the hold time"),
    ("=(SniperMarine(m)?SniperMarine(m).snaimat:0)", "stamp", "sniper aimed shot"),
    ("=(SniperMarine(m)?SniperMarine(m).snhipat:0)", "stamp", "sniper hip shot: you were close"),
    ("=(SniperMarine(m)?SniperMarine(m).snholding:0)", "flag", "sniper holds its spot: sees you"),
    ("=(ChainsawMarine(m)&&m.InStateSequence(m.curstate,m.ResolveState(\"leap\")))", "flag", "chainsaw leap"),
    ("=(ChainsawMarine(m)?ChainsawMarine(m).screamat:0)", "stamp", "screams on seeing you"),
    ("=(VulcanetteZombie(m)?VulcanetteZombie(m).squadvlong:0)", "flag", "longer burst at range"),
]

# Hunter pellets: one header per trigger pull (remaining projectiles in this FireBullet call, range, settle error) and
# one first-contact line per pellet. Read only: counts are the logger's own fields on the marine/bullet.
SHOTLOG = r'''
	//sqai_log only: record the random aim throw A_StartAim applied to a Hunter marine
	static void AimThrown(Actor a,double bound,double up,double right){
		if(!LogOn())return;
		let h=ZombieShotgunner(a);
		if(!h||!(h is "ShotgunMarine")||h.squadsg<1||h.squadsg>3)return;
		h.SquadHAimThrown(bound,up,right);
	}
	//each real HDB_00 pellet: number it, remember its shooter and mark; the first pellet of a pull writes the shot header
	static void PelletFired(HDBulletActor b,int total){
		if(!b||!LogOn())return;
		let h=ZombieShotgunner(b.target);
		if(!h||!(h is "ShotgunMarine")||h.squadsg<1||h.squadsg>3||b.GetClassName()!="HDB_00")return;
		if(h.squadhaimat!=level.time){
			h.squadhaimat=level.time;
			string s=String.Format("hunter shot: %d pellets, %.1f m",total,h.lasttargetdist/HDCONST_ONEMETRE);
			if(h.squadhthrowat)s=s..String.Format("; aim off up %.2f right %.2f deg (max %.1f), fired %d tics after settle",h.squadhup,h.squadhright,h.squadhbound,level.time-h.squadhthrowat);
			else s=s.."; aim off: no settle throw";
			Mob(h,s);
		}
		b.SquadHPellet(h,h.target,h.SquadHNext());
	}
	static void PelletHitActor(HDBulletActor b,Actor hit,vector3 hitpos){
		if(!b||!b.squadhshooter||!LogOn()||hit==b.squadhgoal||!b.SquadHMarkOther())return;
		Mob(b.squadhshooter,String.Format("hunter pellet #%d struck %s",b.squadhid,Name(hit)));
	}
	//first damage packet from this pellet on its intended target = one wounding hit for the hit-rate count
	static void PelletDamaged(HDBulletActor b,Actor hit,int dmg){
		if(!b||!b.squadhshooter||!LogOn()||hit!=b.squadhgoal||!b.SquadHMarkDamage())return;
		Mob(b.squadhshooter,String.Format("hunter pellet #%d hit you for %d",b.squadhid,dmg));
	}
	static void PelletHitWorld(HDBulletActor b,line hitline,int part,vector3 hitpos){
		if(!b||!b.squadhshooter||!LogOn()||!b.SquadHMarkWorld())return;
		let g=b.squadhgoal;
		double d=g?level.Vec3Diff(hitpos,g.pos+(0,0,g.height*0.5)).length()/HDCONST_ONEMETRE:-1.;
		Mob(b.squadhshooter,String.Format("hunter pellet #%d struck %s, %.2f m from you",b.squadhid,
			hitline?"wall":part==SECPART_Ceiling?"ceiling":"floor",d));
	}
'''


def scan(root):
    """Marine classes {name: their Squad mixins} and where each field lives {field: mixin or 'all'} (extend class HDMobBase/HDHumanoid = every marine)."""
    classes, owner = {}, {}
    for f in sorted(glob.glob(os.path.join(root, "zscript", "*", "*.zs"))):
        t = open(f, encoding="utf8").read()
        for m in re.finditer(r"^\s*(mixin\s+Squad\w+;.*)", t, re.M):  # a mixin line belongs to the nearest class above it
            c = re.findall(r"^class\s+(\w+)\s*:", t[:m.start()], re.M)[-1]
            classes.setdefault(c, set()).update(re.findall(r"mixin\s+(Squad\w+);", m[1]))
        blocks = [(b.start(), b[1], b[2]) for b in re.finditer(r"^(mixin class|extend class|class)\s+(\w+)", t, re.M)]
        for d in re.finditer(r"^\s*(?:int|bool|actor|HDMobBase)\s+([^;(]+);", t, re.M):
            blk = [b for b in blocks if b[0] < d.start()][-1]
            for name in re.findall(r"\b(squad\w+)", d[1]):
                owner[name] = blk[2] if blk[1] == "mixin class" else ("all" if blk[1] == "extend class" and blk[2] in ("HDMobBase", "HDHumanoid") else None)
    return classes, owner


def cvars(cvarinfo):
    res = []
    for l in cvarinfo.splitlines():
        m = re.match(r"\s*\w+\s+(int|float|bool|string)\s+(sqai_\w+)\s*=\s*([^;]+);", l)
        if m and m[1] != "string":
            v = {"true": "1", "false": "0"}.get(m[3].strip().lower(), m[3].strip())
            res.append((m[2], v))
    return res


def zs(root, cvarinfo, version):
    ints = [f for f in FIELDS if f[1] != "actor"]
    acts = [f for f in FIELDS if f[1] == "actor"]
    read = []
    classes, owner = scan(root)
    for f in FIELDS:
        assert f[0][0] == "=" or owner.get(f[0]), f"ailog: {f[0]} not found in a mixin or extend class HDMobBase"
    for c, mix in classes.items():
        has = lambda f: (f[0][0] == "=" and (len(f[0].split("|")) < 2 or f[0].split("|")[1] in mix)) or (f[0][0] != "=" and (owner[f[0]] == "all" or owner[f[0]] in mix))
        ex = lambda f: f"({f[0][1:].split('|')[0]})" if f[0][0] == "=" else f"m.{f[0]}"
        iv = "".join(f"v.push(int({ex(f)}{'?1:0' if f[1] == 'flag' else ''}));" if has(f) else "v.push(0);" for f in ints)
        av = "".join(f"w.push({ex(f)});" if has(f) else "w.push(null);" for f in acts)
        read.append(f'\t\tif(a is "{c}"){{let m={c}(a);{iv}{av}return true;}}')
    report = []
    for i, f in enumerate(ints):
        k, lab = f[1], f[2]
        if k == "state":
            names = "".join(f'case {n}:s="{s}";break;' for n, s in f[3].items())
            report.append(f'\t\tif(o!=n&&i=={i}){{string s=""..n;switch(n){{{names}}}Say(a,"{lab}: "..s);}}')
        elif k == "stamp":
            report.append(f'\t\tif(o!=n&&n>0&&i=={i})Say(a,n>level.time?String.Format("{lab} (%.1f s)",(n-level.time)/35.):"{lab}");')
        elif k == "burst":
            report.append(f'\t\tif(n>o&&i=={i}&&(o==0||n-o>{BURST_GAP}))Say(a,"{lab}");')
        elif k == "count":
            report.append(f'\t\tif(n>o&&i=={i})Say(a,"{lab} ("..n..")");')
        else:
            report.append(f'\t\tif(o!=n&&i=={i})Say(a,"{lab}"..(n?"":" off"));')
    cv = "".join(f'Cv(s,"{n}",{v});' for n, v in cvars(cvarinfo))
    return f'''//Squad Tactics AI log (made by ailog.py at build time). Off unless sqai_log is on; writes only to the log file.
class SquadAILog:StaticEventHandler{{
	array<Actor> mar;array<int> lastv;array<Actor> lastw;array<bool> base;
	const NI={len(ints)};const NA={len(acts)};
	static const bool FLAG[]={{{",".join("true" if f[1] == "flag" else "false" for f in ints)}}};
	bool cvdone,on,fromsave;
	static void Log(string s){{
		int t=level.time;
		int sec=t/TICRATE;
		console.PrintfEx(PRINT_HIGH|PRINT_NONOTIFY|PRINT_NOCONSOLE,"SQAI %02d:%02d.%03d %s",sec/60,sec%60,(t%TICRATE)*1000/TICRATE,s);
	}}
	string Who(Actor a){{
		if(!a)return "nobody";
		int i=mar.find(a);
		string n=a.GetClassName();n.replace("Marine","");
		return i<mar.size()?String.Format("#%d %s",i+1,n):a.GetClassName().."";
	}}
	void Say(Actor a,string s){{
		let p=players[consoleplayer].mo;
		//map positions (map units, z = feet height) of the marine and the player, to find the spot again on the map
		Log(String.Format("%s %s hp%d %s| %s | at %d,%d,%d%s",Who(a),a.bFRIENDLY?"ally":"enemy",a.health,p?String.Format("%dm ",int(a.distance3d(p)/HDCONST_ONEMETRE)):"",s,
			int(a.pos.x),int(a.pos.y),int(a.pos.z),p?String.Format(" you %d,%d,%d",int(p.pos.x),int(p.pos.y),int(p.pos.z)):""));
	}}
	//a marine's own line (number, hp, distance, map spots) from anywhere; a non-marine just gets its class name
	//clear line from its gun to where it last saw its target (HD's TryShoot calls frandom: a logger on one co-op PC only
	//must never touch the game's random numbers, so this is a plain trace)
	static bool ShotClear(HDMobBase m){{
		if(!m.target)return false;
		vector3 d=level.Vec3Diff(m.pos,m.lasttargetpos);
		FLineTraceData t;
		m.LineTrace(HDMath.AngleTo(m.pos.xy,m.lasttargetpos.xy),max(1,d.length()-m.target.radius),HDMath.PitchTo(m.pos,m.lasttargetpos),
			TRF_NOSKY|TRF_THRUBLOCK,offsetz:m.gunheight,data:t);
		return t.HitType==TRACE_HitNone||t.HitActor==m.target;
	}}
	//CheckSight in the fields: always SF_IGNOREVISIBILITY, a plain one rolls a random number when the target is invisible
	//sqai_log is per-player: this PC's own setting (logging only, nothing in the game reads it)
	static bool LogOn(){{let c=CVar.GetCVar('sqai_log',players[consoleplayer]);return c&&c.GetBool();}}
	static void Mob(Actor a,string s){{let h=SquadAILog(StaticEventHandler.Find("SquadAILog"));if(h&&a)h.Say(a,s);else Log((a?a.GetClassName().." ":"")..s);}}
	static string Name(Actor a){{let h=SquadAILog(StaticEventHandler.Find("SquadAILog"));return h?h.Who(a):a?a.GetClassName().."":"nobody";}}
	static bool Read(Actor a,out array<int> v,out array<Actor> w){{
{chr(10).join(read)}
		return false;
	}}
	void Add(Actor a){{
		array<int> v;array<Actor> w;
		if(!Read(a,v,w)||mar.find(a)<mar.size())return;
		mar.push(a);base.push(false);
		for(int i=0;i<NI;i++)lastv.push(0);
		for(int i=0;i<NA;i++)lastw.push(null);
	}}
	static void Cv(out string s,string n,double d){{
		let c=CVar.FindCVar(n);
		if(c&&abs(c.GetFloat()-d)>0.0001)s.AppendFormat(" %s=%s",n,c.GetString());
	}}
	void Off(){{on=false;mar.clear();lastv.clear();lastw.clear();base.clear();}}
	void Start(){{ //map start or switched on mid-map: every marine there now
		on=true;
		ThinkerIterator it=ThinkerIterator.Create("HDMobBase");Actor a;
		while(a=Actor(it.Next()))Add(a);
		Log(String.Format("MAP %s - %s%s | Squad Tactics {version} | %d marines",level.mapname,level.levelname,fromsave?" (save loaded)":"",mar.size()));
		if(!cvdone){{cvdone=true;string s="";{cv}Log("changed settings:"..(s==""?" none":s));}}
	}}
	override void WorldLoaded(WorldEvent e){{Off();fromsave=e.IsSaveGame;}}
	override void WorldThingSpawned(WorldEvent e){{if(on&&e.thing is "HDMobBase")Add(e.thing);}}
	override void WorldThingDied(WorldEvent e){{
		if(on&&mar.find(e.thing)<mar.size())Say(e.thing,String.Format("DIED (by %s, %s)",Who(e.inflictor&&e.inflictor.target?e.inflictor.target:e.inflictor),e.thing.damagetypereceived));
	}}
	override void WorldThingDamaged(WorldEvent e){{
		if(on&&e.Inflictor&&e.Inflictor is "HDBulletActor")PelletDamaged(HDBulletActor(e.Inflictor),e.Thing,e.Damage);
		if(on&&e.thing&&e.thing.player&&e.DamageSource&&mar.find(e.DamageSource)<mar.size())Say(e.DamageSource,String.Format("hit you for %d (%s)",e.Damage,e.DamageType));
	}}
	override void WorldTick(){{
		if(!LogOn()){{if(on)Off();return;}}
		if(!on)Start();
		array<int> v;array<Actor> w;
		for(int m=0;m<mar.size();m++){{
			let a=mar[m];
			if(!a||a.health<1)continue;
			v.clear();w.clear();Read(a,v,w);
			int bi=m*NI,ba=m*NA;
			if(base[m]){{
				for(int i=0;i<NI;i++){{int o=lastv[bi+i],n=v[i];if(o!=n)Report(a,i,o,n);}}
				for(int i=0;i<NA;i++)if(lastw[ba+i]!=w[i])ReportA(a,i,w[i]);
			}}
			else for(int i=0;i<NI;i++)if(v[i]&&FLAG[i])Report(a,i,0,v[i]); //first look: traits rolled at spawn (hose, fearless, selfish...) still get their line
			base[m]=true;
			for(int i=0;i<NI;i++)lastv[bi+i]=v[i];
			for(int i=0;i<NA;i++)lastw[ba+i]=w[i];
		}}
	}}
	void Report(Actor a,int i,int o,int n){{
{chr(10).join(report)}
	}}
	void ReportA(Actor a,int i,Actor n){{
		static const string lab[]={{{",".join(f'"{f[2]}"' for f in acts)}}};
		Say(a,n?lab[i].." "..Who(n):lab[i].." ended");
	}}
{SHOTLOG}
}}
'''
