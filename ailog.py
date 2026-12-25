"""Squad Tactics AI log: build.py packs the ZScript this makes (zscript/squad_ailog.zs). Off until the player turns on
sqai_log (Squad Tactics AI > Miscellaneous). Every tic it compares each living marine's Squad Tactics fields with the
last tic and writes a line per change, only to the engine log file (nothing on screen or in the console).
New behaviour worth tracking = one row in FIELDS. From the code itself: SquadAILog.Mob (a marine's line), .Every (the same, at most
once per some seconds for that marine and key, then says how many it left out), .Log (no marine)."""
import os, re, glob

# kind: state = log every change (names), stamp = level.time field newly set, count = went up, flag = bool on/off, actor = who,
# burst = level.time stamp logged only after BURST_GAP tics without one (first launch of a burst)
# last item of a row, optional: {"quiet": s} = at most one line per s seconds (state/flag/actor: the value it settled on follows when the
# time is up; stamps are only counted), "end": (field, names) = why it ended, added to the line for 0, "detail": ZScript string added to
# the line (m = the marine as HDMobBase, n = the new value). A state name None = no line (its own code writes a better one).
BURST_GAP = 17  # tics (~0.5 s): shorter gaps are the same burst
FIELDS = [
    ("squadqr", "state", "first sight", {1: "attacks first", 2: "normal AI"}),
    ("squadspotted", "stamp", "first saw you"),
    ("squadforcehp", "stamp", "forced first attack"),
    ("squadlogshot", "burst", "shot fired", {"detail": 'm.squadaimfired==n?String.Format(" after aiming %.1f s (settle time %.1f s) at %.0f m",m.squadaimtook/35.,m.squadaimlen/35.,m.squadaimdm):""', "quiet": 3}),
    ("=(m.squadaimat&&level.time>m.squadaimat+m.squadaimlen+20?m.squadaimat:0)", "stamp", "aimed but did not fire", {"quiet": 8, "detail": 'String.Format(": %.0f m, settle time %.1f s",m.squadaimdm,m.squadaimlen/35.)'}),
    ("squadurgeat", "stamp", "fired: seen too long without a shot", {"quiet": 6}),
    ("squadrlsafeat", "stamp", "fired: rocket the moment it was past 6 m"),
    ("=(RocketMarine(m)&&RocketMarine(m).SquadRLBacking()&&RocketMarine(m).SquadRLNear())", "flag", "backs off to rocket range"),
    ("squadrlpistol", "flag", "rocket marine stuck 4-6 m 2 s: pistol"),
    ("squadholdtil", "stamp", "holds on hearing", {"quiet": 10}),
    ("squadrushtil", "stamp", "RUSH"),
    ("squadhunttil", "stamp", "hurt-door hunt"),
    ("squadexecgo", "stamp", "rushes in on you downed"),
    ("squadtellat", "stamp", "passed your spot to teammates", {"quiet": 10}),
    ("squadpinfleetil", "stamp", "flees a grenade"),
    ("squadfleefrag", "actor", "runs from a frag near it"),
    ("squadnadesafeg", "actor", "stays in cover from a frag"),
    ("squadsidetil", "stamp", "crossfire sidestep", {"quiet": 6}),
    ("squaddodgecd", "stamp", "dodged your aim"),
    ("squadboomat", "stamp", "explosive follow-up due"),
    ("=(HDOperator(m)?HDOperator(m).squadnoboomat:0)", "stamp", "pistol: teammate near your spot"),
    ("=(HDOperator(m)&&HDOperator(m).SquadRL()?HDOperator(m).wep<0:0)", "flag", "pistol out (rocket marine)"),
    ("squadwndstate", "state", "wounded", {0: "done", 1: "fleeing", 2: "Second Flesh", 3: "stim", 4: "stim injected", 5: "Second Flesh (quiet)", 6: "building distance"}),
    ("squadwndstims", "count", "stims used"),
    ("=(m.squadwndnext>level.time?m.squadwndout:0)|SquadQuickReact", "state", "wound roll", {0: None, 1: "flees to cover", 2: "would flee, no hidden spot far enough: stays", 3: "stims", 4: "fights on", 6: "falls back to cover (morale)"}),
    ("=(m.squadwndnext>level.time?m.squadwndfrom:null)|SquadQuickReact", "actor", "hurt by", {"noend": True}),
    ("squadtc", "state", "cover fight", {0: "left cover", 1: "running to cover", 2: "at cover", 3: "peeking"}),
    ("squadtacdone", "count", "tactical reload"),
    ("squadrlgive", "stamp", "reload run out of sight"),
    ("squadfl", "state", "flank", {0: "stopped", 1: "to the corner", 2: "to the flank spot", 3: "round corners to the flank spot"}, {"end": ("squadflend", {1: "arrived", 2: "too late", 3: "teammate down", 4: "saw you / clear shot at you", 5: "route walk gave up"})}),
    ("squadhelp", "actor", "goes to help"),
    ("squadhelpby", "actor", "helped by"),
    ("squadcfby", "actor", "covering fire from"),
    ("squadcfby2", "actor", "second covering fire from"),
    ("squadfb", "state", "fall back (morale)", {0: "stopped", 1: "wounded", 2: "you close", 3: "teammate killed near", 4: "panic"}, {"end": ("squadfbend", {1: "at cover", 2: "blocked", 3: "too late", 4: "interrupted"})}),
    ("squadrg", "state", "regroup (morale)", {0: "stopped", 1: "walking to a teammate in view", 2: "looking for a way to a teammate", 3: "walking a route to a teammate"}),
    ("squadsrph", "state", "search", {0: None, 1: "guards your last spot", 2: "searches rooms", 3: "stays put after the search", 4: "walks back to where it lost you", 5: "waits where it lost you", 6: "time up, waits for the others"}),
    ("squadbloodat", "stamp", "follows your blood"),
    ("squadwph", "state", "tripwire", {0: None, 1: "to the first wall", 2: "sticks the gum on", 3: "crosses with the string", 4: "sets the frag"}),
    ("squadlone", "state", "hiding alone", {0: "stopped", 1: "in cover, no teammate near"}, {"end": ("squadloneend", {1: "found its courage", 2: "time up", 3: "teammate near", 4: "interrupted"})}),
    ("squadsupon", "state", "pinned down", {0: "over", 1: "by your fire"}),
    ("squadlofon", "state", "waits out of your view", {0: "goes on", 1: "you are firing, its next steps were in your view"}, {"end": ("squadlofend", {1: "you stopped firing or looked away", 2: "time up", 3: "interrupted", 4: "you have it in view"})}),
    ("squadzerkend", "stamp", "LAST STAND BERSERK"),
    ("squadshoveat", "stamp", "shoved a teammate"),
    ("=m.squadhose&&m.squadhoseval<m.SquadMoodV(sqai_hose,\"sqai_mrhose\")|SquadCover", "flag", "hoser (stands and fires full-auto at its morale)", {"quiet": 15}),
    ("squadkamiroll", "stamp", "kamikaze roll"),
    ("squadheld", "flag", "holding a live frag"),
    ("=m.InStateSequence(m.curstate,m.ResolveState(\"squadnadekick\"))|SquadNades", "flag", "kicking your frag"),
    ("=m.InStateSequence(m.curstate,m.ResolveState(\"squadgrab\"))|SquadNades", "flag", "picking up and throwing your frag"),
    ("=((m.squadderpgo is \"HDFragGrenadeRoller\"||m.squadderpgo is \"HDFragGrenade\")&&m.vel.xy.length()<1&&m.distance3d(m.squadderpgo)>HDCONST_ONEMETRE*1.6)|SquadNades", "flag", "STUCK: running at your frag but not moving"),
    ("squadnadeknew", "stamp", "knows you are camping (saw or heard you there)", {"quiet": 15}),
    ("squadblurthrew", "stamp", "frag at its guess of blurred you"),
    ("squadbankthrew", "stamp", "banks a frag off a wall"),
    ("squadfpon", "state", "firing position", {1: "walks to a spot with a line on you", 2: "fights from it"}),
    ("squadnadeat", "stamp", "winding up a grenade"),
    ("squadfragthrew", "stamp", "threw a frag"),
    ("squadnadecut", "stamp", "frag wind-up dropped (chase stopped)"),
    ("squadsmokeat", "stamp", "winds up a smoke grenade"),
    ("squadsmokenext", "stamp", "sniper smoke cooldown starts (next can after it)"),
    ("squadsmokedfor", "stamp", "a teammate throws smoke to cover its flight"),
    ("squadsmkwalk", "state", "walks through smoke after you", {0: "stopped", 1: "morale roll", 2: "you are wounded"}, {"end": ("squadsmkwalkend", {1: "sees you", 2: "at your last spot", 3: "time up (20 s)", 4: "interrupted"})}),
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
    ("=(!m.squadladph&&m.target&&m.CheckSight(m.target,SF_IGNOREVISIBILITY)&&m.squadanchorsaw>=level.time-1&&level.time-max(m.squadsawsince,m.squadtacfired)>10*TICRATE)|SquadQuickReact", "flag", "STARING: sees you 10 s+ without firing", {"quiet": 10}),
    ("=m.threat", "actor", "spooked by", {"quiet": 6, "noend": True}),
    ("=m.bfrightened", "flag", "frightened (HD)", {"quiet": 6}),
    ("=m.target", "actor", "targets", {"quiet": 4}),
    ("=(m.target&&m.CheckSight(m.target,SF_IGNOREVISIBILITY)?m.squadblocker:null)|SquadQuickReact", "actor", "ally in its shot line", {"quiet": 6}),  # sight-gated: cover/covering-fire probes set squadblocker without sight
    ("squadwallno", "stamp", "close wall blocks its gun, no spot clears it", {"quiet": 10}),
    ("=m.InStateSequence(m.curstate,m.ResolveState(\"squadresupply\"))", "flag", "walking out for ammo"),
    ("=m.squadgoal", "actor", "picking up"),
    ("=m.squaddried", "flag", "ran dry, scavenging"),
    ("=m.squadhurry", "flag", "dry in your view: grabs the nearest ammo/gun"),
    ("=min(HDOperator(m)?HDOperator(m).squadsaves:ZombieShotgunner(m)?ZombieShotgunner(m).squadsaves:0,sqai_saves)", "count", "death save used"),  # squadsaves also counts hits after the last save
    ("=(HDOperator(m)?HDOperator(m).jammed:0)", "flag", "ZM66 jammed"),
    ("=(HDMobBase.SquadIsPlayer(m.target)&&m.SquadBlurred(m.target)&&!m.targetinsight&&m.CheckSight(m.target,SF_IGNOREVISIBILITY))", "flag", "Blur Sphere: can't make you out", {"quiet": 6}),
    ("squadfumgone", "flag", "lost its gun"),
    ("squadladchase", "flag", "went down a ladder after you"),
    ("squadladreg", "flag", "ladder trip to join teammates up high"),
    ("=(m.squadladph>=4&&m.squadladsaw&&level.time-m.squadladsaw<15*TICRATE)|SquadQuickReact", "flag", "leaves its ladder up: saw you near its height (back for it after 15 s unseen)"),
    ("=(m.squadladph==5&&m.squadladscan>level.time&&!(m.squadladsaw&&level.time-m.squadladsaw<15*TICRATE))|SquadQuickReact", "flag", "fights before walking back for its ladder"),
    ("=(m.squadladcool>level.time)|SquadQuickReact", "flag", "ladder cooldown (no new ladder yet)"),
    ("=m.bNOFEAR|SquadQuickReact", "flag", "fearless"),
    ("=(m.squadwndnext>level.time&&m.squadwndout>=3&&m.SquadBrave())|SquadQuickReact", "flag", "brave: teammates close, no flee roll", {"quiet": 10}),
    ("squadkickfrom", "actor", "DERP passed by"),
    ("squadhoseon", "flag", "firing full-auto standing", {"quiet": 10}),
    ("squadfumbled", "flag", "dropped its gun (fall)"),
    ("squaddiedreload", "flag", "went down mid-reload"),
    ("=(m.squadnobackat&&level.time-m.squadnobackat<TICRATE)", "flag", "turned side-on: you were looking at its back", {"quiet": 10}),
    ("=(m.squadfleeat>m.squadworkat&&level.time-m.squadfleeat<TICRATE)", "flag", "running away (HD's flee)", {"quiet": 6}),
    ("=(m.squadwndgaveup&&level.time-m.squadwndgaveup<TICRATE)|SquadQuickReact", "flag", "gave up running (time limit)"),
    ("=(m.squadwndcorner&&level.time-m.squadwndcorner<TICRATE)|SquadQuickReact", "flag", "cornered: no headway, stopped running"),
    ("=(m.squadwndtfat&&level.time-m.squadwndtfat<TICRATE)|SquadQuickReact", "flag", "fleeing: turned and fired back"),
    ("squadselfish", "flag", "selfish (no teamwork)"),
    ("squadwndquiet", "flag", "backing off out of your sight to heal"),
    ("squadwndnopain", "stamp", "stim: no flinching"),
    ("=m.squadtchasvia|SquadQuickReact", "flag", "cover run: rounds a corner first"),
    ("squadtcshot", "flag", "peek: shooting"),
    ("squadtcpeekleft", "flag", "peek: left hand (mirrored)"),
    ("=(m.squadtc!=3&&m.SquadLeftHand())|SquadQuickReact", "flag", "cover: shoots left-handed (mirrored)", {"detail": 'n&&m.squadtcleftwhy?(m.squadtcleftwhy==1?": its right side is blocked":": wall on its right"):""'}),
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
    ("=(BFGMarine(m)?BFGMarine(m).lastshove:RocketMarine(m)?RocketMarine(m).lastshove:ThunderMarine(m)?ThunderMarine(m).lastshove:0)", "stamp", "shoved you"),
    ("=(BFGMarine(m)?BFGMarine(m).shovepunch:RocketMarine(m)?RocketMarine(m).shovepunch:ThunderMarine(m)?ThunderMarine(m).shovepunch:0)", "flag", "no room to shove: punching"),
    ("=(SniperMarine(m)?SniperMarine(m).snlaser:0)", "flag", "sniper laser on you", {"quiet": 5}),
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
	//adds one pellet's end to its shooter's result line (written 0.5 s after the first one lands): kind 0 somebody else, 1 you, 2 wall/floor/ceiling
	static void Pellet(Actor a,int kind,string who,int dmg,double off){
		let h=SquadAILog(StaticEventHandler.Find("SquadAILog"));
		if(!h||!a)return;
		int i=h.pem.find(a);
		if(i==h.pem.size()){h.pem.push(a);h.pet.push(level.time+17);h.pey.push(0);h.ped.push(0);h.pew.push(0);h.pen.push(-1);h.peo.push("");h.pes.push(0);}
		if(kind==1){h.pey[i]++;h.ped[i]+=dmg;}
		else if(kind==2){h.pew[i]++;if(off>=0&&(h.pen[i]<0||off<h.pen[i]))h.pen[i]=off;}
		else{h.pes[i]++;if(h.peo[i].IndexOf(who)<0)h.peo[i]=h.peo[i]..(h.peo[i]==""?"":", ")..who;}
	}
	static void PelletHitActor(HDBulletActor b,Actor hit,vector3 hitpos){
		if(!b||!b.squadhshooter||!LogOn()||hit==b.squadhgoal||!b.SquadHMarkOther())return;
		Pellet(b.squadhshooter,0,Name(hit),0,-1);
	}
	//first damage packet from this pellet on its intended target = one wounding hit for the hit-rate count
	static void PelletDamaged(HDBulletActor b,Actor hit,int dmg){
		if(!b||!b.squadhshooter||!LogOn()||hit!=b.squadhgoal||!b.SquadHMarkDamage())return;
		Pellet(b.squadhshooter,1,"",dmg,-1);
	}
	static void PelletHitWorld(HDBulletActor b,line hitline,int part,vector3 hitpos){
		if(!b||!b.squadhshooter||!LogOn()||!b.SquadHMarkWorld())return;
		let g=b.squadhgoal;
		double d=g?level.Vec3Diff(hitpos,g.pos+(0,0,g.height*0.5)).length()/HDCONST_ONEMETRE:-1.;
		Pellet(b.squadhshooter,2,"",0,d);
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
    opts = lambda f: f[-1] if isinstance(f[-1], dict) and any(isinstance(k, str) for k in f[-1]) else {}
    ints = [f for f in FIELDS if f[1] != "actor"]
    ints += [(opts(f)["end"][0], "hidden", "") for f in ints if "end" in opts(f)]
    acts = [f for f in FIELDS if f[1] == "actor"]
    read = []
    classes, owner = scan(root)
    for f in ints + acts:
        assert f[0][0] == "=" or owner.get(f[0]), f"ailog: {f[0]} not found in a mixin or extend class HDMobBase"
    for c, mix in classes.items():
        has = lambda f: (f[0][0] == "=" and (len(f[0].split("|")) < 2 or f[0].split("|")[1] in mix)) or (f[0][0] != "=" and (owner[f[0]] == "all" or owner[f[0]] in mix))
        ex = lambda f: f"({f[0][1:].split('|')[0]})" if f[0][0] == "=" else f"m.{f[0]}"
        iv = "".join(f"v.push(int({ex(f)}{'?1:0' if f[1] == 'flag' else ''}));" if has(f) else "v.push(0);" for f in ints)
        av = "".join(f"w.push({ex(f)});" if has(f) else "w.push(null);" for f in acts)
        read.append(f'\t\tif(a is "{c}"){{let m={c}(a);{iv}{av}return true;}}')
    report = []
    for i, f in enumerate(ints):
        k, lab, o = f[1], f[2], opts(f)
        if k == "hidden":
            continue
        det = f"..({o['detail']})" if "detail" in o else ""
        if k == "state":
            names = "".join(f"case {n}:return;" if s is None else f'case {n}:s="{s}";break;' for n, s in f[3].items())
            why = ""
            if "end" in o:
                j = next(j for j, g in enumerate(ints) if g[1] == "hidden" and g[0] == o["end"][0])
                why = f"if(!n)switch(cur[{j}]){{" + "".join(f'case {n}:s=s.." ({s})";break;' for n, s in o["end"][1].items()) + "}"
            report.append(f'\t\tif(i=={i}){{string s=""..n;switch(n){{{names}}}{why}Say(a,"{lab}: "..s{det});return;}}')
        elif k == "stamp":
            report.append(f'\t\tif(i=={i}){{if(n>0)Say(a,(n>level.time?String.Format("{lab} (%.1f s)",(n-level.time)/35.):"{lab}"){det});return;}}')
        elif k == "burst":
            report.append(f'\t\tif(i=={i}){{if(n>o&&(o==0||n-o>{BURST_GAP}))Say(a,"{lab}"{det});return;}}')
        elif k == "count":
            report.append(f'\t\tif(i=={i}){{if(n>o)Say(a,"{lab} ("..n..")");return;}}')
        else:
            report.append(f'\t\tif(i=={i}){{Say(a,"{lab}"..(n?"":held>0?String.Format(" off after %.1f s",held/35.):" off"){det});return;}}')
    quiet = lambda fs: ",".join(str(int(opts(f).get("quiet", 0) * 35)) for f in fs)
    cv = "".join(f'Cv(s,"{n}",{v});' for n, v in cvars(cvarinfo))
    return f'''//Squad Tactics AI log (made by ailog.py at build time). Off unless sqai_log is on; writes only to the log file.
class SquadAILog:StaticEventHandler{{
	array<Actor> mar;array<int> lastv;array<Actor> lastw;array<bool> base;
	const NI={len(ints)};const NA={len(acts)};
	static const bool FLAG[]={{{",".join("true" if f[1] == "flag" else "false" for f in ints)}}};
	static const bool STAMP[]={{{",".join("true" if f[1] == "stamp" else "false" for f in ints)}}};
	static const bool BURST[]={{{",".join("true" if f[1] == "burst" else "false" for f in ints)}}};
	static const int QUIET[]={{{quiet(ints)}}};
	static const bool NOEND[]={{{",".join("true" if "noend" in opts(f) else "false" for f in acts)}}};
	static const int AQUIET[]={{{quiet(acts)}}};
	array<int> cur; //this tic's values of the marine being compared
	array<int> raw,rawn,said,rawat,onat;array<Actor> araw;array<int> arawn,asaid; //per marine and field: last value seen, changes since its last line, tic of that line (-1 none)
	string tail;int held; //added to the next line: changes left out; how long a flag was on
	array<Actor> eva;array<string> evk;array<int> evt,evn; //Every: marine, key, quiet until, lines left out
	array<Actor> hitm,hitp;array<string> hitt;array<int> hitd,hitn,hita; //hits on players: one line per marine for each 0.5 s (damage types, sum, count, tic of the first)
	array<Actor> pem;array<int> pet,pey,ped,pew,pes;array<double> pen;array<string> peo; //Hunter pellets landing: marine, tic to write, on you, damage, on walls, on others, nearest miss (m), who else
	int censusat,nseen,ndied,nhits,ndmg; //tic of the marine list; map totals
	string lastset;bool titlemap;
	string pwep,pwepnew;int pwepat;bool pblur,pblurnew;int pblurat,pblurfrom;bool pdown,pdead; //you: gun in hand and Blur Sphere (each once it held for 1 s), down, dead
	bool on,fromsave;
	static void Log(string s){{
		if(!LogOn())return;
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
		Log(String.Format("%s %s hp%d %s| %s | at %d,%d,%d%s",Who(a),a.bFRIENDLY?"ally":"enemy",a.health,p?String.Format("%dm ",int(a.distance3d(p)/HDCONST_ONEMETRE)):"",s..tail,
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
	//like Mob, at most one line per secs for this marine and key; the next one says how many were left out
	static void Every(Actor a,string key,double secs,string s){{
		if(!a||!LogOn())return;
		let h=SquadAILog(StaticEventHandler.Find("SquadAILog"));
		if(!h)return;
		int now=level.time;
		for(int i=h.eva.size()-1;i>=0;i--){{
			bool mine=h.eva[i]==a&&h.evk[i]==key;
			if(mine&&now<h.evt[i]){{h.evn[i]++;return;}}
			if(mine&&h.evn[i])s=String.Format("%s (+%d more since the last line)",s,h.evn[i]);
			if(mine||!h.eva[i]||now>h.evt[i]+TICRATE*30){{h.eva.delete(i);h.evk.delete(i);h.evt.delete(i);h.evn.delete(i);}}
			if(mine)break;
		}}
		h.eva.push(a);h.evk.push(key);h.evt.push(now+int(secs*TICRATE));h.evn.push(0);
		h.Say(a,s);
	}}
	static string MoodName(int b){{return b==0?"high":b==1?"normal":b==2?"shaken":"broken";}}
	static string RouteWhy(int w){{ //SquadRouteWalk.why in words
		switch(w){{
		case 1:return "off the walking map";
		case 2:return "no connection to that spot";
		case 3:return "no way there";
		case 4:return "search took too long";
		case 5:return "map changed";
		case 6:return "platform full";
		case 7:return "platform full a moment ago";
		case 10:return "stuck";
		case 11:return "door or lift never opened";
		case 12:return "teleporter failed";
		case 13:return "switch out of reach";
		case 14:return "waited 90 s for its turn";
		case 15:return "jump or ladder failed";
		case 16:return "ladder busy";
		}}
		return w?""..w:"no reason given";
	}}
	static string Name(Actor a){{let h=SquadAILog(StaticEventHandler.Find("SquadAILog"));return h?h.Who(a):a?a.GetClassName().."":"nobody";}}
	static bool Read(Actor a,out array<int> v,out array<Actor> w){{
{chr(10).join(read)}
		return false;
	}}
	void Add(Actor a){{
		array<int> v;array<Actor> w;
		if(!Read(a,v,w)||mar.find(a)<mar.size())return;
		mar.push(a);base.push(false);nseen++;
		for(int i=0;i<NI;i++){{lastv.push(0);raw.push(0);rawn.push(0);said.push(-1);rawat.push(0);onat.push(0);}}
		for(int i=0;i<NA;i++){{lastw.push(null);araw.push(null);arawn.push(0);asaid.push(-1);}}
	}}
	static void Cv(out string s,string n,double d){{
		let c=CVar.FindCVar(n);
		if(c&&abs(c.GetFloat()-d)>0.0001)s.AppendFormat(" %s=%s",n,c.GetString());
	}}
	void Off(){{
		on=false;mar.clear();lastv.clear();lastw.clear();base.clear();
		raw.clear();rawn.clear();said.clear();rawat.clear();onat.clear();araw.clear();arawn.clear();asaid.clear();
		eva.clear();evk.clear();evt.clear();evn.clear();
		hitm.clear();hitp.clear();hitt.clear();hitd.clear();hitn.clear();hita.clear();
		pem.clear();pet.clear();pey.clear();ped.clear();pew.clear();pen.clear();peo.clear();pes.clear();
		tail="";censusat=0;nseen=0;ndied=0;nhits=0;ndmg=0;
		pwep="";pwepnew="";pwepat=0;pblur=false;pblurnew=false;pblurat=0;pdown=false;pdead=false;
	}}
	void Start(){{ //map start or switched on mid-map: every marine there now
		on=true;titlemap=gamestate==GS_TITLELEVEL;
		ThinkerIterator it=ThinkerIterator.Create("HDMobBase");Actor a;
		while(a=Actor(it.Next()))Add(a);
		Log(String.Format("MAP %s - %s%s | Squad Tactics {version} | %s",level.mapname,level.levelname,fromsave?" (save loaded)":"",G_SkillName()));
		if(titlemap)return;
		string s="";{cv}
		if(s=="")s=" none";
		if(s!=lastset){{lastset=s;Log("changed settings:"..s);}}
		SquadAdapt.LogNow();
		censusat=level.time+TICRATE*3;
	}}
	//3 s in (random spawns and armour are final by then): the marines by type, and who wears or is what
	void Census(){{
		array<string> ty;array<int> tn;string ins="",bat="",fear="",down="";int al=0;
		for(int i=0;i<mar.size();i++){{
			let a=mar[i];if(!a||a.health<1)continue;
			string n=a.GetClassName();n.replace("Marine","");if(a.bFRIENDLY){{n="allied "..n;al++;}}
			int k=ty.find(n);if(k<ty.size())tn[k]++;else{{ty.push(n);tn.push(1);}}
			string id=" #"..(i+1);
			if(a.CountInv("SquadInsulatedArmourWorn"))ins=ins..id;
			if(a.CountInv("BattleArmourWorn"))bat=bat..id;
			if(a.bNOFEAR)fear=fear..id;
		}}
		if(!ty.size()){{Log(String.Format("marines: none, %d monsters on the map",level.total_monsters));return;}}
		string s="";
		for(int i=0;i<ty.size();i++)s=s..(i?", ":" ")..tn[i].." "..ty[i];
		Log("marines:"..s..String.Format(" | %d monsters on the map",level.total_monsters)..(ins!=""?" | insulated armour:"..ins:"")..(bat!=""?" | battle armour:"..bat:"")..(fear!=""?" | fearless:"..fear:""));
	}}
	//your side of the fight: gun in hand and Blur Sphere once they held for 1 s, going down, getting up, dying
	void You(){{
		let p=players[consoleplayer].mo;if(!p)return;
		string at=String.Format(" | hp%d at %d,%d,%d",p.health,int(p.pos.x),int(p.pos.y),int(p.pos.z));
		bool dead=p.health<1;
		if(dead!=pdead){{pdead=dead;Log((dead?"you | DIED":"you | alive again")..at);}}
		if(dead)return;
		bool dn=HDMobBase.SquadIsDown(p);
		if(dn!=pdown){{pdown=dn;Log((dn?"you | went down":"you | got up")..at);}}
		let w=players[consoleplayer].readyweapon;
		string wn=w?w.GetTag():"nothing";
		if(w is "NullWeapon")wn=pwepnew; //HD puts this in your hands while you sprint or climb
		if(wn!=pwepnew){{pwepnew=wn;pwepat=level.time;}}
		if(pwepnew!=pwep&&level.time-pwepat>=TICRATE){{pwep=pwepnew;Log("you | in hand: "..pwep..at);}}
		bool bl=p.bshadow;
		if(bl!=pblurnew){{pblurnew=bl;pblurat=level.time;}}
		if(pblurnew!=pblur&&level.time-pblurat>=TICRATE){{
			pblur=pblurnew;
			if(pblur)pblurfrom=pblurat;
			Log((pblur?"you | blurred":String.Format("you | visible again after %.0f s blurred",(pblurat-pblurfrom)/35.))..at);
		}}
	}}
	//a marine's hits on one player within 0.5 s (a burst's bullets, HD's several packets per hit) in one line, all = map ends
	void Hits(bool all=false){{
		for(int i=0;i<hitm.size();i++){{
			let a=hitm[i];let p=hitp[i];
			if(a&&p&&!all&&level.time<hita[i]+17)continue;
			if(a&&p)Say(a,String.Format("hit %s for %d in %d hits (%s), now hp%d",p==players[consoleplayer].mo?"you":"player "..(p.PlayerNumber()+1),hitd[i],hitn[i],hitt[i],p.health));
			hitm.delete(i);hitp.delete(i);hitt.delete(i);hitd.delete(i);hitn.delete(i);hita.delete(i);i--;
		}}
		for(int i=0;i<pem.size();i++){{
			if(pem[i]&&!all&&level.time<pet[i])continue;
			if(pem[i])Say(pem[i],String.Format("hunter pellets: %d hit you for %d, %d missed%s%s",pey[i],ped[i],pew[i],pen[i]>=0?String.Format(" (nearest %.2f m from you)",pen[i]):"",pes[i]?String.Format(", %d hit %s",pes[i],peo[i]):""));
			pem.delete(i);pet.delete(i);pey.delete(i);ped.delete(i);pew.delete(i);pen.delete(i);peo.delete(i);pes.delete(i);i--;
		}}
	}}
	override void WorldUnloaded(WorldEvent e){{
		if(on&&!titlemap)Hits(true);
		if(on&&!titlemap)Log(String.Format("MAP END %s after %d:%02d | %d marines seen, %d died, %d of %d monsters killed | marines hit players %d times for %d",
			level.mapname,level.maptime/TICRATE/60,level.maptime/TICRATE%60,nseen,ndied,level.killed_monsters,level.total_monsters,nhits,ndmg));
	}}
	override void WorldLoaded(WorldEvent e){{Off();fromsave=e.IsSaveGame;}}
	override void WorldThingSpawned(WorldEvent e){{if(on&&e.thing is "HDMobBase")Add(e.thing);}}
	override void WorldThingDied(WorldEvent e){{
		if(on&&mar.find(e.thing)<mar.size()){{ndied++;Say(e.thing,String.Format("DIED (by %s, %s)",Who(e.inflictor&&e.inflictor.target?e.inflictor.target:e.inflictor),e.thing.damagetypereceived));}}
	}}
	override void WorldThingDamaged(WorldEvent e){{
		if(on&&e.Inflictor&&e.Inflictor is "HDBulletActor")PelletDamaged(HDBulletActor(e.Inflictor),e.Thing,e.Damage);
		if(on&&e.thing&&e.thing.player&&e.DamageSource&&mar.find(e.DamageSource)<mar.size()){{
			string ty=""..e.DamageType;int i=0;nhits++;ndmg+=e.Damage;
			while(i<hitm.size()&&(hitm[i]!=e.DamageSource||hitp[i]!=e.thing))i++;
			if(i<hitm.size()){{hitd[i]+=e.Damage;hitn[i]++;if(hitt[i].IndexOf(ty)<0)hitt[i]=hitt[i]..", "..ty;}}
			else{{hitm.push(e.DamageSource);hitp.push(e.thing);hitt.push(ty);hitd.push(e.Damage);hitn.push(1);hita.push(level.time);}}
		}}
	}}
	override void WorldTick(){{
		if(!LogOn()){{if(on)Off();return;}}
		if(!on)Start();
		if(titlemap)return;
		if(censusat&&level.time>=censusat){{censusat=0;Census();}}
		You();
		Hits();
		array<Actor> w;int now=level.time;
		for(int m=0;m<mar.size();m++){{
			let a=mar[m];
			if(!a||a.health<1)continue;
			cur.clear();w.clear();Read(a,cur,w);
			int bi=m*NI,ba=m*NA;
			if(!base[m]){{ //first look: traits rolled at spawn (hose, fearless, selfish...) still get their line
				base[m]=true;
				for(int i=0;i<NI;i++){{
					if(cur[i]&&FLAG[i]){{Report(a,i,0,cur[i]);said[bi+i]=now;onat[bi+i]=now;}}
					lastv[bi+i]=raw[bi+i]=cur[i];
				}}
				for(int i=0;i<NA;i++)lastw[ba+i]=araw[ba+i]=w[i];
				continue;
			}}
			for(int i=0;i<NI;i++){{
				int k=bi+i,o=lastv[k],n=cur[i];
				if(BURST[i]&&n&&o&&n-o<={BURST_GAP}){{lastv[k]=raw[k]=n;continue;}} //same burst goes on
				if(n!=raw[k]){{raw[k]=n;rawat[k]=now;if(!STAMP[i]||n>0)rawn[k]++;}}
				if(o==n)continue;
				if(STAMP[i]&&n<=0){{lastv[k]=n;continue;}}
				if(QUIET[i]&&said[k]>=0&&now<said[k]+QUIET[i]){{if(STAMP[i]||BURST[i])lastv[k]=n;continue;}}
				if(QUIET[i]&&rawn[k]>1)tail=String.Format(" (+%d more since the last line)",rawn[k]-1);
				held=FLAG[i]&&!n&&said[k]>=0?rawat[k]-onat[k]:0;
				if(FLAG[i]&&n)onat[k]=rawat[k];
				Report(a,i,o,n);
				tail="";rawn[k]=0;said[k]=now;lastv[k]=n;
			}}
			for(int i=0;i<NA;i++){{
				int k=ba+i;
				if(w[i]!=araw[k]){{araw[k]=w[i];arawn[k]++;}}
				if(lastw[k]==w[i])continue;
				if(AQUIET[i]&&asaid[k]>=0&&now<asaid[k]+AQUIET[i])continue;
				if(AQUIET[i]&&arawn[k]>1)tail=String.Format(" (+%d more since the last line)",arawn[k]-1);
				ReportA(a,i,w[i]);
				tail="";arawn[k]=0;asaid[k]=now;lastw[k]=w[i];
			}}
		}}
	}}
	void Report(Actor a,int i,int o,int n){{
		let m=HDMobBase(a);
{chr(10).join(report)}
	}}
	void ReportA(Actor a,int i,Actor n){{
		static const string lab[]={{{",".join(f'"{f[2]}"' for f in acts)}}};
		if(!n&&NOEND[i])return;
		Say(a,n?lab[i].." "..Who(n):lab[i].." ended");
	}}
{SHOTLOG}
}}
'''
