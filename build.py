"""Build Squad_Tactics_vX.Y.Z.pk3: patched copies of Hideous Destructor's own script files.
A later-loaded pk3 with the same path (zscript/x.zs) overrides HD's #include, so the patches
are re-applied to the current HD source on every build. Each patch must match exactly once.
Usage: python -I build.py [--no-install] [--release]
--release: build against HD's latest release (HideousDestructor-release.zip) into build/release/, for release assets;
without it the build targets HD's latest main (HideousDestructor-main.zip)."""
import glob, os, re, sys, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)  # -I leaves the script folder off the path
import ailog  # AI log ZScript (ailog.py)
DOOM = os.environ.get("DOOM_DIR") or os.path.normpath(os.path.join(HERE, "..", "..", "Doom"))  # folder holding "Hideous Destructor"
RELEASE = "--release" in sys.argv  # releases target HD's latest release, the main branch targets HD's main
HD_ZIP = os.path.join(DOOM, "Hideous Destructor", "HideousDestructor-release.zip" if RELEASE else "HideousDestructor-main.zip")
VERSION = "5.0.2"  # = the HD release it targets; own fixes bump the last number
NAME = f"Squad_Tactics_v{VERSION}.pk3"  # underscores: GitHub turns spaces in release files into dots
OUT = os.path.join(HERE, "build", *(["release"] if RELEASE else []), NAME)
INSTALL = os.path.join(DOOM, r"Hideous Destructor\MODS", NAME)

STRAP = "invoker.weaponstatus[0]&VULCF_STRAPPED"
HM = "double hm=" + STRAP + "?0.1:1.; //harness: a tenth of the climb, like the BFG"

# Vulcanette harness, ported from the BFG's (wep_bfg.zs togglestrap).
VULC = [
    ("\tVULCF_DIRTYMAG=16,\n", "\tVULCF_DIRTYMAG=16,\n\tVULCF_STRAPPED=32,\n"),
    # harness comes off on death or when the gun leaves your hands; strapped = 0.4x bob
    ("""		drainheat(VULCS_HEAT,18);
	}""", """		drainheat(VULCS_HEAT,18);
		if(
			owner
			&&(
				owner.health<1
				||!owner.player
				||(
					owner.player.readyweapon!=self
					&&!NullWeapon(owner.player.readyweapon)
				)
			)
		)weaponstatus[0]&=~VULCF_STRAPPED;
		double hb=weaponstatus[0]&VULCF_STRAPPED?0.4:1.;
		bobrangex=default.bobrangex*hb;
		bobrangey=default.bobrangey*hb;
	}"""),
    # no droop while strapped
    ("\t\t\t\t&&hdp.pitch<frandom(5,8)\n",
     "\t\t\t\t&&hdp.pitch<frandom(5,8)\n\t\t\t\t&&!(weaponstatus[0]&VULCF_STRAPPED)\n"),
    # dropping a strapped gun unstraps it instead
    ("""	override inventory createtossable(){
""", """	override inventory createtossable(){
		if(weaponstatus[0]&VULCF_STRAPPED){
			if(
				owner
				&&owner.player
				&&owner.player.readyweapon==self
			)owner.player.setpsprite(PSP_WEAPON,findstate("togglestrap"));
			return null;
		}
"""),
    # same mass/bulk trade-off as the BFG harness, 4 lighter to swing, but only 40 bulkier (BFG: 160)
    ("double amt=10+(weaponstatus[VULCS_BATTERY]<0?0:1);",
     "double amt=10+(weaponstatus[VULCS_BATTERY]<0?0:1)-(weaponstatus[0]&VULCF_STRAPPED?4:0);"),
    ("double blx=200+(weaponstatus[VULCS_BATTERY]>=0?ENC_BATTERY_LOADED:0);",
     "double blx=200+(weaponstatus[VULCS_BATTERY]>=0?ENC_BATTERY_LOADED:0)+(weaponstatus[0]&VULCF_STRAPPED?40:0);"),
    # BFG's strap icon, moved left of the zoom number
    ("""			Font.CR_DARKGRAY
		);
	}
	override string gethelptext(){""", """			Font.CR_DARKGRAY
		);
		if(hdw.weaponstatus[0]&VULCF_STRAPPED){
			sb.drawrect(-52,-17,10,1);
			sb.drawrect(-50,-20,8,1);
			sb.drawrect(-47,-23,5,1);
		}
	}
	override string gethelptext(){"""),
    ("\t\tLWPHELP_FIRESHOOT\n",
     "\t\tLWPHELP_FIRESHOOT\n\t\t..LWPHELP_ALTFIRE..StringTable.Localize(\"$BFGWH_ALTFIRE\")\n"),
    # select clears the strap; switching away unstraps first
    ("""	select0:
		GTLG A 0 A_CheckDefaultReflexReticle(VULCS_DOT);
		goto select0bfg;
	deselect0:
		GTLG A 0;
		goto deselect0bfg;
""", """	select0:
		GTLG A 0{
			if(!countinv("NulledWeapon"))invoker.weaponstatus[0]&=~VULCF_STRAPPED;
			A_CheckDefaultReflexReticle(VULCS_DOT);
		}
		goto select0bfg;
	deselect0:
		GTLG A 0 A_JumpIf(
			""" + STRAP + """
			&&!countinv("NulledWeapon")
			,"togglestrap"
		);
		goto deselect0bfg;

	altfire:
		GTLG A 0 A_JumpIf(!sqai_vulcstrap,"nope");
	togglestrap:
		GTLG A 3{
			A_WeaponBusy();
			if(""" + STRAP + """){
				A_SetTics(6);
				A_StartSound("weapons/bfgclick",8);
			}
		}
		GTLG A 1 offset(0,WEAPONTOP+1);
		GTLG A 1 offset(0,WEAPONTOP+2);
		GTLG A 1 offset(0,WEAPONTOP+4);
		GTLG A 1 offset(0,WEAPONTOP+12);
		GTLG A 1 offset(0,WEAPONTOP+20);
		GTLG A 1 offset(0,WEAPONTOP+30);
		GTLG A 1 offset(0,WEAPONTOP+38);
		GTLG A 4{
			invoker.weaponstatus[0]^=VULCF_STRAPPED;
			if(""" + STRAP + """){
				A_SetTics(6);
				A_StartSound("weapons/bfgclick",8,CHANF_OVERLAP);
			}
			A_StartSound("weapons/bfglock",8);
			A_AddBlackout(196,96,72);
		}
		GTLG A 1 offset(0,WEAPONTOP+38);
		GTLG A 1 offset(0,WEAPONTOP+30);
		GTLG A 1 offset(0,WEAPONTOP+22);
		GTLG A 1 offset(0,WEAPONTOP+11);
		GTLG A 1 offset(0,WEAPONTOP+7);
		GTLG A 1 offset(0,WEAPONTOP+4);
		GTLG A 1 offset(0,WEAPONTOP+2);
		GTLG A 1 offset(0,WEAPONTOP+1);
		goto nope;
"""),
    # altfire now straps; firemode alone switches speed
    ("else if(justpressed(BT_FIREMODE|BT_ALTFIRE)){", "else if(justpressed(BT_FIREMODE)||(!sqai_vulcstrap&&justpressed(BT_ALTFIRE))){"),
    # strapped recoil: per-shot climb and spin-down torque
    ("""			A_MuzzleClimb(0,0,-frandom(0.1,0.3),-frandom(0.4,0.8));
""", "\t\t\t" + HM + """
			A_MuzzleClimb(0,0,-frandom(0.1,0.3)*hm,-frandom(0.4,0.8)*hm);
"""),
    ("""			A_MuzzleClimb(frandom(0.4,0.6),-frandom(0.4,0.6));
""", "\t\t\t" + HM + """
			A_MuzzleClimb(frandom(0.4,0.6)*hm,-frandom(0.4,0.6)*hm);
"""),
]

# DERPs and HERPs vs Revenant missiles (BoneDrone): a real bullet, aimed with lead and drop so it lands,
# and any DERP/HERP bullet that hits one destroys it. They also skip their aim pause / spin-up for missiles.
# Aim help is auto mode only: manual control (DERP cmd idle, HERP bnowallbouncesnd) aims as normal.
DRONESHOT = """

// shared by DERPs and HERPs: dead-on aim at Revenant missiles
class SquadDroneShot play{
	// invisible missile-only scan: nearest live hostile Revenant missile in sight within range and within
	// halfangle of the bot's facing sideways, at any height (a vertical slice, no scan dot)
	static BoneDrone Scan(actor bot,double range,double halfangle){
		if(!sqai_dronemissile)return null;
		BoneDrone best=null,bd;
		let it=ThinkerIterator.Create("BoneDrone");
		while(bd=BoneDrone(it.Next())){
			if(bd.health<1||!bd.bshootable||!bot.isHostile(bd))continue;
			double dist=bot.distance3d(bd);
			if(dist>range||bot.absangle(bot.angle,bot.angleto(bd))>halfangle||!bot.checksight(bd))continue;
			range=dist;best=bd;
		}
		return best;
	}
	// turns the shooter straight at its BoneDrone target from muzzle height zofs; true if nothing is in the way
	static bool Aim(actor shooter,double zofs){
		let bd=BoneDrone(shooter.target);
		if(!bd||bd.health<1||!sqai_dronemissile)return false;
		vector3 d=level.vec3diff(shooter.pos+(0,0,zofs),bd.pos+(0,0,bd.height*0.5));
		shooter.angle=atan2(d.y,d.x);
		shooter.pitch=-atan2(d.z,d.xy.length());
		flinetracedata lt;
		shooter.linetrace(shooter.angle,4096,shooter.pitch,offsetz:zofs,data:lt);
		return lt.hitactor==bd;
	}
	// re-aims a just-fired bullet at where the missile will be when the bullet gets there.
	// HD bullets fly straight for their speed each tic, then drop by gravity; the bullet is the newest
	// thinker so it moves last, and the missile moves before its first trace unless it already did this
	// tic (prev is reset to pos at the start of every tic). If a fast missile would slip between two tics
	// of flight, the bullet goes up to 15% faster to land on it.
	// shortcut: assumes the missile keeps its current velocity (its homing adds up to ~5 units over a
	// HERP's longest 4-tic shot, the missile is 24 wide); model its homing if far shots still miss.
	static void Guide(HDBulletActor b,actor shooter){
		let bd=BoneDrone(shooter.target);
		if(!b||!bd||bd.health<1||!sqai_dronemissile)return;
		int moved=bd.pos==bd.prev?1:0;
		int k=0;vector3 aim;double dist;
		do{
			k++;
			aim=bd.pos+bd.vel*(k-1+moved)+(0,0,bd.height*0.5);
			dist=level.vec3diff(b.pos,aim).length();
		}while(k<8&&dist>k*b.speed*1.15);
		b.speed=max(b.speed,dist/k); // the bullet caps each tic's flight at speed, so raise both
		double f=clamp((dist-(k-1)*b.speed)/b.speed,0.,1.);
		aim.z+=b.getgravity()*((k-1)*(k-2)*0.5+f*(k-1));
		vector3 d=level.vec3diff(b.pos,aim);
		b.vel=d.unit()*b.speed;
		b.angle=atan2(d.y,d.x);
		b.pitch=-atan2(d.z,d.xy.length());
		shooter.angle=b.angle;
		shooter.pitch=b.pitch;
	}
}"""

DERP = [
    # its target is gone (a missile that blew up): scans on
    ("\t\tDERP A 0 A_JumpIf(cmd==DERP_IDLE,\"spawn\");\n", "\t\tDERP A 0 A_JumpIf(cmd==DERP_IDLE||!target,\"spawn\"); //Squad Tactics\n"),
    ("\t\tflinetracedata dlt;\n\t\tlinetrace(\n\t\t\tangle,DERP_RANGE,pitch,",
     "\t\tSquadDroneShot.Aim(self,2);\n\t\tflinetracedata dlt;\n\t\tlinetrace(\n\t\t\tangle,DERP_RANGE,pitch,"),
    ("\t\tHDBulletActor.FireBullet(self,\"HDB_9\",zofs:2,spread:2.,speedfactor:frandom(0.97,1.03));\n",
     "\t\tlet shot=HDBulletActor.FireBullet(self,\"HDB_9\",zofs:2,spread:2.,speedfactor:frandom(0.97,1.03));\n"
     "\t\tif(cmd!=DERP_IDLE)SquadDroneShot.Guide(shot,self);\n\t\tsquadsecret=false;\n"),
    # missile in a clear line: straight to aim instead of 3 tics of turning
    ("\t\tDERP AAA 1 A_FaceTarget(20,20,0,0,FAF_TOP,-4);\n",
     "\t\tDERP AAA 1{\n\t\t\tif(cmd!=DERP_IDLE&&SquadDroneShot.Aim(self,2))setstatelabel(\"aim\");\n"
     "\t\t\telse A_FaceTarget(20,20,0,0,FAF_TOP,-4);\n\t\t}\n"),
    # and no 2-tic pause before the first shot
    ("\t\tDERP A 2 A_JumpIf(!DerpTargetCheck(),\"noshot\");\n",
     "\t\tDERP A 2{\n\t\t\tif(!DerpTargetCheck())setstatelabel(\"noshot\");\n"
     "\t\t\telse if(sqai_dronemissile&&BoneDrone(target))A_SetTics(0);\n\t\t}\n"),
    # every look also runs the vertical missile scan over its front half; a missile beats any monster
    ("\t\tif(\n\t\t\tflags&LOF_NOJUMP\n\t\t\t&&target\n",
     "\t\tlet sbd=SquadDroneShot.Scan(self,DERP_RANGE,90);\n"
     "\t\tif(sbd){target=sbd;setstatelabel(\"missile\");return;}\n"
     "\t\tif(\n\t\t\tflags&LOF_NOJUMP\n\t\t\t&&target\n"),
    ("\n\n\n//usable has separate actors to preserve my own sanity",
     DRONESHOT + "\n\n\n//usable has separate actors to preserve my own sanity"),
    # hacked DERP stays secret until its first shot: its crawling doesn't call enemies onto it
    ("\tint ammo;\n\tint botid;\n",
     "\tint ammo;\n\tint botid;\n\tbool squadsecret; //hacked off the enemy: they don't know until it shoots\n"),
    ("\t\tif(bfriendly&&!random(0,50))A_AlertMonsters(0,AMF_TARGETEMITTER);\n",
     "\t\tsquadhumtic=0;\n\t\tif(bfriendly&&!squadsecret&&!random(0,50))A_AlertMonsters(0,AMF_TARGETEMITTER);\n"),
    ("\t\t\t\t\tif(owner.player)mo.bfriendly=true;else mo.bfriendly=owner.bfriendly;\n",
     "\t\t\t\t\tmo.squadsecret=sqai_hacksecret&&!!owner.player&&!mo.bfriendly;\n"
     "\t\t\t\t\tif(owner.player)mo.bfriendly=true;else mo.bfriendly=owner.bfriendly;\n"),
]

HERP = [
    # laser sight (herplaser.zs)
    ("\t\t}else bnogravity=pos.z-floorz<=12;\n\t\tif(bnogravity)vel.xy*=getfriction();\n\t\tsuper.tick();\n",
     "\t\t}else bnogravity=pos.z-floorz<=12;\n\t\tif(bnogravity)vel.xy*=getfriction();\n\t\tsuper.tick();\n\t\tif(!bdestroyed)SquadLaserTick(); //Squad Tactics: laser sight (herplaser.zs)\n"),
    # HERPs put down by engineers are locked for the player (engineer.zs)
    ("\t\t\thu.angle=angle;\n", "\t\t\thu.angle=angle;\n\t\t\tif(squaddrm){hu.weaponstatus[0]|=HERPUsable.SQUADDRM;hu.squadtag=squadtag;} //Squad Tactics: an engineer's HERP stays locked (engineer.zs)\n"),
    ("\taction void A_DeployHERP(){\n", "\taction void A_DeployHERP(){\n\t\tif(A_SquadDRM()){setweaponstate(\"nope\");return;} //Squad Tactics: an engineer's HERP (engineer.zs)\n"),
    ("A_JumpIf(pressingzoom(),\"raisetofire\")", "A_JumpIf(pressingzoom()&&!A_SquadDRM(justpressed(BT_ZOOM)),\"raisetofire\")"),
    ("\n\tunload:\n", "\n\tunload:\n\t\tTNT1 A 0 A_JumpIf(A_SquadDRM(),\"nope\"); //Squad Tactics: an engineer's HERP (engineer.zs)\n"),
    ("\n\treload:\n", "\n\treload:\n\t\tTNT1 A 0 A_JumpIf(A_SquadDRM(),\"nope\"); //Squad Tactics: an engineer's HERP (engineer.zs)\n"),
    ("\n\taltreload:\n", "\n\taltreload:\n\t\tTNT1 A 0 A_JumpIf(A_SquadDRM(),\"nope\"); //Squad Tactics: an engineer's HERP (engineer.zs)\n"),
    ("\n\taltunload:\n", "\n\taltunload:\n\t\tTNT1 A 0 A_JumpIf(A_SquadDRM(),\"nope\"); //Squad Tactics: an engineer's HERP (engineer.zs)\n"),
    ("\t\t\t\tmo.master!=owner\n", "\t\t\t\tmo.master!=owner\n\t\t\t\t&&!mo.squaddrm //Squad Tactics: an engineer's HERP can't be hacked (engineer.zs)\n"),
    # HERPs that see a player in a level's first 8 s shut down: not the ones engineers put down
    ("\t\t\t\t\t&&level.time<(TICRATE<<3)\n", "\t\t\t\t\t&&level.time<(TICRATE<<3)\n\t\t\t\t\t&&!squaddrm //Squad Tactics: an engineer's HERP is never there at the start (engineer.zs)\n"),
    # vertical missile scan: a thin slice at the sweep's angle, floor to ceiling, before the visible 5-line scan
    ("\t\tif(!random(0,8192))battery--;\n\t\tA_ClearTarget();\n",
     "\t\tif(!random(0,8192))battery--;\n\t\tA_ClearTarget();\n"
     "\t\tlet sbd=SquadDroneShot.Scan(self,4096,3);\n"
     "\t\tif(sbd){\n\t\t\ttarget=sbd;\n\t\t\tsetstatelabel(\"ready\");\n"
     "\t\t\tmessage(Stringtable.Localize(\"$HERP_ENEMY\"));\n\t\t\treturn;\n\t\t}\n"),
    # engineers' HERPs hold their fire while an engineer is in the way (engineer.zs)
    ("\t\t\t&&absangle(angle,angleto(target))<1.\n\t\t,\"shoot\");\n",
     "\t\t\t&&absangle(angle,angleto(target))<1.\n\t\t\t&&!SquadEngiInLine() //Squad Tactics: an engineer in the way (engineer.zs)\n\t\t,\"shoot\");\n\t\tHERP A 0 A_JumpIf(SquadHoldOver()||!target,\"idle\"); //Squad Tactics: also when the target is gone (a missile)\n"),
    ("\t\t\t\t}else setstatelabel(\"shoot\");\n", "\t\t\t\t}else if(SquadEngiInLine())setstatelabel(\"aim\"); //Squad Tactics: an engineer in the way (engineer.zs)\n\t\t\t\telse setstatelabel(\"shoot\");\n"),
    # no half-second spin-up for missiles
    ("\t\tHERP A 12 A_StartSound(\"weapons/vulcanup\",CHAN_BODY,CHANF_OVERLAP);\n",
     "\t\tHERP A 12{\n\t\t\tA_StartSound(\"weapons/vulcanup\",CHAN_BODY,CHANF_OVERLAP);\n"
     "\t\t\tif(sqai_dronemissile&&BoneDrone(target))setstatelabel(\"aim\");\n\t\t}\n"),
    ("\t\tHERP A 1 A_FaceTarget(3.,3.,0,0,FAF_TOP,-4);\n",
     "\t\tHERP A 1{if(!SquadDroneShot.Aim(self,6))A_FaceTarget(3.,3.,0,0,FAF_TOP,-4);}\n"),
    ("\t\t\tHDBulletActor.FireBullet(self,\"HDB_426\",zofs:6,spread:1,distantsound:\"world/herpfar\");\n",
     "\t\t\tlet shot=HDBulletActor.FireBullet(self,\"HDB_426\",zofs:6,spread:1,distantsound:\"world/herpfar\");\n"
     "\t\t\tif(!bnowallbouncesnd)SquadDroneShot.Guide(shot,self);\n\t\t\tsquadsecret=false;\n"),
    # hacked HERP stays secret until its first shot: enemies treat its laser dot as their own, as before the hack
    ("\tint botid;\n\n\toverride bool cancollidewith",
     "\tint botid;\n\tbool squadsecret; //hacked off the enemy: they don't know until it shoots\n\n\toverride bool cancollidewith"),
    ("\t\t\thdmobai.frighten(self,128,mst,HDMobAI.FRIGHT_HOSTILEONLY);\n",
     "\t\t\tif(!(HERPBot(mst)&&HERPBot(mst).squadsecret))hdmobai.frighten(self,128,mst,HDMobAI.FRIGHT_HOSTILEONLY);\n"),
    ("\t\t\t\t\tif(owner.player)mo.bfriendly=true;else mo.bfriendly=owner.bfriendly;\n",
     "\t\t\t\t\tmo.squadsecret=sqai_hacksecret&&!!owner.player&&!mo.bfriendly;\n"
     "\t\t\t\t\tif(owner.player)mo.bfriendly=true;else mo.bfriendly=owner.bfriendly;\n"),
]

BONER = [
    ("\toverride bool cancollidewith(actor other,bool passive){\n\t\treturn\n\t\t\tbhitowner",
     """	// any DERP or HERP bullet that hits a Revenant missile destroys it
	override int DamageMobj(actor inflictor,actor source,int damage,name mod,int flags,double angle){
		if(sqai_dronemissile&&(DERPBot(source)||HERPBot(source))){
			damage=health+10; // ends at -10 so the HERP's shoot-the-corpse check lets go
			flags|=DMG_FORCED;
		}
		return super.DamageMobj(inflictor,source,damage,mod,flags,angle);
	}
	override bool cancollidewith(actor other,bool passive){\n\t\treturn\n\t\t\tbhitowner"""),
    # hovering within 5 m of one spot for over 3 s: blows up (A_Die, same as its 10-minute self-destruct)
    ("\t\t\tA_FaceMovementDirection();\n\t\t}\n\t}\n",
     """			A_FaceMovementDirection();
			if(squadsetoff&&health>0)A_Die();
			if(health>0&&sqai_bonerloiter){
				if(
					squadstill<1
					||level.vec3diff(squadspot,pos).length()>HDCONST_ONEMETRE*5
				){
					squadspot=pos;
					squadstill=1;
				}else if(++squadstill>TICRATE*3)A_Die();
			}
		}
	}
	vector3 squadspot;int squadstill; //where it's been hanging around, and for how many tics
	bool squadsetoff; //caught in an explosion: full blast wherever it is
"""),
    ("\t\t\tif(\n\t\t\t\t!target\n", "\t\t\tif(!squadsetoff)if(\n\t\t\t\t!target\n"),
    # jetpacks (revjet.zs): a missile fired in flight doesn't home in
    ("class Boner:HDMobBase replaces Revenant{", '#include "zscript/squad_revjet.zs"'+"\nclass Boner:HDMobBase replaces Revenant{"),
    ('let aaa=spawn("BoneDrone",', 'let aaa=spawn(SquadJetShot(),'),
    ("\t\t\tfirefatigue+=int(HDCONST_MAXFIREFATIGUE*0.8);\n", "\t\t\tif(SquadJetFree()){bfrightened=true;return;}\n\t\t\tfirefatigue+=int(HDCONST_MAXFIREFATIGUE*0.8);\n"),
]

# Ninja Pirate flees when hurt like vanilla, but only for 3-5 s per pain, then comes back at you
PIRATE = [
    ("\tbool cloaked;\n", "\tbool cloaked;\n\tint squadcoward; //tics of running away left\n"),
    # vanilla: runs the whole time it's cloaked under 90 health
    ("\t\tbfrightened=health<90;\n",
     "\t\tif(squadcoward>0)squadcoward--;\n\t\tbfrightened=health<90&&(squadcoward>0||!sqai_pirate);\n"),
    # pain (cloak state): start a 3-5 s run, not extended by more hits
    ("\t\t\tbfrightened=true;\n",
     "\t\t\tbfrightened=true;\n\t\t\tif(health<90&&squadcoward<1)squadcoward=random(3*TICRATE,5*TICRATE);\n"),
    # cloaked chase: while it stalks, the plan walks it and it stays cloaked (pirate.zs)
    ("\t\tA_Chase(\"melee\",flags:CHF_NIGHTMAREFAST);\n",
     "\t\tA_Chase(\"melee\",flags:CHF_NIGHTMAREFAST|(SquadStalks()?CHF_DONTMOVE:0)); //Squad Tactics: stalking (pirate.zs)\n"),
    ("\t\t\t&&health>160\n\t\t\t&&!tsighted\n", "\t\t\t&&health>160\n\t\t\t&&!tsighted\n\t\t\t&&!SquadStalks()\n"),
]
# Imps (imps.zs): their plans hang on overrides in our file; the Healer's shield ball can go to a friend
IMPS = [("class HealerImp:FighterImp{\n", '#include "zscript/squad_imps.zs"\n#include "zscript/squad_pirate.zs"\nclass HealerImp:FighterImp{\n'),
        ("\t\t#### G 0 A_SpawnProjectile(\"ShieldImpBall\",gunheight,8,0,CMF_AIMDIRECTION,pitch);\n",
         "\t\t#### G 0{if(!SquadShieldThrow())A_SpawnProjectile(\"ShieldImpBall\",gunheight,8,0,CMF_AIMDIRECTION,pitch);} //Squad Tactics: for a friend (imps.zs)\n")]

# Backpack: holding reload/unload on loose rounds speeds up, 1x to 3x over 2 s of continuous hold.
# Vanilla cycle = 2-tic insert/extract + 8-tic wait; we shorten the wait. Letting go resets.
PACK = [
    ("\tarray<string> items;\n\tdouble itembulk;\n", """	array<string> items;
	double itembulk;
	int squadstart,squadlast,squadwait;
	void SquadPace(){
		int i=weaponstatus[SISTAT_SELINDEX];
		string s=i>=0&&selectableitems.size()>i?selectableitems[i]:"";
		if(level.maptime<squadlast||level.maptime-squadlast>2)squadstart=level.maptime; //key was let go, or a new map: back to normal speed
		double spd=1.;
		if(sqai_packfast&&((class<HDRoundAmmo>)(s)||(class<FourMilAmmo>)(s)))spd+=min(level.maptime-squadstart,70)/35.;
		squadwait=max(1,int(10/spd+0.5)-2);
	}
"""),
    ("\treload:\n\t\tTNT1 A 2{\n", "\treload:\n\t\tTNT1 A 2{\n\t\t\tinvoker.SquadPace();\n"),
    ("\tunload:\n\t\tTNT1 A 2{\n", "\tunload:\n\t\tTNT1 A 2{\n\t\t\tinvoker.SquadPace();\n"),
]
for key in ("Reload", "Unload"):
    PACK.append(("\t\tTNT1 AAAAAAAA 1 A_JumpIf(!Pressing%s(),\"nope\");\n\t\tgoto readyend;\n" % key, """		TNT1 A 1{
			if(!Pressing%s())return resolvestate("nope");
			if(--invoker.squadwait>0)return resolvestate(null);
			invoker.squadlast=level.maptime;
			return resolvestate("readyend");
		}wait;
""" % key))

# Mag manager: filling and emptying mags/clips takes half the time per round (rounded up, never 0)
MAGS = [
    ("A_SetTics(invoker.thismag.inserttime);", "A_SetTics(sqai_magfast?(invoker.thismag.inserttime+1)/2:invoker.thismag.inserttime);"),
    ("A_SetTics(invoker.thismag.extracttime);", "A_SetTics(sqai_magfast?(invoker.thismag.extracttime+1)/2:invoker.thismag.extracttime);"),
]

# Rocket grenades hitting an enemy before they arm (first 3 tics) land about 600 points of blunt force:
# magic shields soak it first (a Hell Knight's whole 500), small unarmoured enemies (<=150 spawn health) die,
# everything else takes heavy damage and a bleeding wound; Hell Knight weight (mass 1000) and lighter get staggered.
# Unarmed never explodes (vanilla: 1 hit in 21 did). No bounce off monsters: Babuins and healer imps always get pierced (the grenade flies on), anything lighter than
# the Chaingunner (mass 200) 1 in 4 (never our marines); otherwise 1 in 3 (1 in 4 for the heavier ones and our marines) lodges, smokes and explodes inside them 1.8-2.2 s later, else it is gone.
ROCKET = [
    ("\t\tif(!primed&&random(0,20)){\n",
     "\t\tif(!primed&&(sqai_glimpact||random(0,20))){\n\t\t\tif(sqai_glimpact&&blockingobject&&SquadImpact(blockingobject))return;\n"),
    ("""	states{
	spawn:
		ROCQ A 3;
""", """	actor squadpassed;
	override bool CanCollideWith(actor other,bool passive){
		return other!=squadpassed;
	}
	bool SquadImpact(actor victim){
		if(
			!victim.bismonster
			||victim.player
			||!victim.bshootable
			||victim.health<1
		)return false;
		bool through=victim is "Babuin"||victim is "HealerImp"||(victim.mass<200&&!SquadLadder.IsMarine(victim)&&!random(0,3));
		victim.A_StartSound("misc/punch",CHAN_AUTO,CHANF_OVERLAP);
		double punch=600;
		let shl=HDMagicShield(victim.findinventory("HDMagicShield"));
		if(shl&&shl.amount>0){
			punch-=shl.amount;
			HDMagicShield.Deplete(victim,600,shl);
		}
		if(punch>0){
			let arm=HDArmourWorn.Find(victim);
			//forced: marines would otherwise often survive on 5 health
			if(!arm&&victim.spawnhealth()<=150)victim.damagemobj(self,target,victim.health+random(10,30),"melee",DMG_FORCED);
			else{
				victim.damagemobj(self,target,int(punch*frandom(0.2,0.3)*(arm?0.5:1.)),"melee",DMG_NO_ARMOR);
				if(victim)HDBleedingWound.inflict(
					victim,punch*frandom(0.025,0.04),punch*frandom(0.008,0.012),
					source:target,damagetype:"bashing",hitlocation:pos
				);
			}
		}
		if(victim&&victim.mass<=1000)hdmobbase.forcepain(victim);
		if(through){
			squadpassed=victim;
			bmissile=true;
			vel*=frandom(0.5,0.8);
		}else if(!random(0,victim.mass<200&&!SquadLadder.IsMarine(victim)?2:3)){
			//lodged: 1 in 4 per hit for every enemy (1 in 3 on the ones pierced 1 in 4) smokes out of them and goes off 1.8-2.2 s later
			squadlodged=victim;
			squadfuse=random(63,77);
			bnointeraction=true;
			binvisible=true;
			vel=(0,0,0);
		}else destroy();
		return true;
	}
	actor squadlodged;
	int squadfuse;
	override void Tick(){
		if(!squadfuse){super.Tick();return;}
		if(squadlodged)setorigin(squadlodged.pos+(0,0,squadlodged.height*0.5),true);
		if(!(squadfuse%3)){
			let smk=spawn("HDSmoke",pos,ALLOW_REPLACE);
			if(smk){
				smk.scale*=0.4;
				smk.vel+=(frandom(-1,1),frandom(-1,1),frandom(0.3,1.));
			}
		}
		if(--squadfuse)return;
		primed=true;
		bnointeraction=false;
		ExplodeSlowMissile(null,squadlodged);
	}
	states{
	spawn:
		ROCQ A 3;
"""),
]

# Scavenger zombies: a human zombie raised after dropping its gun comes back unarmed and runs the
# squad* states on HDHumanoid (mob.zs): melee within 5 m, else walk to its lost gun, else the nearest
# usable gun in sight (30 m). Own ammo type = endless reloads like vanilla; another ammo type = only
# what's loaded plus mags/shells it collects while its target isn't in its view cone; dry = kept until
# it reaches ammo or a loaded gun (searched every 2 s, idle or not). A held gun is destroyed on pickup
# (weaponstatus kept) and re-dropped on death with the rounds left. Vulcanettes: Chaingunners only, and
# Chaingunners take nothing else. Bodies keep their own sprite (no whole-body swaps), except
# own-body gun art: shotgunners with a rifle/SMG/pistol (SGRF, gunart.py), zombiemen with a pistol (PSZM,
# pistolart.py) or a shotgun (SGZM, sgzmart.py).
SCAV_FIELDS = """
	//Squad Tactics scavengers (see the squad* states below)
	bool squadraised;
	class<HDWeapon> squadgun; //held gun: the actor is destroyed while held, its weaponstatus lives here
	int squadws[HDWEP_STATUSSLOTS];
	int squadtype,squadkind,squadmag,squadcap,squadburst,squadlook,squadstuck,squadidle,squadchasetic;
	class<HDAmmo> squadammo; //mag or shell class that reloads the held gun
	array<int> squadspare; //rounds per collected mag, or shells per collected pile
	actor squadgoal;
	HDWeapon squadknocked; //last gun a player dropped nearby: fetched before anything else, even instead of punching
	double squadbest;
	array<actor> squadskip; //items it got stuck walking to, all ignored until squadskiptil
	array<actor> squadfailed,squadnever; //items it ever got stuck on / stuck on twice (ignored for good: no 13 s walk-into-the-wall loop)
	int squadskiptil;
	transient bool squadskinchk; //not saved: false again after a load, SquadSkinFix runs once
	SpriteID squadskinspr; //sprite forced every tic (gun art), 0 = the class's own; SpriteID = saved by name (a saved int pointed at another sprite once the sprite list changed)
	TranslationID squadtrans; //own translation, saved at a zombieman's first pickup
	bool squadtransset;

	enum SquadGuns{SHG_NONE,SHG_PISTOL,SHG_SMG,SHG_ZM66,SHG_VULC,SHG_HUNTER,SHG_SLAYER}
	enum SquadKinds{SHK_NONE,SHK_9MM,SHK_426,SHK_12GA}
	static int SquadGunType(actor w){
		if(w is "HDPistol")return SHG_PISTOL;
		if(w is "HDSMG")return SHG_SMG;
		if(w is "ZM66AssaultRifle")return SHG_ZM66;
		if(w is "Vulcanette")return SHG_VULC;
		if(w is "Hunter")return SHG_HUNTER;
		if(w is "Slayer")return SHG_SLAYER;
		return SHG_NONE;
	}
	static int SquadAmmoKind(int type){
		if(type==SHG_PISTOL||type==SHG_SMG)return SHK_9MM;
		if(type==SHG_ZM66||type==SHG_VULC)return SHK_426;
		if(type==SHG_HUNTER||type==SHG_SLAYER)return SHK_12GA;
		return SHK_NONE;
	}
	//weaponstatus slot of the magazine (-1 there = none inserted); -1 for tube/break-action guns
	static int SquadMagSlot(int type){
		if(type==SHG_PISTOL)return PISS_MAG;
		if(type==SHG_SMG)return SMGS_MAG;
		if(type==SHG_ZM66)return ZM66S_MAG;
		if(type==SHG_VULC)return VULCS_MAG1;
		return -1;
	}
	//4.26 mags: 51 = sealed 50, +100 = dirty
	static int SquadMag426(int m){return m<0?0:min(m%100,50);}
	//rounds ready to fire: magazine/tube plus a live chamber
	static int SquadRounds(HDWeapon w,int type){
		switch(type){
		case SHG_PISTOL:return max(w.weaponstatus[PISS_MAG],0)+(w.weaponstatus[PISS_CHAMBER]==2?1:0);
		case SHG_SMG:return max(w.weaponstatus[SMGS_MAG],0)+(w.weaponstatus[SMGS_CHAMBER]==2?1:0);
		case SHG_ZM66:return SquadMag426(w.weaponstatus[ZM66S_MAG])+((w.weaponstatus[0]&ZM66F_CHAMBER)?1:0);
		case SHG_VULC:return SquadMag426(w.weaponstatus[VULCS_MAG1]);
		case SHG_HUNTER:return max(w.weaponstatus[HUNTS_TUBE],0)+(w.weaponstatus[HUNTS_CHAMBER]==2?1:0);
		case SHG_SLAYER:return (w.weaponstatus[SLAYS_CHAMBER1]==2?1:0)+(w.weaponstatus[SLAYS_CHAMBER2]==2?1:0);
		}
		return 0;
	}
	static void SquadSetRounds(HDWeapon w,int type,int r){
		int slot=SquadMagSlot(type);
		bool hasmag=slot>=0&&w.weaponstatus[slot]>=0;
		switch(type){
		case SHG_PISTOL:
			w.weaponstatus[PISS_CHAMBER]=r>0?2:0;
			if(hasmag||r>1)w.weaponstatus[PISS_MAG]=max(r-1,0);
			break;
		case SHG_SMG:
			w.weaponstatus[SMGS_CHAMBER]=r>0?2:0;
			if(hasmag||r>1)w.weaponstatus[SMGS_MAG]=max(r-1,0);
			break;
		case SHG_ZM66:
			if(r>0)w.weaponstatus[0]|=ZM66F_CHAMBER;else w.weaponstatus[0]&=~ZM66F_CHAMBER;
			if(hasmag||r>1)w.weaponstatus[ZM66S_MAG]=max(r-1,0);
			break;
		case SHG_VULC:
			if(hasmag||r>0)w.weaponstatus[VULCS_MAG1]=r;
			break;
		case SHG_HUNTER:
			w.weaponstatus[HUNTS_CHAMBER]=r>0?2:0;
			w.weaponstatus[HUNTS_TUBE]=max(r-1,0);
			break;
		case SHG_SLAYER:
			w.weaponstatus[SLAYS_CHAMBER1]=r>0?2:0;
			w.weaponstatus[SLAYS_CHAMBER2]=r>1?2:0;
			break;
		}
	}
	bool SquadWantsGun(HDWeapon w){
		if(!w||w.owner)return false;
		if(SquadOwnGun(w))return true; //Thunder Buster marines (thunder.zs)
		int type=SquadGunType(w);
		if(type==SHG_NONE||(type==SHG_ZM66&&(w.weaponstatus[0]&ZM66F_CHAMBERBROKEN)))return false;
		if((type==SHG_VULC)!=(self is "VulcanetteZombie"))return false;
		return SquadAmmoKind(type)==squadorig||SquadRounds(w,type)>0;
	}
	//pickup priority: its original gun type first, then strongest to weakest
	int SquadRank(int type){
		static const int STRENGTH[]={9,6,5,2,1,4,3}; //SHG_*: Vulcanette, ZM66, Slayer, Hunter, SMG, pistol
		return type==squadorigtype?0:STRENGTH[type];
	}
	//target seen inside the view cone: its own FOV if set, else Doom's 180 degrees
	bool SquadTargetInView(){
		return target&&target.health>0
			&&absangle(angle,angleto(target))<(seefov>0?seefov:90.)
			&&checksight(target);
	}
	//held foreign gun with nothing loaded and no spares (own-kind guns reload from pockets forever)
	bool SquadDry(){
		return squadgun&&squadkind!=squadorig&&squadmag<1&&squadspare.size()<1;
	}
	bool SquadIsAmmo(actor mo){
		if(!squadgun||mo.getclass()!=squadammo||Inventory(mo).owner)return false;
		let mm=HDMagAmmo(mo);
		if(!mm)return Inventory(mo).amount>0;
		mm.SyncAmount();
		for(int i=0;i<mm.mags.size();i++)if(mm.mags[i]>0)return true;
		return false;
	}
	bool SquadCanFetch(HDWeapon w,double range){
		return SquadWantsGun(w)&&distance3d(w)<range&&squadskip.find(w)==squadskip.size()&&squadnever.find(w)==squadnever.size();
	}
	//unarmed or dry: a gun it knocked out of a player's hands first.
	//Unarmed: its lost gun, else the best usable gun (SquadRank, then nearest; keeps its pick on a tie). Dry: ammo for its gun, else a usable gun.
	//Armed with a foreign gun and no target in view: ammo for it.
	actor SquadFindGoal(){
		double range=30*HDCONST_ONEMETRE;
		if(level.time>=squadskiptil)squadskip.clear();
		bool dry=SquadDry();
		if((!squadgun||dry)&&SquadCanFetch(squadknocked,range))return squadknocked;
		if(!squadgun){
			if(SquadCanFetch(squadlost,range))return squadlost;
		}else if(!dry&&(squadkind==squadorig||SquadTargetInView()))return null;
		actor ammo=null,gun=null;
		double ammod=range,gunsc=1e9;
		let it=BlockThingsIterator.Create(self,range);
		while(it.next()){
			let mo=it.thing;
			if(squadskip.find(mo)<squadskip.size()||squadnever.find(mo)<squadnever.size())continue;
			double dd=distance3d(mo);
			bool seen=mo==squadgoal||checksight(mo)||SquadSeeBelow(mo); //keeps its current pick when a ledge hides it; marines look over ledges
			if(dd<ammod&&SquadIsAmmo(mo)&&seen){
				ammo=mo;
				ammod=dd;
			}else if((!squadgun||dry)&&dd<range&&SquadWantsGun(HDWeapon(mo))&&seen){
				double sc=(SquadOwnGun(HDWeapon(mo))?-1:SquadRank(SquadGunType(mo)))*range+(mo==squadgoal?0.:dd);
				if(sc<gunsc){
					gun=mo;
					gunsc=sc;
				}
			}
		}
		return ammo?ammo:gun;
	}
	void A_SquadChase(){
		//once per tic: a blocked shot (A_TurnToAim -> see -> squadsee) lands back here the same tic and recursed till the game crashed
		if(squadchasetic==level.time)return;
		squadchasetic=level.time;
		if(SquadBecome())return; //a loaded gun in hand: a full marine again (marinebecome.zs)
		if(SquadDryReact())return; //dry marine: stims, frags, kamikaze, grenade flee/throw-back, DERP kicks (quickreact.zs)
		if(!target)A_HDLook(LOF_NOJUMP); //walking to an item while idle: still notice players
		if(squadgoal&&Inventory(squadgoal)&&Inventory(squadgoal).owner)squadgoal=null;
		if(--squadlook<1){
			squadlook=18; //called every 4 tics: rescan every 2 s
			let ng=SquadFindGoal();
			if(ng!=squadgoal){
				squadgoal=ng;
				squadstuck=0;
				squadbest=ng?distance2d(ng):0.;
			}
		}
		bool armed=squadgun&&!SquadDry();
		//a gun with rounds (or reloads) left: shoot whenever it can see its target, never punch (squadfire reloads or goes dry)
		if(armed&&target&&target.health>0&&SquadSeesBlurred(target)){
			setstatelabel("squadmissile");
			return;
		}
		if(squadgoal&&SquadLadderWalk(squadgoal))return; //goal up on a platform: the marine ladder beats punching (marinegap.zs)
		if(
			!armed
			&&target
			&&target.health>0
			&&distance3d(target)<5*HDCONST_ONEMETRE
			&&SquadSees(target) //behind a wall or smoke: fetch the gun instead of chasing round the corner
			&&(!squadgoal||(squadgoal!=squadknocked&&distance3d(squadgoal)>=distance3d(target))) //a gun or ammo nearer than the target comes first
		){
			A_HDChase("melee",null);
			return;
		}
		if(squadgoal){
			if(
				distance2d(squadgoal)<radius+squadgoal.radius+32
				&&abs(squadgoal.pos.z-pos.z)<=height
			){
				setstatelabel("squadtake");
				return;
			}
			SquadWalk(squadgoal);
			return;
		}
		if(armed)A_HDChase("melee","squadmissile");
		else A_HDChase("melee",null);
	}
	void SquadWalk(actor dest){
		if(SquadLadderWalk(dest))return; //goal on a platform above: marine ladder (marinegap.zs)
		if(pos.z>floorz+1)return; //airborne (jump down, fall): pushes piled up mid-air and carried it far past the goal
		vector2 to=Vec2To(dest);
		double dd=to.length();
		if(dd<squadbest-4){
			squadbest=dd;
			squadstuck=0;
		}else if(++squadstuck>26){ //3 s without getting closer: ignore it (and every other one it failed) for 10 s
			squadskip.push(dest);
			if(squadfailed.find(dest)<squadfailed.size())squadnever.push(dest);else squadfailed.push(dest);
			squadskiptil=level.time+10*35;
			squadgoal=null;
			squadlook=0;
			return;
		}
		to/=max(dd,1.);
		vector2 dir=to;
		for(int i=0;i<5;i++){ //straight, else veer 45 then 90 degrees around what's in the way
			dir=rotatevector(to,((i+1)/2)*(i%2==1?45.:-45.));
			if(checkmove(pos.xy+dir*radius*2,PCM_DROPOFF))break;
		}
		angle+=clamp(deltaangle(angle,atan2(dir.y,dir.x)),-30,30);
		vel.xy+=dir*speed*0.16;
		CheckFootStepSound();
	}
	void A_SquadTake(){
		let inv=Inventory(squadgoal);
		squadgoal=null;
		squadlook=0;
		if(!inv||inv.owner||distance2d(inv)>radius+inv.radius+32)return;
		let w=HDWeapon(inv);
		if(w){
			if(!SquadWantsGun(w)||(squadgun&&!SquadDry()))return;
			if(SquadOwnGun(w)){SquadOwnTake(w);return;}
			SquadDropGun(); //the empty one in its hands, only now that it has a loaded one
			squadgun=w.getclass();
			for(int i=0;i<HDWEP_STATUSSLOTS;i++)squadws[i]=w.weaponstatus[i];
			squadtype=SquadGunType(w);
			squadkind=SquadAmmoKind(squadtype);
			squadmag=SquadRounds(w,squadtype);
			squadburst=0;
			if(squadtype==SHG_PISTOL){squadcap=15;squadammo="HD9mMag15";}
			else if(squadtype==SHG_SMG){squadcap=30;squadammo="HD9mMag30";}
			else if(squadtype==SHG_HUNTER){squadcap=squadws[HUNTS_TUBESIZE]+1;squadammo="HDShellAmmo";}
			else if(squadtype==SHG_SLAYER){squadcap=2;squadammo="HDShellAmmo";}
			else{squadcap=50;squadammo="HD4mMag";}
			//a foreign Vulcanette's other four mags are its only reloads
			if(squadtype==SHG_VULC&&squadkind!=squadorig){
				for(int i=VULCS_MAG2;i<=VULCS_MAG5;i++){
					if(squadws[i]>0)squadspare.push(SquadMag426(squadws[i]));
					squadws[i]=-1;
				}
			}
			w.destroy();
			SquadDrawGun();
			return;
		}
		if(!SquadIsAmmo(inv))return;
		let mm=HDMagAmmo(inv);
		if(mm){
			mm.SyncAmount();
			for(int i=mm.mags.size()-1;i>=0;i--){
				if(mm.mags[i]<1)continue; //empties stay on the floor
				squadspare.push(min(mm.mags[i],squadcap));
				mm.mags.delete(i);
			}
			mm.amount=mm.mags.size();
			if(mm.amount<1)mm.destroy();
		}else{
			squadspare.push(inv.amount);
			inv.destroy();
		}
	}
	void A_SquadShoot(){
		switch(squadtype){
		case SHG_PISTOL:
			HDBulletActor.FireBullet(self,"HDB_9",spread:3.,speedfactor:frandom(0.97,1.03));
			A_StartSound("weapons/pistol",CHAN_WEAPON);
			A_EjectPistolCasing();
			break;
		case SHG_SMG:
			HDBulletActor.FireBullet(self,"HDB_9",speedfactor:1.1);
			A_StartSound("weapons/smg",CHAN_WEAPON);
			A_EjectSMGCasing();
			break;
		case SHG_ZM66:
			HDBulletActor.FireBullet(self,"HDB_426");
			A_StartSound("weapons/rifle",CHAN_WEAPON);
			break;
		case SHG_VULC:
			HDBulletActor.FireBullet(self,"HDB_426",spread:2,distantsound:"world/vulcfar");
			A_StartSound("weapons/vulcanette",CHAN_WEAPON,CHANF_OVERLAP);
			break;
		case SHG_HUNTER:
			Hunter.Fire(self,squadws[HUNTS_CHOKE]);
			break;
		case SHG_SLAYER:
			Slayer.Fire(self,squadmag<2,squadws[squadmag<2?SLAYS_CHOKE2:SLAYS_CHOKE1]);
			A_StartSound("weapons/slayersingle",CHAN_WEAPON);
			break;
		}
		if(self is "HoopBubble")frame=6; //the SS sprite fires on G, the others on F
		A_MonsterMuzzleClimb(frandom(-0.05,0.3),frandom(-0.05,0.2));
		squadmag--;
		if(squadburst<1){
			if(squadtype==SHG_SMG)squadburst=random(2,8);
			else if(squadtype==SHG_ZM66)squadburst=random(1,5);
			else if(squadtype==SHG_VULC)squadburst=random(4,20);
			else squadburst=1;
		}
		squadburst--;
		if(squadmag<1)squadburst=0;
	}
	void A_SquadAfterShot(){
		if(squadburst>0){
			A_SetTics(squadtype==SHG_VULC?0:1);
			return;
		}
		if(squadtype==SHG_HUNTER){
			A_StartSound("weapons/huntrackbak",8);
			A_SpawnItemEx("HDSpentShell",
				cos(pitch)*8,0,height-7-sin(pitch)*8,
				vel.x+cos(pitch)*cos(angle-random(86,90))*6,
				vel.y+cos(pitch)*sin(angle-random(86,90))*6,
				vel.z+sin(pitch)*random(5,7),0,
				SXF_ABSOLUTEMOMENTUM|SXF_NOCHECKPOSITION|SXF_TRANSFERPITCH
			);
			A_SetTics(random(8,14));
		}else A_SetTics(random(4,12));
	}
	void A_SquadReload(){
		int slot=SquadMagSlot(squadtype);
		if(slot>=0){
			if(squadws[slot]>=0)HDMagAmmo.SpawnMag(self,squadammo,0); //drop the empty
			squadws[slot]=0;
			A_StartSound("weapons/rifleload",8);
		}else A_StartSound("weapons/huntreload",8);
		if(squadkind==squadorig)squadmag=squadcap; //own ammo type: endless pockets, like vanilla
		else if(slot>=0){
			squadmag=squadspare[0];
			squadspare.delete(0);
		}else{
			while(squadmag<squadcap&&squadspare.size()>0){
				squadmag++;
				squadspare[0]--;
				if(squadspare[0]<1)squadspare.delete(0);
			}
		}
	}
	void SquadDropGun(bool dropgun=true){
		if(!squadgun)return;
		HDWeapon w=null;
		if(dropgun)w=DropNewWeapon(squadgun);
		if(w){
			for(int i=0;i<HDWEP_STATUSSLOTS;i++)w.weaponstatus[i]=squadws[i];
			SquadSetRounds(w,squadtype,squadmag);
		}
		bool mags=SquadMagSlot(squadtype)>=0;
		for(int i=0;i<squadspare.size();i++){
			if(mags)HDMagAmmo.SpawnMag(self,squadammo,squadspare[i]);
			else{
				let s=Inventory(DropNewItem(squadammo));
				if(s)s.amount=squadspare[i];
			}
		}
		squadspare.clear();
		squadgun=null;
	}
	override void SquadDeathDrop(){SquadDropGun(!SquadLadder.IsMarine(self)||squadtype!=SHG_PISTOL||SquadAI.Roll(3));}
	override void SquadRaise(){
		if(
			sqai_scavenge
			&&bhasdropped
			&&squadorig>0
			&&(
				self is "ZombieStormtrooper"
				||self is "ZombieShotgunner"
				||self is "UndeadHomeboy"
				||self is "VulcanetteZombie"
				||self is "HoopBubble"
				||(self is "HDOperator"&&!(self is "BotBot"))
			)
		){
			squadhvmoving=false;squadraised=true;
			squaddried=false; //a marine that ran dry and died: plain scavenger now (ranked picks, AMMO_FIELDS)
			squadhurry=false;
			squadgoal=null;
			squadlook=0;
			squadskip.clear();
			if((bhashelmet&&self is "ZombieShotgunner")||self is "VulcanetteZombie"||self is "ShotgunMarine")SquadDrawGun(); //jackboot/Chaingunner: fists until it has a gun
		}
	}
	//own body, held gun drawn: zombieman and shotgunner sprites only (Doom art; Freedoom and other bodies unchanged)
	void SquadDrawGun(){
		if(!bplayingid)return;
		bool shotgun=squadtype==SHG_HUNTER||squadtype==SHG_SLAYER;
		if((bhashelmet&&self is "ZombieShotgunner")||self is "ShotgunMarine"||self is "ChainsawMarine"){ //helmeted jackboot / shotgun / sawless chainsaw marine (Doomguy body): Allied Marines art
			int t=squadgun?squadtype:SHG_NONE;
			squadskinspr=GetSpriteIndex(t==SHG_NONE?"ALY1":t==SHG_PISTOL?"ALY2":t==SHG_HUNTER?"ALY5":t==SHG_SLAYER?"AL11":"ALY3");
			return;
		}
		if(sprite==GetSpriteIndex("POSS")||sprite==GetSpriteIndex("PSZM")||sprite==GetSpriteIndex("SGZM")){ //zombieman: pistol or shotgun art
			if(!squadtransset){squadtransset=true;squadtrans=translation;}
			//the SMG zombie's colours blacken palette 92-111, the shotgun's steel: rifle-zombie colours instead
			if(shotgun&&self is "ZombieStormtrooper")A_SetTranslation("ZombieRifle");
			else translation=squadtrans;
			squadskinspr=GetSpriteIndex(squadtype==SHG_PISTOL?"PSZM":shotgun?"SGZM":"POSS");
		}
		else if(sprite==GetSpriteIndex("SPOS")||sprite==GetSpriteIndex("SGRF"))squadskinspr=GetSpriteIndex(shotgun?"SPOS":"SGRF");
		else if(sprite==GetSpriteIndex("CPOS")||sprite==GetSpriteIndex("VBRS")||(self is "VulcanetteMarine"&&(sprite==GetSpriteIndex("ALY6")||sprite==GetSpriteIndex("ALY1"))))squadskinspr=GetSpriteIndex(squadgun?"CPOS":"VBRS"); //unarmed Chaingunner: Berserker Commando art
	}
	bool SquadInOwnStates(){
		return instatesequence(curstate,resolvestate("squadsee"))
			||instatesequence(curstate,resolvestate("squadtake"))
			||instatesequence(curstate,resolvestate("squadaim"));
	}
	override void Tick(){
		super.Tick();
		if(!self||isfrozen())return;
		if(!squadskinchk){squadskinchk=true;SquadSkinFix();}
		if(squadskinspr)sprite=SquadBareSkin(); //class states re-set their own sprite (spawn); kept through death (weaponless when down/dead, allies.zs)
		if(!squadraised)return;
		//idle (no target): still looks for a gun or ammo every 2 s
		if(--squadidle<1){
			squadidle=70;
			if(
				!target
				&&inpainablesequence(self)
				&&!instatesequence(curstate,resolvestate("standup"))
				&&!SquadInOwnStates()
				&&(!squadgun||SquadDry()||squadkind!=squadorig)
				&&SquadFindGoal()
			){
				squadlook=0;
				setstatelabel("squadsee");
			}
		}
	}
"""
SCAV_STATES = """		stop; //ends HD's standup chain: walking with a picked-up gun counted as getting up (weaponless look)
	squadsee:
		#### ABCD 4 A_SquadChase();
		loop;
	squadtake:
		#### E 10 A_StartSound("weapons/pocket",9);
		#### E 6 A_SquadTake();
		---- A 0 setstatelabel("squadsee");
	squadmissile:
		#### ABCD 3 A_TurnToAim(40,shootstate:"squadaim");
		loop;
	squadaim:
		#### E 3 A_FaceLastTargetPos(30);
		#### E 1 A_StartAim(maxtics:random(0,35),leadtype:SAL_LEAD_RANDOM,inaccuracy:10);
	squadfire:
		#### E 0 A_JumpIf(squadmag<1,"squadreload");
		#### F 1 bright light("SHOT") A_SquadShoot();
		#### E 1 A_SquadAfterShot();
		#### E 0 A_JumpIf(squadburst>0,"squadfire");
		#### E 0 A_JumpIf(squadmag<1,"squadreload");
		#### E 0 A_JumpIf(random(0,2)&&target&&SquadSeesBlurred(target),"squadaim");
		---- A 0 setstatelabel("squadsee");
	squadreload:
		#### A 0 A_JumpIf(squadkind!=squadorig&&squadspare.size()<1,"squaddry");
		#### ABCD 3 A_HDChase("melee",null,CHF_FLEE);
		#### E 10 A_StartSound("weapons/pocket",9);
		#### E 8 A_SquadReload();
		---- A 0 setstatelabel("squadsee");
	squaddry:
		#### E 8{squadlook=0;} //foreign gun, nothing left: keep it, search for ammo or a loaded gun
		---- A 0 setstatelabel("squadsee");
		stop; //ends the state chain for SquadInOwnStates
	squadsprites: //never entered: GetSpriteIndex only finds sprites some state names (else -1 = crash when drawn)
		PSZM A 0;
		SGZM A 0;
		SGRF A 0;
		ALY1 A 0;
		ALY2 A 0;
		ALY3 A 0;
		SSHG A 0;
		ALY5 A 0;
		ALY8 A 0;
		AL10 A 0;
		AL17 A 0;
		SQTB A 0;
		ALY9 A 0;
		AL11 A 0;
		VBRS A 0;
		stop;
"""
SCAV_MOB = [
    ("\tHDWeapon DropNewWeapon(class<hdweapon> type){\n\t\tlet www=HDWeapon(DropNewItem(type,256));\n",
     "\tHDWeapon squadlost; //Squad Tactics: the gun this mob dropped last\n"
     "\tint squadorig; //ammo kind of the first gun it dropped (HDHumanoid.SHK_*)\n"
     "\tint squadorigtype; //type of that gun (HDHumanoid.SHG_*): top of its pickup priority list\n"
     "\tHDWeapon DropNewWeapon(class<hdweapon> type){\n\t\tlet www=HDWeapon(DropNewItem(type,256));\n"
     "\t\tif(www){\n\t\t\tsquadlost=www;SquadKeptGun(www);\n"
     "\t\t\tif(!squadorig){\n\t\t\t\tsquadorigtype=HDHumanoid.SquadGunType(www);\n"
     "\t\t\t\tsquadorig=HDHumanoid.SquadAmmoKind(squadorigtype);\n\t\t\t}\n\t\t}\n"),
    ("\tbool jammed;\n", "\tbool jammed;\n" + SCAV_FIELDS),
    ("\tmelee:\n", SCAV_STATES + "\tmelee:\n"),
    # an unarmed scavenger's melee never chains into an aimed shot
    ('findstate("aiming",true)\n', 'findstate("aiming",true)&&!squadraised\n'),
]
SCAV_DAMAGE = [
    ("\tvirtual void deathdrop(){}\n",
     "\tvirtual void deathdrop(){}\n\tvirtual void SquadDeathDrop(){}\n\tvirtual void SquadRaise(){}\n"),
    # held gun drops even when a half-raised corpse skips deathdrop()
    ("\t\t\t\t\tbfloatbob=false;\n", "\t\t\t\t\tbfloatbob=false;\n\t\t\t\t\tSquadDeathDrop();\n"),
    ("\t\taff.master=self;aff.ticker=0;\n", "\t\taff.master=self;aff.ticker=0;\n\t\tSquadRaise();\n"),
]
# The player drops the gun in hand on death (HD keeps it on the corpse); same rules as HD's Disarm. OnDrop below marks it for scavengers.
DEATH_DROP = [("\t\t\tif(www)www.OnPlayerDeathOrIncap();\n\t\t\tif(player.attacker is \"HDFire\")",
               "\t\t\tif(www)www.OnPlayerDeathOrIncap();\n"
               "\t\t\tif(sqai_deathdrop&&www&&www.owner==self&&!www.bdontdisarm){ //Squad Tactics\n"
               "\t\t\t\tif(www is \"Vulcanette\")www.weaponstatus[0]&=~VULCF_STRAPPED; //a strapped gun would only start to unstrap\n"
               "\t\t\t\telse if(www is \"BFG9K\")www.weaponstatus[0]&=~BFGF_STRAPPED;\n"
               "\t\t\t\tDropInventory(www);\n\t\t\t}\n"
               "\t\t\tif(player.attacker is \"HDFire\")")]

# Any gun a player drops (knocked loose, incapacitated, fumbled, fall, or dropped by hand): every raised scavenger
# within 30 m makes it its first pick, used while unarmed or dry, even instead of punching (SquadFindGoal, A_SquadChase)
DROPPED = [("\t\t\tif(hd_encumbrance<1.){\n", "\t\t\tif(hd_encumbrance<1.&&!sqai_nowepmax){ //Squad Tactics\n"),
            ("\t\t\tif(ttt!=\"\")hdp.wephelptext=\"\\cu\"..gettag()..\"\\n\"..ttt;\n",
             "\t\t\tif(ttt!=\"\")hdp.wephelptext=\"\\cu\"..gettag()..\"\\n\"..ttt..SquadLaserSight.HelpLine(self); //Squad Tactics: laser take-off combo\n"),
            ("\toverride void OnDrop(Actor dropper){\n\t\tif(bjustchucked&&target){\n",
            "\toverride void OnDrop(Actor dropper){\n"
            "\t\tif(dropper&&dropper.player&&(HDHumanoid.SquadGunType(self)||self is \"ThunderBuster\")){ //Squad Tactics\n"
            "\t\t\tlet it=BlockThingsIterator.Create(dropper,30*HDCONST_ONEMETRE);\n"
            "\t\t\twhile(it.next()){\n"
            "\t\t\t\tlet zzz=HDHumanoid(it.thing);\n"
            "\t\t\t\tif(zzz&&zzz.squadraised&&zzz.health>0&&(HDHumanoid.SquadGunType(self)||zzz.SquadOwnGun(self))){\n"
            "\t\t\t\t\tzzz.squadknocked=self;\n\t\t\t\t\tzzz.squadlook=0;\n\t\t\t\t}\n"
            "\t\t\t}\n\t\t}\n"
            "\t\tif(bjustchucked&&target){\n")]

# every way into a scavenger's native gun code goes through see/missile/shoot; it rescans for guns at once
SCAV_JUMP = [("\n\t" + l + ":\n", "\n\t" + l + ":\n\t\t#### A 0{if(squadraised){squadlook=0;setstatelabel(\"squadsee\");}}\n")
             for l in ("see", "missile", "shoot")]

# Pistol zombie drawn with a pistol in Doom (Leviathan's sprites, sprites/PSZM* from pistolart.py).
# nodelay: the action also runs on spawn, later frames are #### and keep the sprite.
PISTOL_LOOK = [("\t\tPOSS E 1{\n\t\t\tA_HDLook();\n",
                "\t\tPOSS E 1 nodelay{\n\t\t\tif(bplayingid)sprite=getspriteindex(\"PSZM\");\n\t\t\tA_HDLook();\n")]

# Doomguy-body marines drawn with the Allied Marines set for the gun in hand (sprites/ALY*, marineart.py), Doom only.
# HD's own translations (Rifleman, Enforcer, Redshirt, HattedJackboot...) recolour them like PLAY.
OPERATOR = [
    # our HDOperator code lives in operator.zs (extend class): fields, scavenger raise, sprite swap, ammo, resupply
    ("\t\tA_SetTranslation(trnsl);\n\t}\n", "\t\tA_SetTranslation(trnsl);\n\t\tSquadSprInit(); //Squad Tactics\n\t}\n"),
    ("\t\tif(messagetimer>0)messagetimer--;\n", "\t\tif(messagetimer>0)messagetimer--;\n\t\tSquadSprTick(); //Squad Tactics\n"),
    # a scavenger has nothing of its own to reload, no rocket range rule, and shoots whatever it picked up
    ("\t\tif(!threat){\n", "\t\tif(!threat&&!squadraised){\n"),
    ("\t\tif(wep==HDMW_ROCKET)meleethreshold=-800;\n", "\t\tif(wep==HDMW_ROCKET&&!squadraised)meleethreshold=SquadRL()?-SQUAD_RLMIN:-800; //Squad Tactics: rocket launcher marine backs off and holds fire within 6 m (HD: 800 units, ~22 m)\n"),
    ("\t\tout statelabel missilestate\n\t){\n",
     "\t\tout statelabel missilestate\n\t){\n\t\tif(squadraised)return super.CanDoMissile(targsight,targdist,missilestate);\n"),
    # raised, it goes back for its main gun, not the pistol dropped after it (rocket launcher: not usable, pistol stays)
    # our pistol carriers drop it 3 in 10 on death: SquadDeathPistolDrop() wraps HD's whole HDPistol block (statuses included)
    ("\t\t\t//drop the pistol\n\t\t\tdropped=DropNewWeapon(\"HDPistol\");\n\t\t\tdropped.vel=vel+(frandom(-1,1),frandom(-1,1),2);\n"
     "\t\t\tif(pistolloaded){\n\t\t\t\tdropped.weaponstatus[PISS_MAG]=pistolloaded-1;\n\t\t\t\tdropped.weaponstatus[PISS_CHAMBER]=2;\n"
     "\t\t\t}else{\n\t\t\t\tdropped.weaponstatus[PISS_MAG]=0;\n\t\t\t\tdropped.weaponstatus[PISS_CHAMBER]=0;\n\t\t\t}\n",
     "\t\t\t//drop the pistol\n\t\t\tlet squadmain=squadlost;\n\t\t\tif(SquadDeathPistolDrop()){\n"
     "\t\t\t\tdropped=DropNewWeapon(\"HDPistol\");\n\t\t\t\tdropped.vel=vel+(frandom(-1,1),frandom(-1,1),2);\n"
     "\t\t\t\tif(pistolloaded){\n\t\t\t\t\tdropped.weaponstatus[PISS_MAG]=pistolloaded-1;\n\t\t\t\t\tdropped.weaponstatus[PISS_CHAMBER]=2;\n"
     "\t\t\t\t}else{\n\t\t\t\t\tdropped.weaponstatus[PISS_MAG]=0;\n\t\t\t\t\tdropped.weaponstatus[PISS_CHAMBER]=0;\n\t\t\t\t}\n\t\t\t}\n"
     "\t\t\tif(SquadGunType(squadmain)||squadmain is \"ThunderBuster\")squadlost=squadmain;\n"),
]
# Thunderbuster marine (thunder.zs, packed as zscript/squad_thunder.zs): HDMW_THUNDER = 5, gunloaded = battery charge
OPERATOR += [
    ("\t\tHDMW_ROCKET=4,\n", "\t\tHDMW_ROCKET=4,\n\t\tHDMW_THUNDER=5, //Squad Tactics: Thunderbuster marine\n\t\tHDMW_BFG=6, //Squad Tactics: BFG marine\n\t\tHDMW_BOSS=7, //Squad Tactics: sniper marine (boss rifle)\n"),
    ("\t\telse if(wep==HDMW_ROCKET)gunmax=randompick(6,1,1,1,1);", "\t\telse if(wep==HDMW_THUNDER)gunmax=20;\n\t\telse if(wep==HDMW_BOSS)gunmax=10; //Squad Tactics: sniper marine\n\t\telse if(wep==HDMW_BFG)gunmax=1; //Squad Tactics: BFG marine: one ball, then two fresh batteries\n\t\telse if(wep==HDMW_ROCKET)gunmax=randompick(6,1,1,1,1);"),
    ("\t\t\telse if(wep==HDMW_ROCKET)trnsl=\"Rocketeer\";\n", "\t\t\telse if(wep==HDMW_ROCKET)trnsl=\"Rocketeer\";\n\t\t\telse if(wep==HDMW_THUNDER)trnsl=\"Thunderer\";\n\t\t\telse if(wep==HDMW_BOSS)trnsl=\"Sniperer\";\n\t\t\telse if(wep==HDMW_BFG)trnsl=random(1,5)==1?\"Pinker\":\"Silverer\"; //Squad Tactics: 1 in 5 BFG marines pink\n"),
    ("\t\t\t\t\tawp==HDMW_ROCKET\n\t\t\t\t\t&&gunloaded<random(1,gunmax)\n",
     "\t\t\t\t\tawp==HDMW_ROCKET\n\t\t\t\t\t&&gunloaded<random(1,gunmax)\n\t\t\t\t)||(\n\t\t\t\t\t(awp==HDMW_THUNDER||awp==HDMW_BFG) //Squad Tactics\n\t\t\t\t\t&&gunloaded<1\n\t\t\t\t)||(\n\t\t\t\t\tawp==HDMW_BOSS //Squad Tactics: sniper marine\n\t\t\t\t\t&&gunloaded<random(1,gunmax>>1)\n"),
    ("\t\t\t\t||(wep<=4&&gunloaded>0)\n", "\t\t\t\t||(wep<=HDMW_BOSS&&gunloaded>0)\n"),
    ("\t\t\t\telse if(wep==HDMW_ROCKET)setstatelabel(\"shootrl\");\n",
     "\t\t\t\telse if(wep==HDMW_ROCKET)setstatelabel(\"shootrl\");\n\t\t\t\telse if(wep==HDMW_THUNDER)setstatelabel(\"shootthunder\");\n\t\t\t\telse if(wep==HDMW_BFG)setstatelabel(\"shootbfg\");\n\t\t\t\telse if(wep==HDMW_BOSS)setstatelabel(\"snipe\");\n"),
    ("class Rifleman:HDOperator{\n", '#include "zscript/squad_quickreact.zs"\n#include "zscript/squad_tbscope.zs"\n#include "zscript/squad_obituary.zs"\n#include "zscript/squad_marineheavy.zs"\n#include "zscript/squad_marinefootsteps.zs"\n#include "zscript/squad_adapt.zs"\n#include "zscript/squad_ailog.zs"\n#include "zscript/squad_moblog.zs"\n#include "zscript/squad_marinemorale.zs"\n#include "zscript/squad_marinewake.zs"\n#include "zscript/squad_marineroute.zs"\n#include "zscript/squad_marinebust.zs"\n#include "zscript/squad_marinedoor.zs"\n#include "zscript/squad_marinewire.zs"\n#include "zscript/squad_marinenades.zs"\n#include "zscript/squad_marinesmoke.zs"\n#include "zscript/squad_marinesearch.zs"\n#include "zscript/squad_searchgas.zs"\n#include "zscript/squad_marinecover.zs"\n#include "zscript/squad_marineherp.zs"\n#include "zscript/squad_marinederp.zs"\n#include "zscript/squad_marinegap.zs"\n#include "zscript/squad_teabag.zs"\n#include "zscript/squad_operator.zs"\n#include "zscript/squad_thunder.zs"\n#include "zscript/squad_bfgmarine.zs"\n#include "zscript/squad_sniper.zs"\n#include "zscript/squad_chainsaw.zs"\n#include "zscript/squad_allies.zs"\n#include "zscript/squad_marinebecome.zs"\n#include "zscript/squad_pickslots.zs"\n#include "zscript/squad_slayertoggle.zs"\n#include "zscript/squad_derphum.zs"\n#include "zscript/squad_bfgnomove.zs"\n#include "zscript/squad_midtex.zs"\n#include "zscript/squad_weaponkeys.zs"\n#include "zscript/squad_thermal.zs"\n#include "zscript/squad_thermwarm.zs"\n#include "zscript/squad_nvscene.zs"\n#include "zscript/squad_lasersight.zs"\n#include "zscript/squad_herplaser.zs"\n#include "zscript/squad_lasergunspr.zs"\n#include "zscript/squad_smoke.zs"\n#include "zscript/squad_teargas.zs"\n#include "zscript/squad_thunderzone.zs"\n#include "zscript/squad_firezone.zs"\n#include "zscript/squad_blood.zs"\n#include "zscript/squad_darkness.zs"\n#include "zscript/squad_customs.zs"\n#include "zscript/squad_tips.zs"\n#include "zscript/squad_known.zs"\n#include "zscript/squad_noise.zs"\nclass Rifleman:HDOperator{\n'),
] + SCAV_JUMP
# Explosives vs teammates (our marines only, SquadBlastTeam is false on HD's): a live monster on its side within sqai_teamgl m
# of the GL grenade / rocket spot = gun, else pistol, else no shot
OPERATOR += [
    ("\t\t\t\t&&lasttargetdist<random(100,200)\n", "\t\t\t\t&&!rlcommit&&lasttargetdist<random(100,200) //Squad Tactics: a rocket marine that began this shot from far enough finishes it\n"),
    ("\tshootrl:\n", "\tshootrl:\n\t\t#### E 0 SquadNoBoom(); //Squad Tactics\n"),
    ("\tshootgl:\n", "\tshootgl:\n\t\t#### E 0 SquadNoBoom(); //Squad Tactics\n"),
]
# Adaptive Tactics, explosives: rocket marine launcher shots in grenade mode now and then (operator.zs SquadRLGren)
OPERATOR += [
    ("\t\t#### E 1{\n\t\t\tclass<actor> mn=\"RocketGrenade\";\n\t\t\tA_LeadTarget(frandom(0.1,0.8)",
     "\t\t#### E 0 SquadRLGren(); //Squad Tactics\n\t\t#### E 1{\n\t\t\tclass<actor> mn=\"RocketGrenade\";\n\t\t\tA_LeadTarget(frandom(0.1,0.8)"),
    ("\t\t#### E 0 A_CheckKeepShooting(\"shootgl\");\n",
     "\t\t#### E 0 SquadRLGrenEnd(); //Squad Tactics\n\t\t#### E 0 A_CheckKeepShooting(\"shootgl\");\n"),
]
# Rocket launcher marine = its own hostile class RocketMarine (Rocketeer subclass, HD's Rocketeers stay vanilla):
# rocket mode (straight shot, never lobbed; grenade mode only through Adaptive Tactics, above), HD's own brown Rocketeer suit
OPERATOR += [
    ("\t\t\t\t\t(wep==HDMW_ROCKET&&gunloaded>0)\n",
     "\t\t\t\t\t(wep==HDMW_ROCKET&&gunloaded>0&&!(self is \"RocketMarine\")) //Squad Tactics: rocket launcher marine never lobs, rocket mode only\n"),
    ("\t\tif(abs(wep)==HDMW_ROCKET){\n", "\t\tif(!missilestate&&SquadRL())return false; //Squad Tactics: reload chase calls (no missile state) keep the gun in hand: a launcher pick mid pistol reload dropped a pistol mag and refilled the launcher\n\t\tif(abs(wep)==HDMW_ROCKET){\n"),
    ("\t\t\telse wep=-HDMW_ROCKET;\n", "\t\t\telse wep=-HDMW_ROCKET;\n\t\t\tif(SquadRocketPick(targdist))return false; //Squad Tactics: rocket launcher marine range rules (operator.zs)\n"),
    # our marines: 12% battle armour instead of garrison, same as HD's operators; chainsaw marine 50% in chainsaw.zs
    ("\t\tgivearmour(1.,0.12,0.6);\n",
     "\t\tgivearmour(1.,(self is \"BFGMarine\")?1.:0.12,0.6); //Squad Tactics: BFG marine always battle armour\n"),
]
# ZM66 marine = its own hostile class ZM66Marine (fields stay 0 on every other operator = vanilla):
# 1 in 5 has the grenade launcher; fire (squadzmfire): 1 in 5 the gun's 3-round burst (2), rest auto bursts of 3 (half), 5 (3 in 8) or 10 (1 in 8) rounds (1), never semi
OPERATOR += [
    ("\t\t#### E 0{gunspent=min(gunloaded,randompick(1,1,1,1,1,3));}\n",
     "\t\t#### E 0{gunspent=min(gunloaded,squadzmfire==1?randompick(3,3,3,3,5,5,5,10):squadzmfire==2?3:randompick(1,1,1,1,1,3));} //Squad Tactics: ZM66 marine fire mode\n"),
    ("\tfirezm66end:\n",
     "\t\t#### F 0 A_JumpIf(gunspent>0,\"firezm66\"); //Squad Tactics: ZM66 marine bursts longer than 3 rounds\n\tfirezm66end:\n"),
    ("\t\t\t\tif(glloaded)dropped.weaponstatus[0]|=ZM66F_GRENADELOADED;\n",
     "\t\t\t\tif(glloaded)dropped.weaponstatus[0]|=ZM66F_GRENADELOADED;\n"
     "\t\t\t\tif(squadnogl)dropped.weaponstatus[0]|=ZM66F_NOLAUNCHER; //Squad Tactics: ZM66 marine\n"
     "\t\t\t\tif(self is \"ZM66Marine\")dropped.weaponstatus[ZM66S_AUTO]=squadzmfire==2?2:1;\n"),
    ("\t\t\t\t\tawp==HDMW_ZM66\n\t\t\t\t\t&&(\n\t\t\t\t\t\t!glloaded\n",
     "\t\t\t\t\tawp==HDMW_ZM66\n\t\t\t\t\t&&(\n\t\t\t\t\t\t(!glloaded&&!squadnogl) //Squad Tactics\n"),
    ("\t\t\t\tglloaded=true;\n\t\t\t\tpistolloaded=15;\n", "\t\t\t\tglloaded=!squadnogl; //Squad Tactics\n\t\t\t\tpistolloaded=15;\n"),
]
# hose (marinecover.zs): full-auto marines stand and fire burst after burst until the target dies or hides
OPERATOR += [
    ("\t\t#### E 0 A_CheckKeepShooting(\"pullzm66\");\n",
     "\t\t#### E 0 SquadHosePause(gunloaded>0); //Squad Tactics: hose\n\t\t#### E 0 SquadHoseFire(gunloaded>0,\"shootzm66\");\n\t\t#### E 0 A_CheckKeepShooting(\"pullzm66\");\n"),
    ("\t\t#### E 0 A_CheckKeepShooting(\"firesmg\");\n",
     "\t\t#### E 0 SquadHosePause(gunloaded>0); //Squad Tactics: hose\n\t\t#### E 0 SquadHoseFire(gunloaded>0,\"shootsmg\");\n\t\t#### E 0 A_CheckKeepShooting(\"firesmg\");\n"),
    ("\t\t#### ABCD 3 A_TurnToAim(40,shootstate:\"aiming\");\n",
     "\t\t#### ABCD 3 A_TurnToAim(SquadAimTurn(40),shootstate:\"aiming\"); //Squad Tactics: our marines swing round faster (Reality difficulty)\n"),
]
# SMG marine = its own hostile class SMGMarine (Infiltrator subclass): 1 in 4 has the grenade launcher (half of those as the GL SMG, no Blooper); 3 in 10 fire 3-round bursts (squadzmfire 2), rest HD's own SMG operator fire
OPERATOR += [
    ("\tshootsmg:\n\t\t#### E 1;\n", "\tshootsmg:\n\t\t#### E 1{squadsmgburst=0;} //Squad Tactics: SMG marine burst count\n"),
    ("\t\t#### E 0 A_JumpIf(\n\t\t\tgunloaded>0\n\t\t\t&&random(0,2)\n\t\t\t&&checksight(target)\n\t\t,\"firesmg\");\n\tfiresmgend:\n",
     "\t\t#### E 0{\n\t\t\tif(squadzmfire==2){if(gunloaded>0&&++squadsmgburst<3)setstatelabel(\"firesmg\");} //Squad Tactics: SMG marine 3-round burst\n"
     "\t\t\telse if(gunloaded>0&&random(0,2)&&checksight(target))setstatelabel(\"firesmg\");\n\t\t}\n\tfiresmgend:\n\t\t#### E 0{squadsmgburst=0;}\n"),
    ("\t\t\t\t\tdropped.weaponstatus[SMGS_CHAMBER]=0;\n\t\t\t\t}\n",
     "\t\t\t\t\tdropped.weaponstatus[SMGS_CHAMBER]=0;\n\t\t\t\t}\n"
     "\t\t\t\tif(self is \"SMGMarine\")dropped.weaponstatus[SMGS_AUTO]=squadzmfire==2?1:2; //Squad Tactics: SMG marine: burst or auto\n"
     "\t\t\t\tif(squadsmggl){if(glloaded)dropped.weaponstatus[0]|=SGLF_GRENADELOADED;else dropped.weaponstatus[0]&=~SGLF_GRENADELOADED;}\n"),
    ("\t\t\t\tdropped=DropNewWeapon(\"HDSMG\");\n",
     "\t\t\t\tdropped=DropNewWeapon(squadsmggl?(class<HDWeapon>)(\"SquadSMGGL\"):(class<HDWeapon>)(\"HDSMG\")); //Squad Tactics: SMG marine with the GL SMG\n"),
    # launcherless SMG marine: never reloads or drops a grenade launcher (same rules as the ZM66 marine)
    ("\t\t\t\t\tawp==HDMW_SMG\n\t\t\t\t\t&&(\n\t\t\t\t\t\t!glloaded\n",
     "\t\t\t\t\tawp==HDMW_SMG\n\t\t\t\t\t&&(\n\t\t\t\t\t\t(!glloaded&&!squadnogl) //Squad Tactics\n"),
    ("\t\t\tif(wep!=HDMW_SMG&&wep!=HDMW_HUNTER)return;\n",
     "\t\t\tif((wep!=HDMW_SMG&&wep!=HDMW_HUNTER)||squadnogl||squadsmggl)return; //Squad Tactics: no launcher or the GL SMG, no Blooper\n"),
]

# Vulcanette marine (vulcmarine.zs, packed as zscript/squad_vulcmarine.zs): VulcanetteZombie subclass, these hooks only touch it
VULC_MARINE = [
    # raised without his gun: a punch ends here, and cover fire would shoot with empty hands
    ("\tconsidercover:\n\t\tCPOS E 1;\n", "\tconsidercover:\n\t\t#### A 0{if(squadraised){squadlook=0;setstatelabel(\"squadsee\");}} //Squad Tactics\n\t\tCPOS E 1;\n"),
    # noticed you by sound while scanning: HD goes straight to the attack and fires into the wall between; ours starts its hunt instead
    ("\t\tCPOS EEEEEE 4 A_HDLook(label:\"missile\");\n",
     "\t\tCPOS EEEEEE 4{if(self is \"VulcanetteMarine\")A_HDLook();else A_HDLook(label:\"missile\");} //Squad Tactics: our marine never opens fire on a noise\n"),
    # a teammate stepped into the line while it aimed: no burst (vulcmarine.zs SquadVulcHold)
    ("\tvoid A_VulcZombieShot(){\n", "\tvoid A_VulcZombieShot(){\n\t\tif(SquadVulcHold()){setstatelabel(\"see\");return;} //Squad Tactics\n"),
    # longer bursts at range (vulcmarine.zs SquadVulcEnd): one burst-end hook + a shot counter
    ("\t\t\tburstcount<1\n\t\t\t||noammo()\n", "\t\t\tSquadVulcEnd() //Squad Tactics: Vulcanette marine longer bursts at range\n\t\t\t||noammo()\n"),
    ("\t\tburstcount--;\n\t\tchambers--;\n", "\t\tburstcount--;squadvshots++; //Squad Tactics\n\t\tchambers--;\n"),
    ("\t\t\tburstcount=random(3,5);\n", "\t\t\tburstcount=SquadVulcBurst(); //Squad Tactics: Vulcanette marine burst length\n"),
    ("}class VulcanetteZombie:HDHumanoid{\n", '}\n#include "zscript/squad_vulcmarine.zs"\nclass VulcanetteZombie:HDHumanoid{\n'),
    ("\t\tCPOS ABCD 5 A_TurnToAim(30,shootstate:\"aim\");\n",
     "\t\tCPOS ABCD 5 A_TurnToAim(SquadAimTurn(30),shootstate:\"aim\"); //Squad Tactics: our marines swing round faster (Reality difficulty)\n"),
    ('HDBulletActor.FireBullet(self,"HDB_426",spread:2,',
     'HDBulletActor.FireBullet(self,"HDB_426",spread:2+((self is "VulcanetteMarine"&&target)?max(0,distance3d(target)-HDCONST_ONEMETRE*20)/(HDCONST_ONEMETRE*10):0),'
     ' //Squad Tactics: Vulcanette marine: +1 spread per 10 m past 20 m\n\t\t\t'),
    # our Vulcanette marine carries no pistol: keep HD's random handgun drop for HD's own zombiemen only
    ("\t\t\tDropNewItem(\"HDHandgunRandomDrop\");\n", "\t\t\tif(!SquadLadder.IsMarine(self))DropNewItem(\"HDHandgunRandomDrop\"); //Squad Tactics\n"),
]
GAS_CHASE = [("\t\tif(onground)CheckFootstepSound();\n",  # tear gas: monsters walk out of it, never into it (misc/teargas.zs)
              "\t\tif(onground)CheckFootstepSound();\n\t\tint sqgas=SquadGas.Chase(self,speedmult);if(sqgas>1)return;if(sqgas)flags|=CHF_DONTMOVE; //Squad Tactics: tear gas (teargas.zs)\n"
              "\t\tint sqhz=SquadMonHaz(speedmult);if(sqhz>1)return;if(sqhz)flags|=CHF_DONTMOVE; //Squad Tactics: other monsters keep off marine door busters and tripwires they know (marinebust.zs)\n")]
DARK_LOOK = [("\t\t\t\t\t&&checksight(other)\n",  # darkness: noticing a player in the first place (misc/darkness.zs)
              "\t\t\t\t\t&&checksight(other)&&!SquadDarkHandler.Hides(self,other)&&!SquadSmoke.Screens(self,other) //Squad Tactics: darkness (darkness.zs), smoke and tear gas (smoke.zs)\n")]
HEAR_FRESH = [("\t\t\tif(newtarget==lastheard)lastheard=null;\n",  # hearing a target starts HD's out-of-sight count over: past its limit a marine forgot the target on its next step and alerted again at every footstep
               "\t\t\tif(newtarget==lastheard){lastheard=null;if(SquadLadder.IsMarine(self))bouncecount=0;} //Squad Tactics: a marine that hears you again doesn't forget you at once\n")]
SMOKE_LOOK = [("\t\tbool newtargetinsight=checksight(newtarget);\n",  # smoke + tear gas: a new target behind smoke isn't seen (misc/smoke.zs)
               "\t\tbool newtargetinsight=checksight(newtarget)&&!SquadSmoke.Screens(self,newtarget); //Squad Tactics: smoke and tear gas (smoke.zs)\n")]
SMOKE_SIGHT = [("\t\t;\n\t\tif(targetinsight){\n\t\t\tlasttargetpos=target.pos;\n",
                "\t\t;\n\t\tif(targetinsight&&SquadSmoke.Hides(self,target))targetinsight=false; //Squad Tactics: smoke grenade clouds block sight (smoke.zs)\n\t\tif(targetinsight){\n\t\t\tlasttargetpos=target.pos;\n")]
NO_SPRINT = [("\t\t\t//hurry up!\n\t\t\tspeedmult*=1.7;\n",
              "\t\t\t//hurry up!\n\t\t\tif(!(self is \"VulcanetteMarine\"))speedmult*=1.7; //Squad Tactics: Vulcanette marine never sprints\n"),
             ("\t\tif(HDAIOverride.HDChase(self,meleestate,missilestate,flags,speedmult))return;\n",
              "\t\tif(HDAIOverride.HDChase(self,meleestate,missilestate,flags,speedmult))return;\n\t\tif(flags&CHF_FLEE||bfrightened)squadfleeat=level.time; //Squad Tactics: running away may show its back (SquadFaceGuard)\n")]

# All HD monsters: extra first-sight reaction time for the target player's latency help (moblatency.zs).
# The tick deadline is checked besides HD's own reactiontime counter, which counts A_HDChase calls.
MOB_LATENCY = [("\t\tif(reactiontime>0)reactiontime--;\n",
                "\t\tif(reactiontime>0)reactiontime--;\n\t\tSquadLatMobSync();SquadLatMobArm(); //Squad Tactics: latency help for all monsters (moblatency.zs)\n"),
               ("\t\t\treactiontime<2\n",
                "\t\t\treactiontime<2&&!SquadLatMobHeld() //Squad Tactics: latency help (moblatency.zs)\n"),
               ("\t\t&&!reactiontime\n",
                "\t\t&&!reactiontime&&!SquadLatMobHeld() //Squad Tactics: latency help (moblatency.zs)\n")]

# Pain Lords and Knaves (painlord.zs): their plans run on top of HD's chase; the Lord's heavy ball can go to the corner its target went behind
PAIN_CHASE = [("\t\tif(\n\t\t\thealth<1\n\t\t\t||MustUnstick()\n",
               "\t\tint sqpn=SquadPainChase();if(sqpn&1)missilestate=null;if(sqpn&2)meleestate=null;if(sqpn&4)flags|=CHF_DONTMOVE|CHF_NODIRECTIONTURN; //Squad Tactics: Pain Lords, panic (painlord.zs)\n"
               "\t\tif(\n\t\t\thealth<1\n\t\t\t||MustUnstick()\n")]
PAIN_CHASE += [("(painlord.zs)\n\t\tif(\n\t\t\thealth<1\n\t\t\t||MustUnstick()\n",
                "(painlord.zs)\n\t\tflags|=SquadDsChase(flags); //Squad Tactics: waits before a place where others keep dying (noise.zs)\n\t\tif(\n\t\t\thealth<1\n\t\t\t||MustUnstick()\n")]
# a small monster in a walking Knave's way: walks on and shoves it aside instead of turning off
PAIN_CHASE += [("\t\t\t\t\t\t||blockingmobj!=target\n\t\t\t\t\t)\n",
                "\t\t\t\t\t\t||blockingmobj!=target\n\t\t\t\t\t)&&!SquadPainBump(blockingmobj,vecto,i,flags) //Squad Tactics: a Knave shoves small ones aside (painlord.zs)\n")]
PAIN_LORD = [("\t\tBOSS H 12 bright A_SpawnProjectile(\"BelphBall\",34,0,0,2,pitch);\n\t\tBOSS H 18;\n",
              "\t\tBOSS H 12 bright{if(!SquadCornerBall())A_SpawnProjectile(\"BelphBall\",34,0,0,2,pitch);} //Squad Tactics: corner shot (painlord.zs)\n"
              "\t\tBOSS H 18;\n\t\tBOSS H 0 A_JumpIf(squadpncorner==2,\"see\");\n")]

# All HD monsters: a gun line blocked by the lip of their own ledge = step up to clear it (mobledge.zs)
MOB_LEDGE = [("\t\t//consider doing a missile if no threat to flee\n\t\tif(\n\t\t\t!threat\n\t\t\t||bnofear\n\t\t){\n",
              "\t\t//consider doing a missile if no threat to flee\n\t\tif(\n\t\t\t!threat\n\t\t\t||bnofear\n\t\t){\n\t\t\tint sqml=SquadMobLedge(missilestate,flags,speedmult);if(sqml>1)return;if(sqml)missilestate=null; //Squad Tactics: steps up to shoot past its ledge (mobledge.zs)\n")]
# All HD monsters: HD's own wall climb, not up to a dead end (mobclimb.zs)
OWN_CLIMB = [("\tbool CheckClimb(){\n", "\tbool CheckClimb(){\n\t\tif(!SquadClimbOk())return false; //Squad Tactics: not up to a dead end (mobclimb.zs)\n")]
# All HD monsters on foot: the way round to where they know the player to be (monsterways.zs)
MOB_WAYS = [("\t\t\tbclimber\n\t\t\t&&CheckClimb()\n","\t\t\tbclimber\n\t\t\t&&SquadWayClimb(flags) //Squad Tactics: planned climbs too (mobclimb.zs)\n"),
            ("\t\t//if the above fucks up, just brute-force *some* valid value\n",
             "\t\tif(!threatpresent)vecto=SquadWayDir(vecto,flags); //Squad Tactics: the way round obstacles (monsterways.zs)\n\t\t//if the above fucks up, just brute-force *some* valid value\n")]
MOB_LEDGE_SPID = [("\tmissile:\n\t\tSPID # 0 A_StartSound(\"spider/walk\",CHAN_BODY);\n",
                   "\tmissile:\n\t\tSPID # 0 A_JumpIf(SquadMobLedgeBar(),\"see\"); //Squad Tactics: not into its own ledge (mobledge.zs)\n\t\tSPID # 0 A_StartSound(\"spider/walk\",CHAN_BODY);\n")]

# Shotgun marine = own hostile class ShotgunMarine (ZombieShotgunner subclass, Doomguy body like the helmeted jackboot):
# 70% Hunter, 30% Slayer, full side saddles. squadsg: 0 = HD's shotgunners (vanilla), 1 pump, 2 semi, 3 full auto, 4 Slayer.
# Slayer: both barrels 1 in 5 (HD 1 in 6). Full auto: 1 in 5 attacks = 3 shots 6 tics apart (the player's auto rate).
# Hunter marines pace their shots like the ZM66 marine (below); when hosing, semi/auto waits 7-13 tics between shots. Fire mode never flips (HD's shotgunners flip semi/pump).
SHOTGUN_MARINE = [
    # Hunter marine paces its attacks like the ZM66 marine (shotgunmarine.zs SquadAfterShot + minmissilechance 24): after a shot back to chasing with you in view
    # (else 60% fires again at your last spot), keeps chasing while it sees you, operator aim timing. The hose path (marinecover.zs) is untouched.
    ("\t\t#### E 0 A_Jump(127,\"see\");\n\t\t#### E 0 A_Jump(32,\"aiming\");\n",
     "\t\t#### E 0 SquadAfterShot(); //Squad Tactics: Hunter marine paces like the ZM66 marine\n\t\t#### E 0 A_Jump(127,\"see\");\n\t\t#### E 0 A_Jump(32,\"aiming\");\n"),
    ("\t\t#### E 1 A_SetTics(random(3,8));\n\t\t#### E 0 A_Jump(127,\"see\");\n\t\tgoto roam;\n",
     "\t\t#### E 1 A_SetTics(squadsg?2:random(3,8)); //Squad Tactics: Hunter marine: ZM66 marine's 2-tic wait\n\t\t#### E 0 SquadAfterShot();\n\t\t#### E 0 A_Jump(127,\"see\");\n\t\tgoto roam;\n"),
    ("\t\t#### A 0 A_Jump(116,\"roam\",\"roam\",\"roam\",\"roam2\",\"roam2\");\n",
     "\t\t#### A 0 A_JumpIf(squadsg>0&&squadsg<4&&targetinsight,\"see\"); //Squad Tactics: Hunter marine keeps chasing while it sees you, like the ZM66 marine\n\t\t#### A 0 A_Jump(116,\"roam\",\"roam\",\"roam\",\"roam2\",\"roam2\");\n"),
    ("\t\t#### ABCD 3 A_TurnToAim(40,shootstate:\"aiming\");\n",
     "\t\t#### ABCD 3 A_TurnToAim(SquadAimTurn(40),shootstate:\"aiming\"); //Squad Tactics: our marines swing round faster (Reality difficulty)\n"),
    ("\t\t#### E 1 A_StartAim(rate:0.94,maxtics:random(3,40),leadtype:SAL_LEAD_RANDOM,inaccuracy:13);\n",
     "\t\t#### E 1{ //Squad Tactics: Hunter marine aims as long as the ZM66 marine\n\t\t\tif(squadsg>0&&squadsg<4)A_StartAim(rate:0.88,mintics:random(0,timesdied),leadtype:SAL_LEAD_RANDOM,inaccuracy:13);\n\t\t\telse A_StartAim(rate:0.94,maxtics:random(3,40),leadtype:SAL_LEAD_RANDOM,inaccuracy:13);\n\t\t}\n"),
    ("\t\t\tif(wep==-1)setstatelabel(\"shootzm66\");\n",
     "\t\t\tif(lastinginjury>0){ //Squad Tactics: operator-style aim shake (tough cap 2-6)\n\t\t\t\tdouble lic=min(lastinginjury,2+4*squadinj);\n\t\t\t\tangle+=frandom(-0.4,0.4)*lic;\n\t\t\t\tpitch+=frandom(-0.5,0.2)*lic;\n\t\t\t}\n"
     "\t\t\tif(wep==-1)setstatelabel(\"shootzm66\");\n"),
    ("\t\t\telse setstatelabel(\"shootsg\");\n",
     "\t\t\telse{\n\t\t\t\tsquadsgburst=(squadsg==3&&!random(0,4))?2:0; //Squad Tactics: auto marine: 1 in 5 attacks fire 3 shots\n\t\t\t\tsetstatelabel(\"shootsg\");\n\t\t\t}\n"),
    ("\t\t\tif(gunloaded>1&&!random(0,5)){\n",
     "\t\t\tif(gunloaded>1&&!random(0,squadsg?4:5)){ //Squad Tactics: Slayer marine 1 in 5\n"),
    ("\t\t\tif(Hunter.Fire(self,choke)<=Hunter.HUNTER_MINSHOTPOWER)semi=false;\n",
     "\t\t\tif(Hunter.Fire(self,choke)<=Hunter.HUNTER_MINSHOTPOWER&&!squadsg)semi=false; //Squad Tactics: marine keeps its mode\n"),
    ("\t\t\t\tif(!random(0,7))semi=false;\n", "\t\t\t\tif(!random(0,7)&&!squadsg)semi=false; //Squad Tactics\n"),
    ("\t\t\tif(!random(0,7))semi=true;\n", "\t\t\tif(!random(0,7)&&!squadsg)semi=true; //Squad Tactics\n"),
    ("\t\t#### E 1{\n\t\t\tif(gunspent)setstatelabel(\"chambersg\");\n\t\t\telse A_SetTics(random(3,8));\n\t\t}\n",
     "\t\t#### E 1{\n\t\t\tif(gunspent)setstatelabel(\"chambersg\");\n"
     "\t\t\telse if(squadsg==3&&squadsgburst>0&&gunloaded>0)A_SetTics(5); //Squad Tactics: burst, a shot every 6 tics\n"
     "\t\t\telse if(squadsg==2||squadsg==3)A_SetTics(SquadHoseOk(gunloaded>0)?random(7,13):2); //Squad Tactics: ZM66 marine's 2-tic wait after a burst; the hose keeps its 7-13\n"
     "\t\t\telse A_SetTics(random(3,8));\n\t\t}\n"
     "\t\t#### E 0{if(squadsg==3&&squadsgburst>0&&gunloaded>0){squadsgburst--;setstatelabel(\"shootsg\");}} //Squad Tactics\n"
     "\t\t#### E 0 SquadHosePause(gunloaded>0); //Squad Tactics: hose (marinecover.zs)\n\t\t#### E 0 SquadHoseFire(gunloaded>0,\"shoot\");\n"),
    ("\t\t\t\t\twp.weaponstatus[HUNTS_FIREMODE]=semi?1:0;\n",
     "\t\t\t\t\twp.weaponstatus[HUNTS_FIREMODE]=squadsg?squadsg-1:semi?1:0; //Squad Tactics: marine's mode\n"),
    ("\t\t\t\t\twp.weaponstatus[SHOTS_SIDESADDLE]=random(0,12);\n\t\t\t\t\twp.weaponstatus[0]&=~HUNTF_CANFULLAUTO;\n",
     "\t\t\t\t\twp.weaponstatus[SHOTS_SIDESADDLE]=squadsg?SquadTakeRounds(\"HDShellAmmo\",12):random(0,12); //Squad Tactics: marine: saddle = shells left in its pockets, max 12\n"
     "\t\t\t\t\tif(squadsg==3)wp.weaponstatus[0]|=HUNTF_CANFULLAUTO;\n\t\t\t\t\telse wp.weaponstatus[0]&=~HUNTF_CANFULLAUTO;\n"),
    ("\t\t\t\t\twp.weaponstatus[SHOTS_SIDESADDLE]=random(0,12);\n\t\t\t\t\twp.weaponstatus[SLAYS_CHOKE1]",
     "\t\t\t\t\twp.weaponstatus[SHOTS_SIDESADDLE]=squadsg?SquadTakeRounds(\"HDShellAmmo\",12):random(0,12); //Squad Tactics: marine: saddle = shells left in its pockets, max 12\n\t\t\t\t\twp.weaponstatus[SLAYS_CHOKE1]"),
    ("class DeadJackboot:DeadZombieShotgunner{", '#include "zscript/squad_shotgunmarine.zs"\n#include "zscript/squad_engineer.zs"\nclass DeadJackboot:DeadZombieShotgunner{'),
    # our Shotgun / ShellShade marines carry no pistol: keep HD's random handgun drop for HD's own shotgunners only
    ("\t\t\tDropNewItem(\"HDHandgunRandomDrop\");\n", "\t\t\tif(!SquadLadder.IsMarine(self))DropNewItem(\"HDHandgunRandomDrop\"); //Squad Tactics\n"),
]

JACKBOOT_LOOK = [("\t\t\tsprite=GetSpriteIndex(\"PLAYA1\");\n",
                  "\t\t\tsprite=GetSpriteIndex(\"PLAYA1\");\n"
                  "\t\t\tif(bplayingid)squadskinspr=GetSpriteIndex(\"ALY3\"); //Squad Tactics: ZM66 = Allied Marines machine gun\n")]
GHOST_LOOK = [("\t\t#### E 20 A_SetScale(frandom(0.9,1.1));\n",
               "\t\t#### E 20{\n\t\t\tif(bplayingid&&sprite==GetSpriteIndex(\"PLAY\"))sprite=GetSpriteIndex(\"ALY3\"); //Squad Tactics\n"
               "\t\t\tA_SetScale(frandom(0.9,1.1));\n\t\t}\n")]

# Super Shorty: a Slayer with no stock (so no side saddle), sprites/SSHYA0.lmp from shortyart.py.
# 25% of world Slayers (map spawners, random backpacks); zombie drops stay Slayers.
SHORTY_CLASS = """// Squad Tactics: shorter, lighter, faster hands, more kick and spread
class SuperShorty:Slayer{
	default{
		//$Category "Weapons/Hideous Destructor"
		//$Title "Super Shorty"
		//$Sprite "SSHYA0"
		+hdweapon.norandombackpackspawn //backpacks roll it from their Slayers instead
		inventory.pickupmessage "You got the Super Shorty!";
		tag "Super Shorty";
		hdweapon.refid "ssl"; //HD reads 3 letters, so loadout "ssla" = "ssl" + an ignored "a"
		hdweapon.barrelsize 20,1,1; //Slayer 26, about -20%
	}
	override string,double getpickupsprite(bool usespare){return "SSHYA0",1.;}
	override string gethelptext(){ //Slayer's without the side saddle lines
		LocalizeHelp();
		return
		LWPHELP_FIRE..StringTable.Localize("$SLAWH_FIRE")..weaponstatus[SLAYS_CHOKE1]..")
"
		..LWPHELP_ALTFIRE..StringTable.Localize("$SLAWH_ALTFIRE")..weaponstatus[SLAYS_CHOKE2]..")
"
		..LWPHELP_RELOAD.."  Reload
"
		..LWPHELP_FIREMODE..StringTable.Localize("$SLAWH_FMODE")
		..LWPHELP_USE.."+"..LWPHELP_UNLOAD..StringTable.Localize("$SLAWH_UPUNL")
		..LWPHELP_UNLOADUNLOAD
		;
	}
	override double gunmass(){return 4;} //Slayer 6, about -30%
	override double weaponbulk(){return 70;} //Slayer 100, -30%
	override void InitializeWepStats(bool idfa){
		super.InitializeWepStats(idfa);
		weaponstatus[SHOTS_SIDESADDLE]=0;
	}
	override void Consolidate(){ //the Slayer's fills a side saddle: those shells go back to the pockets
		super.Consolidate();
		if(owner&&weaponstatus[SHOTS_SIDESADDLE]>0)owner.A_GiveInventory("HDShellAmmo",weaponstatus[SHOTS_SIDESADDLE]);
		weaponstatus[SHOTS_SIDESADDLE]=0;
	}
	double shortyskip;
	override void DoEffect(){ //reload/unload faster: 39 tics from pockets (Slayer 69)
		super.DoEffect();
		let psp=owner&&owner.player&&owner.player.readyweapon==self?owner.player.FindPSprite(PSP_WEAPON):null;
		if(
			!psp||!psp.curstate
			||!(psp.curstate.InStateSequence(FindState("reloadstart"))||psp.curstate.InStateSequence(FindState("unloadend")))
		){
			shortyskip=0;
			return;
		}
		shortyskip+=0.85; //tuned on the state chain: 1-tic frames cannot shrink
		while(shortyskip>=1&&psp.tics>1){
			psp.tics--;
			shortyskip--;
		}
	}
	states{
	select0: //Slayer: ready 7 tics in, this 5
		SH2G A 0{A_SquadShortySprite();invoker.swapbarrels=cvar.getcvar("hd_swapbarrels",player);}
		---- A 1 A_JumpIfInventory("NulledWeapon",1,"select1small");
		---- A 0 A_TakeInventory("NulledWeapon");
		---- A 1 A_Raise(14);
		---- A 1 A_Raise(40);
		---- A 1 A_Raise(30);
		---- A 1 A_Raise(10);
		---- A 1 A_Raise(2);
		wait;
	deselect0: //Slayer: gone 8 tics in, this 5
		SH2G A 0 A_SquadShortySprite();
		---- A 0 A_JumpIfInventory("NulledWeapon",1,"deselect1small");
		---- A 1 A_Lower(1);
		---- A 1 A_Lower(3);
		---- A 1 A_Lower(8);
		---- A 1 A_Lower(24);
		---- A 1 A_Lower(36);
		---- A 1 A_Lower(24);
		wait;
	spawn:
		SSHY A -1;
		stop;
	}
}
extend class Slayer{
	//Super Shorty in hand: the SSG's own SHT2 pictures. A sprite pack with SHT2K0 draws SHT2 in the Slayer's
	//frame order with its own offsets: use it as is; else SSHG (TEXTURES) puts vanilla SHT2 in HD's frame order.
	action void A_SquadShortySprite(){
		if(!(invoker is "SuperShorty")||!player)return;
		let psp=player.FindPSprite(PSP_WEAPON);
		if(psp)psp.sprite=GetSpriteIndex(Wads.CheckNumForName("SHT2K0",wads.ns_sprites,-1,false)>=0?"SHT2":"SSHG");
	}
}

"""
SHORTY = [
    # the gun in hand, not the first Slayer in the inventory (findinventory is exact-class: a Shorty is never found)
    ('\t\tlet sss=Slayer(caller.findinventory("Slayer"));\n',
     '\t\tlet sss=caller.player?Slayer(caller.player.readyweapon):null; //Squad Tactics\n'
     '\t\tif(!sss)sss=Slayer(caller.findinventory("Slayer"));\n'),
    # the stored shotpower only drives the muzzle climb: Shorty +30% recoil
    ("\t\t\tsss.shotpower=shotpower;\n", '\t\t\tsss.shotpower=shotpower*(sss is "SuperShorty"?1.3:1.);\n'),
    ("\t\tspread*=shotpower;\n", '\t\tspread*=shotpower;\n\t\tif(sss is "SuperShorty")spread*=1.2;\n'),
    # no side saddle to load
    ('A_JumpIf(invoker.weaponstatus[SHOTS_SIDESADDLE]>=12,"nope");',
     'A_JumpIf(invoker.weaponstatus[SHOTS_SIDESADDLE]>=12||invoker is "SuperShorty","nope");'),
    # firemode as a toggle (slayertoggle.zs); HD's hold check stays as the else branch
    ('\t\t\tif(PressingFireMode()){\n',
     '\t\t\tif(sqai_slayertoggle){if(invoker.SquadSlayerMode(PressingFireMode(),PressingReload())){setweaponstate("reloadss");return;}}\n'
     '\t\t\telse if(PressingFireMode()){\n'),
    ('\t\t\tlet ggg=Slayer(spawn("Slayer",pos,ALLOW_REPLACE));\n',
     '\t\t\tlet ggg=Slayer(spawn(SquadAI.Roll(sqai_shorty)?"SuperShorty":"Slayer",pos,ALLOW_REPLACE));\n'),
    ("class SlayerRandom:IdleDummy{\n", SHORTY_CLASS + "class SlayerRandom:IdleDummy{\n"),
    # the Slayer's states that name SH2G: a Shorty switches to SSHG right after (#### keeps it)
    ('\t\tSH2G A 0 A_JumpIf(pressingunload()&&(pressinguse()||pressingzoom()),"cannibalize");\n',
     '\t\tSH2G A 0 A_SquadShortySprite();\n\t\t#### A 0 A_JumpIf(pressingunload()&&(pressinguse()||pressingzoom()),"cannibalize");\n'),
    ('\t\tSH2G B 1 offset(0,56);\n', '\t\tSH2G B 1 offset(0,56) A_SquadShortySprite();\n'),
    ('\t\tSH2G C 5 A_StartSound("weapons/sshotl",8,CHANF_OVERLAP);\n',
     '\t\tSH2G C 5{A_SquadShortySprite();A_StartSound("weapons/sshotl",8,CHANF_OVERLAP);}\n'),
]
SHORTY_PACK = [("\t\t\t\tclass<inventory> addthis=(class<inventory>)(allactorclasses[si.randomizables[random(0,si.randomizables.size()-1)]]);\n",
                "\t\t\t\tclass<inventory> addthis=(class<inventory>)(allactorclasses[si.randomizables[random(0,si.randomizables.size()-1)]]);\n"
                "\t\t\t\tif(addthis==\"Slayer\"&&SquadAI.Roll(sqai_shorty))addthis=\"SuperShorty\"; //Squad Tactics\n")]

# Blur Sphere loadout code "blr" (free in HD + installed add-ons); any refid also lists it in the loadout editor
BLUR = [('\t\ttag "$TAG_BLURSPHERE";\n', '\t\ttag "$TAG_BLURSPHERE";\n\t\thdpickup.refid "blr"; //Squad Tactics\n')]

# Insulated armour (insulated.zs, packed as zscript/squad_insulated.zs): radiation suit fire/cold/electricity cuts + Garrison
# level armour; garrison sprite tinted (TINT); handler swaps 2 in 10 map Garrison armours for it and
# puts one beside 2 in 10 map Battle armours.
INSULATED = [("class GarrisonArmour:HDArmour replaces GreenArmor{\n",
              '#include "zscript/squad_insulated.zs"\nclass GarrisonArmour:HDArmour replaces GreenArmor{\n')]
# Downed player (marinecover.zs SquadDownWind/SquadDownShot, sqai_downaim): a longer wind-up, then bullets on the body
DOWN_AIM = [("\t\tA_SetTics(lag);\n", "\t\tlag=SquadAimLag(lag,rate,maxtics); //Squad Tactics: aim settle scales with distance for our marines (quickreact.zs)\n\t\tlag=SquadDownWind(lag)+SquadThruAdd(); //Squad Tactics: downed player (marinecover.zs), through his own smoke (marinesmoke.zs)\n\t\tSquadHunterAim.Begin(self); //Squad Tactics: clear the Hunter aim diagnostic\n\t\tSquadAimTrackStart(lag); //Squad Tactics: gun tracks the target while the aim settles (sqai_aimtrack, quickreact.zs)\n\t\tA_SetTics(lag);\n"),
            ("\t\tif(!inaccuracy)return;\n", "\t\tif(!inaccuracy||SquadExecuting())return; //Squad Tactics: finishing you off, no throw-off (quickreact.zs)\n\t\tdouble sqhpit=pitch,sqhangle=angle;\n"),
            ("\t\t\tA_ThrowOffAim(iii);\n", "\t\t\tA_ThrowOffAim(SquadHunterAim.Cap(self,iii)); //Squad Tactics: less Hunter throw-off up close (shotgunmarine.zs)\n"),
            ("\t\tangle+=DecideOnHandedness(frandom(0,inaccuracy));\n", "\t\tangle+=DecideOnHandedness(frandom(0,inaccuracy));\n\t\tsquadaimoffp=sqhpit-pitch;squadaimoffa=deltaangle(sqhangle,angle); //Squad Tactics: throw-off kept while the gun tracks (quickreact.zs)\n\t\tSquadAILog.AimThrown(self,inaccuracy,sqhpit-pitch,deltaangle(sqhangle,angle)); //Squad Tactics: AI log aim error\n")]
TINT = "0:255=%[0.165,0.093,0.020]:[1.69,0.92,0.18]"  # garrison sprite's median shade -> A35912 (163,89,18)
TRNSLATE = f'SquadInsulated="{TINT}"\n'  # world pickup: the garrison sprite itself, tinted
THUNDER = '"112:127=%[0,0,0]:[0.7,1.05,1.45]"'  # Thunderbuster marine: light blue suit; skin ramps = HD's Infiltrator ones
SILVER = '"112:127=%[0.15,0.15,0.17]:[1.15,1.17,1.25]"'  # BFG marine: silver suit (top was 1.75 = too white)
PINK = '"112:127=%[0.15,0.03,0.08]:[1.5,0.65,1.05]"'  # BFG marine, 1 in 5: pink suit
ENGINEER = '"112:127=%[0.165,0.093,0.020]:[1.69,0.92,0.18]"'  # engineer marine: the insulated armour's orange tan, suit only
OLIVE = '"112:127=%[0,0,0]:[0.24,0.24,0.26]"'  # sniper marine: black suit (HD's dark grey Infiltrator top is 0.5)
for name, suit in (("Thunderer", THUNDER), ("Silverer", SILVER), ("Pinker", PINK), ("Sniperer", OLIVE), ("Engineer", ENGINEER)):
    TRNSLATE += (f'White{name}={suit}\n'
                 f'Brown{name}={suit},"48:79=61:79","18:21=63:63","213:213=63:63"\n'
                 f'Black{name}={suit},"48:79=66:79","18:21=68:68","213:213=66:66"\n')
TRNSLATE += 'SquadVulcRed="112:127=%[0,0,0]:[1.35,0.2,0.15]"\n'  # Vulcanette marine: red suit (ALY6 = Doomguy palette)
TRNSLATE += 'SquadSawGreen="112:127=%[0,0,0]:[0.3,0.6,0.25]"\n'  # chainsaw marine: dark-ish green suit (ALY7 = Doomguy palette)
for _k in range(1, 9):  # thermal heat key (misc/thermal.zs, shaders/squadthermal.fp): green 0, blue full, red = heat; 8 = alive, lower = cooling body
    TRNSLATE += f'SqHeat{_k}="0:255=%[{0.25 + 0.45 * _k / 8:.3f},0,1]:[{0.25 + 0.75 * _k / 8:.3f},0,1]"\n'
    for _b in range(8):  # 640-class sensor (sqai_thermsensor 0): range band 0-7 from the wearer in green, 0.012 per band
        TRNSLATE += f'SqHeat{_k}_{_b}="0:255=%[{0.25 + 0.45 * _k / 8:.3f},{0.012 * (_b + 1):.3f},1]:[{0.25 + 0.75 * _k / 8:.3f},{0.012 * (_b + 1):.3f},1]"\n'
def insulated_icons(w, h, ox, oy):  # same tint for the HUD icons (no translation param there)
    return "".join(f'sprite {n},{w},{h}{{\n\toffset {o}\n\tpatch ARMSA0,0,0{{translation "{TINT}"}}\n}}\n'
                   for n, o in (("ARMFA0", f"{ox},{oy}"), ("ARMFB0", "0,-8")))
TEXTURES = insulated_icons(35, 22, 18, 22)
# Doom's own armour picture is smaller. Must match HD's ARMER0: drawbar fills a black box at the screen corner when the sizes differ
TEXTURES_ID = insulated_icons(31, 17, 15, 17)
# Super Shorty in hand (SSHG): HD's Doom 2 layout of the Slayer frames, drawn only from the IWAD's SHT2 pictures;
# A/K moved left so the barrel tips sit where the Slayer's do (screen x 159-160; SHT2A0's own offset puts them at 163-164)
# SQSHCLN = SHT2A0 without its stray orange pixel (column 8, row 21): put together from four crops that skip it
TEXTURES += ''.join(f'graphic optional {n},{w},{h}{{\n\tpatch SHT2A0,{px},{py}{{}}\n}}\n' for n, w, h, px, py in (
    ("SQSHL", 8, 55, 0, 0), ("SQSHR", 50, 55, -9, 0), ("SQSHT", 1, 21, -8, 0), ("SQSHB", 1, 33, -8, -22)))
TEXTURES += 'graphic optional SQSHCLN,59,55{\n' + ''.join(f'\tpatch {n},{x},{y}{{}}\n' for n, x, y in (
    ("SQSHL", 0, 0), ("SQSHR", 9, 0), ("SQSHT", 8, 0), ("SQSHB", 8, 22))) + '}\n'
TEXTURES += ('sprite optional SSHGA0,59,55{\n\toffset -130,-113\n\tpatch SQSHCLN,0,0{}\n}\n'
             'sprite optional SSHGK0,59,55{\n\toffset -114,-105\n\txscale 0.90\n\tyscale 0.92\n\tpatch SQSHCLN,0,0{}\n}\n'
             'sprite optional SSHGB0,81,80{\n\toffset -130,-118\n\txscale 0.95\n\tyscale 0.9\n\tpatch SHT2G0,0,0{}\n}\n'
             'sprite optional SSHGC0,77,43{\n\toffset -150,-124\n\tpatch SHT2F0,-124,0{}\n}\n'
             'sprite optional SSHGF0,77,85{\n\toffset -120,-100\n\tpatch SHT2G0,0,0{flipx}\n}\n')
for _f in "DL":  # L/M = HD's one-shell frames (never on Doom 2): same as D/E
    TEXTURES += f'sprite optional SSHG{_f}0,240,63{{\n\toffset -45,-125\n\tpatch SHT2E0,0,0{{}}\n}}\n'
for _f in "EM":
    TEXTURES += f'sprite optional SSHG{_f}0,88,51{{\n\toffset -120,-117\n\tpatch SHT2F0,0,0{{}}\n}}\n'
LANGUAGE = ('[enu]\nSQUAD_HERPDRM="Its DRM protection is too strong... can\'t use it.";\nSQUAD_HERPBOOM="The HERP blew up! Its engineer is still alive.";\nTAG_SQUADINSULATED="insulated armor";\nTAG_SQUADINSULATEDWORN="insulated armor (worn)";\n'
            'PICKUP_SQUADINSULATED="Picked up the insulated armor.";\n'
            '[en enc eng eni ena enz default]\nTAG_SQUADINSULATED="insulated armour";\nTAG_SQUADINSULATEDWORN="insulated armour (worn)";\n'
            'PICKUP_SQUADINSULATED="Picked up the insulated armour.";\n')

OBITUARIES = {  # killed by a marine: one line of the group at random (zscript/misc/obituary.zs)
    "ZM66": [
        "%o hoped it would jam.",
        "%o caught the whole burst.",
        "%o was on the wrong end of a barrel.",
        "%o got two in the chest and one in the head.",
    ],
    "SMG": [
        "%o was perforated by 9mm.",
        "%o got hosed down.",
        "%o died of many small problems.",
        "%o was turned into a colander.",
        "%o thought 9mm was a sidearm round.",
    ],
    "SHOTGUN": [
        "%o took a dose of buckshot to heart.",
        "%o ate both barrels.",
        "%o was too close for comfort.",
        "%o got the full spread.",
        "%o chewed on some 12 gauge.",
    ],
    "SHELLSHADE": [
        "%o was consumed by the darkness.",
        "%o should have listened for the static.",
        "%o jumped at the wrong shadow.",
        "%o was likely eaten by a grue.",
        "%o swears there was nobody there.",
    ],
    "SNIPER": [
        "%o had a head the size of a football field.",
        "%o never heard the shot.",
        "%o stood still for too long.",
        "%o peeked the same corner twice.",
        "%o saw a glint in the distance.",
    ],
    "ROCKET": [
        "%o had their giblets spread wide by a rocket.",
        "%o tried to rocket jump.",
        "%o caught a rocket with their teeth.",
        "%o is now a matter of cleanup.",
        "%o didn't dodge the slow one.",
    ],
    "THUNDER": [
        "%o was struck by lightning.",
        "%o rode the lightning.",
        "%o was cooked from the inside.",
        "%o completed the circuit.",
        "%o smells like burnt flesh.",
    ],
    "VULC": [
        "%o thought they could take on a minigun.",
        "%o heard the barrels spin.",
        "%o absorbed most of the ammo budget.",
        "%o brought a body to a bullet storm.",
        "%o was put through the shredder.",
    ],
    "BFG": [
        "%o saw the green light.",
        "%o was reduced to atoms.",
        "%o found out what the F stands for.",
        "%o left only a pair of smoking boots.",
    ],
    "CHAINSAW": [
        "%o was sawn apart.",
        "%o found some meat.",
        "%o was split down the middle.",
        "%o heard the engine too late.",
        "%o is half the player they used to be.",
    ],
    "ENGINEER": [
        "%o failed inspection.",
        "%o was not up to code.",
        "%o has been decommissioned.",
        "%o needed a little more gun.",
        "%o voided their warranty.",
    ],
    "PISTOL": [
        "%o wasn't worth the good ammo.",
        "%o lost to the starting weapon.",
        "%o was finished off with the backup gun.",
        "%o brought a big gun to a pistol fight.",
    ],
    "FRAG": [
        "%o didn't throw it back in time.",
        "%o went to pick up a pineapple.",
        "%o heard something roll by.",
        "%o counted to five. It was a three.",
        "%o jumped on the grenade for nobody.",
    ],
    "MELEE": [
        "%o lost a fistfight with a marine.",
        "%o brought a face to a fistfight.",
        "%o was beaten to a pulp.",
        "%o led with their chin.",
        "%o got knocked out cold.",
    ],
    "HERP": [
        "%o picked up an engineer's HERP.",
        "%o ignored the beeping.",
        "%o should have left it where it was.",
        "%o violated the license agreement.",
        "%o stole a ticking turret.",
    ],
}
LANGUAGE += "[enu default]\n" + "".join(f'SQOB_{k}_{i}="{x}";\n' for k, v in OBITUARIES.items() for i, x in enumerate(v, 1))

BFGZAP = [  # BFG ball zaps read their shooter: a removed shooter (marine) = VM abort
    ("\tvoid A_BFGBallZap(){\n", "\tvoid A_BFGBallZap(){\n\t\tif(!target)return; //Squad Tactics: shooter gone\n"),
    ("\tvoid A_BFGBallSplodeZap(){\n", "\tvoid A_BFGBallSplodeZap(){\n\t\tif(!target)return; //Squad Tactics: shooter gone\n"),
    # sqai_bfgnomove (bfgnomove.zs): a player's ball, tail and sparks ignore the player's movement
    ("a.vel+=caller.vel*0.9-spot*0.03;", "a.vel+=SquadBfgMove(caller)*0.9-spot*0.03;"),
    ("bbb.vel=inflictor.vel+ballvel*4.;", "bbb.vel=SquadBfgMove(inflictor)+ballvel*4.;"),
    ("bbb.vel=inflictor.vel+ballvel*bbb.speed;", "bbb.vel=SquadBfgMove(inflictor)+ballvel*bbb.speed;"),
]
# HDFireball adds its shooter's movement again on its first tic; skipped for a player's BFG ball (sqai_bfgnomove)
BFGBALL_MOVE = [
    ("\t\t\tvel+=target.vel;\n", "\t\t\tif(!(self is \"BFGBalle\")||!BFG9k.SquadBfgNoMove(target))vel+=target.vel;\n"),
]

# Tough marines (SquadTough() true via SquadQuickReact on every gun marine + chainsaw.zs): health and painchance
# come from the menu (SquadStats); here: half the stun per hit, stun wears off 2x faster, stunned = 85% speed
# (HD: 40%, random lurches), lasting injury strength rolled per injury (worst kept): never slower than 13-8 of 16 speed, aim shake 2-6 at most (HD 0.1 speed, 10),
# pain = cry and fire straight back (no sidestep/flee). Pain cries while stunned stay HD's.
TOUGH_DAMAGE = [
    ("\tvirtual void deathdrop(){}\n", "\tvirtual void deathdrop(){}\n\tvirtual bool SquadTough(){return false;}\n"),
    ("stunned+=(damage<<(inpain?3:2));", "stunned+=(damage<<(inpain?3:2))>>(SquadTough()?1:0);"),
    ("stunned+=(damage>>(inpain?2:3));", "stunned+=(damage>>((inpain?2:3)+(SquadTough()?1:0)));"),
    ("stunned-=max(1,(spawnhealth()>>7));", "stunned-=max(SquadTough()?2:1,(spawnhealth()>>7));"),
    ("speed=frandom(0,default.speed*3.);", "speed=SquadTough()?default.speed*0.85:frandom(0,default.speed*3.);"),
    ("}else speed=default.speed*0.4;", "}else speed=default.speed*(SquadTough()?0.85:0.4);"),
]
TOUGH_OPERATOR = [
    # injury strength rolled per injury (worst kept): slowest 13 down to 8 of 16 speed, aim shake cap 2 to 6
    ('lastinginjury+=max((mod=="bashing"?0:1),(damage>>5));',
     'lastinginjury+=max((mod=="bashing"?0:1),(damage>>5));\n\t\t\tsquadinj=max(squadinj,frandom(0,1));'),
    ("speed=max(0.1,16-lastinginjury*frandom(0.5,1.));", "speed=max(SquadTough()?13.-5*squadinj:0.1,16-lastinginjury*frandom(0.5,1.));"),
    ('\t\t\t\t||(random(0,2))\n\t\t\t)\n\t\t){', '\t\t\t\t||(random(0,2))\n\t\t\t)\n\t\t\t&&SquadSave()\n\t\t){'), # death save limit (operator.zs)
    ("double lic=min(lastinginjury,10);", "double lic=min(lastinginjury,SquadTough()?2+4*squadinj:10);"),
    ('\t\t#### G 3 A_HDMPain();\n\t\t#### G 0 A_Jump(100,"see");\n',
     '\t\t#### G 3 A_HDMPain();\n\t\t#### G 0 A_JumpIf(SquadTough(),"squadpainfire");\n\t\t#### G 0 A_Jump(100,"see");\n'),
    ("\tdeath.bleedout:\n", "\tsquadpainfire:\n\t\t#### G 0 A_CPosRefire();\n\t\t#### E 0 A_Jump(256,\"missile\");\n\tdeath.bleedout:\n"),
]
# Shot while firing (marinecover.zs SquadWildPain/SquadWildTic): the pain state's first frame may jump to the wild spray
WILD_HOOK = '\t\t#### G 0 A_JumpIf(SquadWildPain(),"squadwild"); //Squad Tactics: shot while firing (marinecover.zs)\n'
WILD_OPERATOR = [("\tpain:\n\t\t#### G 3;\n", "\tpain:\n" + WILD_HOOK + "\t\t#### G 3;\n")]
WILD_SHOTGUN = [("\tpain:\n\t\t#### G 3 A_Jump(12,1);\n", "\tpain:\n" + WILD_HOOK + "\t\t#### G 3 A_Jump(12,1);\n")]
WILD_VULC = [("\tpain:\n\t\tCPOS G 3;\n", "\tpain:\n" + WILD_HOOK.replace("####", "CPOS") + "\t\tCPOS G 3;\n")]
TOUGH_SHOTGUN = [('if(target&&distance3d(target)<100)setstatelabel("see");',
                  'if(SquadTough()||(target&&distance3d(target)<100))setstatelabel("see");')]

# Marine rush (quickreact.zs): a bullet that reaches the player's body tells the shooting mob (before armour, so a hit it "saw")
MORALE_PDMG = [("\t\tint originaldamage=damage;\n",
                "\t\tif(source&&source!=self&&damage>0&&mod!=\"bleedout\"&&mod!=\"invisiblebleedout\")SquadMoraleHandler.PlayerHit(source,self); //Squad Tactics: any monster hitting you raises marine morale (marinemorale.zs)\n\t\tint originaldamage=damage;\n")]
MORALE_WOUND = [("\t\tif(!HDBleedingWound.canbleed(bleeder))return null;\n",
                 "\t\tif(!HDBleedingWound.canbleed(bleeder))return null;\n\t\tSquadMoraleHandler.PlayerWounded(bleeder); //Squad Tactics: hits on you that wound count fully for marine morale (marinemorale.zs)\n")]
BLOOD_DROP = [("\t\t\tblood.gravity=HDCONST_GRAVITY;\n",
               "\t\t\tblood.gravity=HDCONST_GRAVITY;\n\t\t\tSquadBloodHandler.Drop(bleeder,blood); //Squad Tactics: bleeding drops stay on the floor (blood.zs)\n")]
MORALE_BULLET = [("\t\t\t\tvector3 crackpos=oldcrackpos;\n",
                  "\t\t\t\tSquadMoraleHandler.BulletSeg(self,oldcrackpos,newpos); //Squad Tactics: close calls for shared morale (marinemorale.zs)\n\t\t\t\tvector3 crackpos=oldcrackpos;\n")]
MORALE_INCAP = [("\tvoid A_Capacitated(){\n\t\tincapacitated=0;\n",
                 "\tvoid A_Capacitated(){\n\t\tincapacitated=0;\n\t\tsquadfakingincap=false; //Squad Tactics: Play Dead ended (marinemorale.zs)\n"),
                ("\t\tincapacitated=1;\n\n\t\tsetstatelabel(\"spawn\");\n",
                 "\t\tsquadfakingincap=!!(flags&HDINCAP_FAKING); //Squad Tactics: Play Dead does not move morale (marinemorale.zs)\n\t\tincapacitated=1;\n\n\t\tsetstatelabel(\"spawn\");\n")]
RUSH_HIT = [("\t\t//determine bullet resistance\n",
             "\t\tif(hdp&&hdmobbase(target))hdmobbase(target).SquadHitPlayer(hdp,self is \"HDB_frag\"); //Squad Tactics: marine rush (frag = explosive)\n\t\tSquadMoraleHandler.BulletHit(hitactor,target); //Squad Tactics: shared morale (marinemorale.zs): a bullet hitting a marine cancels its close call\n\t\t//determine bullet resistance\n"),
            ("\t\t\tbbb.target=source?source:caller;\n",
             "\t\t\tbbb.target=source?source:caller;\n\t\t\tif(hdmobbase(bbb.target)){hdmobbase(bbb.target).SquadFired();hdmobbase(bbb.target).SquadShotMade();} //Squad Tactics: marine shot = tell the team (quickreact.zs), AI log: shot fired\n\t\t\telse if(bbb.target&&bbb.target.player)SquadRushHandler.PlayerShot(bbb.target); //Squad Tactics: shot at = no tactical reload\n")]
BUST_BUMP = [("\t\t\t\t\t\tckmv=blockingline.activate(self,0,SPAC_Use);\n",
              "\t\t\t\t\t\tckmv=!SquadBustBump(blockingline,vecto,flags)&&blockingline.activate(self,0,SPAC_Use); //Squad Tactics: a marine heading for you busts the door instead (marinebust.zs)\n")]
# HD's chase walking into the posts of a marine tripwire the marine knows: hops it (marinewire.zs SquadWireBump)
WIRE_BUMP = [("\t\t\t\t\t}else ckmv=false;\n",
              "\t\t\t\t\t}else{int sqwb=SquadWireBump(blockingmobj,vecto);if(sqwb==2){maxdropoffheight=mdohbak;return;}ckmv=sqwb==1;} //Squad Tactics: hops a tripwire it knows (marinewire.zs)\n")]
# a flying monster crossing a marine tripwire's string passes over it (marinewire.zs GumAndString.SquadFlyOver)
WIRE_FLY = [("\t\tactor wiretripper=wirecheck.hitactor;\n",
             "\t\tactor wiretripper=wirecheck.hitactor;\n\t\tif(wiretripper&&SquadFlyOver(wiretripper))wiretripper=tracer; //Squad Tactics: flyers pass over marine tripwires (marinewire.zs)\n")]
BUST_UNSTICK = [("\t\t---- A 1{\n\t\t\tactor dbs=spawn(\"DoorBuster\",pos,ALLOW_REPLACE);\n",
                 "\t\t---- A 1{\n\t\t\tif(SquadBustBreak())return; //Squad Tactics: a marine's buster breaks apart, no pickup (marinebust.zs)\n\t\t\tactor dbs=spawn(\"DoorBuster\",pos,ALLOW_REPLACE);\n")]
BUST_HOLE = [("\t\t\tbool busted=doordestroyer.destroydoor(self,140+boost,32+boost,dedicated:true);\n",
              "\t\t\tbool busted=doordestroyer.destroydoor(self,140+boost,32+boost,dedicated:true);\n\t\t\tSquadBustHole(busted); //Squad Tactics: high enough for a marine (marinebust.zs)\n")]
SOUND_FADE = [("\t\t\t\tactor stt=lastheard?lastheard:cursector.soundtarget;\n",
               "\t\t\t\tactor stt=SquadHeardWho(); //Squad Tactics: noises fade and only carry so far (noise.zs)\n")]
RUSH_VIRT = [("\tvirtual bool SquadTough(){return false;}\n", "\tvirtual bool SquadTough(){return false;}\n\tvirtual bool SquadDryReact(){return false;}\n\tvirtual void SquadFired(){}\n\tvirtual void SquadShotMade(){}\n\tvirtual bool SquadTold(actor p,vector3 spot){return false;}\n\tvirtual void SquadHitPlayer(actor victim,bool boom){}\n\tvirtual void SquadHeardFlesh(actor p){}\n\tvirtual void SquadHeardNade(actor p,bool thrown){}\n\tvirtual void SquadDerpCatch(actor d,int step,actor from,int at){}\n\tvirtual void SquadDerpNear(actor d){}\n\tvirtual void SquadDerpRush(actor d){}\n\tvirtual actor SquadDerpRushing(){return null;}\n\tvirtual int SquadNadeGo(actor g,int left){return 0;}\n\tvirtual bool SquadNadeTick(actor g){return false;}\n\tvirtual bool SquadBlastTeam(vector3 spot,double r){return false;}\n\tvirtual bool SquadLadderWalk(actor dest){return false;}\n\tvirtual void SquadLadderIdle(){}\n\tvirtual void SquadFumble(){}\n\tvirtual bool SquadNoMain(){return false;}\n\tvirtual bool SquadNeedsCover(actor by){return false;}\n\tvirtual bool SquadDownedFor(actor by){return false;}\n\tvirtual bool SquadTreated(bool stim){return false;}\n\tvirtual actor SquadHelpTarget(){return null;}\n\tvirtual bool SquadFlanking(){return false;}\n\tvirtual bool SquadHoseStop(){return false;}\n\tvirtual bool SquadFlankPin(int til){return false;}\n\tvirtual void SquadAimedAt(actor p,bool on){}\n\tvirtual void SquadShotAt(){}\n\tvirtual bool SquadWallShot(double d){return false;}\n\tvirtual bool SquadTeammate(){return false;}\n\tvirtual clearscope vector3 SquadGunPos(){return (0,0,gunheight);}\n\tvirtual clearscope double SquadGunRight(){return 0;}\n\tvirtual void SquadGunTick(){}\n")]
# no shot into a wall or solid prop right in front of the gun (peeking from cover): HD lets any wall hit pass (TS_GEOMETRYOK)
WALL_SHOT = [("\t\t\toffsetside:0,\n\t\t\tdata:flt\n\t\t);\n\t\tif(",
              "\t\t\toffsetside:hdm?hdm.SquadGunRight():0, //Squad Tactics: from the gun's side (marinecover.zs)\n\t\t\tdata:flt\n\t\t);\n"
              "\t\tif(hdm&&flt.hittype!=Trace_HitNone&&(flt.hittype!=Trace_HitActor||SquadAI.Prop(flt.hitactor,target))&&hdm.SquadWallShot(flt.distance))return false; //Squad Tactics: solid props count as walls\n\t\tif(")]
# Midtexture gunfire (misc/midtex.zs, toggle sqai_midtex): drawn pixels of a two-sided line's middle texture stop bullets,
# see-through gaps let them pass; TryShoot (every HD gunner's clear-shot check) sees the same pixels
MID_BULLET = [("\t\t\ttraceresults bres=blt.results;\n",
               "\t\t\tSquadMidTex.Bullet(self,blt,realpos); //Squad Tactics: midtexture gunfire (midtex.zs)\n\t\t\ttraceresults bres=blt.results;\n"),
              ("\t\t\t\t\t\t||!checkmove(bres.hitpos.xy+vu.xy*0.4) //if in any event it won't fit\n",
               "\t\t\t\t\t\t||SquadMidHit(hitline) //Squad Tactics: drawn midtexture pixel (midtex.zs)\n\t\t\t\t\t\t||!checkmove(bres.hitpos.xy+vu.xy*0.4) //if in any event it won't fit\n"),
              ("\t\t\t\t\tlevel.ispointinlevel(pendest)\n",
               "\t\t\t\t\tlevel.ispointinlevel(pendest)&&i>=squadmidpen //Squad Tactics: a midtexture has some thickness (midtex.zs)\n")]
MID_SHOT = [("\t\t);\n\t\tif(hdm&&flt.hittype!=Trace_HitNone", "\t\t);\n\t\tSquadMidTex.Shot(flt); //Squad Tactics: midtexture gunfire (midtex.zs)\n\t\tif(hdm&&flt.hittype!=Trace_HitNone"),
            ("\t\t\t\toffsetside:0,\n\t\t\t\tdata:flt\n\t\t\t);\n", "\t\t\t\toffsetside:0,\n\t\t\t\tdata:flt\n\t\t\t);\n\t\t\tSquadMidTex.Shot(flt); //Squad Tactics: midtexture gunfire (midtex.zs)\n"),
            ("\t\t\toffsetside:-pradius,\n\t\t\tdata:flt\n\t\t);\n", "\t\t\toffsetside:-pradius,\n\t\t\tdata:flt\n\t\t);\n\t\tSquadMidTex.Shot(flt); //Squad Tactics: midtexture gunfire (midtex.zs)\n"),
            ("\t\t\toffsetside:pradius,\n\t\t\tdata:flt\n\t\t);\n", "\t\t\toffsetside:pradius,\n\t\t\tdata:flt\n\t\t);\n\t\tSquadMidTex.Shot(flt); //Squad Tactics: midtexture gunfire (midtex.zs)\n")]
# Gun side (marinecover.zs SquadGunPos/SquadMuzzle, toggle sqai_gunside): marine shots start beside the body where the firing sprite draws the gun,
# turned to converge on the aim point (SquadGunTick caches the offset per sprite set)
GUN_POS = [("\t\tif(hdm)return (0,0,hdm.gunheight);\n", "\t\tif(hdm)return hdm.SquadGunPos(); //Squad Tactics: gun side (marinecover.zs)\n")]
GUN_BULLET = [("\t\t\t}else{\n\t\t\t\tbbb.angle+=caller.angle;\n\t\t\t\tbbb.pitch+=caller.pitch;\n\t\t\t}\n",
               "\t\t\t}else{\n\t\t\t\tbbb.angle+=caller.angle;\n\t\t\t\tbbb.pitch+=caller.pitch;\n\t\t\t\tSquadMuzzle.Aim(caller,bbb); //Squad Tactics: from the gun's side, same aim point (marinecover.zs)\n\t\t\t}\n")]
# Hunter pellet diagnostics (ailog.py SquadAILog.PelletFired/HitActor/HitWorld, sqai_log only): number every real HDB_00
# pellet and log its first contact. Calls only read state and write the logger's own fields on the shooter/bullet.
SHOT_HITS = [("\t\t\tbbb.A_ChangeVelocity(forward,side,updown,CVF_RELATIVE);\n\t\t}while(amount>0);",
              "\t\t\tbbb.A_ChangeVelocity(forward,side,updown,CVF_RELATIVE);\n\t\t\tSquadAILog.PelletFired(bbb,amount+1); //Squad Tactics: AI log Hunter pellets\n\t\t}while(amount>0);"),
             ("\t){\n\t\tdouble pen=penetration();\n\t\t//TODO: MATERIALS AFFECTING PENETRATION AMOUNT",
              "\t){\n\t\tSquadAILog.PelletHitWorld(self,hitline,hitpart,pos); //Squad Tactics: AI log Hunter pellet geometry miss\n\t\tdouble pen=penetration();\n\t\t//TODO: MATERIALS AFFECTING PENETRATION AMOUNT"),
             ("\tvirtual void onhitactor(actor hitactor,vector3 hitpos,vector3 vu,int flags=0){\n",
              "\tvirtual void onhitactor(actor hitactor,vector3 hitpos,vector3 vu,int flags=0){\n\t\tSquadAILog.PelletHitActor(self,hitactor,hitpos); //Squad Tactics: AI log Hunter pellet actor hit\n")]
GUN_OPSHOT = [("\t\tactor mmm=spawn(missiletype,(pos.xy,pos.z+gunheight),ALLOW_REPLACE);\n\t\tmmm.target=self;\n\t\tmmm.angle=angle;\n\t\tmmm.pitch=pitch;\n",
               "\t\tactor mmm=spawn(missiletype,pos+SquadGunPos(),ALLOW_REPLACE); //Squad Tactics: gun side (marinecover.zs)\n\t\tmmm.target=self;\n\t\tmmm.angle=angle;\n\t\tmmm.pitch=pitch;\n\t\tSquadMuzzle.Aim(self,mmm);\n\t\tif(mmm&&HDMobBase(self))HDMobBase(self).SquadShotMade(); //Squad Tactics: AI log: projectile fired (ailog.py)\n")]
# sqai_tbscope (per player): scattershot shows the detonator's scope, with its own 54 m limit as the range numbers
TB_SCOPE = [
    ("\t\tif(\n\t\t\t!alt\n\t\t\t&&scopeview\n\t\t){\n",
     "\t\tint sqrange=alt?int(2000/HDCONST_ONEMETRE):hdw.weaponstatus[TBS_MAXRANGEDISPLAY]; //Squad Tactics: scope in scattershot mode\n"
     "\t\tif(\n\t\t\t(!alt||CVar.GetCVar('sqai_tbscope',players[consoleplayer]).GetBool())\n\t\t\t&&scopeview\n\t\t){\n\t\t\talt=false; //same picture in both modes\n"),
    ("\t\t\t\t\t&&tb.rangefinder<hdw.weaponstatus[TBS_MAXRANGEDISPLAY]\n", "\t\t\t\t\t&&tb.rangefinder<sqrange\n"),
    ("\t\t\tsb.drawnum(hdw.weaponstatus[TBS_MAXRANGEDISPLAY],\n\t\t\t\t24+bob.x", "\t\t\tsb.drawnum(sqrange,\n\t\t\t\t24+bob.x"),
]
# Thunder Buster scope zoom, same keys as the ZM66 (misc/tbscope.zs)
TB_ZOOM = [
    ("\t\t\tA_WeaponReady(WRF_ALL&~WRF_ALLOWUSER1);\n\t\t}goto readyend;\n",
     "\t\t\tif(!SquadZoomKeys())A_WeaponReady(WRF_ALL&~WRF_ALLOWUSER1); //Squad Tactics: scope zoom (tbscope.zs)\n\t\t}goto readyend;\n"),
    ("texman.setcameratotexture(hpc,ctex,3);", "texman.setcameratotexture(hpc,ctex,ThunderBuster(hdw).SquadZoom()*0.1); //Squad Tactics: scope zoom (tbscope.zs)"),
    ("\t\tint bat=hdw.weaponstatus[TBS_BATTERY];\n\t\tif(bat>0)sb.drawwepnum(bat,20);\n",
     "\t\tsb.drawnum(ThunderBuster(hdw).SquadZoom(),-30,-22,sb.DI_SCREEN_CENTER_BOTTOM|sb.DI_TEXT_ALIGN_RIGHT,Font.CR_DARKGRAY); //Squad Tactics: scope zoom, where the ZM66 shows it\n"
     "\t\tint bat=hdw.weaponstatus[TBS_BATTERY];\n\t\tif(bat>0)sb.drawwepnum(bat,20);\n"),
    ('..StringTable.Localize("$THBWH_MODE")\n',
     '..StringTable.Localize("$THBWH_MODE")\n\t\t..LWPHELP_ZOOM.."+"..LWPHELP_FIREMODE.."+"..LWPHELP_UPDOWN..StringTable.Localize("$ZMWH_ZPFMOD") //Squad Tactics: scope zoom\n'),
    ("\t\t\t\\cualt - 0/1, whether to start in spray fire mode\";\n",
     "\t\t\t\\cualt - 0/1, whether to start in spray fire mode\n\t\t\t\\cuzoom - 16-70, 10x the resulting FOV in degrees\";\n"),
    ("\t\tint fm=getloadoutvar(input,\"alt\",1);\n",
     "\t\tint sqz=getloadoutvar(input,\"zoom\",3); //Squad Tactics: scope zoom\n\t\tif(sqz>=0)weaponstatus[SQZOOMSLOT]=clamp(sqz,SQZOOMMIN,SQZOOMMAX);\n\t\tint fm=getloadoutvar(input,\"alt\",1);\n"),
]
MID_THUNDER = [("\t\t\tdata:tlt\n\t\t);\n", "\t\t\tdata:tlt\n\t\t);\n\t\tSquadMidTex.Beam(tlt); //Squad Tactics: midtexture gunfire (midtex.zs)\n"),
               ("\t\t\t\t\tdata:frt\n\t\t\t\t);\n", "\t\t\t\t\tdata:frt\n\t\t\t\t);\n\t\t\t\tSquadMidTex.Beam(frt); //Squad Tactics: midtexture gunfire (midtex.zs)\n")]
GUN_THUNDER = [("\t\tvector3 shootpos=(0,0,zoffset);\n",
                "\t\tvector3 shootpos=(0,0,zoffset);\n\t\tif(hdmobbase(caller)){vector3 sqg=hdmobbase(caller).SquadGunPos();shootpos.xy=sqg.xy;vector2 sqt=SquadMuzzle.Turn(caller,caller.pos+shootpos);shootangle+=sqt.x;shootpitch+=sqt.y;} //Squad Tactics: gun side (marinecover.zs)\n")]
HEAVY_SHOT_VULC = [("\t\tA_StartSound(\"weapons/vulcanette\",CHAN_WEAPON,CHANF_OVERLAP);\n\t\tA_AlertMonsters();\n", "\t\tA_StartSound(\"weapons/vulcanette\",CHAN_WEAPON,CHANF_OVERLAP);\n\t\tA_AlertMonsters();\n\t\tSquadHeavy.Shot(self,true); //Squad Tactics: hostile marines hear the Vulcanette\n")]
HEAVY_SHOT_THUNDER = [("\t\tif(battery<1){\n\t\t\tsetweaponstate(\"nope\");\n\t\t\treturn;\n\t\t}\n", "\t\tif(battery<1){\n\t\t\tsetweaponstate(\"nope\");\n\t\t\treturn;\n\t\t}\n\t\tSquadHeavy.Shot(self,false); //Squad Tactics: hostile marines hear the Thunder Buster\n")]
HEAVY_SHOT_BFG = [("\tactor ShootBall(actor inflictor,actor source){\n", "\tactor ShootBall(actor inflictor,actor source){\n\t\tSquadHeavy.ShotBFG(source); //Squad Tactics: hostile marines hear the BFG9K (players only)\n")]
GUN_TICK = [("\t\tif(firefatigue>0)firefatigue--;\n", "\t\tif(firefatigue>0)firefatigue--;\n\t\tSquadGunTick(); //Squad Tactics: gun side offset for the sprite in hand (marinecover.zs)\n")]
# Player footsteps: hostile marines hear by movement speed (healthy 800-bulk baseline 13/7/2 m, also the most; floors 9/5/1 m; on liquid 18/12/5, floors 12/8/3), crouched or still silent (marinefootsteps.zs)
FOOTSTEP = [
    ("\t\tif(player.crouchfactor<0.7){\n\t\t\tif(frame==3)return;\n\t\t\tmult*=0.4;\n\t\t}\n", ""),
    ("\t\tHDHumanoid.FootStepSound(self,mult);\n",
     "\t\tSquadPlayerStep(mult); //Squad Tactics: footstep playback and marine hearing (marinefootsteps.zs)\n"),
    ("\n\t\tif(frandom(0,20)<mult*mult){\n\t\t\tblockthingsiterator it=blockthingsiterator.create(self,256);\n\t\t\twhile(it.next()){\n\t\t\t\tlet itt=hdmobbase(it.thing);\n\t\t\t\tif(\n\t\t\t\t\t!!itt\n\t\t\t\t\t&&itt.target==self\n\t\t\t\t\t&&!HDMath.IsDead(itt)\n\t\t\t\t){\n\t\t\t\t\titt.lasttargetpos=(pos.x+frandom(-64,64),pos.y+frandom(-64,64),floorz);\n\t\t\t\t\tbreak;\n\t\t\t\t}\n\t\t\t}\n\t\t\tit.destroy();\n\t\t}\n", ""),
]
# An optional distance scale on HD's common footstep sound: players use it to fade walking out at the current walking radius (2 m at baseline, 5 m on liquid).
FOOTSTEP_ATTEN = [
    ("\tstatic void FootStepSound(\n\t\tactor caller,\n\t\tdouble mult=1.,\n\t\tsound drysound=\"\",\n\t\tsound wetsound=\"\"\n\t){",
     "\tstatic void FootStepSound(\n\t\tactor caller,\n\t\tdouble mult=1.,\n\t\tsound drysound=\"\",\n\t\tsound wetsound=\"\",\n\t\tdouble attenuation=1.\n\t){"),
    ("caller.A_StartSound(wetsound,88,CHANF_OVERLAP,volume:mult);",
     "caller.A_StartSound(wetsound,88,CHANF_OVERLAP,volume:mult,attenuation:attenuation);"),
    ("caller.A_StartSound(drysound,88,CHANF_OVERLAP,volume:mult);",
     "caller.A_StartSound(drysound,88,CHANF_OVERLAP,volume:mult,attenuation:attenuation);"),
]
# SMG with an underbarrel grenade launcher (smggl.zs, packed as zscript/squad_smggl.zs; pickup art sprites/SGLN*, SGLS* from smgglart.py)
SMGGL = [("class HDSMGRandom:IdleDummy{", '#include "zscript/squad_smggl.zs"\nclass HDSMGRandom:IdleDummy{'),
         ('let lll=HDSMG(spawn("HDSMG",pos,ALLOW_REPLACE));', 'let lll=HDSMG(spawn(SquadSMGGL.SquadWorldSMG(),pos,ALLOW_REPLACE)); //Squad Tactics: 1 in 4 world SMGs have the GL')]

# Encumbrance knockback resistance (pushresist.zs, packed as zscript/squad_pushresist.zs): every push on the player scaled by SquadPushResist.Mult
PUSH_BLAST = [("extend class HDActor{", '#include "zscript/squad_pushresist.zs"\nextend class HDActor{'),
              ("if(push.length()>0)it.vel+=push;", "if(push.length()>0)it.vel+=push*SquadPushResist.Mult(it);"),
              # a Revenant missile within sqai_blastbonerm metres of a blast (damage or shrapnel, not plain fire)
              # that the blast can see goes off next tic, full blast; the search reaches at least that far
              ("\t\t\timmolateradius\n\t\t);\n",
               "\t\t\timmolateradius\n\t\t);\n"
               "\t\tif(sqai_blastboner&&(blastdamage>0||fragradius>0))bigradius=max(bigradius,sqai_blastbonerm*HDCONST_ONEMETRE);\n"),
              ("\t\t\tif(!tiers)continue;\n",
               "\t\t\tif(!tiers)continue;\n"
               "\t\t\tif(sqai_blastboner&&BoneDrone(it)&&(blastdamage>0||fragradius>0)&&dist<=sqai_blastbonerm*HDCONST_ONEMETRE)BoneDrone(it).squadsetoff=true;\n")]
# Real detonations feed the marine evacuation handler. Its hook surrounds HD's common blast loop, so weapons, barrels,
# monsters and other content all count once; calls with no concussive or frag effect are only fire/push effects, and
# launch fire and a burning pool explicitly opt out before calling A_HDBlast.
BLAST_REACT = [
    ("\t\t//get the biggest radius\n\t\tdouble bigradius=max(",
     "\t\t//get the biggest radius\n\t\tSquadBlastHandler.Begin(caller,blastdamage,fragradius); //Squad Tactics\n\t\tdouble bigradius=max("),
    ("\t\tif(caller)caller.addz(-callerhalfheight);\n\t}\n}",
     "\t\tSquadBlastHandler.End(); //Squad Tactics\n\t\tif(caller)caller.addz(-callerhalfheight);\n\t}\n}"),
]
BLAST_SKIP_ROCKET = [
    ("\t\t\t\tA_HDBlast(\n\t\t\t\t\tblastradius:128,blastdamage:96,blastdamagetype:\"fire\",",
     "\t\t\t\tSquadBlastHandler.Skip(); //Squad Tactics: rocket launch flash, not a detonation\n\t\t\t\tA_HDBlast(\n\t\t\t\t\tblastradius:128,blastdamage:96,blastdamagetype:\"fire\","),
]
BLAST_SKIP_BARREL = [
    ("\t\t\tif(!random(0,4))A_HDBlast(\n\t\t\t\trandom(12,128),random(2,4),64,\"Balefire\"\n\t\t\t);",
     "\t\t\tif(!random(0,4)){\n\t\t\t\tSquadBlastHandler.Skip(); //Squad Tactics: a burning pool, not a detonation\n\t\t\t\tA_HDBlast(\n\t\t\t\t\trandom(12,128),random(2,4),64,\"Balefire\"\n\t\t\t\t);\n\t\t\t}"),
    ("\tdeath:\n\t\tFIR7 A 0{\n\t\t\tA_HDBlast(\n\t\t\t\timmolateradius:stamina+4,",
     "\tdeath:\n\t\tFIR7 A 0{\n\t\t\tSquadBlastHandler.Skip(); //Squad Tactics: a fire pool going out, not a detonation\n\t\t\tA_HDBlast(\n\t\t\t\timmolateradius:stamina+4,"),
    ("\t\t\tA_HDBlast(\n\t\t\t\timmolateradius:24,",
     "\t\t\tSquadBlastHandler.Skip(); //Squad Tactics: a flame splash, not a detonation\n\t\t\tA_HDBlast(\n\t\t\t\timmolateradius:24,"),
]
# Scattershot's impact puff (BeamSpotFlash) also calls A_HDBlast for its small electrical spark. Only the beam's
# Detonator explosion (BeamSpot.A_BeamSpotBoom) is a real detonation and counts.
BLAST_SKIP_THUNDER = [
    ("\t\tA_HDBlast(\n\t\t\tn*2,random(1,n),n,\"electrical\",",
     "\t\tSquadBlastHandler.Skip(); //Squad Tactics: scattershot impact spark, not a detonation\n\t\tA_HDBlast(\n\t\t\tn*2,random(1,n),n,\"electrical\","),
]
PUSH_ARMOUR = [("victim.vel+=(victim.pos-puffpos).unit()*0.01*originaldamage;", "victim.vel+=(victim.pos-puffpos).unit()*0.01*originaldamage*SquadPushResist.Mult(victim);"),
               ("hitactor.vel+=vu*0.001*hitheight*mass;", "hitactor.vel+=vu*0.001*hitheight*mass*SquadPushResist.Mult(hitactor);")]
PUSH_SHIELD = [("\t\t\t/victim.mass\n\t\t);", "\t\t\t/victim.mass\n\t\t)*SquadPushResist.Mult(victim);")]
ROLL_FUMBLE = [("&&hdw.bweaponbusy\n\t\t\t\t&&!random(0,40)", "&&hdw.bweaponbusy\n\t\t\t\t&&frandom(0,41)<sqai_rollfumble")]
# Allied bots (allies.zs): HD's added-bot rifleman spawns through replacement, so it gets the marine AI copy
BOT_ALLY = [('\t\tBotBot bb=BotBot(spawn("BotBot",pos));\n', '\t\tBotBot bb=BotBot(spawn("BotBot",pos,ALLOW_REPLACE)); //Squad Tactics: allied bot AI (allies.zs)\n')]
THERMAL = [  # thermal mode on the light amp goggles (misc/thermal.zs)
    ("\t\tsuper.Tick();\n", "\t\tsuper.Tick();\n\t\tSquadThermalWatch(); //Squad Tactics: thermal goggles (thermal.zs)\n"),
    ("\tvoid UndoFullbright(){\n\t\tif(!owner||!owner.player)return;\n", "\tvoid UndoFullbright(){\n\t\tSquadThermalOff(!worn); //Squad Tactics: thermal goggles (thermal.zs)\n\t\tif(!owner||!owner.player)return;\n"),
    ("\t\t\tif(oldliteamp){\n", "\t\t\tif(SquadThermalTick(nv,spent)){}else //Squad Tactics: thermal goggles (thermal.zs)\n\t\t\tif(oldliteamp){\n"),
    ("\t\t\tint cmd=player.cmd.buttons;\n\t\t\tif(cmd&BT_USE){\n", "\t\t\tint cmd=player.cmd.buttons;\n\t\t\tif(invoker.SquadThermalUse(cmd)){}else //Squad Tactics: Zoom + use = thermal mode (thermal.zs)\n\t\t\tif(cmd&BT_USE){\n"),
]
# Items copy the colours of whoever drops them: hand them the real ones while the thermal goggles paint heat colours.
THERM_ARMOUR = [('tossed.translation=owner.translation;', "tossed.translation=SquadThermalHandler.TrueColours(owner); //Squad Tactics: never the thermal goggles' heat colours (thermal.zs)")]
THERM_PICKUP = [('iii.translation=onr.translation;', "iii.translation=SquadThermalHandler.TrueColours(onr); //Squad Tactics: never the thermal goggles' heat colours (thermal.zs)")]
THERM_MAG = [('iii.translation=owner.translation;', "iii.translation=SquadThermalHandler.TrueColours(owner); //Squad Tactics: never the thermal goggles' heat colours (thermal.zs)")]
THERM_WEAPON = [('if(bdroptranslation)translation=oldowner.translation;', "if(bdroptranslation)translation=SquadThermalHandler.TrueColours(oldowner); //Squad Tactics: never the thermal goggles' heat colours (thermal.zs)")]
THERM_HERP = [('hu.translation=translation;', "hu.translation=SquadThermalHandler.TrueColours(self); //Squad Tactics: never the thermal goggles' heat colours (thermal.zs)"),
              ('hu.translation=self.translation;', "hu.translation=SquadThermalHandler.TrueColours(self); //Squad Tactics: never the thermal goggles' heat colours (thermal.zs)")]
THERM_DERP = [('ddd.translation=self.translation;', "ddd.translation=SquadThermalHandler.TrueColours(self); //Squad Tactics: never the thermal goggles' heat colours (thermal.zs)"),
              ('\t\ttranslation=owner.translation;', "\t\ttranslation=SquadThermalHandler.TrueColours(owner); //Squad Tactics: never the thermal goggles' heat colours (thermal.zs)")]
NVSCENE_PICKUP = [  # night vision under the HUD (misc/nvscene.zs): HD's shader calls go through SquadNiteVis
    ("\t\tif(IsConsolePlayer())PPShader.SetEnabled(shaderName,enabled);\n", "\t\tif(IsConsolePlayer())SquadNiteVis.Enable(shaderName,enabled); //Squad Tactics: night vision under the HUD (nvscene.zs)\n"),
    ("PPShader.SetUniform1f(shaderName,", "PPShader.SetUniform1f(SquadNiteVis.Name(shaderName),"),
    ("PPShader.SetUniform2f(shaderName,", "PPShader.SetUniform2f(SquadNiteVis.Name(shaderName),"),
    ("PPShader.SetUniform3f(shaderName,", "PPShader.SetUniform3f(SquadNiteVis.Name(shaderName),"),
    ("PPShader.SetUniform1i(shaderName,", "PPShader.SetUniform1i(SquadNiteVis.Name(shaderName),"),
]
NVSCENE_OFF = [('PPShader.SetEnabled("NiteVis",false);', 'SquadNiteVis.Enable("NiteVis",false); //Squad Tactics: night vision under the HUD (nvscene.zs)')]
# Same uniforms as HD's NiteVis in its gldefs.txt, run on the 3D view ("scene") instead of the whole screen.
NVSCENE_GLDEFS = ('HardwareShader PostProcess scene{\n\tName "SquadNiteVis"\n\tShader "nitevis.fp" 330\n\tUniform float exposure\n'
    '\tUniform float timer\n\tUniform int u_resfactor\n\tUniform int u_hscan\n\tUniform int u_vscan\n\tUniform int u_scanfactor\n'
    '\tUniform float u_scanstrength\n\tUniform int u_posterize\n\tUniform vec3 u_posfilter\n\tUniform vec3 u_negfilter\n'
    '\tUniform float u_whiteclip\n\tUniform float u_desat\n}\n\n')
THERMAL_SCOPES = {  # thermal goggles on scope pictures (misc/thermal.zs SquadThermCam): file -> (camera texture suffix, width, height)
    "zm66": ("ZM66", 720, 720), "liberator": ("LIB", 720, 720), "bossrifle": ("BOSS", 720, 720),
    "brontornis": ("BRON", 720, 720), "launcher": ("RLAUN", 720, 720), "thunderbuster": ("TB", 308, 224)}
def _thermscope(k):
    if k == "TB":
        return [('name ctex="HDXCAM_TB";', 'name ctex=SquadThermCam.Tex("HDXCAM_TB"); //Squad Tactics: thermal scope (thermal.zs)')]
    return [(f'(hpc,"HDXCAM_{k}"', f'(hpc,SquadThermCam.Tex("HDXCAM_{k}")'), (f'CheckForTexture("HDXCAM_{k}"', f'CheckForTexture(SquadThermCam.Tex("HDXCAM_{k}")')]
THERMAL_PALS = "IGBNSRK"  # thermal colours (sqai_thermpal): iron, gray, blue, green, sepia, red hot, black hot
THERMAL_ANIMDEFS = "".join(f"cameratexture SQT{v}{p}_{k} {w} {h}\n" for k, w, h in THERMAL_SCOPES.values() for v in "CRSD" for p in THERMAL_PALS)
THERMAL_CAMGLDEFS = "".join(f'HardwareShader Texture SQT{v}{p}_{k}{{\n\tShader "shaders/squadthermcam{v.lower()}{p.lower()}.fp"\n}}\n' for k, w, h in THERMAL_SCOPES.values() for v in "CRSD" for p in THERMAL_PALS)

# Reality difficulty: a new skill between Hideous (hard) and b e a u t i f u l (nightmare).
# Our MAPINFO lump (loaded after HD's mapinfo.txt) clears HD's skills and re-adds them with Reality in between.
# Inserting it shifts nightmare from skill 4 to 5, so HD's two skill-number checks follow.
def reality_skills(hd, root):
    """HD's skill list from its mapinfo.txt, with Reality inserted between hard and nightmare."""
    src = hd.read(root + "mapinfo.txt").decode("utf8").replace("\r\n", "\n")
    a = src.find("clearskills\n")
    b = src.find('include "castingcall.txt"')
    if a < 0 or b < a:
        sys.exit("HD mapinfo.txt changed: no clearskills..castingcall skill list")
    blk = src[a:b].rstrip("\n") + "\n"
    seam = 'skill hard{\n\tSpawnFilter=Hard\n\tName="$SKILL_HARD"\n\tKey="u"\n}\nskill nightmare{'
    if blk.count(seam) != 1:
        sys.exit("HD mapinfo.txt changed: hard/nightmare skill block not found as expected (Reality patch)")
    return blk.replace(seam, 'skill hard{\n\tSpawnFilter=Hard\n\tName="$SKILL_HARD"\n\tKey="u"\n}\n'
                            'skill reality{ //Squad Tactics: the Reality difficulty\n\tSpawnFilter=Hard\n\tName="Reality"\n\tKey="r"\n}\nskill nightmare{')
REALITY_MOB = [("bool fastmonsters=skill==4||sv_fastmonsters;",
                "bool fastmonsters=skill==5||sv_fastmonsters; //Squad Tactics: nightmare moved to skill 5, Reality is 4")]
REALITY_BOSS = [("int maxhp=skill+2;",
                 "int maxhp=(skill==5?4:skill)+2; //Squad Tactics: nightmare moved to skill 5, Reality is 4")]
# A roll can throw off the Babuins hanging on the player (babuin.zs)
BAB_FLING = [("\t\trealpitch=pitch;\n\n\t\tA_ChangeVelocity(0.2*amt,",
              "\t\trealpitch=pitch;\n\t\tSquadRollFling(amt); //Squad Tactics: may throw off a Babuin (babuin.zs)\n\n\t\tA_ChangeVelocity(0.2*amt,")]
# A Babuin hanging on a player: only mashing Use, a roll or a wall gets it off; its grip forces the weapon down (babuin.zs)
BAB_GRIP = [("\t\t\t\t)>frandom(10,100)\n", "\t\t\t\t)>SquadLatchSlip() //Squad Tactics: turning doesn't shake it off a player (babuin.zs)\n")]
BAB_LOWER = [("\t\t\t||totallyblocked\n\t\t\t||abs(wepbob.x)>45", "\t\t\t||totallyblocked\n\t\t\t||SquadBabLower() //Squad Tactics: a Babuin hangs on you (babuin.zs)\n\t\t\t||abs(wepbob.x)>45")]
# Lost Souls hold on the same way (lostsoul.zs, included here because this HD file only loads with the Doom games)
SKULL_GRIP = [("class FlyingSkull:HDMobBase replaces Hatchling{", '#include "zscript/squad_lostsoul.zs" //Squad Tactics\nclass FlyingSkull:HDMobBase replaces Hatchling{'),
              ("\t\t\tabsangle(latched.angle,latchedlastangle)>30\n\t\t\t||!trymove(latched.pos.xy+angletovector(latched.angle+latchangle,latchdist),true)\n",
               "\t\t\tSquadSkullSlips(latched.pos.xy+angletovector(latched.angle+latchangle,latchdist)) //Squad Tactics: turning doesn't shake it off a player\n"),
              ("\t\t\tother!=latched\n", "\t\t\tother!=latched\n\t\t\t&&!SquadSkullPass(other) //Squad Tactics: just thrown off\n")]
# Our own help texts instead of HD's random tips (misc/tips.zs)
TIPS_SHOW = [("\tvoid showgametip(){\n", "\tvoid showgametip(){\n\t\tif(SquadShowTip())return; //Squad Tactics: our own tips (tips.zs)\n")]
TIPS_DRAW = [("string s=hpl.helptip;", "string s=SquadTips.Shown(hpl); //Squad Tactics: our tips with the player's keys (tips.zs)")]
# an engineer's HERP stays orange on the screen of the player who carries it (engineer.zs)
ENGI_BAR = [
    ('\t\tdrawinventoryicon(ivs,(posx+invselinterpx,posy+invselinterpy),\n',
     "\t\tif(SquadHerpInk.Locked(ivs)){ //Squad Tactics: an engineer's HERP stays orange (engineer.zs)\n\t\t\ttextureid sqi;vector2 sqs;[sqi,sqs]=geticon(ivs,0);\n\t\t\tdrawtexture(sqi,(posx+invselinterpx,posy+invselinterpy),flags|DI_ITEM_CENTER,scale:sqs,translation:SquadHerpInk.Of(ivs));\n\t\t}else drawinventoryicon(ivs,(posx+invselinterpx,posy+invselinterpy),\n"),
    ('\t\t\t\t\t|((\n\t\t\t\t\t\t(ivsh&&ivsh.bdroptranslation)\n\t\t\t\t\t\t||(ivsw&&ivsw.bdroptranslation)\n\t\t\t\t\t)?DI_TRANSLATABLE:0),\n\t\t\t\t\talpha:isthis?1.:0.6,scale:applyscale*(isthis?1.:0.6)\n',
     '\t\t\t\t\t|((\n\t\t\t\t\t\t(ivsh&&ivsh.bdroptranslation)\n\t\t\t\t\t\t||(ivsw&&ivsw.bdroptranslation)\n\t\t\t\t\t)&&!SquadHerpInk.Locked(item)?DI_TRANSLATABLE:0),\n\t\t\t\t\talpha:isthis?1.:0.6,scale:applyscale*(isthis?1.:0.6),translation:SquadHerpInk.Of(item)\n'),
    ('\t\t\t\t\t|((\n\t\t\t\t\t\t(ivsh&&ivsh.bdroptranslation)\n\t\t\t\t\t\t||(ivsw&&ivsw.bdroptranslation)\n\t\t\t\t\t)?DI_TRANSLATABLE:0),\n\t\t\t\talpha:0.6+(invselinterpy*0.08),scale:applyscale*(0.6-(invselinterpy*0.05))\n',
     '\t\t\t\t\t|((\n\t\t\t\t\t\t(ivsh&&ivsh.bdroptranslation)\n\t\t\t\t\t\t||(ivsw&&ivsw.bdroptranslation)\n\t\t\t\t\t)&&!SquadHerpInk.Locked(thisitem)?DI_TRANSLATABLE:0),\n\t\t\t\talpha:0.6+(invselinterpy*0.08),scale:applyscale*(0.6-(invselinterpy*0.05)),translation:SquadHerpInk.Of(thisitem)\n'),
]
ENGI_HERP = [
    ('\t\t\t\tsb.DI_SCREEN_CENTER|sb.DI_ITEM_CENTER|sb.DI_TRANSLATABLE,\n\t\t\t\tscale:(2,2)\n',
     "\t\t\t\tsb.DI_SCREEN_CENTER|sb.DI_ITEM_CENTER|(SquadHerpInk.Locked(hdw)?0:sb.DI_TRANSLATABLE),\n\t\t\t\tscale:(2,2),translation:SquadHerpInk.Of(hdw) //Squad Tactics: an engineer's HERP stays orange (engineer.zs)\n"),
]
ENGI_PACK = [
    ('\tbool selectedicontranslate;\n',
     "\tbool selectedicontranslate;\n\tbool squadselorange,squadperorange; //Squad Tactics: an engineer's HERP stays orange (engineer.zs)\n"),
    ('\t\t\t\tonpersonicon=dds;\n',
     '\t\t\t\tonpersonicon=dds;\n\t\t\t\tsquadperorange=SquadHerpInk.Locked(item);\n'),
    ('\t\t\t\tselectedicon=dds;\n',
     '\t\t\t\tselectedicon=dds;\n\t\t\t\tsquadselorange=SquadHerpInk.Stored(items[seli]);\n'),
    ('(onpersonicontranslate?sb.DI_TRANSLATABLE:0),\n\t\t\t\talpha:0.6,\n\t\t\t\tscale:onpersoniconscale\n',
     '(onpersonicontranslate&&!squadperorange?sb.DI_TRANSLATABLE:0),\n\t\t\t\talpha:0.6,\n\t\t\t\tscale:onpersoniconscale,translation:SquadHerpInk.Ink(squadperorange)\n'),
    ('(selectedicontranslate?sb.DI_TRANSLATABLE:0),\n\t\t\t\tscale:selectediconscale\n',
     '(selectedicontranslate&&!squadselorange?sb.DI_TRANSLATABLE:0),\n\t\t\t\tscale:selectediconscale,translation:SquadHerpInk.Ink(squadselorange)\n'),
]
PATCHES = {"zscript/tips.zs": TIPS_SHOW, "zscript/statusbar.zs": TIPS_DRAW + ENGI_BAR, "zscript/mob_demon.zs": BAB_GRIP, "filter/doom.id/zscript/mob_lostsoul.zs": SKULL_GRIP, "zscript/pl_extras.zs": BAB_FLING, "zscript/pickup.zs": NVSCENE_PICKUP + THERM_PICKUP, "zscript/magammo.zs": THERM_MAG, "zscript/player.zs": NVSCENE_OFF + FOOTSTEP, "zscript/pl_ticker.zs": NVSCENE_OFF + BAB_LOWER, "zscript/liteamp.zs": THERMAL, "zscript/wep_smg.zs": SMGGL, "zscript/wep_bfg.zs": BFGZAP + HEAVY_SHOT_BFG, "zscript/fireball.zs": BFGBALL_MOVE, "zscript/armour.zs": INSULATED + PUSH_ARMOUR + THERM_ARMOUR, "zscript/explosion.zs": PUSH_BLAST + BLAST_REACT, "zscript/shields.zs": PUSH_SHIELD, "zscript/mob_attack.zs": DOWN_AIM, "zscript/blursphere.zs": BLUR, "zscript/wep_slayer.zs": SHORTY, "zscript/derp.zs": DERP + THERM_DERP, "zscript/herp.zs": HERP + THERM_HERP + ENGI_HERP,
           "zscript/mob_bossbrain.zs": REALITY_BOSS,
           "zscript/mob_boner.zs": BONER, "zscript/mob_spectre.zs": PIRATE, "zscript/mob_imp.zs": IMPS,
           "zscript/backpack.zs": PACK + SHORTY_PACK + ENGI_PACK, "zscript/magmanager.zs": MAGS,
           "zscript/wep_rocket.zs": ROCKET + BLAST_SKIP_ROCKET, "zscript/mob_barrel.zs": BLAST_SKIP_BARREL,
           "zscript/weapon.zs": DROPPED + THERM_WEAPON, "zscript/pl_death.zs": DEATH_DROP, "zscript/pl_move.zs": ROLL_FUMBLE, "zscript/pl_respawn.zs": BOT_ALLY, "zscript/pl_incap.zs": MORALE_INCAP,
           "zscript/mob.zs": OWN_CLIMB + SCAV_MOB + GUN_TICK + FOOTSTEP_ATTEN, "zscript/function.zs": GUN_POS, "zscript/wep_thunderbuster.zs": GUN_THUNDER + MID_THUNDER + HEAVY_SHOT_THUNDER + TB_SCOPE + TB_ZOOM + _thermscope("TB") + BLAST_SKIP_THUNDER, "zscript/wep_vulcanette.zs": VULC + HEAVY_SHOT_VULC, "zscript/mob_damage.zs": SCAV_DAMAGE + TOUGH_DAMAGE + RUSH_VIRT, "zscript/bullet.zs": RUSH_HIT + MORALE_BULLET + GUN_BULLET + MID_BULLET + SHOT_HITS, "zscript/pl_damage.zs": MORALE_PDMG, "zscript/wounds.zs": MORALE_WOUND + BLOOD_DROP,
           "zscript/mob_operator.zs": OPERATOR + TOUGH_OPERATOR + WILD_OPERATOR + GUN_OPSHOT, "zscript/mob_squadghost.zs": GHOST_LOOK,
           "zscript/mob_baron.zs": PAIN_LORD, "zscript/mob_ai.zs": PAIN_CHASE + NO_SPRINT + SOUND_FADE + BUST_BUMP + WIRE_BUMP + SMOKE_SIGHT + DARK_LOOK + SMOKE_LOOK + HEAR_FRESH + GAS_CHASE + MOB_LATENCY + MOB_LEDGE + MOB_WAYS + REALITY_MOB, "zscript/mob_spiderdemon.zs": MOB_LEDGE_SPID, "zscript/doorbuster.zs": BUST_UNSTICK, "zscript/wep_tripwires.zs": WIRE_FLY, "zscript/mob_ai_static.zs": WALL_SHOT + MID_SHOT,
           **{f"zscript/mob_zom{z}.zs": SCAV_JUMP + (PISTOL_LOOK if z == "pist" else JACKBOOT_LOOK + SHOTGUN_MARINE + TOUGH_SHOTGUN + WILD_SHOTGUN if z == "shotgun" else VULC_MARINE + WILD_VULC if z == "vulc" else [])
              for z in ("rifle", "shotgun", "pist", "vulc", "nazi")},
           **{f"zscript/wep_{f}.zs": _thermscope(k) for f, (k, w, h) in THERMAL_SCOPES.items() if k != "TB"}}


# ---- Enemy ammo reserves (AMMO, applied after PATCHES on the same files) ----
# Gun enemies get limited spare ammo (pockets); dry with none: walk to fitting ammo within 30 m (takes up to 4 mags,
# 16 shells or 4 rocket grenades), else every gun dry = scavenge a gun like a raised zombie (empties stay slung, dropped on death).
# Picked-up ammo not loaded falls out on death. Own ammo kind no longer reloads endlessly for raised scavengers either.
AMMO_FIELDS = """	//Squad Tactics: pockets, one entry per mag (rounds in it) or per pile of loose rounds
	array<class<HDAmmo> > squadpc;
	array<int> squadpn;
	array<bool> squadpp; //picked up from the map: falls out on death unless loaded
	bool squadinf; //never runs out (BotBot)
	array<class<HDAmmo> > squadneeds; //ammo it walks out for (its own dry guns)
	int squadrestil; //after a search found nothing: no new one before this level.time
	bool squaddried; //scavenging because its own guns went dry (not raised)
	bool squadhurry; //went dry with the target in view: keeps its nearest ammo/gun pick (even facing away), then fights
	bool squadfight; //took that ammo: no collecting until it has fired (rounds loaded drop below squadpeak)
	int squadpeak;
	static bool SquadIsMag(class<HDAmmo> c){return (class<HDMagAmmo>)(c)!=null;}
	//pickups stop here: 16 shells, else 4 (mags, rocket grenades)
	static int SquadMin(class<HDAmmo> c){
		class<HDAmmo> sh="HDShellAmmo";
		return c==sh?16:4;
	}
	virtual int SquadMagFloor(class<HDAmmo> c){return 1;} //picks up no mag with less in it (BFG marine: full batteries only)
	virtual bool SquadKeepsAmmo(class<HDAmmo> c){return false;} //picked-up ammo of that kind never falls out on death
	static class<HDAmmo> SquadAmmoClass(int type){
		if(type==SHG_PISTOL)return "HD9mMag15";
		if(type==SHG_SMG)return "HD9mMag30";
		if(type==SHG_ZM66||type==SHG_VULC)return "HD4mMag";
		return "HDShellAmmo";
	}
	//mags of that class, or loose rounds
	int SquadHas(class<HDAmmo> c){
		if(squadinf)return 999;
		bool mag=SquadIsMag(c);
		int n=0;
		for(int i=0;i<squadpc.size();i++)if(squadpc[i]==c)n+=mag?1:squadpn[i];
		return n;
	}
	int SquadBestMag(class<HDAmmo> c){
		if(squadinf)return 999;
		int n=0;
		for(int i=0;i<squadpc.size();i++)if(squadpc[i]==c)n=max(n,squadpn[i]);
		return n;
	}
	void SquadPocket(class<HDAmmo> c,int n,bool picked=false){
		if(n<1)return;
		squadpc.push(c);
		squadpn.push(n);
		squadpp.push(picked);
	}
	void SquadStockMags(class<HDAmmo> c,int mags,int rounds){
		for(int i=0;i<mags;i++)SquadPocket(c,rounds);
	}
	void SquadUnpocket(int i){
		squadpc.delete(i);
		squadpn.delete(i);
		squadpp.delete(i);
	}
	//fullest mag of that class: its rounds, -1 if none
	int SquadTakeMag(class<HDAmmo> c,int full){
		if(squadinf)return full;
		int b=-1;
		for(int i=0;i<squadpc.size();i++)if(squadpc[i]==c&&(b<0||squadpn[i]>squadpn[b]))b=i;
		if(b<0)return -1;
		int n=squadpn[b];
		SquadUnpocket(b);
		return n;
	}
	//up to n loose rounds
	int SquadTakeRounds(class<HDAmmo> c,int n){
		if(squadinf)return n;
		int got=0;
		for(int i=squadpc.size()-1;i>=0&&got<n;i--){
			if(squadpc[i]!=c)continue;
			int t=min(n-got,squadpn[i]);
			got+=t;
			squadpn[i]-=t;
			if(squadpn[i]<1)SquadUnpocket(i);
		}
		return got;
	}
	//picked-up ammo still in the pockets falls out on death. Unthrown grenades: one roll, N in 10 each (menu, 0 never):
	//frags one/two (never more than it still has), smoke/gas can one, SMG smoke two (thrown or not). Snipers: own rows
	void SquadDropPicked(){
		bool sn=SniperMarine(self)&&squadsmokecarrier,smg=self is "SMGMarine";
		for(int k=0;k<3;k++){
			class<HDAmmo> nc="HDFragGrenadeAmmo";
			if(k==1)nc="SquadSmokeGrenadeAmmo";else if(k==2)nc="SquadGasGrenadeAmmo";
			int n=0;
			for(int i=squadpc.size()-1;i>=0;i--)if(squadpc[i]==nc){n+=squadpn[i];SquadUnpocket(i);}
			int nd=0;
			if(sn&&k==1){
				double r2=frandom(0,10);
				nd=r2<sqai_snsmokedrop2?2:r2<sqai_snsmokedrop2+sqai_snsmokedrop1?1:0;
			}else{
				double n1=k==0?sqai_fragdropn1:k==2?sqai_gasdropn:smg?sqai_smgsmokedropn1:sqai_smokedropn;
				double n2=k==0?sqai_fragdropn2:k==1&&smg?sqai_smgsmokedropn2:0;
				double r=frandom(0,10);
				if(r<n2)nd=k==0?min(n,2):2; //SMG smoke two: thrown or not
				else if(r<n2+n1)nd=min(n,1);
			}
			if(nd>0){let s=Inventory(DropNewItem(nc));if(s)s.amount=nd;}
		}
		for(int i=squadpc.size()-1;i>=0;i--){
			if(!squadpp[i])continue;
			if(SquadIsMag(squadpc[i]))HDMagAmmo.SpawnMag(self,squadpc[i],squadpn[i]);
			else{
				let s=Inventory(DropNewItem(squadpc[i]));
				if(s)s.amount=squadpn[i];
			}
			SquadUnpocket(i);
		}
	}
	void A_SquadStartResupply(){
		squadgoal=null;
		squadlook=0;
		setstatelabel("squadresupply");
	}
	//native reload with nothing for it in the pockets: walk out for fitting ammo
	void A_SquadReserve(class<HDAmmo> c){
		if(SquadHas(c))return;
		squadneeds.clear();
		squadneeds.push(c);
		A_SquadStartResupply();
	}
	//rounds it can still fire (HDOperator's SquadAllDry also counts its pockets)
	int SquadLoaded(){
		let sg=ZombieShotgunner(self);
		if(sg)return sg.gunloaded;
		let st=ZombieStormtrooper(self);
		if(st)return max(st.mag,0);
		let hb=UndeadHomeboy(self);
		if(hb)return max(hb.thismag,0)+(hb.chamber==2?1:0);
		let vz=VulcanetteZombie(self);
		if(vz)return max(vz.thismag,0)+vz.mags;
		let ss=HoopBubble(self);
		if(ss)return max(ss.gunloaded-1,0); //reloads below 2
		let op=HDOperator(self);
		if(op)return max(op.gunloaded,0)+max(op.pistolloaded,0);
		return 0;
	}
	//one-gun enemies: dry = nothing in the gun and none of what it searches for in the pockets
	virtual bool SquadAllDry(){
		if(SquadLoaded()>0)return false;
		for(int i=0;i<squadneeds.size();i++)if(SquadHas(squadneeds[i]))return false;
		return true;
	}
	//every gun dry, no fitting ammo within 30 m: the empties stay slung (dropped on death), it scavenges like a raised zombie
	void SquadScavenge(){
		squadhvmoving=false;squadraised=true;
		squaddried=true;
		SquadDriedUp();
		squadhurry=false;
		squadneeds.clear();
		squadgoal=null;
		squadlook=0;
		squadskip.clear();
		if((bhashelmet&&self is "ZombieShotgunner")||self is "VulcanetteZombie"||self is "ShotgunMarine"||self is "ChainsawMarine")SquadDrawGun(); //fists until it has a gun
		setstatelabel("squadsee");
	}
	//walks to fitting ammo within 30 m (squadneeds, via SquadFindGoal), item after item up to the cap;
	//none (left): every gun dry = scavenge, else back to its gun (no new search for 5 s)
	void A_SquadResupply(){
		if(SquadDryReact())return; //marine reactions (quickreact.zs)
		if(GetAge()<1)return; //woken on its spawn tic (boss cube spawns): HD loads the gun and the pockets are stocked on its first tic, judge 4 tics later
		if(!target)A_HDLook(LOF_NOJUMP);
		bool alldry=SquadAllDry();
		if(alldry&&SquadTargetInView())squadhurry=true;
		if(!alldry&&SquadTargetInView()){ //something to shoot with and the target in view: fight, back to collecting once it's out of view (Tick)
			setstatelabel("see");
			return;
		}
		if(squadgoal&&!SquadIsAmmo(squadgoal)&&!(squadhurry&&SquadWantsGun(HDWeapon(squadgoal)))){ //a gun it runs for stays the goal, else it never gives up on one it can't reach
			squadgoal=null;
			squadlook=0;
		}
		if(--squadlook<1){
			squadlook=18; //called every 4 tics: rescan every 2 s
			let ng=SquadFindGoal();
			if(ng!=squadgoal){
				squadgoal=ng;
				squadstuck=0;
				squadbest=ng?distance2d(ng):0.;
			}
			if(!squadgoal){
				squadneeds.clear();
				if(alldry)SquadScavenge();
				else{
					squadrestil=level.time+5*TICRATE;
					setstatelabel("see");
				}
				return;
			}
		}
		if(squadgoal&&SquadLadderWalk(squadgoal))return; //goal up on a platform: the marine ladder beats punching (marinegap.zs)
		if(alldry&&target&&target.health>0&&distance3d(target)<5*HDCONST_ONEMETRE&&SquadSees(target)&&(!squadgoal||distance3d(squadgoal)>=distance3d(target))){ //as in A_SquadChase: seen, and no nearer ammo
			A_HDChase("melee",null);
			return;
		}
		if(!squadgoal)return;
		if(
			distance2d(squadgoal)<radius+squadgoal.radius+32
			&&abs(squadgoal.pos.z-pos.z)<=height
		){
			setstatelabel("squadtake");
			return;
		}
		SquadWalk(squadgoal);
	}
"""
AMMO_MOB = [
    ("\tstatic int SquadGunType(actor w){\n", AMMO_FIELDS + "\tstatic int SquadGunType(actor w){\n"),
    ("\t\treturn squadgun&&squadkind!=squadorig&&squadmag<1&&squadspare.size()<1;\n",
     "\t\treturn squadgun&&squadmag<1&&SquadHas(squadammo)<1;\n"),
    ("\t\treturn SquadAmmoKind(type)==squadorig||SquadRounds(w,type)>0;\n",
     "\t\treturn SquadRounds(w,type)>0||SquadHas(SquadAmmoClass(type))>0;\n"),
    # held gun's ammo, or (native) the ammo of its own dry guns; never past the pickup cap
    ("\t\tif(!squadgun||mo.getclass()!=squadammo||Inventory(mo).owner)return false;\n",
     "\t\tclass<HDAmmo> c=(class<HDAmmo>)(mo.getclass());\n"
     "\t\tif(\n\t\t\t!c\n\t\t\t||!(squadgun?c==squadammo:(!squadraised&&squadneeds.find(c)<squadneeds.size()))\n"
     "\t\t\t||Inventory(mo).owner\n\t\t\t||SquadHas(c)>=SquadMin(c)\n\t\t)return false;\n"),
    ("\t\tfor(int i=0;i<mm.mags.size();i++)if(mm.mags[i]>0)return true;\n\t\treturn false;\n",
     "\t\tfor(int i=0;i<mm.mags.size();i++)if(mm.mags[i]>=SquadMagFloor(c))return true;\n\t\treturn false;\n"),
    # a living enemy out for ammo never takes guns (that comes after SquadScavenge)
    ("\t\tif((!squadgun||dry)&&SquadCanFetch(squadknocked,range))return squadknocked;\n",
     "\t\tif(squadraised&&(!squadgun||dry)&&SquadCanFetch(squadknocked,range))return squadknocked;\n"),
    ("\t\t\tif(SquadCanFetch(squadlost,range))return squadlost;\n\t\t}else if(!dry&&(squadkind==squadorig||SquadTargetInView()))return null;\n",
     "\t\t\tif(squadraised&&SquadCanFetch(squadlost,range))return squadlost;\n\t\t}else if(!dry&&SquadTargetInView())return null;\n"),
    ("\t\t\t}else if((!squadgun||dry)&&dd<range&&SquadWantsGun(HDWeapon(mo))&&seen){\n",
     "\t\t\t}else if((squadraised||hurry)&&(!squadgun||dry)&&dd<range&&SquadWantsGun(HDWeapon(mo))&&seen){\n"),
    # went dry with the target in view: nearest ammo or usable gun, whichever is closer, then shoot back.
    # Any dry scavenger: its best usable gun beats ammo that's farther away
    ("\t\tbool dry=SquadDry();\n",
     "\t\tbool dry=SquadDry();\n\t\tbool hurry=(SquadTargetInView()||squadhurry)&&(squadraised?squaddried&&(!squadgun||dry):SquadAllDry());\n"),
    ("\t\t\t\tdouble sc=(SquadOwnGun(HDWeapon(mo))?-1:SquadRank(SquadGunType(mo)))*range+(mo==squadgoal?0.:dd);\n",
     "\t\t\t\tdouble sc=(hurry?0.:(SquadOwnGun(HDWeapon(mo))?-1:SquadRank(SquadGunType(mo)))*range)+(mo==squadgoal?0.:dd);\n"),
    ("\t\treturn ammo?ammo:gun;\n", "\t\tif((hurry||dry)&&gun&&ammo&&distance3d(gun)<ammod)return gun;\n\t\treturn ammo?ammo:gun;\n"),
    # a living enemy that takes a gun fights with it from then on (its empties stay slung)
    ("\t\t\tw.destroy();\n\t\t\tSquadDrawGun();\n", "\t\t\tw.destroy();\n\t\t\tif(!squadraised)SquadScavenge();\n\t\t\tSquadDrawGun();\n"),
    ("\t\t\t//a foreign Vulcanette's other four mags are its only reloads\n\t\t\tif(squadtype==SHG_VULC&&squadkind!=squadorig){\n"
     "\t\t\t\tfor(int i=VULCS_MAG2;i<=VULCS_MAG5;i++){\n\t\t\t\t\tif(squadws[i]>0)squadspare.push(SquadMag426(squadws[i]));\n",
     "\t\t\t//a picked-up Vulcanette's other four mags go to the pockets (they fall out on death unless loaded)\n\t\t\tif(squadtype==SHG_VULC){\n"
     "\t\t\t\tfor(int i=VULCS_MAG2;i<=VULCS_MAG5;i++){\n\t\t\t\t\tif(squadws[i]>0)SquadPocket(\"HD4mMag\",SquadMag426(squadws[i]),true);\n"),
    ("""		let mm=HDMagAmmo(inv);
		if(mm){
			mm.SyncAmount();
			for(int i=mm.mags.size()-1;i>=0;i--){
				if(mm.mags[i]<1)continue; //empties stay on the floor
				squadspare.push(min(mm.mags[i],squadcap));
				mm.mags.delete(i);
			}
			mm.amount=mm.mags.size();
			if(mm.amount<1)mm.destroy();
		}else{
			squadspare.push(inv.amount);
			inv.destroy();
		}
""", """		class<HDAmmo> c=(class<HDAmmo>)(inv.getclass());
		let mm=HDMagAmmo(inv);
		if(mm){
			mm.SyncAmount();
			for(int i=mm.mags.size()-1;i>=0&&SquadHas(c)<SquadMin(c);i--){ //only up to the pickup cap
				if(mm.mags[i]<SquadMagFloor(c))continue; //empties stay on the floor
				SquadPocket(c,mm is "HD4mMag"?SquadMag426(mm.mags[i]):mm.mags[i],!SquadKeepsAmmo(c));
				mm.mags.delete(i);
			}
			mm.amount=mm.mags.size();
			if(mm.amount<1)mm.destroy();
		}else{
			int n=min(inv.amount,SquadMin(c)-SquadHas(c));
			SquadPocket(c,n,true);
			inv.amount-=n;
			if(inv.amount<1)inv.destroy();
		}
"""),
    ("""		if(squadkind==squadorig)squadmag=squadcap; //own ammo type: endless pockets, like vanilla
		else if(slot>=0){
			squadmag=squadspare[0];
			squadspare.delete(0);
		}else{
			while(squadmag<squadcap&&squadspare.size()>0){
				squadmag++;
				squadspare[0]--;
				if(squadspare[0]<1)squadspare.delete(0);
			}
		}
""", "\t\tif(slot>=0)squadmag=max(SquadTakeMag(squadammo,squadcap),0); //out of the pockets, any ammo kind\n"
     "\t\telse squadmag+=SquadTakeRounds(squadammo,squadcap-squadmag);\n"),
    ("\toverride void SquadDeathDrop(){SquadDropGun(!SquadLadder.IsMarine(self)||squadtype!=SHG_PISTOL||SquadAI.Roll(3));}\n",
     "\toverride void SquadDeathDrop(){\n\t\tSquadDropGun(!SquadLadder.IsMarine(self)||squadtype!=SHG_PISTOL||SquadAI.Roll(3));\n\t\tSquadDropPicked();\n\t}\n"),
    ("\t\t\t\t&&(!squadgun||SquadDry()||squadkind!=squadorig)\n", ""),  # idle: any gun collects ammo up to the cap
    ("\t\t#### A 0 A_JumpIf(squadkind!=squadorig&&squadspare.size()<1,\"squaddry\");\n",
     "\t\t#### A 0 A_JumpIf(SquadHas(squadammo)<1,\"squaddry\");\n"),
    ("\t\t#### E 6 A_SquadTake();\n\t\t---- A 0 setstatelabel(\"squadsee\");\n",
     "\t\t#### E 6 A_SquadTake();\n\t\t---- A 0{bool h=squadhurry;squadhurry=false;if(squadraised)setstatelabel(\"squadsee\");else if(h){squadfight=true;squadpeak=0;setstatelabel(\"see\");}else A_SquadStartResupply();} //living: under fire shoots back first, else more up to the cap\n"),
    ("\tsquadsprites:", "\tsquadresupply:\n\t\t#### ABCD 4 A_SquadResupply();\n\t\tloop;\n\tsquadsprites:"),
    # went dry, still short of the pickup cap: back to collecting whenever it's chasing with the target out of view
    ("\t\tif(!squadraised)return;\n\t\t//idle (no target)",
     "\t\tif(squadfight){ //after a dry grab under fire: shoots back before collecting more, unless it loses sight of the target\n"
     "\t\t\tint l=SquadLoaded();\n\t\t\tif(l<squadpeak||!target||target.health<1||!checksight(target))squadfight=false;\n\t\t\telse squadpeak=l;\n\t\t}\n"
     "\t\tif(\n\t\t\t!squadraised\n\t\t\t&&!squadfight\n\t\t\t&&squadneeds.size()\n\t\t\t&&level.time>=squadrestil\n"
     "\t\t\t&&(instatesequence(curstate,resolvestate(\"see\"))||instatesequence(curstate,resolvestate(\"spawn\"))) //chasing or idle\n\t\t\t&&!SquadTargetInView()\n"
     "\t\t)A_SquadStartResupply(); //Squad Tactics\n\t\tif(!squadraised)return;\n\t\t//idle (no target)"),
]
AMMO_PIST = [
    ("\t\tthismag=random(1,15);\n\t\tchamber=2;\n",
     "\t\tthismag=random(1,15);\n\t\tchamber=2;\n\t\tSquadStockMags(\"HD9mMag15\",random(4,7),15); //Squad Tactics\n"),
    ("\t\tthismag=15;\n", "\t\tthismag=max(SquadTakeMag(\"HD9mMag15\",15),0); //Squad Tactics: out of the pockets\n"),
    ("\treload:\n\t\t#### ABCD 4 A_HDChase(\"melee\",null,CHF_FLEE);\n",
     "\treload:\n\t\t#### A 0 A_SquadReserve(\"HD9mMag15\"); //Squad Tactics\n\t\t#### ABCD 4 A_HDChase(\"melee\",null,CHF_FLEE);\n"),
]
AMMO_RIFLE = [
    ("\t\t\tmag=random(1,30);\n", "\t\t\tmag=random(1,30);\n"
     "\t\t\tSquadStockMags(\"HD9mMag30\",random(4,7),30); //Squad Tactics\n\t\t\tSquadPocket(\"HDFragGrenadeAmmo\",random(1,3));\n"),
    ("\t\t\tmag=random(1,50);\n", "\t\t\tmag=random(1,50);\n\t\t\tSquadStockMags(\"HD4mMag\",random(4,7),50); //Squad Tactics\n"),
    ("\t\t\t\t&&dt<1000\n\t\t\t)setstatelabel(\"frag\");\n",
     "\t\t\t\t&&dt<1000\n\t\t\t\t&&SquadTakeRounds(\"HDFragGrenadeAmmo\",1)>0 //Squad Tactics: 1-3 grenades, never searched for\n"
     "\t\t\t)setstatelabel(\"frag\");\n"),
    ("\treload:\n\t\t---- A 0 A_JumpIf(mag<0,\"unloadedreload\");\n",
     "\treload:\n\t\t---- A 0{if(firemode==-2)A_SquadReserve(\"HD9mMag30\");else A_SquadReserve(\"HD4mMag\");} //Squad Tactics\n"
     "\t\t---- A 0 A_JumpIf(mag<0,\"unloadedreload\");\n"),
    ("\t\t\tif(firemode==-2)mag=30;else mag=50;\n",
     "\t\t\tif(firemode==-2)mag=max(SquadTakeMag(\"HD9mMag30\",30),0);else mag=max(SquadTakeMag(\"HD4mMag\",50),0); //Squad Tactics\n"),
]
AMMO_SHOTGUN = [
    ("\t\t\tHDMagAmmo.SpawnMag(self,\"HD4mMag\",gunloaded);\n",
     "\t\t\tif(gunloaded>0)SquadPocket(\"HD4mMag\",gunloaded); //Squad Tactics: part-used mag (tactical reload) goes in a pocket\n\t\t\telse HDMagAmmo.SpawnMag(self,\"HD4mMag\",gunloaded);\n"),
    ("\t\tsemi=randompick(0,0,1);\n\t}\n", "\t\tsemi=randompick(0,0,1);\n"
     "\t\tif(wep<0)SquadStockMags(\"HD4mMag\",random(4,7),50); //Squad Tactics\n\t\telse SquadPocket(\"HDShellAmmo\",SquadAI.Rnd(sqai_shells0,sqai_shells1));\n\t}\n"),
    ("\treload:\n\t\t#### A 0{\n\t\t\tif(wep==-1)setstatelabel(\"reloadzm66\");\n",
     "\treload:\n\t\t#### A 0{if(wep<0)A_SquadReserve(\"HD4mMag\");else A_SquadReserve(\"HDShellAmmo\");} //Squad Tactics\n"
     "\t\t#### A 0{\n\t\t\tif(wep==-1)setstatelabel(\"reloadzm66\");\n"),
    ("\t\t\tA_StartSound(\"weapons/rifleclick2\");\n\t\t\tgunloaded=50;\n",
     "\t\t\tA_StartSound(\"weapons/rifleclick2\");\n\t\t\tgunloaded=max(SquadTakeMag(\"HD4mMag\",50),0); //Squad Tactics\n"),
    ("\t\t\tA_StartSound(\"weapons/sshotc\",8);\n\t\t\tgunloaded=2;\n",
     "\t\t\tA_StartSound(\"weapons/sshotc\",8);\n\t\t\tgunloaded=SquadTakeRounds(\"HDShellAmmo\",2); //Squad Tactics\n"),
] + [(f"\t\t#### {f} 0{{\n\t\t\tgunloaded++;\n",
      f"\t\t#### {f} 0{{\n\t\t\tif(SquadTakeRounds(\"HDShellAmmo\",1)<1){{setstatelabel(\"reloadsgend\");return;}} //Squad Tactics\n\t\t\tgunloaded++;\n")
     for f in "BCD"]
AMMO_VULC = [
    ("\t\tmags=4;\n\t\tthismag=50;\n", "\t\tmags=4;\n\t\tthismag=50;\n\t\tSquadStockMags(\"HD4mMag\",(self is \"VulcanetteMarine\")?4:random(4,8),50); //Squad Tactics: Vulcanette marine 4 spare mags\n"),
    ("\treload:\n\t\tCPOS A 0 A_JumpIf(!target||!checksight(target),\"loadamag\");\n",
     "\treload:\n\t\tCPOS A 0 A_SquadReserve(\"HD4mMag\"); //Squad Tactics\n\t\tCPOS A 0 A_JumpIf(!target||!checksight(target),\"loadamag\");\n"),
    ("\t\t\tif(thismag<0)thismag=50;\n\t\t\telse if(mags<4)mags++;\n",
     "\t\t\tif(!SquadHas(\"HD4mMag\")){ //Squad Tactics: pockets empty\n\t\t\t\tsetstatelabel(\"see\");\n\t\t\t\treturn;\n\t\t\t}\n"
     "\t\t\tif(thismag<0)thismag=SquadTakeMag(\"HD4mMag\",50);\n\t\t\telse if(mags<4){\n"
     "\t\t\t\tSquadTakeMag(\"HD4mMag\",50); //shortcut: the gun counts its spare mags as full, so a part-used pocket mag loads as 50\n"
     "\t\t\t\tmags++;\n\t\t\t}\n"),
]
AMMO_NAZI = [
    ("\t\tgunloaded=31;\n\t\tgivearmour(1.);\n", "\t\tgunloaded=31;\n\t\tgivearmour(1.);\n\t\tSquadStockMags(\"HD9mMag30\",random(4,7),30); //Squad Tactics\n"),
    ("\treload:\n\t\tSSWV A 3 A_HDChase(\"melee\",null,CHF_FLEE);\n",
     "\treload:\n\t\tSSWV A 0 A_SquadReserve(\"HD9mMag30\"); //Squad Tactics\n\t\tSSWV A 3 A_HDChase(\"melee\",null,CHF_FLEE);\n"),
    ("\t\t\tgunloaded+=30;\n", "\t\t\tgunloaded+=max(SquadTakeMag(\"HD9mMag30\",30),0); //Squad Tactics\n"),
    # HD drops the SS's SMG with random rounds: a dry SS would hand out a loaded gun
    ("\t\t\t\twp.weaponstatus[SMGS_MAG]=random(0,30);\n\t\t\t\twp.weaponstatus[SMGS_CHAMBER]=2;\n",
     "\t\t\t\twp.weaponstatus[SMGS_MAG]=max(gunloaded-1,0); //Squad Tactics: the rounds it really has\n"
     "\t\t\t\twp.weaponstatus[SMGS_CHAMBER]=gunloaded>0?2:0;\n"),
]
RELOAD_DROP = '\t\t\tint loaded=wep<0?pistolloaded:gunloaded;\n\t\t\tif(\n\t\t\t\tloaded>=0\n\t\t\t\t&&oldthing!=""\n\t\t\t){\n\t\t\t\tHDMagAmmo.SpawnMag(self,oldthing,max(0,loaded));\n\t\t\t\tA_StartSound("weapons/rifleclick",8);\n\t\t\t\tA_StartSound("weapons/rifleunload",8,CHANF_OVERLAP);\n\t\t\t}\n\t\t\tif(wep<0)pistolloaded=-1;else gunloaded=-1;\n'
AMMO_OPERATOR = [
    ("\t\t\t\t\twep==HDMW_SMG\n\t\t\t\t\t&&gunloaded>0\n",
     "\t\t\t\t\t(wep==HDMW_SMG||(wep==HDMW_ZM66&&!jammed)) //Squad Tactics: a part-used ZM66 mag (tactical reload) is pocketed too\n\t\t\t\t\t&&gunloaded>0\n"),
    ("\t\tgunloaded=gunmax;\n\n", "\t\tgunloaded=gunmax;\n\t\tSquadStockOperator(); //Squad Tactics\n\n"),
    ("\tbool ReloadNow(double dist){\n", "\tbool ReloadNowHD(double dist){ //Squad Tactics: ours in operator.zs\n"),
    ("\tbool LeaveToReload(double dist){\n", "\tbool LeaveToReloadHD(double dist){\n"),
    ("\t\t//reload if possible\n", "\t\tif(SquadResupply(meleestate!=NULL))return; //Squad Tactics\n\t\t//reload if possible\n"),
    # reload state: only what the pockets hold; the pistol first when the main gun can't be reloaded
    ("\t\t\t\tpistolloaded<15\n\t\t\t\t&&(\n\t\t\t\t\tgunloaded>0\n",
     "\t\t\t\tpistolloaded<15\n\t\t\t\t&&SquadBestMag(\"HD9mMag15\")>pistolloaded //Squad Tactics\n\t\t\t\t&&!(abs(wep)==HDMW_BFG&&SquadCanMain()) //the BFG before the pistol\n"
     "\t\t\t\t&&(\n\t\t\t\t\tgunloaded>0\n\t\t\t\t\t||!SquadCanMain()\n"),
    ("\t\t\t\tif(gunloaded<1)setstatelabel(\"reloadmag\");\n\t\t\t\telse if(!glloaded)setstatelabel(\"reloadgl\");\n",
     "\t\t\t\tif(SquadCanMain())setstatelabel(\"reloadmag\");\n\t\t\t\telse if(SquadCanGL())setstatelabel(\"reloadgl\");\n"),
    ("\t\t\t\tif(gunloaded<gunmax)setstatelabel(\"reloadsg\");\n\t\t\t\telse if(!glloaded)setstatelabel(\"reloadgl\");\n",
     "\t\t\t\tif(SquadCanMain())setstatelabel(\"reloadsg\");\n\t\t\t\telse if(SquadCanGL())setstatelabel(\"reloadgl\");\n"),
    ("\t\t\telse if(wep==HDMW_ROCKET)setstatelabel(\"reloadrl\");\n", "\t\t\telse if(wep==HDMW_ROCKET&&SquadCanMain())setstatelabel(\"reloadrl\");\n"
     "\t\t\telse if(wep==HDMW_THUNDER&&SquadCanMain())setstatelabel(\"reloadthunder\"); //Squad Tactics\n"
     "\t\t\telse if(wep==HDMW_BFG&&SquadCanMain())setstatelabel(\"reloadbfg\");\n"
     "\t\t\telse if(wep==HDMW_BOSS&&SquadCanMain())setstatelabel(\"reloadboss\");\n"),
    # reloadsgloop also serves the rocket launcher (HD's reloadrl jumps into it): main gun's ammo
    ("\t\t\tif(gunloaded<gunmax){\n\t\t\t\tgunloaded++;\n\t\t\t\tA_StartSound(\"weapons/sshotl\",8);\n",
     "\t\t\tif(gunloaded<gunmax&&SquadTakeRounds(SquadMainAmmo(),1)>0){ //Squad Tactics\n\t\t\t\tgunloaded++;\n\t\t\t\tA_StartSound(\"weapons/sshotl\",8);\n"),
    ("\t\t\tgunloaded>=gunmax\n\t\t\t||(\n\t\t\t\tgunloaded>0\n\t\t\t\t&&CheckTargetInSight()\n",
     "\t\t\tgunloaded>=gunmax\n\t\t\t||SquadHas(SquadMainAmmo())<1\n\t\t\t||(\n\t\t\t\tgunloaded>0\n\t\t\t\t&&CheckTargetInSight()\n"),
    ("\t\t\tif(gunloaded<gunmax){\n\t\t\t\tgunloaded++;\n\t\t\t\tA_StartSound(\"weapons/rockreload\"",
     "\t\t\tif(gunloaded<gunmax&&SquadTakeRounds(\"HDRocketAmmo\",1)>0){ //Squad Tactics\n\t\t\t\tgunloaded++;\n\t\t\t\tA_StartSound(\"weapons/rockreload\""),
    ("\t\t#### A 0 A_JumpIf(gunloaded<gunmax,\"reloadsgloop\");\n",
     "\t\t#### A 0 A_JumpIf(gunloaded<gunmax&&SquadHas(\"HDRocketAmmo\")>0,\"reloadsgloop\");\n"),
    ("\t\t\t\tif(wep<0)pistolloaded=-1;else gunloaded=-1;\n\t\t\t\treturn;\n",
     "\t\t\t\tif(wep<0)SquadPocket(\"HD9mMag15\",pistolloaded); //Squad Tactics: the part-used mag goes back in the pockets\n"
     "\t\t\t\telse SquadPocket(SquadMainAmmo(),gunloaded);\n\t\t\t\tif(wep<0)pistolloaded=-1; else gunloaded=-1;\n\t\t\t\treturn;\n"),
    # old mag dropped: only the gun being reloaded is emptied (HD's release always empties the main gun, see RELEASE_TEXT)
    (RELOAD_DROP, RELOAD_DROP.replace("int loaded=wep<0?pistolloaded:gunloaded;", "int loaded=(wep<0?pistolloaded:gunloaded);").replace("=-1;else ", "=-1; else ")),
    ("\t\t\tif(wep<0)pistolloaded=15;\n\t\t\telse gunloaded=gunmax;\n",
     "\t\t\tif(wep<0)pistolloaded=max(SquadTakeMag(\"HD9mMag15\",15),0); //Squad Tactics: fullest pocket mag\n"
     "\t\t\telse gunloaded=max(SquadTakeMag(SquadMainAmmo(),gunmax),0);\n"),
    ("\t\t\tglloaded=1;\n", "\t\t\tglloaded=SquadTakeRounds(\"HDRocketAmmo\",1)>0; //Squad Tactics\n"),
]
AMMO = {"zscript/mob.zs": AMMO_MOB, "zscript/mob_zompist.zs": AMMO_PIST, "zscript/mob_zomrifle.zs": AMMO_RIFLE,
        "zscript/mob_zomshotgun.zs": AMMO_SHOTGUN, "zscript/mob_zomvulc.zs": AMMO_VULC, "zscript/mob_zomnazi.zs": AMMO_NAZI,
        "zscript/mob_operator.zs": AMMO_OPERATOR}

# ---- Natural spawns (SPAWNS, applied last): no Undead Operators or ZM66 Burst Guys from map monsters ----
# HD's RandomSpawners pick the monster. SquadMarineCapHandler (bfgmarine.zs) swaps
# those picks for HD's patched spawner, and Plutonia's DECORATE chaingunner replacer for a copy without them (PLUTO_CHAIN must still match HD's file).
SPAWNS = {
    "zscript/mob_zomvulc.zs": [('\t\tdropitem "UndeadRifleman",256,2;\n', "")],
    "zscript/mob_zomshotgun.zs": [('\t\tdropitem "UndeadJackbootman",256,60;\n', ""),
                                  # stealth shotgun guys: plain ZombieShotgunner rolled the ZM66 1 in 4
                                  ("if(!accuracy){wep=random(0,1)-random(0,1);", "if(!accuracy){wep=!random(0,2); //Squad Tactics: no ZM66")],
}
PLUTO_CHAIN = ('actor plutochaingunner:randomspawner replaces chaingunguy{\n\tdropitem "vulcanettezombie",256,2\n'
               '\tdropitem "undeadjackbootman",256,2\n\tdropitem "zombiestormtrooper",256,2\n\tdropitem "undeadrifleman",256,1\n'
               '\tdropitem "enemyherp",256,1\n\tdropitem "enemyderp",256,1\n}')


BROKEN = []  # every patch that no longer fits HD, listed together at the end of the build


# --release only: spots where HD's latest release still has older text than HD main (the patches are written against main).
# Each (main text, release text) pair is swapped in both sides of every patch on that file. Empty these when HD releases again.
# every noise a player's weapon makes is noted with its kind (noise.zs)
def _noise(kind, was="", old=None):
    old = old or f"A_AlertMonsters({was});"
    return (old, old.replace(f"A_AlertMonsters({was})", f"A_AlertMonsters(SquadNoise.Made(self,SquadNoise.NS_{kind}{',' + was if was else ''}))"))
NOISE = {"smg": [_noise("SMG", "200")], "pistol": [_noise("PISTOL", "256")],
         "revolver": [("A_AlertMonsters(masterball?512:256);", "A_AlertMonsters(SquadNoise.Made(self,SquadNoise.NS_355,masterball?512:256));")],
         "chainsaw": [_noise("SAW")], "hunter": [_noise("HUNTER")], "slayer": [_noise("SLAYER")], "zm66": [_noise("ZM66")], "liberator": [_noise("LIB")],
         "thunderbuster": [_noise("THUNDER", old="\t\tTNT1 A 20 A_AlertMonsters();"), _noise("SCATTER", old="\n\t\tA_AlertMonsters();")],
         "launcher": [_noise("ROCKET")], "rocket": [_noise("BLAST")], "bossrifle": [_noise("BOSS")], "vulcanette": [_noise("VULC")],
         "grenade": [("caller.A_AlertMonsters();", "caller.A_AlertMonsters(SquadNoise.Made(caller,SquadNoise.NS_BLAST));")],
         "bfg": [_noise("BFG"), ("\t\t\tDistantNoise.Make(self,\"world/bfgfar\");", "\t\t\tDistantNoise.Make(self,\"world/bfgfar\");\n\t\t\tSquadNoise.BfgHit(self);")], "brontornis": [_noise("BRONTO")]}
for _w, _l in NOISE.items():
    PATCHES[f"zscript/wep_{_w}.zs"] = PATCHES.get(f"zscript/wep_{_w}.zs", []) + _l
PATCHES["zscript/doorbuster.zs"] = PATCHES["zscript/doorbuster.zs"] + BUST_HOLE + [_noise("BLAST")]
# yells, jetpack, burning: a kind of their own (noise.zs). The taunt's second alert went through walls; the berserk yell came from the item, which alerts nobody
for _f, _l in {"pl_extras": [("\t\t\tHDMobAI.HDNoiseAlert(target);\n", ""), ("target.A_AlertMonsters(0,AMF_TARGETEMITTER);", "target.A_AlertMonsters(SquadNoise.Made(target,SquadNoise.NS_VOICE),AMF_TARGETEMITTER);")],
               "injectors": [("\t\t\t\tA_AlertMonsters();\n", "\t\t\t\thdp.A_AlertMonsters(SquadNoise.Made(hdp,SquadNoise.NS_VOICE));\n")],
               "jetpack": [_noise("VOICE")], "pl_damage": [_noise("VOICE")]}.items():
    PATCHES[f"zscript/{_f}.zs"] = PATCHES.get(f"zscript/{_f}.zs", []) + _l
RELEASE_TEXT = {
    # HD's release opens the scope in both modes and reads the mode inside that block
    "zscript/wep_thunderbuster.zs": [("\t\tif(\n\t\t\t!alt\n\t\t\t&&scopeview\n\t\t){\n", "\t\tif(scopeview){\n\t\t\tbool alt=hdw.weaponstatus[0]&TBF_ALT;\n"),
                                     ("\t\tint sqrange=alt?", "\t\tbool alt=hdw.weaponstatus[0]&TBF_ALT;\n\t\tint sqrange=alt?")],
    # no shutdown at the start of a level in the release: nothing to change
    "zscript/herp.zs": [("\t\t\t\t\t&&!squaddrm //Squad Tactics: an engineer's HERP is never there at the start (engineer.zs)\n", ""), ("\t\t\t\t\t&&level.time<(TICRATE<<3)\n", "\t\t\t\ttarget=hitactor;\n")],
    "zscript/derp.zs": [("\t\tif(\n\t\t\tflags&LOF_NOJUMP\n\t\t\t&&target\n", "\t\tif(flags&LOF_NOJUMP&&target")],
    "zscript/mob_operator.zs": [("gunmax=randompick(6,1,1,1,1);", "gunmax=6;"),
                                (RELOAD_DROP, '\t\t\tif(\n\t\t\t\tgunloaded>=0\n\t\t\t\t&&oldthing!=""\n\t\t\t){\n\t\t\t\tHDMagAmmo.SpawnMag(self,oldthing,max(0,gunloaded));\n\t\t\t\tA_StartSound("weapons/rifleclick",8);\n\t\t\t\tA_StartSound("weapons/rifleunload",8,CHANF_OVERLAP);\n\t\t\t}\n\t\t\tgunloaded=-1;\n'),
                                # no sidearm check by distance in the release: nothing to change, a rocket marine's begun shot is let through by SquadNoBoom alone
                                ("\t\t\t\t&&!rlcommit&&lasttargetdist<random(100,200) //Squad Tactics: a rocket marine that began this shot from far enough finishes it\n", "\t\t\tif(!A_CheckBlast(target)){\n"),
                                ("\t\t\t\t&&lasttargetdist<random(100,200)\n", "\t\t\tif(!A_CheckBlast(target)){\n"),
                                ("\t\t\t\tpistolloaded<15\n\t\t\t\t&&(\n\t\t\t\t\tgunloaded>0\n", "\t\t\t\tpistolloaded<1\n\t\t\t\t&&(\n\t\t\t\t\tgunloaded>0\n"),
                                ("\t\t\t\tif(wep<0)pistolloaded=-1;else gunloaded=-1;\n\t\t\t\treturn;\n", "\t\t\t\tgunloaded=-1;\n\t\t\t\treturn;\n"),
                                # rocket marine's grenade-mode lob: older rocket lead line, and the GL attack ends without a keep-shooting check
                                ("\t\t#### E 1{\n\t\t\tclass<actor> mn=\"RocketGrenade\";\n\t\t\tA_LeadTarget(frandom(0.1,0.8)",
                                 "\t\t#### E 1{\n\t\t\tclass<actor> mn=\"RocketGrenade\";\n\t\t\tA_LeadTarget(lasttargetdist/getdefaultbytype(mn).speed,HDLT_DONTABORT,delay:1);\n\t\t\thdmobai.DropAdjust(self,mn,speedmult:4.)"),
                                ("\t\t#### E 0 A_CheckKeepShooting(\"shootgl\");\n", "\t\tgoto see;\n\n\n\tshootpistol:")],
}
RELEASE_PATH = {"zscript/mob_squadghost.zs": "zscript/squadghost.zs"}  # renamed in HD main


def patched(hd, root, path, reps):
    src = hd.read(root + path).decode("utf8").replace("\r\n", "\n")
    if RELEASE:
        for m, r in RELEASE_TEXT.get(path, []):
            reps = [(old.replace(m, r), new.replace(m, r)) for old, new in reps]
    for old, new in reps:
        n = src.count(old)
        if n != 1:
            BROKEN.append(f"{path}: patch matches {n} times, HD changed here:\n{old[:200]}")
            continue
        src = src.replace(old, new)
    return src


# In-game marine AI menu (HD options > Squad Tactics AI, below HD's add-on menu). One row = one server cvar the .zs code reads
# by name (SquadAI in quickreact.zs: chances "x in 10", times in seconds). Row: (cvar, default, min, max, step, label)
# or (cvar, True/False, label); a plain string = a heading (on a page, or between pages in the top menu); a row between pages = a setting on the top menu. Optional last item on a slider row = a subtitle line under it. Python int default = int cvar, float = float cvar.
# Laser colours (sqai_lasercolor/sqai_laserothercol): name + beam skin colour, same order as misc/lasersight.zs COLBEAM.
# Frame SQLB A + n draws skin n; A = red = the sniper marine's beam (it never changes frame).
LASER_COLS = [("Red", b"\xff\x20\x20"), ("Green", b"\x30\xff\x30"), ("Blue", b"\x40\x60\xff"), ("Yellow", b"\xff\xff\x30"),
              ("Orange", b"\xff\x90\x20"), ("Purple", b"\xc0\x50\xff"), ("Cyan", b"\x30\xff\xff"), ("White", b"\xff\xff\xff")]
# Rows in AI_MENU_USER become per-player cvars, each player sets their own: personal taste only, never game rules.
# Code still running for other players (thermal goggles on every PC, weapon pick tracking) must read the owner's value
# (CVar.GetCVar(name, owner.player)); screen-only code reads the viewer's (players[consoleplayer]). All others are server cvars.
AI_MENU_USER = {"sqai_tips", "sqai_babtip", "sqai_skulltip", "sqai_tbscope", "sqai_laserothers", "sqai_laserreload", "sqai_lasercolor", "sqai_laserothercol", "sqai_laserlight", "sqai_laserotherlight", "sqai_snlight", "sqai_lasercustom", "sqai_laserothercustom", "sqai_smokecustom", "sqai_sncolor", "sqai_sncustom", "sqai_thermpal", "sqai_thermglow", "sqai_thermreal", "sqai_thermsensor", "sqai_thermagc", "sqai_thermbright", "sqai_thermstart", "sqai_thermsmear",
                "sqai_thermnuc", "sqai_nvscene", "sqai_pickslots", "sqai_log"}
AI_MENU = [
    "Marine behaviour",
    ("Reality settings", [
        "Used only on the Reality difficulty",
        ("sqai_realqr", 0.0, 0, 10, 0.1, "Chance to skip the quick first shot (in 10)"),
        ("sqai_realaimnear", 0.2, 0, 1.5, 0.05, "Aim settle: time up close (s)"),
        ("sqai_realaimfar", 1.0, 0.1, 2.0, 0.05, "Aim settle: time at 40 m (s)"),
        ("sqai_realaim100", 2.0, 0.1, 5.0, 0.05, "Aim settle: time at 100 m (s)"),
        ("sqai_realaim200", 3.0, 0.1, 5.0, 0.05, "Aim settle: time at 200 m (s)"),
        ("sqai_aimtrack", True, "Guns track you while aiming"),
        ("sqai_realturn", True, "Marines turn faster"),
    ]),
    ("First sight", [
        "Reacting to you",
        ("sqai_sight0", 0.25, 0, 3, 0.05, "Reaction time, shortest (s)"),
        ("sqai_sight1", 0.35, 0, 3, 0.05, "Reaction time, longest (s)"),
        ("sqai_heavysight", 0.0, 0, 2, 0.05, "Extra aim time, Vulcanette + Rocket (s)"),
        ("sqai_qrnormal", 2.5, 0, 10, 0.1, "Chance to skip the quick first shot (in 10)"),
        "Waking up in a fight",
        ("sqai_wake", True, "Sleeping marines wake in a fight nearby"),
        ("sqai_wakebullet", 3.0, 0, 10, 0.1, "Wakes on your bullets within (m)"),
        ("sqai_wakeseen", 30.0, 0, 100, 0.1, "Wakes seeing a teammate fight within (m)"),
        "Firing when it sees you",
        ("sqai_nadeshoot", True, "Shoots at once at a grenade in your hand"),
        ("sqai_urge", 3.0, 0, 10, 0.1, "Fires for sure after seeing you for (s)"),
        ("sqai_urgelook", 1.5, 0, 10, 0.1, "Same while you look its way (s)"),
        ("sqai_urgecone", 30.0, 0, 90, 0.1, "Looking its way within (degrees)"),
        ("sqai_urgenear", 17.0, 0, 50, 0.1, "Full chance up to (m) away"),
        ("sqai_urgefar", 20.0, 0, 100, 0.1, "Farther: waits 1x longer per (m), 0 = off"),
        ("sqai_hunternear", 40.0, 5.0, 100.0, 0.1, "Hunter aim error within 10 m (%)"),
    ]),
    ("Ambush on hearing you", [
        ("sqai_holddark", 2.0, 0, 10, 0.1, "Chance to hold still, dark room (in 10)"),
        ("sqai_holdlit", 0.8, 0, 10, 0.1, "Chance to hold still, lit room (in 10)"),
        ("sqai_holddarklight", 144, 0, 256, 8, "A room is dark below light level"),
        ("sqai_holdsight0", 0.25, 0, 3, 0.05, "Shoots when it sees you after, shortest (s)"),
        ("sqai_holdsight1", 0.25, 0, 3, 0.05, "Shoots when it sees you after, longest (s)"),
        "You close",
        ("sqai_holdneard", 25.0, 0, 100, 0.1, "Close means within (m)"),
        ("sqai_holdnear0", 60.0, 0, 300, 0.1, "Holds for, shortest (s)"),
        ("sqai_holdnear1", 90.0, 0, 300, 0.1, "Holds for, longest (s)"),
        "You further",
        ("sqai_holdmidd", 55.0, 0, 200, 0.1, "Further means within (m)"),
        ("sqai_holdmid0", 90.0, 0, 300, 0.1, "Holds for, shortest (s)"),
        ("sqai_holdmid1", 180.0, 0, 300, 0.1, "Holds for, longest (s)"),
        "You far away",
        ("sqai_holdfar0", 160.0, 0, 300, 0.1, "Holds for, shortest (s)"),
        ("sqai_holdfar1", 240.0, 0, 300, 0.1, "Holds for, longest (s)"),
    ]),
    ("Rushing you", [
        "After hitting you",
        ("sqai_rushchance", 5.0, 0, 10, 0.1, "Chance to rush after a hit on you (in 10)"),
        ("sqai_rushwindow", 3.0, 0, 10, 0.1, "If you break line of sight within (s)"),
        ("sqai_rushtime0", 10.0, 0, 60, 0.1, "Rush lasts, shortest (s)"),
        ("sqai_rushtime1", 18.0, 0, 60, 0.1, "Rush lasts, longest (s)"),
        ("sqai_rushspeed", 1.7, 0.5, 3, 0.1, "Rush speed (times walking speed)"),
        ("sqai_rushnocover", 5.0, 0, 30, 0.1, "No taking cover after a rush for (s)"),
        ("sqai_boomdelay0", 2.0, 0, 10, 0.1, "Next explosive after a hit, shortest (s)"),
        ("sqai_boomdelay1", 3.0, 0, 10, 0.1, "Next explosive after a hit, longest (s)"),
        "Chasing you",
        ("sqai_rtchase", True, "Walks a real route to your last spot"),
        "Door busters",
        ("sqai_bust", True, "Blows doors open to chase you"),
        ("sqai_bustcarry", 10.0, 0, 10, 0.1, "Chance a marine carries one (in 10)"),
        ("sqai_bustdrop", 0.2, 0, 10, 0.1, "Unused one drops when it dies (in 10)"),
        ("sqai_doorbust", 1.0, 0, 10, 0.1, "Door roll weight: door buster"),
        ("sqai_doorgas", 1.0, 0, 10, 0.1, "Door roll weight: tear gas through it"),
        ("sqai_doornone", 1.0, 0, 10, 0.1, "Door roll weight: just opens it"),
        ("sqai_busthp", 60, 0, 200, 5, "When your health is at or below"),
        ("sqai_bustwindow", 15.0, 0, 30, 0.1, "Or after a hit, if you hide within (s)"),
        ("sqai_bustsafe", 3.0, 2, 20, 0.1, "Backs off before setting it off (m)"),
        ("sqai_bustheard", 4.0, 0, 10, 0.1, "Sets it off hearing you at the door within (m)"),
        ("sqai_bustmonsters", True, "Other monsters back off from its buster"),
        ("sqai_bustnade", 5.0, 0, 10, 0.1, "Frag through the hole first (in 10)"),
        ("sqai_huntchance", 5.0, 0, 10, 0.1, "Hurt hunt chance (in 10)"),
        ("sqai_huntrecruit", 10.0, 0, 50, 0.1, "Hunt recruits within (m)"),
        ("sqai_huntmax", 2, 0, 5, 1, "Extra teammates in a hunt"),
        "Up close",
        ("sqai_shove", 6.0, 0, 10, 0.1, "Shove you, then shoot (in 10)"),
        ("sqai_shovecd0", 1.0, 0, 20, 0.1, "Shove again after, shortest (s)"),
        ("sqai_shovecd1", 2.0, 0, 20, 0.1, "Shove again after, longest (s)"),
        ("sqai_shovepunch", 7.5, 0, 10, 0.1, "Punch if you're back in reach early (in 10)"),
        "Second Flesh",
        ("sqai_fleshhear", 30.0, 0, 50, 0.1, "Hears you use it within (m)"),
        ("sqai_fleshchance", 5.0, 0, 10, 0.1, "Chance to rush you then (in 10)"),
        "You downed",
        ("sqai_exec", True, "Finishes you off when you go down"),
        ("sqai_exechear", 30.0, 0, 50, 0.1, "Hears you go down within (m)"),
        ("sqai_rtexec", True, "Walks a real route to you when you're down"),
        ("sqai_downaim", True, "Aims carefully at you when you're down"),
        ("sqai_downwind", 1.5, 0, 5, 0.1, "Wind-up before shooting you down (s)"),
        ("sqai_teabag", 2.5, 0, 10, 0.1, "ZM66/SMG marines teabag your body (in 10)"),
    ]),
    ("Dodging your aim", [
        "Facing you",
        ("sqai_noback", 35.0, 0, 90, 0.1, "Never turns its back on you within (degrees)"),
        "Most marines",
        ("sqai_dodgerange", 40.0, 0, 200, 0.1, "Notices your aim within (m), 0 = off"),
        ("sqai_dodgecone", 6.0, 0, 30, 0.1, "Your aim is on it within (degrees)"),
        ("sqai_dodgedelay", 0.5, 0, 3, 0.1, "Notices your aim after (s)"),
        ("sqai_dodgefirst0", 1.5, 0, 10, 0.05, "Dodge when your aim lands, lowest (in 10)"),
        ("sqai_dodgefirst1", 3.0, 0, 10, 0.05, "Dodge when your aim lands, highest (in 10)"),
        ("sqai_dodgethen0", 0.25, 0, 10, 0.05, "Then every half second, lowest (in 10)"),
        ("sqai_dodgethen1", 0.5, 0, 10, 0.05, "Then every half second, highest (in 10)"),
        ("sqai_dodgerise0", 0.5, 0, 10, 0.05, "Plus per second of aim, lowest (in 10)"),
        ("sqai_dodgerise1", 1.0, 0, 10, 0.05, "Plus per second of aim, highest (in 10)"),
        ("sqai_dodgem0", 0.75, 0, 5, 0.05, "Dodge distance, shortest (m)"),
        ("sqai_dodgem1", 1.5, 0, 5, 0.05, "Dodge distance, longest (m)"),
        ("sqai_dodget0", 0.25, 0, 2, 0.05, "Dodge takes, shortest (s)"),
        ("sqai_dodget1", 0.35, 0, 2, 0.05, "Dodge takes, longest (s)"),
        ("sqai_dodgewait0", 2.0, 0, 10, 0.1, "No dodge again for, shortest (s)"),
        ("sqai_dodgewait1", 3.0, 0, 10, 0.1, "No dodge again for, longest (s)"),
        "SMG marines",
        ("sqai_dodgesmgfirst0", 2.0, 0, 10, 0.05, "Dodge when your aim lands, lowest (in 10)"),
        ("sqai_dodgesmgfirst1", 3.5, 0, 10, 0.05, "Dodge when your aim lands, highest (in 10)"),
        ("sqai_dodgesmgthen0", 0.25, 0, 10, 0.05, "Then every half second, lowest (in 10)"),
        ("sqai_dodgesmgthen1", 0.75, 0, 10, 0.05, "Then every half second, highest (in 10)"),
        ("sqai_dodgesmgrise0", 0.5, 0, 10, 0.05, "Plus per second of aim, lowest (in 10)"),
        ("sqai_dodgesmgrise1", 1.25, 0, 10, 0.05, "Plus per second of aim, highest (in 10)"),
        ("sqai_dodgesmgm0", 1.0, 0, 5, 0.05, "Dodge distance, shortest (m)"),
        ("sqai_dodgesmgm1", 1.75, 0, 5, 0.05, "Dodge distance, longest (m)"),
        ("sqai_dodgesmgt0", 0.2, 0, 2, 0.05, "Dodge takes, shortest (s)"),
        ("sqai_dodgesmgt1", 0.25, 0, 2, 0.05, "Dodge takes, longest (s)"),
    ]),
    ("Fighting from cover", [
        "Taking cover",
        ("sqai_coverrange", 16.0, 0, 40, 0.1, "Looks for cover within (m), 0 = off"),
        ("sqai_coverengaged", 3.0, 0, 20, 0.1, "Only if it saw you in the last (s)"),
        ("sqai_coverleash", 3.0, 0, 10, 0.1, "Stays within (m) of its cover"),
        ("sqai_coverforgethi0", 2.0, 0, 300, 0.1, "Leaves cover after losing you, high, min (s)"),
        ("sqai_coverforgethi1", 5.0, 0, 300, 0.1, "Leaves cover after losing you, high, max (s)"),
        ("sqai_coverforgetnm0", 5.0, 0, 300, 0.1, "Leaves cover after losing you, shortest (s)"),
        ("sqai_coverforgetnm1", 10.0, 0, 300, 0.1, "Leaves cover after losing you, longest (s)"),
        ("sqai_coverforgetlow0", 15.0, 0, 300, 0.1, "Leaves cover after losing you, shaken, min (s)"),
        ("sqai_coverforgetlow1", 20.0, 0, 300, 0.1, "Leaves cover after losing you, shaken, max (s)"),
        ("sqai_coverforgetbr0", 35.0, 0, 300, 0.1, "Leaves cover after losing you, broken, min (s)"),
        ("sqai_coverforgetbr1", 60.0, 0, 300, 0.1, "Leaves cover after losing you, broken, max (s)"),
        ("sqai_rtcover", True, "Hides round corners to flee or reload"),
        "Firing positions",
        ("sqai_fp", True, "Shoots from a spot when it can't reach you"),
        ("sqai_fpfar", 20.0, 0, 100, 0.1, "Can't reach = walk to you longer by over (m)"),
        ("sqai_fpafter", 3.0, 0, 30, 0.1, "After you stay put for (s)"),
        ("sqai_fpwalk", 20.0, 1, 60, 0.1, "Walks to a firing spot within (m)"),
        ("sqai_fpmaxt", 4.0, 0.5, 20, 0.1, "Firing spot within (s of running)"),
        ("sqai_fpstagger", 2.0, 0, 10, 0.1, "Next marine heads out after (s)"),
        ("sqai_fphide", True, "Prefers a walk there out of your view"),
        ("sqai_fpcover", 8.0, 0, 60, 0.1, "Leaves cover with no shot at you for (s)"),
        ("sqai_fphold", 10.0, 1, 60, 0.1, "Gives up after not seeing you for (s)"),
        ("sqai_fpgap0", 1.0, 0, 10, 0.1, "Bursts where you showed, every, shortest (s)"),
        ("sqai_fpgap1", 2.0, 0, 10, 0.1, "Bursts where you showed, every, longest (s)"),
        "Alone in cover",
        ("sqai_lone", True, "Stays hidden with no teammate near"),
        ("sqai_lonenear", 15.0, 1, 60, 0.1, "Alone: no teammate within (m)"),
        ("sqai_lonemax", 30.0, 5, 120, 0.1, "Stays hidden at most (s)"),
        ("sqai_lonebrave", 5.0, 1, 20, 0.1, "Comes out after you fight others for (s)"),
        ("sqai_lonehear", 40.0, 0, 100, 0.1, "Notices others fighting you within (m)"),
        "Under your fire",
        ("sqai_sup", True, "Your fire near it pins it down"),
        ("sqai_supr", 3.5, 0.5, 10, 0.1, "Counts bullets passing or landing within (m)"),
        ("sqai_supbuild", 1.5, 0, 10, 0.1, "Pinned after fire near it for (s)"),
        ("sqai_supquiet", 3.0, 0.5, 15, 0.1, "Stays pinned after the last bullet for (s)"),
        ("sqai_lof", True, "Won't step into your view while you fire"),
        ("sqai_lofquiet", 2.0, 0.5, 10, 0.1, "You count as firing for (s) after a shot"),
        ("sqai_lofrange", 40.0, 5, 100, 0.1, "Only when you are within (m)"),
        ("sqai_lofmax", 20.0, 5, 120, 0.1, "Waits out of your view at most (s)"),
        "Peeking out",
        ("sqai_peek0", 1.0, 0, 10, 0.1, "Peeks out after, shortest (s)"),
        ("sqai_peek1", 3.0, 0, 10, 0.1, "Peeks out after, longest (s)"),
        ("sqai_peekrange", 3.0, 0, 10, 0.1, "Steps out up to (m) to peek"),
        ("sqai_gunside", True, "Shoots from the gun side"),
        ("sqai_wallm", 3.0, 0, 10, 0.1, "No firing into a wall closer than (m)"),
        "Reloading",
        ("sqai_reloadcover", 10.0, 0, 40, 0.1, "Runs to cover to reload, within (m)"),
        ("sqai_tacreload", True, "Swaps part-used mags when quiet"),
        ("sqai_tacunseen", 5.0, 0, 60, 0.1, "Quiet: hasn't seen you for (s)"),
        ("sqai_tacquiet", 5.0, 0, 60, 0.1, "Quiet: hasn't fired for (s)"),
        ("sqai_tacshot", 8.0, 0, 60, 0.1, "Quiet: you haven't shot at it for (s)"),
        ("sqai_tacnear", 12.0, 0, 60, 0.1, "Quiet: you are farther than (m)"),
        ("sqai_tacfull", 7.5, 1, 10, 0.1, "Only if its mag is under (tenths full)"),
    ]),
    ("Searching for you", [
        "Splitting up",
        ("sqai_search", True, "Splits up and searches for you"),
        ("sqai_srchgroup", 40.0, 10, 100, 0.1, "Searches with teammates within (m)"),
        ("sqai_srchguard", 3.5, 0, 10, 0.1, "Guards your last spot (in 10)"),
        ("sqai_srchreach", 40.0, 10, 100, 0.1, "Checks rooms within (m of walking)"),
        ("sqai_srchlook", 2.0, 0, 10, 0.1, "Looks round each room for (s)"),
        ("sqai_srchbust", True, "Uses door busters while searching"),
        ("sqai_srchgas", 7.0, 0, 10, 0.1, "Gasses a dead-end room first (in 10)"),
        ("sqai_srchgascamp", 3.0, 0, 10, 0.1, "Added if you camped or headed there (in 10)"),
        ("sqai_srchgassm", 3.0, 0, 10, 0.1, "Gasses a small room to block it (in 10)"),
        ("sqai_srchgassmm", 20.0, 4, 20, 0.1, "Small room: at most this wide (m)"),
        "How long",
        ("sqai_srchhi0", 70.0, 5, 300, 0.1, "Searches, high morale, shortest (s)"),
        ("sqai_srchhi1", 90.0, 5, 300, 0.1, "Searches, high morale, longest (s)"),
        ("sqai_srch0", 45.0, 5, 300, 0.1, "Searches, normal morale, shortest (s)"),
        ("sqai_srch1", 60.0, 5, 300, 0.1, "Searches, normal morale, longest (s)"),
        ("sqai_srchlow0", 35.0, 5, 300, 0.1, "Searches, shaken, shortest (s)"),
        ("sqai_srchlow1", 45.0, 5, 300, 0.1, "Searches, shaken, longest (s)"),
        ("sqai_srchstay", 5.0, 0, 10, 0.1, "After a search, stay put (in 10)"),
        "Bodies and teammates",
        ("sqai_srchbody", 20.0, 0, 60, 0.1, "Finds a teammate's body within (m)"),
        ("sqai_srchrecruit_on", True, "Searchers bring idle teammates along"),
        ("sqai_srchrecruit", 15.0, 0, 60, 0.1, "Brings teammates it sees within (m)"),
        ("sqai_srchsleep", False, "Also wakes sleeping teammates to search"),
        "Your blood",
        ("sqai_bloodtrail", True, "Follows your fresh blood on the floor"),
        ("sqai_bloodfresh", 60.0, 10, 300, 0.1, "Follows blood newer than (s)"),
        ("sqai_bloodsee", 10.0, 2, 30, 0.1, "Sees blood on the floor within (m)"),
    ]),
    ("Teamwork", [
        "Telling teammates where you are",
        ("sqai_tellrange", 30.0, 0, 100, 0.1, "Tells teammates where you are, within (m)"),
        ("sqai_tellhops", 2, 0, 10, 1, "Passed on, steps (0 = off)"),
        ("sqai_tellmax", 4, 0, 20, 1, "Teammates told per shout, most"),
        ("sqai_tellcd", 1.0, 0, 10, 0.1, "Shouts again after (s)"),
        "Covering fire",
        ("sqai_cfrange", 20.0, 0, 100, 0.1, "Covering fire for a teammate, within (m)"),
        ("sqai_cfgap0", 0.5, 0, 10, 0.1, "Covering fire, bursts every, shortest (s)"),
        ("sqai_cfgap1", 1.5, 0, 10, 0.1, "Covering fire, bursts every, longest (s)"),
        "Helping downed teammates",
        ("sqai_helprange", 15.0, 0, 100, 0.1, "Helps a downed teammate up, within (m)"),
        ("sqai_helpchance", 8.0, 0, 10, 0.1, "Helps a downed teammate, chance (in 10)"),
        ("sqai_helpwait", 0.5, 0, 5, 0.1, "Waits beside it before treating (s)"),
        ("sqai_helpdose", 1.4, 0.1, 10, 0.1, "Second Flesh on the teammate, per wound (s)"),
        ("sqai_helpstim", True, "Gives the downed teammate a stim"),
        ("sqai_helpgiveup", 3.0, 0.5, 20, 0.1, "Gives up after not getting closer for (s)"),
        ("sqai_rthelp", True, "Walks a real route to a downed teammate"),
        "Flanking",
        ("sqai_flankrange", 20.0, 0, 100, 0.1, "Flanks with a teammate within (m)"),
        ("sqai_flankchance", 4.0, 0, 10, 0.1, "Flanks, chance per try (in 10)"),
        ("sqai_flankwait", 5.0, 1, 120, 0.1, "Tries to flank again after (s)"),
        ("sqai_flankwalk", 20.0, 2, 60, 0.1, "Flanking walk, longest (m)"),
        ("sqai_flankangle", 60.0, 20, 180, 0.1, "Flanking angle from its teammate (degrees)"),
        ("sqai_flanklast", 15.0, 0, 60, 0.1, "Flanks your last known spot for (s)"),
        ("sqai_flankshoot", 5.0, 0, 10, 0.1, "Shoots during a flank run, chance (in 10)"),
        ("sqai_flankpincer", True, "Two marines flank you from both sides"),
        ("sqai_rtflank", True, "Flanks round corners and through doors"),
        ("sqai_rtflankwalk", 35.0, 5, 80, 0.1, "Flanking route walk, longest (m)"),
        "Positions and friendly fire",
        ("sqai_sidestep", True, "Steps aside when a teammate blocks its shot"),
        ("sqai_sidecorpse", True, "Steps aside when a big corpse blocks its shot"),
        ("sqai_barrel", True, "Shoots a barrel you stand near"),
        ("sqai_barrelr", 7.0, 0, 14, 0.1, "Counts you as near a barrel within (m)"),
        ("sqai_leash", 4.0, 0, 20, 0.1, "Keeps its spot while it sees you, within (m)"),
        ("sqai_teamgl", 4.0, 0, 20, 0.1, "No grenade/rocket near a teammate (m)"),
        ("sqai_teamfrag", 10.0, 0, 20, 0.1, "No thrown frag this close to a teammate (m)"),
    ]),
    ("Wounded marines", [
        ("sqai_wounded", True, "Wounded marines flee, stim and heal"),
        ("sqai_wndcool", 3.0, 0, 30, 0.1, "Rolls again on a hit after (s)"),
        ("sqai_wndfar", 20.0, 0, 50, 0.1, "You count as far away past (m)"),
        "You far away",
        ("sqai_wndfarhp", 5.0, 0, 10, 0.1, "Counts as hurt below (tenths of health)"),
        ("sqai_wndflee", 3.0, 0, 10, 0.1, "Chance to flee (in 10)"),
        ("sqai_wndbraven", 2, 1, 10, 1, "No flee roll with this many teammates close"),
        ("sqai_wndbraver", 10.0, 0, 50, 0.1, "Teammates count as close within (m)"),
        ("sqai_wndhidden", 1.0, 0, 10, 0.1, "Escaped once out of your sight for (s)"),
        ("sqai_wndrun", 20.0, 0, 60, 0.1, "Gives up running away after (s)"),
        ("sqai_wndcorner", 2.0, 0, 10, 0.1, "Cornered after no headway for (s)"),
        ("sqai_wndshoot", 3.0, 0, 10, 0.1, "Chance to fire back while fleeing (in 10)"),
        ("sqai_wndaway0", 15.0, 0, 40, 0.1, "Then backs off a further, shortest (m)"),
        ("sqai_wndaway1", 25.0, 0, 40, 0.1, "Then backs off a further, longest (m)"),
        "You close",
        ("sqai_wndnearhp", 6.0, 0, 10, 0.1, "Counts as hurt below (tenths of health)"),
        ("sqai_wndstim", 3.0, 0, 10, 0.1, "Chance to stim at once (in 10)"),
        "Teammates killed close by",
        ("sqai_panic", 3.0, 0, 10, 0.1, "Chance to flee after 2 quick kills (in 10)"),
        ("sqai_panicstep", 1.0, 0, 10, 0.1, "Chance added per further kill (in 10)"),
        ("sqai_panicwin", 2.0, 0.5, 10, 0.1, "Kills count as quick within (s)"),
        ("sqai_panicr", 16.0, 0, 50, 0.1, "Sees the kill within (m)"),
        ("sqai_wndfleet0", 2.5, 0, 10, 0.1, "Panic: seen this long = fights, shortest (s)"),
        ("sqai_wndfleet1", 3.5, 0, 10, 0.1, "Panic: seen this long = fights, longest (s)"),
        "Doors",
        ("sqai_doorshut", True, "Shut doors behind them when running away"),
        "Fearless marines",
        ("sqai_wndfearstim", 5.0, 0, 10, 0.1, "Stims at once, checked first (in 10)"),
        "Shot while firing",
        ("sqai_wild", 3.0, 0, 10, 0.1, "Chance to keep firing wildly (in 10)"),
        ("sqai_wild0", 0.4, 0.1, 3, 0.1, "Fires wildly for, shortest (s)"),
        ("sqai_wild1", 0.8, 0.1, 3, 0.1, "Fires wildly for, longest (s)"),
        ("sqai_wildarc", 40.0, 0, 120, 0.1, "Gun swings up to (degrees)"),
        "Healing",
        ("sqai_wndwait", 5.0, 0, 120, 0.1, "Heals after losing you if he didn't run (s)"),
        ("sqai_quiethp", 5.0, 0, 10, 0.1, "Closed wounds: heals below (tenths of health)"),
        ("sqai_quietfar", 12.0, 0, 60, 0.1, "Backs off out of sight first within (m)"),
        ("sqai_healhear", 13.0, 0, 60, 0.1, "Moves away on hearing you within (m)"),
        ("sqai_healdeath", 10.0, 0, 60, 0.1, "Moves away on seeing a teammate die in (m)"),
        ("sqai_stims", 2, 0, 10, 1, "Stims carried"),
        ("sqai_stimheal", 8.0, 0, 50, 1, "Stim heals per second"),
        ("sqai_stimtime", 20.0, 0, 120, 0.1, "Stim heals for (s)"),
        ("sqai_stimnopain", 120.0, 0, 600, 0.1, "Stim: no pain flinch for (s)"),
        "Last stand berserk",
        ("sqai_zerkhp", 5.0, 0, 10, 0.1, "Bleeding and below this much health (tenths)"),
        ("sqai_zerkrange", 25.0, 0, 100, 0.1, "You within (m)"),
        ("sqai_zerkroll", 10.0, 0.5, 60, 0.1, "Rolls every (s)"),
        ("sqai_zerkchance", 0.7, 0, 10, 0.1, "Chance (in 10)"),
        ("sqai_zerkchance2", 2.0, 0, 10, 0.1, "Vulcanette and rocket marines: chance (in 10)"),
        ("sqai_zerktime0", 20.0, 1, 120, 0.1, "Drops dead after, shortest (s)"),
        ("sqai_zerktime1", 30.0, 1, 120, 0.1, "Drops dead after, longest (s)"),
        ("sqai_zerkpunch", 3.0, 1, 10, 0.1, "Punch strength (x a normal punch)"),
    ]),
    ("Morale", [
        "Shared by all marines (allies have their own)",
        ("sqai_mrshow", False, "Show the marine morale counter"),
        ("sqai_mrstart", 6.0, 0, 10, 0.1, "Morale at the start of each map (0-10)"),
        ("sqai_mrhighdrop", 0.1, 0, 1, 0.05, "High morale drops by (points)"),
        ("sqai_mrhighdropt", 60, 1, 300, 5, "High morale drops every (s)"),
        ("sqai_mrlowrise", 0.1, 0, 1, 0.05, "Shaken/broken morale rises by (points)"),
        ("sqai_mrlowriset", 30, 1, 300, 5, "Shaken/broken morale rises every (s)"),
        ("sqai_mrcalm", 15.0, 0, 120, 0.1, "Allies settle back after a quiet spell of (s)"),
        ("sqai_mrdrift", 0.02, 0, 1, 0.01, "Allies settle back per second (points)"),
        "Losses (scaled to how many marines are left)",
        ("sqai_mrkill", 1.5, 0, 10, 0.05, "A tenth of them killed in view (points)"),
        ("sqai_mrkillu", 0.75, 0, 10, 0.05, "A tenth of them killed out of view (points)"),
        ("sqai_mrkillpct", 25, 0, 100, 5, "Map kill count step (percent)"),
        ("sqai_mrkillpen", 0.5, 0, 5, 0.05, "Lost for good per kill count step (points)"),
        ("sqai_mrseen", 30.0, 0, 100, 0.1, "Teammates see a death within (m)"),
        ("sqai_mrdown", 0.75, 0, 10, 0.05, "A tenth of them knocked down (points)"),
        ("sqai_mrpknock", 5.0, 0, 10, 0.05, "Gained when you get knocked down (points)"),
        ("sqai_mrpdead", 7.0, 0, 10, 0.05, "Gained when you die (points)"),
        "Close calls and hits on you",
        ("sqai_mrnear", 0.01, 0, 1, 0.01, "Close call (points)"),
        ("sqai_mrnearr", 1.0, 0, 5, 0.05, "Bullet counts as a close call within (m)"),
        ("sqai_mrphit", 1.0, 0, 5, 0.05, "Gained per hit that wounds you (points)"),
        ("sqai_mrphitarmor", 0.5, 0, 5, 0.05, "Gained per hit that doesn't wound you (points)"),
        ("sqai_mrphitcool", 2.5, 0, 30, 0.1, "Hits on you count once every (s)"),
        ("sqai_mrallypdown", 2.0, 0, 10, 0.05, "Allies lose when you go down or die (points)"),
        ("sqai_mrallyhit", 0.05, 0, 1, 0.01, "Allies gain per hit on a monster (points)"),
        ("sqai_mrminor", 0.1, 0, 2, 0.05, "Close calls: most per second (points)"),
    ]),
    ("Morale tactics", [
        "Normal morale always uses the usual settings",
        ("sqai_mrfx", True, "Morale changes how marines fight"),
        "Attacking: high / shaken / broken",
        ("sqai_mrrush0", 7.0, 0, 10, 0.1, "Rush after a hit on you, high (in 10)"),
        ("sqai_mrrush2", 2.0, 0, 10, 0.1, "Rush after a hit on you, shaken (in 10)"),
        ("sqai_mrrush3", 0.0, 0, 10, 0.1, "Rush after a hit on you, broken (in 10)"),
        ("sqai_mrpinrush0", 7.0, 0, 10, 0.1, "Rush on hearing your pin, high (in 10)"),
        ("sqai_mrpinrush2", 4.0, 0, 10, 0.1, "Rush on hearing your pin, shaken (in 10)"),
        ("sqai_mrpinrush3", 3.0, 0, 10, 0.1, "Rush on hearing your pin, broken (in 10)"),
        ("sqai_mrflank0", 6.0, 0, 10, 0.1, "Flank, high (in 10)"),
        ("sqai_mrflank2", 2.0, 0, 10, 0.1, "Flank, shaken (in 10)"),
        ("sqai_mrflank3", 0.0, 0, 10, 0.1, "Flank, broken (in 10)"),
        ("sqai_mrhose0", 2.0, 0, 10, 0.1, "Stand and fire nonstop, high (in 10)"),
        ("sqai_mrhose2", 0.0, 0, 10, 0.1, "Stand and fire nonstop, shaken (in 10)"),
        ("sqai_mrhose3", 0.0, 0, 10, 0.1, "Stand and fire nonstop, broken (in 10)"),
        ("sqai_mrdbust0", 2.0, 0, 10, 0.1, "Door roll buster weight, high"),
        ("sqai_mrdbustmax", 3.0, 0, 10, 0.1, "Door roll buster weight, morale at 10"),
        ("sqai_mrdbust2", 0.5, 0, 10, 0.1, "Door roll buster weight, shaken"),
        ("sqai_mrdbust3", 0.0, 0, 10, 0.1, "Door roll buster weight, broken"),
        ("sqai_mrdgas0", 1.0, 0, 10, 0.1, "Door roll tear gas weight, high"),
        ("sqai_mrdgasmax", 1.0, 0, 10, 0.1, "Door roll tear gas weight, morale at 10"),
        ("sqai_mrdgas2", 2.0, 0, 10, 0.1, "Door roll tear gas weight, shaken"),
        ("sqai_mrdgas3", 2.0, 0, 10, 0.1, "Door roll tear gas weight, broken"),
        ("sqai_mrexec", True, "Shaken/broken: no sprint at you when down"),
        ("sqai_mrfpcover0", 5.0, 0, 60, 0.1, "Leaves cover for a firing spot, high (s)"),
        "Defensive: shaken / broken",
        ("sqai_mrcover2", 20.0, 0, 40, 0.1, "Looks for cover within, shaken (m)"),
        ("sqai_mrcover3", 25.0, 0, 40, 0.1, "Looks for cover within, broken (m)"),
        ("sqai_mrpeek2", 2.0, 0.5, 5, 0.1, "Peek lasts at most, shaken (s)"),
        ("sqai_mrpeek3", 1.5, 0.5, 5, 0.1, "Peek lasts at most, broken (s)"),
        ("sqai_mrpeekswap", True, "Peeks from another spot each time"),
        ("sqai_mrcf2", 30.0, 0, 100, 0.1, "Covering fire within, shaken (m)"),
        ("sqai_mrcf3", 30.0, 0, 100, 0.1, "Covering fire within, broken (m)"),
        ("sqai_mrcfn2", 2, 1, 2, 1, "Marines covering a teammate, shaken"),
        ("sqai_mrcfn3", 2, 1, 2, 1, "Marines covering a teammate, broken"),
        ("sqai_mrhold2", 2.0, 1, 5, 0.1, "Waits in ambush on hearing you, shaken (x)"),
        ("sqai_mrhold3", 3.0, 1, 5, 0.1, "Waits in ambush on hearing you, broken (x)"),
        ("sqai_mrcamp2", 5.0, 0, 10, 0.1, "Frag at your spot, shaken (in 10)"),
        ("sqai_mrcamp3", 6.5, 0, 10, 0.1, "Frag at your spot, broken (in 10)"),
        ("sqai_mrcampt2", 3.0, 0, 60, 0.1, "Frag after you stay put, shaken, shortest (s)"),
        ("sqai_mrcamptx2", 5.0, 0, 60, 0.1, "Frag after you stay put, shaken, longest (s)"),
        ("sqai_mrcampt3", 3.0, 0, 60, 0.1, "Frag after you stay put, broken, shortest (s)"),
        ("sqai_mrcamptx3", 5.0, 0, 60, 0.1, "Frag after you stay put, broken, longest (s)"),
        ("sqai_mrdodge2", 1.5, 1, 3, 0.05, "Dodges your aim, shaken (x)"),
        ("sqai_mrdodge3", 2.0, 1, 3, 0.05, "Dodges your aim, broken (x)"),
        ("sqai_mrrl2", 15.0, 0, 40, 0.1, "Runs to cover to reload within, shaken (m)"),
        ("sqai_mrrl3", 15.0, 0, 40, 0.1, "Runs to cover to reload within, broken (m)"),
        ("sqai_mrfpcover2", 14.0, 0, 60, 0.1, "Leaves cover for a firing spot, shaken (s)"),
        ("sqai_mrfpcover3", 0.0, 0, 60, 0.1, "Leaves cover for a firing spot, broken (s)"),
        ("sqai_mrfpburst", True, "Shaken/broken: bursts at where you showed"),
        ("sqai_mrfphide", True, "Shaken/broken: firing spot only if hidden way"),
        "Fall back and regroup: shaken / broken",
        ("sqai_mrfb", True, "Falls back to cover facing you"),
        ("sqai_mrfb2", 6.0, 0, 10, 0.1, "Falls back, shaken (in 10)"),
        ("sqai_mrfb3", 9.0, 0, 10, 0.1, "Falls back, broken (in 10)"),
        ("sqai_mrfbnear", 10.0, 0, 40, 0.1, "When you get within (m)"),
        ("sqai_mrfbkill", 8.0, 0, 40, 0.1, "Or a teammate dies within (m)"),
        ("sqai_mrfbrange", 15.0, 2, 40, 0.1, "Looks for cover within (m)"),
        ("sqai_mrfbfar", 3.0, 0, 20, 0.1, "Cover at least this much farther (m)"),
        ("sqai_mrfbteam", 10.0, 0, 40, 0.1, "Prefers cover within this of a teammate (m)"),
        ("sqai_mrfbwalk", 25.0, 0, 60, 0.1, "Cover round corners within (m of walking)"),
        ("sqai_mrfbspeed", 1.0, 0.5, 1.7, 0.1, "Walking speed (x normal)"),
        ("sqai_mrfbcool", 6.0, 0, 60, 0.1, "Waits before falling back again (s)"),
        ("sqai_mrrg", True, "Lone marines regroup"),
        ("sqai_mryell", 1.5, 0, 10, 0.1, "Yells while you see it, per second (in 10)"),
        ("sqai_mrrgnear", 10.0, 2, 40, 0.1, "Lone = no teammate within (m)"),
        ("sqai_mrrgfar", 40.0, 5, 100, 0.1, "Walks to a teammate within (m of walking)"),
        ("sqai_mrrgseen", 10.0, 0, 60, 0.1, "Knows teammates it saw within (s)"),
        ("sqai_mrrgshout", 20.0, 0, 60, 0.1, "Shouting range, through walls (m)"),
        ("sqai_mrrgsteps", 2, 0, 4, 1, "Passed on by teammates, steps"),
        "Wounds and fear",
        ("sqai_mrhelp0", 10.0, 0, 10, 0.1, "Helps a downed teammate, high (in 10)"),
        ("sqai_mrhelp2", 5.0, 0, 10, 0.1, "Helps a downed teammate, shaken (in 10)"),
        ("sqai_mrhelp3", 3.0, 0, 10, 0.1, "Helps a downed teammate, broken (in 10)"),
        ("sqai_mrstim0", 5.0, 0, 10, 0.1, "Wounded: stims at once, high (in 10)"),
        ("sqai_mrpanic0", 1.5, 0, 10, 0.1, "Panic after 2 quick kills, high (in 10)"),
        ("sqai_mrpanic2", 5.0, 0, 10, 0.1, "Panic after 2 quick kills, shaken (in 10)"),
        ("sqai_mrpanic3", 8.0, 0, 10, 0.1, "Panic after 2 quick kills, broken (in 10)"),
        ("sqai_mrpstep0", 0.5, 0, 10, 0.1, "Panic per further kill, high (in 10)"),
        ("sqai_mrpstep2", 1.5, 0, 10, 0.1, "Panic per further kill, shaken (in 10)"),
        ("sqai_mrpstep3", 2.0, 0, 10, 0.1, "Panic per further kill, broken (in 10)"),
        ("sqai_mrzerk3", 2.0, 0, 10, 0.1, "Last stand berserk, broken (in 10)"),
        ("sqai_mrzerkv3", 4.0, 0, 10, 0.1, "Berserk, Vulcanette/rocket, broken (in 10)"),
        "Tripwires",
        ("sqai_mrtripadd2", 2.0, 0, 10, 0.1, "Tripwire chance added, shaken (in 10)"),
        ("sqai_mrtripadd3", 4.0, 0, 10, 0.1, "Tripwire chance added, broken (in 10)"),
    ]),
    ("Grenades", [
        "Carrying grenades",
        ("sqai_campfragchance", 10.0, 0, 10, 0.1, "Chance a marine carries frags (in 10)"),
        ("sqai_campfrags0", 2, 0, 5, 1, "Frags carried, fewest"),
        ("sqai_campfrags1", 2, 0, 5, 1, "Frags carried, most"),
        ("sqai_fragdropn1", 0.7, 0, 10, 0.1, "Drops one frag on death (in 10)"),
        ("sqai_fragdropn2", 0.4, 0, 10, 0.1, "Drops two frags on death (in 10)"),
        ("sqai_smokecarry", 2.0, 0, 10, 0.1, "Carries 1 smoke grenade instead (in 10)"),
        ("sqai_smokecarrysmg", 6.0, 0, 10, 0.1, "SMG marine carries smoke instead (in 10)"),
        ("sqai_smokedropn", 1.0, 0, 10, 0.1, "Smoke carrier drops it on death (in 10)"),
        ("sqai_smgsmokedropn1", 1.0, 0, 10, 0.1, "SMG carrier drops one on death (in 10)"),
        ("sqai_smgsmokedropn2", 0.0, 0, 10, 0.1, "SMG carrier drops two on death (in 10)"),
        ("sqai_smokegroup", 3, 0, 10, 1, "Group this big always has smoke (0 off)"),
        ("sqai_smokegroupr", 15.0, 5, 40, 0.1, "Group: each within (m) of another"),
        ("sqai_gasmarines", True, "Marines carry tear gas"),
        ("sqai_gascarry", 2.0, 0, 10, 0.1, "Carries 1 tear gas grenade instead (in 10)"),
        ("sqai_gascarrysg", 6.0, 0, 10, 0.1, "Shotgun marine carries tear gas (in 10)"),
        ("sqai_gascarrysmg", 2.0, 0, 10, 0.1, "SMG marine carries tear gas (in 10)"),
        ("sqai_gasdropn", 1.0, 0, 10, 0.1, "Tear gas carrier drops it on death (in 10)"),
        "Using smoke",
        ("sqai_smokeuse", True, "Marines throw their smoke grenades"),
        ("sqai_smokeflee", 7.0, 0, 10, 0.1, "Smoke while fleeing (in 10)"),
        ("sqai_smokecover", 6.0, 0, 10, 0.1, "Smoke for a fleeing teammate (in 10)"),
        ("sqai_smokerush", 5.0, 0, 10, 0.1, "Smoke before a rush (in 10)"),
        ("sqai_smokemin", 6.0, 0, 30, 0.1, "No smoke closer to you than (m)"),
        "Smoke hiding you",
        ("sqai_smokewalk0", 5.0, 0, 10, 0.1, "High morale walks through smoke (in 10)"),
        ("sqai_smokewalk1", 2.5, 0, 10, 0.1, "Normal morale walks through smoke (in 10)"),
        ("sqai_smokewalkm", 15.0, 1, 100, 0.1, "Walks into smoke this close to the can (m)"),
        ("sqai_smokeboom", 6.0, 0, 10, 0.1, "Shaken/broken: explosives into smoke (in 10)"),
        ("sqai_smokeshot", 1.0, 0, 10, 0.1, "Shots at your last spot in smoke (in 10/s)"),
        ("sqai_smokeshothear", 3.5, 0, 10, 0.1, "Same when it just heard you (in 10/s)"),
        ("sqai_smokehunt", True, "Wounded you: everyone walks through smoke"),
        "Flushing you out",
        ("sqai_camprad", 6.0, 0, 20, 0.1, "Camping means staying within (m)"),
        ("sqai_campouter", 12.0, 0, 40, 0.1, "Spot you left: outer circle (m)"),
        ("sqai_camplinger", 30.0, 0, 120, 0.1, "Spot you left stays remembered for (s)"),
        ("sqai_campknow0", 4.0, 0, 60, 0.1, "Once it knows you camp there, shortest (s)"),
        ("sqai_campknow1", 8.0, 0, 60, 0.1, "Once it knows you camp there, longest (s)"),
        ("sqai_camproll", 3.0, 0.5, 20, 0.1, "Rolls to throw every (s)"),
        ("sqai_campchance", 3.3, 0, 10, 0.1, "Chance to throw (in 10)"),
        ("sqai_campmin", 8.0, 0, 50, 0.1, "Throws from at least (m)"),
        ("sqai_campmax", 30.0, 0, 50, 0.1, "Throws from at most (m)"),
        ("sqai_gasmin", 10.0, 0, 50, 0.1, "Tear gas: throws from at least (m)"),
        ("sqai_gasmax", 30.0, 0, 50, 0.1, "Tear gas: throws from at most (m)"),
        "Blur sphere",
        ("sqai_blurnade", 2.5, 0, 10, 0.1, "Throw at its guess of blurred you (in 10)"),
        ("sqai_blurroll", 3.0, 0.5, 20, 0.1, "Rolls to throw every (s)"),
        ("sqai_blurfresh", 5.0, 0, 30, 0.1, "Guess counts for (s)"),
        "Bank throws",
        ("sqai_fragbank", True, "Banks frags off walls round corners"),
        ("sqai_bankreach", 3.0, 0.5, 6, 0.1, "Bank throw must stop within (m) of you"),
        "Tripwires",
        ("sqai_tripwire", True, "Sets tripwires in narrow spots"),
        ("sqai_tripset", 4.0, 0, 10, 0.1, "Chance per narrow spot (in 10)"),
        ("sqai_tripmax", 6, 0, 20, 1, "Most marine tripwires at once"),
        ("sqai_tripdoorr", 20.0, 0, 40, 0.1, "Runs to a door to wire it, within (m)"),
        ("sqai_tripsee", 10.0, 0, 30, 0.1, "Sees a tripwire within (m)"),
        ("sqai_tripmiss", 3.5, 0, 10, 0.1, "Misses a tripwire coming into view (in 10)"),
        ("sqai_tripclear", 6.0, 0, 20, 0.1, "Keeps clear of a known tripwire frag (m)"),
        ("sqai_tripmonsters", True, "Other monsters notice marine tripwires"),
        ("sqai_tripmissmon", 1.0, 0, 10, 0.1, "Other monsters miss a wire or buster (in 10)"),
        "Kamikaze",
        ("sqai_kamihealth", 2.5, 0, 10, 0.1, "Below this much health (tenths)"),
        ("sqai_kamirange", 12.0, 0, 40, 0.1, "You within (m)"),
        ("sqai_kamiroll", 4.0, 0.5, 20, 0.1, "Rolls every (s)"),
        ("sqai_kamichance", 1.5, 0, 10, 0.1, "Chance (in 10)"),
        "Your grenades",
        ("sqai_pinhear", 16.0, 0, 50, 0.1, "Hears you pull a pin within (m)"),
        ("sqai_pinrush", 8.0, 0, 50, 0.1, "May rush you within (m), else runs away"),
        ("sqai_pinrushchance", 5.0, 0, 10, 0.1, "Chance it rushes you (in 10)"),
        ("sqai_pinrushtime", 5.0, 0, 30, 0.1, "That rush lasts up to (s)"),
        ("sqai_pinfleespeed", 1.7, 0.5, 3, 0.1, "Runs away at (times walking speed)"),
        ("sqai_nadecover", True, "Stays in cover the blast can't reach"),
        "Throwing your frag back",
        ("sqai_throwbackr", 10.0, 0, 30, 0.1, "Throws your frag back within (m)"),
        ("sqai_throwbackreact0", 0.25, 0, 2, 0.05, "Throw-back reaction, shortest (s)"),
        ("sqai_throwbackreact1", 0.4, 0, 2, 0.05, "Throw-back reaction, longest (s)"),
        ("sqai_fuzeguess0", 0.75, 0, 3, 0.05, "Fuze guess, lowest (1 = guesses right)"),
        ("sqai_fuzeguess1", 1.6, 0, 3, 0.05, "Fuze guess, highest (1 = guesses right)"),
        "Kicking your frag away",
        ("sqai_nadekick", 2.5, 0, 10, 0.1, "Kicks your frag away instead (in 10)"),
        ("sqai_nadekickd0", 20.0, 0, 60, 0.1, "Clean kick sends it, shortest (m)"),
        ("sqai_nadekickd1", 35.0, 0, 60, 0.1, "Clean kick sends it, longest (m)"),
        ("sqai_nadekickspread", 25.0, 0, 90, 0.1, "Clean kick goes off line by up to (degrees)"),
        ("sqai_nadecurve", 10.0, 0, 10, 0.1, "Kicked frag curls (in 10, 2x on a scuff)"),
        ("sqai_nadecurvem", 4.0, 0, 10, 0.1, "Curl bends it sideways up to (m)"),
        ("sqai_nadehitspeed", 5.0, 0, 30, 0.1, "Kicked frag hurts you above (m/s)"),
        ("sqai_nadekickscuff", 2.5, 0, 10, 0.1, "Kick scuffs it off to the side (in 10)"),
        ("sqai_nadekickwhiff", 1.0, 0, 10, 0.1, "Kick misses it completely (in 10)"),
        "Thunder Buster blasts",
        ("sqai_zapavoid", True, "Keeps out of Thunder Buster blast zaps"),
        ("sqai_zapavoid0", 2.0, 0, 10, 0.1, "Keeps out of it for, shortest (s)"),
        ("sqai_zapavoid1", 4.0, 0, 10, 0.1, "Keeps out of it for, longest (s)"),
        "Burning things",
        ("sqai_fireavoid", True, "Keeps out of harmful lingering fire"),
    ]),
    ("DERPs and HERPs", [
        "Kicking your DERP",
        ("sqai_kickr", 1.5, 0, 5, 0.1, "Kicks your DERP within (m), 0 = off"),
        ("sqai_kickkill", 5.0, 0, 10, 0.1, "Chance a lone kick wrecks it (in 10)"),
        ("sqai_kickpass", 5.0, 0, 10, 0.1, "Chance to pass it to a teammate (in 10)"),
        ("sqai_passr", 10.0, 0, 30, 0.1, "Passes to teammates within (m)"),
        ("sqai_kickdist0", 6.0, 0, 30, 0.1, "Kick distance, shortest (m)"),
        ("sqai_kickdist1", 10.0, 0, 30, 0.1, "Kick distance, longest (m)"),
        "A teammate under DERP fire",
        ("sqai_derprush", 12.0, 0, 40, 0.1, "Rushes a DERP firing at a teammate (m)"),
        ("sqai_derpgroup", 10.0, 0, 40, 0.1, "Sends marines near that teammate first (m)"),
        ("sqai_derprushtime", 10.0, 0, 60, 0.1, "Gives up that run after (s)"),
        "Shooting DERPs",
        ("sqai_dshoot", 20.0, 0, 50, 0.1, "Shoots your DERP within (m)"),
        ("sqai_xfcover", 10.0, 0, 10, 0.1, "Runs for cover from you and a DERP (in 10)"),
        ("sqai_xfsecs", 2.0, 0.5, 5, 0.1, "Only to cover it reaches within (s)"),
        "HERPs",
        ("sqai_herp", True, "Hides from and blows up your HERP"),
        ("sqai_herpsee", 40.0, 0, 100, 0.1, "Spots your HERP within (m)"),
        ("sqai_herpretry0", 3.0, 0, 20, 0.1, "Next explosive at it after, shortest (s)"),
        ("sqai_herpretry1", 5.0, 0, 20, 0.1, "Next explosive at it after, longest (s)"),
        ("sqai_herpfrag", 8.0, 0, 20, 0.1, "No frag at it this close to a teammate (m)"),
        ("sqai_herpunhit", 3.25, 0, 20, 0.05, "Stops hiding when not hit for (s)"),
        ("sqai_herpgiveup", 5.0, 0, 30, 0.1, "Stops hiding after (s) anyway"),
    ]),
    ("Jumping, ladders, falls and teleporters", [
        "Walking first",
        ("sqai_rtledge", True, "Walks round instead of ladders and jumps"),
        ("sqai_rtledgemax", 5.0, 0, 100, 0.1, "Walks round if at most this much longer (m)"),
        ("sqai_rtjump", True, "Mixes ladders and jumps into its routes"),
        ("sqai_rttele", True, "Marines take teleporters to get somewhere"),
        "Gap jumps",
        ("sqai_gap", 5.0, 0, 10, 0.1, "Widest gap it jumps (m), 0 = never"),
        ("sqai_gaplight", 6.0, 0, 10, 0.1, "SMG + Chainsaw marines (m)"),
        ("sqai_gapheavy", 3.5, 0, 10, 0.1, "Vulcanette, Rocket + BFG marines (m)"),
        ("sqai_gapcd0", 5.0, 0, 30, 0.1, "Waits between jumps, shortest (s)"),
        ("sqai_gapcd1", 8.0, 0, 30, 0.1, "Waits between jumps, longest (s)"),
        "Ladders",
        ("sqai_ladmin", 1.5, 0, 16, 0.1, "Climbs to teammates at least (m) up"),
        ("sqai_ladheight", 16.0, 0, 40, 0.1, "Highest platform (m), 0 = never"),
        ("sqai_ladrange", 40.0, 0, 100, 0.1, "Platforms within (m)"),
        ("sqai_crowdspace", 3.0, 1.0, 20.0, 0.1, "Space per marine on a platform (m2)"),
        ("sqai_crowdcool", 10.0, 2.0, 30.0, 0.1, "Forgets a full or busy landing for (s)"),
        ("sqai_ladcool", 60.0, 0, 300, 0.1, "Waits before putting up another ladder (s)"),
        "Falls",
        ("sqai_falldmg", 1.0, 0, 3, 0.1, "Fall damage (1 = same as yours)"),
        ("sqai_jumpmax", 5.0, 0, 16, 0.1, "Highest drop it jumps down (m)"),
        ("sqai_sawjumpmax", 12.0, 0, 16, 0.1, "Chainsaw marine highest drop (m)"),
        ("sqai_fumble", 3.3, 0, 10, 0.1, "Hard landing knocks its gun away (in 10)"),
        ("sqai_fumbletime", 1.6, 0, 10, 0.1, "Picks it back up after (s)"),
    ]),
    "Marine kit",
    # per marine type, set once at spawn (SquadRushHandler.SquadStats in quickreact.zs); defaults = the class defaults
    # (flinch = painchance/25.6; armour = each class's givearmour; fearless = +nofear)
    ("Health, armour, fear", ["All marines", ("sqai_saves", 1, 0, 20, 1, "Death saves per marine (HD: no limit)")] + [r for k, name, hp, fl, bat, fear in (
        # battle = givearmour's 2nd number x10: build.py OPERATOR patch (BFG 1., others 0.12), shotgunmarine.zs,
        # chainsaw.zs, vulcmarine.zs (0.12); flinch given as the class painchance
        ("zm66", "Rifle (ZM66) marine", (100, 130), 120, 1.2, 0.7), ("smg", "SMG marine", (100, 130), 120, 1.2, 0.7),
        ("sg", "Shotgun marine", (100, 130), 100, 1.2, 0.7), ("rocket", "Rocket marine", (130, 160), 120, 1.2, 0.7),
        ("thunder", "Thunder Buster marine", (100, 130), 120, 1.2, 0.7), ("vulc", "Vulcanette marine", (130, 160), 84.48, 1.2, 0.7),
        ("bfg", "BFG marine", (130, 160), 120, 5.0, 0.7), ("saw", "Chainsaw marine", (200, 200), 16, 5.0, 10.0),
        ("shade", "ShellShade marine", (130, 160), 100, 1.2, 0.7), ("sn", "Sniper marine", (100, 130), 120, 1.2, 0.7))
        for r in (name,
                  (f"sqai_{k}hplo", hp[0], 10, 1000, 10, "Health, lowest (rolled at spawn)"),
                  (f"sqai_{k}hphi", hp[1], 10, 1000, 10, "Health, highest"),
                  (f"sqai_{k}flinch", fl/25.6, 0, 10, 0.1, "Flinches when hit, chance (in 10)"),
                  (f"sqai_{k}armour", 10.0, 0, 10, 0.5, "Wears armour, chance (in 10)"),
                  (f"sqai_{k}battle", bat, 0, 10, 0.1, "Armour is battle armour, chance (in 10)"),
                  (f"sqai_{k}fearless", fear, 0, 10, 0.1, "Fearless, chance (in 10)"))]),
    ("Guns", [
        "Gun choice",
        ("sqai_zmgl", 2.0, 0, 10, 0.1, "ZM66 marine has a grenade launcher (in 10)"),
        ("sqai_zmgunburst", 2.0, 0, 10, 0.1, "ZM66 marine uses 3-round burst (in 10)"),
        ("sqai_smggl", 2.5, 0, 10, 0.1, "SMG marine has a grenade launcher (in 10)"),
        ("sqai_smgglsmg", 5.0, 0, 10, 0.1, "Launcher fitted to the SMG (in 10)"),
        ("sqai_smgburst", 3.0, 0, 10, 0.1, "SMG marine fires bursts (in 10)"),
        ("sqai_slayer", 3.0, 0, 10, 0.1, "Shotgun marine has a Slayer (in 10)"),
        ("sqai_hunterauto", 2.0, 0, 10, 0.1, "Hunter on full auto (in 10)"),
        "Standing full-auto fire (ZM66, SMG, semi + auto Hunter)",
        ("sqai_hose", 1.0, 0, 10, 0.1, "Stands and fires nonstop (in 10)"),
        ("sqai_hose0", 0.2, 0, 2, 0.05, "Pause between bursts, shortest (s)"),
        ("sqai_hose1", 0.5, 0, 2, 0.05, "Pause between bursts, longest (s)"),
        "Vulcanette marine bursts",
        ("sqai_vburst0", 4, 1, 30, 1, "Rounds per burst, fewest"),
        ("sqai_vburst1", 7, 1, 30, 1, "Rounds per burst, most"),
        ("sqai_vlong0", 18.0, 0, 200, 0.1, "Bursts start getting longer at (m)"),
        ("sqai_vlong1", 70.0, 0, 200, 0.1, "Longest bursts at (m)"),
        ("sqai_vlongx", 3.0, 1, 5, 0.1, "Longest bursts, times the normal length"),
    ]),
    ("Reload times", [
        ("sqai_rlmag0", 2.0, 0, 10, 0.1, "ZM66 + SMG magazine, shortest (s)"),
        ("sqai_rlmag1", 3.0, 0, 10, 0.1, "ZM66 + SMG magazine, longest (s)"),
        ("sqai_rlpis0", 1.0, 0, 10, 0.1, "Pistol, shortest (s)"),
        ("sqai_rlpis1", 1.2, 0, 10, 0.1, "Pistol, longest (s)"),
        ("sqai_rlgl0", 2.0, 0, 10, 0.1, "Grenade launcher, shortest (s)"),
        ("sqai_rlgl1", 3.0, 0, 10, 0.1, "Grenade launcher, longest (s)"),
        ("sqai_rlthun0", 2.0, 0, 10, 0.1, "Thunderbuster battery, shortest (s)"),
        ("sqai_rlthun1", 3.0, 0, 10, 0.1, "Thunderbuster battery, longest (s)"),
        ("sqai_rlbfg0", 3.5, 0, 10, 0.1, "BFG, both batteries, shortest (s)"),
        ("sqai_rlbfg1", 4.0, 0, 10, 0.1, "BFG, both batteries, longest (s)"),
        ("sqai_rlrock0", 1.2, 0, 10, 0.1, "Rocket, single-shot launcher, shortest (s)"),
        ("sqai_rlrock1", 1.4, 0, 10, 0.1, "Rocket, single-shot launcher, longest (s)"),
        ("sqai_rlrock60", 2.8, 0, 10, 0.1, "Rocket, 6-shot, empty to full, shortest (s)"),
        ("sqai_rlrock61", 3.3, 0, 10, 0.1, "Rocket, 6-shot, empty to full, longest (s)"),
        ("sqai_rlhunt0", 2.3, 0, 10, 0.1, "Hunter, empty to full, shortest (s)"),
        ("sqai_rlhunt1", 2.8, 0, 10, 0.1, "Hunter, empty to full, longest (s)"),
        ("sqai_rlslay0", 1.1, 0, 10, 0.1, "Slayer, shortest (s)"),
        ("sqai_rlslay1", 1.3, 0, 10, 0.1, "Slayer, longest (s)"),
        ("sqai_rlvulc0", 4.0, 0, 10, 0.1, "Vulcanette, empty to full, shortest (s)"),
        ("sqai_rlvulc1", 5.0, 0, 10, 0.1, "Vulcanette, empty to full, longest (s)"),
    ]),
    ("Ammo and drops", [
        "Ammo",
        ("sqai_mags0", 5, 0, 15, 1, "ZM66 spare mags, fewest"),
        ("sqai_mags1", 6, 0, 15, 1, "ZM66 spare mags, most"),
        ("sqai_smgmags0", 4, 0, 15, 1, "SMG spare mags, fewest"),
        ("sqai_smgmags1", 7, 0, 15, 1, "SMG spare mags, most"),
        ("sqai_shells0", 22, 0, 60, 1, "Shotgun shells, fewest"),
        ("sqai_shells1", 32, 0, 60, 1, "Shotgun shells, most"),
        ("sqai_rockets0", 2, 0, 15, 1, "Rocket grenades with a launcher, fewest"),
        ("sqai_rockets1", 3, 0, 15, 1, "Rocket grenades with a launcher, most"),
        ("sqai_rmrockets0", 6, 0, 20, 1, "Rocket marine rockets, fewest"),
        ("sqai_rmrockets1", 10, 0, 20, 1, "Rocket marine rockets, most"),
        ("sqai_tbbat0", 2, 0, 10, 1, "Thunderbuster batteries, fewest"),
        ("sqai_tbbat1", 3, 0, 10, 1, "Thunderbuster batteries, most"),
        ("sqai_bfgbat0", 6, 2, 20, 1, "BFG marine batteries, fewest"),
        ("sqai_bfgbat1", 8, 2, 20, 1, "BFG marine batteries, most"),
        ("sqai_snclips0", 2, 0, 10, 1, "Sniper boss rifle clips, fewest"),
        ("sqai_snclips1", 3, 0, 10, 1, "Sniper boss rifle clips, most"),
        "Pistol mags",
        ("sqai_zm66pmags0", 4, 0, 15, 1, "Rifle (ZM66) marine, fewest"),
        ("sqai_zm66pmags1", 4, 0, 15, 1, "Rifle (ZM66) marine, most"),
        ("sqai_smgpmags0", 4, 0, 15, 1, "SMG marine, fewest"),
        ("sqai_smgpmags1", 4, 0, 15, 1, "SMG marine, most"),
        ("sqai_rocketpmags0", 4, 0, 15, 1, "Rocket marine, fewest"),
        ("sqai_rocketpmags1", 4, 0, 15, 1, "Rocket marine, most"),
        ("sqai_thunderpmags0", 4, 0, 15, 1, "Thunder Buster marine, fewest"),
        ("sqai_thunderpmags1", 4, 0, 15, 1, "Thunder Buster marine, most"),
        ("sqai_bfgpmags0", 4, 0, 15, 1, "BFG marine, fewest"),
        ("sqai_bfgpmags1", 4, 0, 15, 1, "BFG marine, most"),
        ("sqai_snpmags0", 3, 0, 15, 1, "Sniper marine, fewest"),
        ("sqai_snpmags1", 4, 0, 15, 1, "Sniper marine, most"),
        "On death",
        ("sqai_sparedrop", 1.0, 0, 10, 0.1, "Chance a spare mag falls out (in 10)"),
    ]),
    ("Special marines", [
        "Thunderbuster marine",
        ("sqai_tbkami", 1.0, 0, 10, 0.1, "Thunderbuster kamikaze chance (in 10)"),
        ("sqai_tbkamirange", 6.0, 0, 20, 0.1, "Thunderbuster kamikaze, you within (m)"),
        "Thunderbuster and BFG marines",
        ("sqai_shove0", 3.0, 0, 20, 0.1, "Shoves again after, shortest (s)"),
        ("sqai_shove1", 5.0, 0, 20, 0.1, "Shoves again after, longest (s)"),
        "BFG marine",
        ("sqai_bfgcrowd", 2, 0, 10, 1, "BFG holds fire with this many in the way"),
        ("sqai_bfgnext0", 3.0, 0, 20, 0.1, "BFG shots apart, shortest (s)"),
        ("sqai_bfgnext1", 5.0, 0, 20, 0.1, "BFG shots apart, longest (s)"),
        "Chainsaw marine",
        ("sqai_sawleap", 5.0, 0, 10, 0.1, "Chainsaw leap chance (in 10)"),
        ("sqai_sawleaprange", 12.0, 0, 30, 0.1, "Chainsaw leaps at you within (m)"),
        ("sqai_sawjump", 3.5, 0, 6, 0.1, "Chainsaw jumps up ledges up to (m)"),
        "ShellShade marine",
        ("sqai_shadesphere", 7.5, 0, 10, 0.1, "ShellShade drops its Blur Sphere (in 10)"),
        ("sqai_shadehum", 1.0, 0, 1.3, 0.1, "ShellShade static loudness"),
        "Sniper marine",
        ("sqai_snlocknear", 0.6, 0.1, 5, 0.1, "Laser held before a shot: up close (s)"),
        ("sqai_snlock", 1.4, 0.1, 5, 0.1, "Laser held before a shot: far away (s)"),
        ("sqai_snlight", True, "Sniper laser dot lights up walls"),
        ("sqai_sncolor", 0, [c for c, _ in LASER_COLS] + ["Custom", "Rainbow"], "Sniper laser colour"),
        ("sqai_sncustom", "#ff2020", "Custom sniper laser colour"),
        ("sqai_snclose", 10.0, 0, 30, 0.1, "Quick hip shots within (m)"),
        ("sqai_sndist", 40.0, 0, 200, 0.1, "Spawns only this far from you (m)"),
        ("sqai_snview", 20.0, 5, 100, 0.1, "Spawn spot needs open view this far (m)"),
        ("sqai_snarc", 25.0, 0, 180, 0.1, "Open view wedge at least this wide (degrees)"),
        ("sqai_snmove", 15.0, 0, 40, 0.1, "Bad spot: looks for a better one within (m)"),
        ("sqai_snhand", True, "Bad spot: another spawn on the map takes it"),
        ("sqai_snselfish", 10.0, 0, 10, 0.1, "Snipers are selfish (in 10)"),
        ("sqai_snpost", 12.0, 0, 50, 0.1, "Stays within this far of its post (m)"),
        ("sqai_snsprint", 6.0, 2, 10, 0.1, "Sprints to a new post at (m/s)"),
        ("sqai_snrunchance", 3.0, 0, 10, 0.1, "Quick shot each second it sprints (in 10)"),
        ("sqai_snrunm", 25.0, 0, 50, 0.1, "Quick shot on the run within (m)"),
        ("sqai_snrunoff", 8.0, 0, 20, 0.1, "Quick shot on the run off by up to (degrees)"),
        ("sqai_snsmoke", True, "Carries 2 smoke grenades instead of frags"),
        ("sqai_snthru", True, "Aims through its own grey smoke"),
        ("sqai_snthruadd", 0.65, 0, 5, 0.05, "Aiming through it takes longer by (s)"),
        ("sqai_snsmokerange", 18.0, 0, 50, 0.1, "Smoke and move when you are within (m)"),
        ("sqai_snsmokecd", 60.0, 0, 300, 0.1, "Waits before its second smoke (s)"),
        ("sqai_snsmokedrop1", 5.0, 0, 10, 0.1, "Drops one smoke grenade on death (in 10)"),
        ("sqai_snsmokedrop2", 2.5, 0, 10, 0.1, "Drops two smoke grenades on death (in 10)"),
    ]),
    "Marine spawns",
    ("Spawning", [
        # natural rolls (bfgmarine.zs Marine()): each map monster of these kinds, chance to spawn as a marine instead
        "Natural spawns: chance a monster spawns as a marine",
        ("sqai_spzombie", 1.7, 0, 10, 0.1, "Zombieman (in 10)"),
        ("sqai_spshotgun", 1.7, 0, 10, 0.1, "Shotgun Guy (in 10)"),
        ("sqai_spimp", 1.8, 0, 10, 0.1, "Imp (in 10)"),
        ("sqai_spchain", 2.0, 0, 10, 0.1, "Chaingunner (in 10)"),
        ("sqai_sppinky", 0.5, 0, 10, 0.1, "Pinky (in 10)"),
        ("sqai_spspectre", 0.5, 0, 10, 0.1, "Spectre (in 10)"),
        ("sqai_ssmarines", True, "Turn Wolfenstein SS into marines"),
        "Enemies from other mods",
        ("sqai_custommarines", False, "Turn all custom enemies into marines"),
        "BFG marines: chance one spawns alongside a big enemy",
        ("sqai_sparach", 0.5, 0, 10, 0.1, "Arachnotron (in 10)"),
        ("sqai_spmanc", 0.5, 0, 10, 0.1, "Mancubus (in 10)"),
        ("sqai_spbig", 0.5, 0, 10, 0.1, "Baron of Hell (in 10)"),
        ("sqai_spvile", 0.8, 0, 10, 0.1, "Arch-Vile (in 10)"),
        ("sqai_bigrange", 20.0, 1, 100, 0.1, "Replaces a small enemy within (m)"),
        ("sqai_bigapart", 70.0, 0, 200, 1.0, "Distance between these BFG marines (m)"),
        ("sqai_bigapartmin", 30.0, 0, 200, 1.0, "If none is that far, at least (m)"),
        "Marine mix: Zombieman spawns",
        ("sqai_mixzm66", 7, 0, 30, 1, "Rifle (ZM66) marine, weight"),
        ("sqai_mixsmg", 7, 0, 30, 1, "SMG marine, weight"),
        ("sqai_mixsg", 7, 0, 30, 1, "Shotgun marine, weight"),
        ("sqai_mixvulc", 3, 0, 30, 1, "Vulcanette marine, weight"),
        ("sqai_mixrocket", 1, 0, 30, 1, "Rocket marine, weight"),
        ("sqai_mixthunder", 1, 0, 30, 1, "Thunder Buster marine, weight"),
        ("sqai_mixsniper", 1, 0, 30, 1, "Sniper marine, weight"),
        "Marine mix: Shotgun Guy spawns",
        ("sqai_sgmixzm66", 7, 0, 30, 1, "Rifle (ZM66) marine, weight"),
        ("sqai_sgmixsmg", 7, 0, 30, 1, "SMG marine, weight"),
        ("sqai_sgmixsg", 7, 0, 30, 1, "Shotgun marine, weight"),
        ("sqai_sgmixvulc", 3, 0, 30, 1, "Vulcanette marine, weight"),
        ("sqai_sgmixrocket", 1, 0, 30, 1, "Rocket marine, weight"),
        ("sqai_sgmixthunder", 1, 0, 30, 1, "Thunder Buster marine, weight"),
        ("sqai_sgmixsniper", 1, 0, 30, 1, "Sniper marine, weight"),
        "Marine mix: Imp spawns",
        ("sqai_impmixzm66", 7, 0, 30, 1, "Rifle (ZM66) marine, weight"),
        ("sqai_impmixsmg", 7, 0, 30, 1, "SMG marine, weight"),
        ("sqai_impmixsg", 7, 0, 30, 1, "Shotgun marine, weight"),
        ("sqai_impmixvulc", 3, 0, 30, 1, "Vulcanette marine, weight"),
        ("sqai_impmixrocket", 1, 0, 30, 1, "Rocket marine, weight"),
        ("sqai_impmixthunder", 1, 0, 30, 1, "Thunder Buster marine, weight"),
        ("sqai_impmixsniper", 1, 0, 30, 1, "Sniper marine, weight"),
        "Marine mix: Chaingunner spawns",
        ("sqai_cgall", False, "Any marine type can replace Chaingunners"),
        ("sqai_cgvulc", 8, 0, 30, 1, "Vulcanette marine, weight"),
        ("sqai_cgrocket", 1, 0, 30, 1, "Rocket marine, weight"),
        ("sqai_cgthunder", 1, 0, 30, 1, "Thunder Buster marine, weight"),
        ("sqai_cgsniper", 1, 0, 30, 1, "Sniper marine, weight"),
        ("sqai_cgazm66", 10, 0, 10, 1, "Rifle (ZM66) marine, weight"),
        ("sqai_cgasmg", 10, 0, 10, 1, "SMG marine, weight"),
        ("sqai_cgasg", 10, 0, 10, 1, "Shotgun marine, weight"),
        ("sqai_cgavulc", 10, 0, 10, 1, "Vulcanette marine, weight"),
        ("sqai_cgarocket", 10, 0, 10, 1, "Rocket marine, weight"),
        ("sqai_cgathunder", 10, 0, 10, 1, "Thunder Buster marine, weight"),
        ("sqai_cgasniper", 10, 0, 10, 1, "Sniper marine, weight"),
        ("sqai_cgasaw", 10, 0, 10, 1, "Chainsaw marine, weight"),
        ("sqai_cgabfg", 10, 0, 10, 1, "BFG marine, weight"),
        "Most per map",
        ("sqai_capbfg", 10, 0, 1000, 1, "Most BFG marines per enemy count below"),
        ("sqai_capsaw", 10, 0, 1000, 1, "Most chainsaw marines per enemy count below"),
        ("sqai_capsniper", 10, 0, 100, 1, "Most sniper marines per enemy count below"),
        ("sqai_engcap", 10, 0, 100, 1, "Most engineer marines per enemy count below"),
        ("sqai_capper", 100, 50, 2000, 50, "Enemy count for all four marine limits"),
        "Map start",
        ("sqai_topup", 20, 0, 100, 1, "At least this many marines per 100 enemies"),
        ("sqai_nearbfg", 0.5, 0, 10, 0.1, "Near a map BFG: turns marine (in 10)"),
        ("sqai_nearbfgrange", 25.0, 0, 100, 0.1, "Near a map BFG means within (m)"),
        ("sqai_nearbfgmax", 2, 0, 20, 1, "BFG marines by a map BFG at most, per area"),
        ("sqai_nearbfgarea", 50.0, 10, 500, 0.1, "That area is (m)"),
        ("sqai_nearsaw", 0.5, 0, 10, 0.1, "Near a map chainsaw: turns marine (in 10)"),
        ("sqai_nearsawrange", 25.0, 0, 100, 0.1, "Near a map chainsaw means within (m)"),
        ("sqai_cellthunder", 3.5, 0, 10, 0.1, "Thunder marine on a cell pile (in 10)"),
        ("sqai_cellpile", 5, 1, 20, 1, "A cell pile is at least this many cells"),
        ("sqai_cellpilerange", 10.0, 1, 30, 0.1, "Cell pile cells within (m)"),
        ("sqai_cellmax", 2, 0, 10, 1, "Cell pile Thunder marines at most, per area"),
        ("sqai_cellarea", 20.0, 10, 500, 0.1, "That area is (m)"),
        ("sqai_boxrocket", 3.5, 0, 10, 0.1, "Rocket marine on a rocket box pile (in 10)"),
        ("sqai_boxpile", 5, 1, 20, 1, "A box pile is at least this many boxes"),
        ("sqai_boxpilerange", 10.0, 1, 30, 0.1, "Box pile boxes within (m)"),
        ("sqai_boxmax", 2, 0, 10, 1, "Box pile Rocket marines at most, per area"),
        ("sqai_boxarea", 20.0, 10, 500, 0.1, "That area is (m)"),
        "Engineer marines",
        ("sqai_engchance", 3.0, 0, 10, 0.1, "Engineer beside an enemy HERP (in 10)"),
        ("sqai_engnearwep", 3.0, 0, 10, 0.1, "Engineer by a map weapon (in 10)"),
        ("sqai_engnearkey", 3.5, 0, 10, 0.1, "Engineer by a key (in 10)"),
        ("sqai_engneardoor", 3.5, 0, 10, 0.1, "Engineer by a key door (in 10)"),
        ("sqai_engspotmax", 2, 1, 10, 1, "Most engineers around each of those"),
        ("sqai_engspotrange", 25.0, 0, 100, 0.1, "Around means within (m)"),
        ("sqai_engapart", 8.0, 0, 50, 0.1, "Those engineers spawn this far apart (m)"),
        ("sqai_adrobotstart", 15.0, 0, 100, 0.1, "Not by those in view of your start in (m)"),
        ("sqai_engrepair", True, "Engineers repair their HERPs"),
        ("sqai_engfix", 3.0, 1, 30, 0.1, "Full HERP repair takes (s)"),
        ("sqai_engplace", True, "Engineers put down new HERPs"),
        ("sqai_engfirst", 0.7, 0, 5, 0.1, "First HERP when he finds you, within (s)"),
        ("sqai_engreplacelo", 6.0, 1, 120, 0.1, "Replaces a lost HERP in, fastest (s)"),
        ("sqai_engreplace", 9.0, 1, 120, 0.1, "Replaces a lost HERP in, slowest (s)"),
        ("sqai_engeverylo", 12.0, 1, 600, 0.1, "Adds another HERP after, fastest (s)"),
        ("sqai_engevery", 20.0, 1, 600, 0.1, "Adds another HERP after, slowest (s)"),
        ("sqai_engaway", 16.0, 0, 100, 0.1, "Adds one when this far from his HERPs (m)"),
        ("sqai_engmax", 3, 1, 10, 1, "Most HERPs standing per engineer"),
        ("sqai_engboom", 30, 0, 100, 1, "His HERP blows up when taken, damage"),
        ("sqai_engderp", 5.0, 0, 10, 0.1, "Engineers throw a DERP in trouble (in 10)"),
        ("sqai_engderpmax", 2, 0, 10, 1, "Most working DERPs per engineer"),
        ("sqai_engderpdrop", 3.0, 0, 10, 0.1, "Killed engineer drops a DERP (in 10)"),
        ("sqai_engsetup", 2.0, 1, 15, 0.1, "Setting up a HERP takes (s)"),
        ("sqai_engleash", 15.0, 0, 100, 0.1, "Guards within this of where he spawned (m)"),
        ("sqai_engselfish", 10.0, 0, 10, 0.1, "Engineers are selfish (in 10)"),
        ("sqai_engsmoke", True, "Engineers cover themselves with smoke"),
        ("sqai_engsmokerange", 12.0, 0, 50, 0.1, "Smoke when you close in within (m)"),
        ("sqai_engsmokecd", 20.0, 0, 300, 0.1, "Waits before his next smoke (s)"),
        ("sqai_engsmkhurt", 1.0, 0, 10, 0.1, "Smoke when you hurt him (in 10)"),
        ("sqai_engsmkherp", 3.5, 0, 10, 0.1, "Smoke when you destroy his HERP (in 10)"),
        ("sqai_engmove", 5.0, 0, 10, 0.1, "Moves to a new post under smoke (in 10)"),
        ("sqai_engthru", True, "Aims through his own orange smoke"),
    ]),
    # adapt.zs: each level measures how you play, later levels' marines answer it. Values = at full strength, marine mix = one slider per report level;
    # X() scales multipliers up from 1, Mix() picks the level's slider, Add() adds to chances but leaves 0 (off) off, so the other pages' settings still rule
    ("Adaptive Tactics", [
        ("sqai_adapton", True, "Adaptive Tactics"),
        ("sqai_adapt", 10.0, 0, 10, 0.1, "Strength (10 = can reach a lot)"),
        ("sqai_adaptstart", 3, 1, 10, 1, "Maps before marines start answering"),
        ("sqai_adaptmaps", 8, 3, 20, 1, "Maps of heavy use to reach full strength"),
        ("sqai_adaptdecay", 2.0, 0.5, 4, 0.1, "Forgetting speed (x learning speed)"),
        ("sqai_adaptreport", True, "Level start: counter-doctrine report"),
        "You use shotguns, SMGs and pistols",
        ("sqai_adclosemix1", 1.1, 1, 5, 0.05, "Rifle + Vulcanette marines, a little (x)"),
        ("sqai_adclosemix2", 1.15, 1, 5, 0.05, "Rifle + Vulcanette marines, medium (x)"),
        ("sqai_adclosemix", 1.2, 1, 5, 0.05, "Rifle + Vulcanette marines, a lot (x)"),
        ("sqai_adclosecover1", 1.2, 1, 3, 0.1, "Cover search range, a little (x)"),
        ("sqai_adclosecover2", 1.3, 1, 3, 0.1, "Cover search range, medium (x)"),
        ("sqai_adclosecover", 1.5, 1, 3, 0.1, "Cover search range, a lot (x)"),
        "You shoot from far away or use the Boss rifle",
        ("sqai_adlongsniper1", 1.3, 1, 5, 0.05, "Sniper marines, a little (x)"),
        ("sqai_adlongsniper2", 1.55, 1, 5, 0.05, "Sniper marines, medium (x)"),
        ("sqai_adlongsniper", 1.8, 1, 5, 0.05, "Sniper marines, a lot (x)"),
        ("sqai_adlongsnipercap1", 5, 0, 50, 1, "Sniper limit per enemy count, a little (+)"),
        ("sqai_adlongsnipercap2", 10, 0, 50, 1, "Sniper limit per enemy count, medium (+)"),
        ("sqai_adlongsnipercap", 15, 0, 50, 1, "Sniper limit per enemy count, a lot (+)"),
        ("sqai_adlongsnguar1", 2.5, 0, 10, 0.1, "Sure sniper spots, a little (in 10)"),
        ("sqai_adlongsnguar2", 5.0, 0, 10, 0.1, "Sure sniper spots, medium (in 10)"),
        ("sqai_adlongsnguar", 7.5, 0, 10, 0.1, "Sure sniper spots, a lot (in 10)"),
        ("sqai_adlongdodge1", 1.3, 1, 5, 0.1, "Chance to dodge your aim, a little (x)"),
        ("sqai_adlongdodge2", 1.6, 1, 5, 0.1, "Chance to dodge your aim, medium (x)"),
        ("sqai_adlongdodge", 2.0, 1, 5, 0.1, "Chance to dodge your aim, a lot (x)"),
        ("sqai_adlonghold1", 1.2, 1, 3, 0.1, "Cover hold after losing you, a little (x)"),
        ("sqai_adlonghold2", 1.3, 1, 3, 0.1, "Cover hold after losing you, medium (x)"),
        ("sqai_adlonghold", 1.5, 1, 3, 0.1, "Cover hold after losing you, a lot (x)"),
        ("sqai_adlongflank1", 1.5, 0, 10, 0.1, "Flank chance, plus, a little (in 10)"),
        ("sqai_adlongflank2", 2.5, 0, 10, 0.1, "Flank chance, plus, medium (in 10)"),
        ("sqai_adlongflank", 4.0, 0, 10, 0.1, "Flank chance, plus, a lot (in 10)"),
        ("sqai_adlongcover1", 1.2, 1, 3, 0.1, "Cover search range, a little (x)"),
        ("sqai_adlongcover2", 1.3, 1, 3, 0.1, "Cover search range, medium (x)"),
        ("sqai_adlongcover", 1.5, 1, 3, 0.1, "Cover search range, a lot (x)"),
        "You use explosives",
        ("sqai_adboomreach1", 1.2, 1, 3, 0.1, "Grenade throw-back range, a little (x)"),
        ("sqai_adboomreach2", 1.3, 1, 3, 0.1, "Grenade throw-back range, medium (x)"),
        ("sqai_adboomreach", 1.5, 1, 3, 0.1, "Grenade throw-back range, a lot (x)"),
        ("sqai_adboomreact1", 0.9, 0.1, 1, 0.05, "Throw-back reaction time, a little (x)"),
        ("sqai_adboomreact2", 0.8, 0.1, 1, 0.05, "Throw-back reaction time, medium (x)"),
        ("sqai_adboomreact", 0.7, 0.1, 1, 0.05, "Throw-back reaction time, a lot (x)"),
        ("sqai_adboomfear1", 1.0, 0, 10, 0.1, "Fearless chance, plus, a little (in 10)"),
        ("sqai_adboomfear2", 2.0, 0, 10, 0.1, "Fearless chance, plus, medium (in 10)"),
        ("sqai_adboomfear", 3.0, 0, 10, 0.1, "Fearless chance, plus, a lot (in 10)"),
        ("sqai_adboomrl1", 2.0, 0, 10, 0.1, "Grenade-mode rocket shots, a little (in 10)"),
        ("sqai_adboomrl2", 3.0, 0, 10, 0.1, "Grenade-mode rocket shots, medium (in 10)"),
        ("sqai_adboomrl", 4.0, 0, 10, 0.1, "Grenade-mode rocket shots, a lot (in 10)"),
        ("sqai_adboomfrags1", 0, 0, 5, 1, "Extra frags carried, a little"),
        ("sqai_adboomfrags2", 1, 0, 5, 1, "Extra frags carried, medium"),
        ("sqai_adboomfrags", 2, 0, 5, 1, "Extra frags carried, a lot"),
        ("sqai_adboomuse1", 1.1, 1, 3, 0.05, "Frag throw chances, a little (x)"),
        ("sqai_adboomuse2", 1.2, 1, 3, 0.05, "Frag throw chances, medium (x)"),
        ("sqai_adboomuse", 1.3, 1, 3, 0.05, "Frag throw chances, a lot (x)"),
        "You use the Thunder Buster",
        ("sqai_adinsul1", 4.0, 0, 10, 0.1, "Insulated armour, a little (in 10)"),
        ("sqai_adinsul2", 7.5, 0, 10, 0.1, "Insulated armour, medium (in 10)"),
        ("sqai_adinsul", 10.0, 0, 10, 0.1, "Insulated armour, a lot (in 10)"),
        "You use DERPs and HERPs",
        ("sqai_adrobotmix1", 1.1, 1, 5, 0.05, "Rocket + Thunder marines, a little (x)"),
        ("sqai_adrobotmix2", 1.15, 1, 5, 0.05, "Rocket + Thunder marines, medium (x)"),
        ("sqai_adrobotmix", 1.2, 1, 5, 0.05, "Rocket + Thunder marines, a lot (x)"),
        ("sqai_adrobotherp1", 5.0, 0, 10, 0.1, "Engineer beside a HERP, a little (in 10)"),
        ("sqai_adrobotherp2", 7.0, 0, 10, 0.1, "Engineer beside a HERP, medium (in 10)"),
        ("sqai_adrobotherp", 9.0, 0, 10, 0.1, "Engineer beside a HERP, a lot (in 10)"),
        ("sqai_adrobotgun1", 5.0, 0, 10, 0.1, "Engineer by a map weapon, a little (in 10)"),
        ("sqai_adrobotgun2", 7.5, 0, 10, 0.1, "Engineer by a map weapon, medium (in 10)"),
        ("sqai_adrobotgun", 10.0, 0, 10, 0.1, "Engineer by a map weapon, a lot (in 10)"),
        ("sqai_adderpboom1", 2.5, 0, 10, 0.1, "Explosives at your DERP, a little (in 10)"),
        ("sqai_adderpboom2", 4.5, 0, 10, 0.1, "Explosives at your DERP, medium (in 10)"),
        ("sqai_adderpboom", 7.0, 0, 10, 0.1, "Explosives at your DERP, a lot (in 10)"),
        ("sqai_adderpgun1", 2.5, 0, 10, 0.1, "Shoots, not kicks DERP, a little (in 10)"),
        ("sqai_adderpgun2", 4.5, 0, 10, 0.1, "Shoots, not kicks DERP, medium (in 10)"),
        ("sqai_adderpgun", 7.0, 0, 10, 0.1, "Shoots, not kicks DERP, a lot (in 10)"),
        ("sqai_adherpsee1", 1.2, 1, 3, 0.1, "Spots your HERP from, a little (x)"),
        ("sqai_adherpsee2", 1.3, 1, 3, 0.1, "Spots your HERP from, medium (x)"),
        ("sqai_adherpsee", 1.5, 1, 3, 0.1, "Spots your HERP from, a lot (x)"),
        ("sqai_adherpretry1", 0.85, 0.1, 1, 0.05, "Wait between HERP explosives, a little (x)"),
        ("sqai_adherpretry2", 0.65, 0.1, 1, 0.05, "Wait between HERP explosives, medium (x)"),
        ("sqai_adherpretry", 0.5, 0.1, 1, 0.05, "Wait between HERP explosives, a lot (x)"),
        "You use the blur sphere",
        ("sqai_adblur1", 1.3, 1, 5, 0.1, "Tells teammates from, a little (x)"),
        ("sqai_adblur2", 1.6, 1, 5, 0.1, "Tells teammates from, medium (x)"),
        ("sqai_adblur", 2.0, 1, 5, 0.1, "Tells teammates from, a lot (x)"),
        ("sqai_adblurnade1", 1.3, 1, 4, 0.1, "Frags at blurred you, a little (x)"),
        ("sqai_adblurnade2", 1.6, 1, 4, 0.1, "Frags at blurred you, medium (x)"),
        ("sqai_adblurnade", 2.0, 1, 4, 0.1, "Frags at blurred you, a lot (x)"),
        "You camp in one spot",
        ("sqai_adcampgas1", 1.3, 1, 4, 0.1, "Tear gas carriers, a little (x)"),
        ("sqai_adcampgas2", 1.6, 1, 4, 0.1, "Tear gas carriers, medium (x)"),
        ("sqai_adcampgas", 2.0, 1, 4, 0.1, "Tear gas carriers, a lot (x)"),
        ("sqai_adcampnade1", 1.2, 1, 4, 0.1, "Camping throws, a little (x)"),
        ("sqai_adcampnade2", 1.3, 1, 4, 0.1, "Camping throws, medium (x)"),
        ("sqai_adcampnade", 1.5, 1, 4, 0.1, "Camping throws, a lot (x)"),
        "You wear battle armour",
        ("sqai_adarmourmix1", 1.1, 1, 5, 0.05, "Shotgun marines, a little (x)"),
        ("sqai_adarmourmix2", 1.15, 1, 5, 0.05, "Shotgun marines, medium (x)"),
        ("sqai_adarmourmix", 1.2, 1, 5, 0.05, "Shotgun marines, a lot (x)"),
        ("sqai_adarmourheavy1", 1.1, 1, 5, 0.05, "Rocket + Thunder marines, a little (x)"),
        ("sqai_adarmourheavy2", 1.15, 1, 5, 0.05, "Rocket + Thunder marines, medium (x)"),
        ("sqai_adarmourheavy", 1.2, 1, 5, 0.05, "Rocket + Thunder marines, a lot (x)"),
        "You fire a lot of 7.76",
        ("sqai_adbattle1", 1.5, 0, 10, 0.1, "Battle armour chance, a little (in 10)"),
        ("sqai_adbattle2", 1.7, 0, 10, 0.1, "Battle armour chance, medium (in 10)"),
        ("sqai_adbattle", 2.0, 0, 10, 0.1, "Battle armour chance, a lot (in 10)"),
        "You kill them without getting hurt",
        ("sqai_adtopup1", 3, 0, 100, 1, "More marines per 100 enemies, a little (+)"),
        ("sqai_adtopup2", 6, 0, 100, 1, "More marines per 100 enemies, medium (+)"),
        ("sqai_adtopup", 10, 0, 100, 1, "More marines per 100 enemies, a lot (+)"),
        ("sqai_adurge1", 0.85, 0.1, 1, 0.05, "Time before they open fire, a little (x)"),
        ("sqai_adurge2", 0.75, 0.1, 1, 0.05, "Time before they open fire, medium (x)"),
        ("sqai_adurge", 0.6, 0.1, 1, 0.05, "Time before they open fire, a lot (x)"),
        ("sqai_adcfrange1", 1.2, 1, 3, 0.1, "Covering fire range, a little (x)"),
        ("sqai_adcfrange2", 1.3, 1, 3, 0.1, "Covering fire range, medium (x)"),
        ("sqai_adcfrange", 1.5, 1, 3, 0.1, "Covering fire range, a lot (x)"),
        ("sqai_adcfgap1", 0.85, 0.1, 1, 0.05, "Covering fire gap, a little (x)"),
        ("sqai_adcfgap2", 0.75, 0.1, 1, 0.05, "Covering fire gap, medium (x)"),
        ("sqai_adcfgap", 0.6, 0.1, 1, 0.05, "Covering fire gap, a lot (x)"),
    ]),
    ("Heavy defense stance", [
        "Defensive preparations",
        ("sqai_hv", True, "Hold, split up and sortie against heavy weapons"),
        ("sqai_hvmem", 5.0, 0.5, 30, 0.1, "Remember your heavy weapons for (min)"),
        ("sqai_hvnade", True, "Frag a player pushing a held position"),
        ("sqai_hvnadechance", 3.0, 0, 10, 0.1, "Advance frag chance, steady (in 10)"),
        ("sqai_hvnadecool", 8.0, 1, 60, 0.1, "Minimum time between advance frags (s)"),
    ]),
    "Other enemies",
    # not marines: presets leave everything from here on alone
    ("All enemies", [
        ("sqai_soundfade", 15.0, 0, 120, 0.1, "Enemies forget your noise after (s)"),
        ("sqai_mobways", True, "Enemies find their way round obstacles"),
        ("sqai_mobtele", True, "All other enemies take teleporters"),
        ("sqai_mobwaylane", True, "Way round: each walks its own line"),
        ("sqai_mobwayweave", True, "Way round: they weave in the open"),
        ("sqai_mobwaywait", True, "Way round: they don't all start at once"),
        ("sqai_mobwayalt", True, "Way round: some take a second way in"),
        ("sqai_mobwayaltn", 4.0, 0, 10, 0.1, "Way round: chance for the second way (in 10)"),
        ("sqai_mobwayclimb", True, "Way round: they climb ledges"),
        ("sqai_mobwayclimbn", 4.0, 0, 10, 0.1, "Way round: chance to climb (in 10)"),
        ("sqai_mobledge", True, "Enemies step up to shoot past ledges"),
        ("sqai_mobblood", True, "Enemies follow your blood"),
        ("sqai_mobbloodm", 8.0, 2, 30, 0.1, "Enemies notice blood within (m)"),
        ("sqai_mobbloodfresh", 60.0, 10, 300, 0.1, "Enemies follow blood newer than (s)"),
        ("sqai_scavenge", True, "Raised zombies and marines look for a new gun"),
        ("sqai_learn", True, "Enemies learn from deaths"),
        ("sqai_learnn", 3, 2, 20, 1, "Learning: deaths in one place"),
        ("sqai_learnwait0", 15.0, 0, 120, 0.1, "Learning: shortest wait (s)"),
        ("sqai_learnwait1", 30.0, 0, 120, 0.1, "Learning: longest wait (s)"),
        ("sqai_learngroup", 3, 1, 20, 1, "Learning: how many then go in"),
    ]),
    ("How far weapons carry", [
        ("sqai_nsstrict", True, "Stricter sound rules"),
        ("sqai_nstele", False, "Teleporter closets hear from their exit"),
        ("sqai_nssmg", 15, 0, 300, 1, "SMG (m)"),
        ("sqai_nspistol", 15, 0, 300, 1, "9mm pistol (m)"),
        ("sqai_ns355", 25, 0, 300, 1, "Revolver (m)"),
        ("sqai_nssaw", 30, 0, 300, 1, "Chainsaw (m)"),
        ("sqai_nshunter", 50, 0, 300, 1, "Hunter (m)"),
        ("sqai_nsslayer", 50, 0, 300, 1, "Slayer (m)"),
        ("sqai_nszm66", 50, 0, 300, 1, "ZM66 (m)"),
        ("sqai_nsbfg", 30, 0, 300, 1, "BFG9K shot (m)"),
        ("sqai_nsbronto", 95, 0, 300, 1, "Brontornis (m)"),
        ("sqai_nslib", 100, 0, 300, 1, "Liberator (m)"),
        ("sqai_nsthunder", 130, 0, 300, 1, "Thunder Buster, detonator (m)"),
        ("sqai_nsscatter", 30, 0, 300, 1, "Thunder Buster, scattershot (m)"),
        ("sqai_nsrocket", 45, 0, 300, 1, "Rocket launcher (m)"),
        ("sqai_nsvulc", 50, 0, 300, 1, "Vulcanette (m)"),
        ("sqai_nsbfghit", 50, 0, 300, 1, "BFG9K ball going off (m)"),
        ("sqai_nsboss", 100, 0, 300, 1, "Boss rifle (m)"),
        ("sqai_nsblast", 45, 0, 300, 1, "Explosions (m)"),
        ("sqai_nsvoice", 30, 0, 300, 1, "Taunts, yells, jetpack, burning (m)"),
        ("sqai_nscough", 20, 0, 300, 1, "Coughing in tear gas (m)"),
        ("sqai_nsother", 50, 0, 300, 1, "Everything else (m)"),
    ]),
    ("Babuins", [
        ("sqai_babscent", True, "Babuins track your blood"),
        ("sqai_babsmell", 8.0, 2, 30, 0.1, "Babuins smell blood within (m)"),
        ("sqai_babfresh", 60.0, 10, 300, 0.1, "Babuins track blood newer than (s)"),
        ("sqai_babcircle", True, "Babuins circle you before attacking"),
        ("sqai_babcirclechance", 7.0, 0, 10, 0.1, "Chance a Babuin circles (in 10)"),
        ("sqai_babring", 7.0, 5, 12, 0.1, "Babuins circle at (m)"),
        ("sqai_babcirctime", 4.0, 1, 20, 0.1, "Babuins circle for at most (s)"),
        ("sqai_babfeed", True, "Babuins eat corpses"),
        ("sqai_babfeedm", 10.0, 2, 30, 0.1, "Babuins go for corpses within (m)"),
        ("sqai_babfeedn", 4, 1, 4, 1, "Most Babuins eating one corpse"),
        ("sqai_babfeedgib", 30.0, 0, 60, 0.1, "Corpses are gibbed after being eaten for (s)"),
        ("sqai_babfeedhear", 15.0, 0, 50, 0.1, "Eating Babuins hear you within (m)"),
        ("sqai_bablower", True, "Babuins on you force your weapon down"),
        ("sqai_babmash", True, "Mash Use to get Babuins off you"),
        ("sqai_babtip", True, "Show the mash Use tip"),
        ("sqai_babmashn", 12, 2, 30, 1, "Use presses to get Babuins off"),
        ("sqai_babmashless", 2, 0, 10, 1, "Fewer presses each time it happens again"),
        ("sqai_babmashmin", 6, 2, 30, 1, "Fewest presses to get one off"),
        ("sqai_babmashsecs", 8.0, 0, 60, 0.1, "It counts as again within (s)"),
        ("sqai_babmashfast", 8.0, 2, 12, 0.1, "Flung off at full speed from (presses/s)"),
        ("sqai_babfling", 5.0, 0, 10, 0.1, "Chance a roll flings a Babuin off (in 10)"),
        ("sqai_babflingspd", 25.0, 5, 60, 0.1, "Babuins are flung off at (m/s)"),
        ("sqai_babflingkill", 16.0, 5, 60, 0.1, "Hitting a wall can kill a Babuin from (m/s)"),
        ("sqai_babflinghit", 40, 0, 200, 1, "Damage to enemies a flung Babuin hits"),
        ("sqai_babflinghitspd", 12.0, 5, 60, 0.1, "Flung Babuins hurt enemies from (m/s)"),
    ]),
    ("Imps", [
        "Healer",
        ("sqai_healbody", True, "Healers go looking for corpses"),
        ("sqai_healbodym", 15.0, 2, 50, 0.1, "Healers go for corpses within (m)"),
        ("sqai_healbodynear", 10.0, 0, 30, 0.1, "Healers skip corpses near you within (m)"),
        ("sqai_healback", True, "Healers stay behind other enemies"),
        ("sqai_healbackm", 20.0, 5, 50, 0.1, "Healers look for a friend within (m)"),
        ("sqai_healhide", 6.0, 1, 30, 0.1, "Healers without friends hide for (s)"),
        ("sqai_healshield", True, "Healers shield friends"),
        ("sqai_healshieldm", 15.0, 2, 50, 0.1, "Healers shield friends within (m)"),
        ("sqai_healshieldsecs", 2.0, 1, 20, 0.1, "Time between a Healer's shield balls (s)"),
        ("sqai_healcover", True, "Healers cover themselves while raising"),
        ("sqai_healcoverin", 4.0, 0, 10, 0.1, "Chance a Healer covers itself (in 10)"),
        ("sqai_healhovern", 2, 1, 6, 1, "Shield balls around a raising Healer"),
        "Fighter",
        ("sqai_imppounce", True, "Fighters leap at you"),
        ("sqai_imppounceopen", 5.0, 0, 10, 0.1, "Leap when you reload or look away (in 10)"),
        ("sqai_imppouncein", 2.0, 0, 10, 0.1, "Leap at any other time (in 10)"),
        ("sqai_imppounceevery", 2.0, 0.5, 20, 0.1, "Rolls for other leaps every (s)"),
        ("sqai_imppouncem", 14.0, 5, 30, 0.1, "Leap at you within (m)"),
        ("sqai_imppouncespd", 16.0, 5, 30, 0.1, "Speed of a leap (m/s)"),
        ("sqai_imppounceturn", 300, 0, 720, 10, "Turn after you in the air (degrees/s)"),
        ("sqai_imppouncewarn", 0.4, 0.1, 2, 0.1, "Hisses before a leap for (s)"),
        ("sqai_imppouncecool", 4.0, 1, 60, 0.1, "Time between leaps of one Fighter (s)"),
        ("sqai_impduck", True, "Fighters step out of sight after a throw"),
        ("sqai_impduckin", 6.0, 0, 10, 0.1, "Chance they do (in 10)"),
        ("sqai_impduckm", 4.0, 1, 15, 0.1, "They step out of sight within (m)"),
        "Mage",
        ("sqai_magekeep", True, "Mages keep their distance"),
        ("sqai_magenear", 10.0, 3, 30, 0.1, "Mages back off within (m)"),
        ("sqai_magefar", 20.0, 5, 50, 0.1, "Mages come closer beyond (m)"),
        ("sqai_mageflush", True, "Mages flush you out of hiding"),
        ("sqai_mageflushsecs", 3.0, 1, 20, 0.1, "Mages flush you out after (s)"),
        ("sqai_mageflushn", 2, 0, 6, 1, "Fighters that go round for a Mage"),
    ]),
    ("Lost Souls", [
        ("sqai_skullgrip", True, "Lost Souls hang on like Babuins"),
        ("sqai_skulllower", True, "Lost Souls on you force your weapon down"),
        ("sqai_skullmash", True, "Mash Use to get Lost Souls off you"),
        ("sqai_skulltip", True, "Show the mash Use tip"),
        ("sqai_skullmashn", 12, 2, 30, 1, "Use presses to get Lost Souls off"),
        ("sqai_skullmashless", 2, 0, 10, 1, "Fewer presses each time it happens again"),
        ("sqai_skullmashmin", 6, 2, 30, 1, "Fewest presses to get one off"),
        ("sqai_skullmashsecs", 8.0, 0, 60, 0.1, "It counts as again within (s)"),
        ("sqai_skullmashfast", 8.0, 2, 12, 0.1, "Flung off at full speed from (presses/s)"),
        ("sqai_skullfling", 5.0, 0, 10, 0.1, "Chance a roll flings a Lost Soul off (in 10)"),
        ("sqai_skullflingspd", 25.0, 5, 60, 0.1, "Lost Souls are flung off at (m/s)"),
        ("sqai_skullweight", False, "Flung Lost Souls fall and can die on walls"),
        ("sqai_skullflingkill", 16.0, 5, 60, 0.1, "Hitting a wall can kill one from (m/s)"),
    ]),
    ("Ninja Pirates", [
        ("sqai_pirate", True, "Ninja Pirates come back after running"),
        ("sqai_piratestalk", True, "Cloaked Ninja Pirates get behind you"),
        ("sqai_piratestalkn", 1, 1, 10, 1, "Ninja Pirates that do so at once"),
        ("sqai_piratewait", 5.0, 0, 60, 0.1, "They wait behind you for up to (s)"),
    ]),
    ("Pain Lords and Knaves", [
        ("sqai_paincharge", True, "They charge when their shield breaks"),
        ("sqai_painchargen", 4.0, 0, 10, 0.1, "Chance to charge (in 10)"),
        ("sqai_painchargem", 8.3, 2, 30, 0.1, "They charge from within (m)"),
        ("sqai_painchargesecs", 6.0, 1, 20, 0.1, "They charge for up to (s)"),
        ("sqai_painshove", True, "Charges shove smaller monsters aside"),
        ("sqai_painwalk", 7.0, 0, 10, 0.1, "Knaves shove while walking (in 10)"),
        ("sqai_painback", 2.0, 0, 10, 0.1, "Knaves fall back instead (in 10)"),
        ("sqai_painbackm", 15.0, 0, 40, 0.1, "No falling back with another within (m)"),
        ("sqai_paincorner", True, "Pain Lords blast the corner you hide behind"),
        ("sqai_paincornerm", 40.0, 5, 80, 0.1, "Pain Lords blast corners within (m)"),
        ("sqai_painroom", True, "Pain Lords hold the room when you hide"),
        ("sqai_painhold", 20.0, 0, 60, 0.1, "Pain Lords hold it for (s)"),
        ("sqai_painorder", True, "Pain Lords send others after you"),
        ("sqai_painorderm", 25.0, 5, 60, 0.1, "Pain Lords' orders reach (m)"),
        ("sqai_painorderkn", 2, 0, 8, 1, "Most Knaves a Pain Lord sends"),
        ("sqai_painordersm", 6, 0, 12, 1, "Most Imps and Babuins a Pain Lord sends"),
        ("sqai_painrallysm", 4, 0, 12, 1, "Most Imps and Babuins a Knave sends"),
        ("sqai_painrallym", 15.0, 5, 60, 0.1, "Knaves' orders reach (m)"),
        ("sqai_painpanic", True, "Small demons may panic when one dies"),
        ("sqai_painpanicin", 3.0, 0, 10, 0.1, "Chance for each to panic (in 10)"),
        ("sqai_painpanicm", 10.0, 2, 30, 0.1, "They panic within (m)"),
        ("sqai_painpanicsecs", 4.0, 1, 30, 0.1, "They panic for about (s)"),
    ]),
    ("Revenants", [
        "Missiles",
        ("sqai_bonerloiter", True, "Hovering Revenant missiles blow up"),
        ("sqai_blastboner", True, "Explosions set off Revenant missiles"),
        ("sqai_blastbonerm", 2.5, 0.5, 10, 0.1, "Explosion sets off missiles within (m)"),
        "Jetpacks",
        ("sqai_revjet", True, "Some Revenants have jetpacks"),
        ("sqai_revjetn", 3.0, 0, 10, 0.1, "Chance for a Revenant to have one (in 10)"),
        ("sqai_revjettime", 3.0, 1, 10, 0.1, "Jetpack: flies for about (s)"),
        ("sqai_revjetcool", 3.0, 1, 60, 0.1, "Jetpack: time between flights (s)"),
        ("sqai_revjetspd", 9.0, 4, 16, 0.1, "Jetpack: flying speed (m/s)"),
        ("sqai_revjetaway", 7.0, 0, 20, 0.1, "Jetpack: flies away from you within (m)"),
        ("sqai_revjetslide", 10.0, 0, 10, 0.1, "Jetpack: chance to skid as it lands (in 10)"),
        ("sqai_revjetdrop", 1.0, 0, 10, 0.1, "Jetpack: chance to drop it on death (in 10)"),
    ]),
    ("Robots", [
        ("sqai_dronemissile", True, "DERPs and HERPs shoot down Revenant missiles"),
        ("sqai_herplaser", True, "HERPs have laser sights"),
        ("sqai_herplaseralways", True, "HERP lasers always on"),
        ("sqai_hacksecret", True, "Hacked DERPs/HERPs hidden until they fire"),
        ("sqai_derphum", True, "Active DERPs always whir"),
    ]),
    "Logging",
    ("sqai_log", False, "Log what each marine decides (for bug reports)"),
    "Everything else",
    # not enemy AI: player gear, items, darkness, multiplayer
    ("sqai_tips", True, "Show Squad Tactics tips"),
    ("Your weapons", [
        "Handling",
        ("sqai_slayertoggle", True, "Slayer firemode toggles double barrel"),
        ("sqai_vulcstrap", True, "Vulcanette harness on altfire"),
        ("sqai_tbscope", True, "Thunder Buster scope in scattershot mode"),
        ("sqai_bfgnomove", False, "BFG ball ignores your movement"),
        ("sqai_glimpact", True, "Unarmed launcher grenades hurt"),
        ("sqai_rollfumble", 1.0, 0, 5, 0.1, "Gun drops when rolling (x HD's chance)"),
        "Laser sight",
        ("sqai_laser", True, "Laser sights (item, beam, drops)"),
        ("sqai_laserseen", True, "Marines notice your laser"),
        ("sqai_lasersniper", 10.0, 0, 10, 0.1, "Sniper rifle drop has a laser sight (in 10)"),
        ("sqai_laserweapon", 2.0, 0, 10, 0.1, "Laser sight mounted on map weapons (in 10)"),
        ("sqai_laserammo", 1.5, 0, 10, 0.1, "Laser sight next to ammo boxes (in 10)"),
        ("sqai_lasercolor", 0, [c for c, _ in LASER_COLS] + ["Custom", "Rainbow"], "Laser sight colour"),
        ("sqai_lasercustom", "#ff2020", "Custom laser colour"),
        ("sqai_laserlight", True, "Your laser dot lights up walls"),
        ("sqai_laserreload", True, "Laser stays on while reloading"),
        "Smoke grenades",
        ("sqai_smoke", True, "Smoke grenades (item, clouds block sight)"),
        ("sqai_smokecustom", "#ffffff", "Custom smoke colour"),
        ("sqai_smokefind", 2.0, 0, 10, 0.1, "Frags found as smoke grenades (in 10)"),
        ("sqai_smokesecs", 60.0, 10, 150, 0.1, "Smoke grenade burns for (s)"),
        ("sqai_smokesize", 25.0, 8, 40, 0.1, "Smoke wall length (m)"),
        ("sqai_smokeold", False, "Old smoke grenade behavior"),
        "Tear gas grenades",
        ("sqai_gas", True, "Tear gas grenades (item, gas cloud)"),
        ("sqai_gasfind", 2.0, 0, 10, 0.1, "Frags found as tear gas (in 10)"),
        ("sqai_gassecs", 30.0, 10, 90, 0.1, "Tear gas can hisses for (s)"),
        ("sqai_gassize", 15.0, 6, 30, 0.1, "Tear gas cloud length (m)"),
        ("sqai_gasrate", 25.0, 5, 100, 0.1, "Gas dose breathed per second at the can"),
        ("sqai_gaslight", 30.0, 5, 120, 0.1, "Light dose clears after (s)"),
        ("sqai_gasheavy", 60.0, 5, 180, 0.1, "Heavy dose clears after (s)"),
        ("sqai_gasstim", 35.0, 0, 90, 0.1, "Stim clears gas sooner by (%)"),
        ("sqai_gasshake", 1.0, 0, 3, 0.05, "Gassed aim wobble (x)"),
        ("sqai_gascough", True, "Gassed people and monsters cough"),
        ("sqai_gasaim", 4.0, 0, 10, 0.1, "Gassed monsters shoot wide by (degrees)"),
        "Carrying and reloading",
        ("sqai_magfast", True, "Mag manager twice as fast"),
        ("sqai_packfast", True, "Backpack: holding reload or unload speeds up"),
        ("sqai_nowepmax", False, "No weapon count limit (encumbrance under 1)"),
        ("sqai_pushkept", 4.0, 0, 10, 0.1, "Knockback at 1500 bulk or more (in 10)"),
        ("sqai_deathdrop", True, "You drop the gun in your hand when you die"),
    ]),
    ("Goggles", [
        "Thermal mode",
        ("sqai_thermal", True, "Light amp thermal mode (Zoom + use)"),
        ("sqai_thermstart", True, "Goggles start in thermal mode"),
        ("sqai_thermdrain", 3.0, 1, 10, 0.1, "Battery drain (x full brightness)"),
        ("sqai_thermpal", 0, ["Iron", "Gray", "Blue", "Green", "Sepia", "Red hot", "Black hot"], "Colours"),
        ("sqai_thermglow", False, "Dark world with glow round heat"),
        ("sqai_thermbright", False, "Bright walls"),
        ("sqai_thermreal", True, "Sensor look (coarse, grainy)"),
        ("sqai_thermsensor", 0, ["640-class", "Classic"], "Sensor"),
        ("sqai_thermcool", 45.0, 5, 180, 0.1, "Bodies cool down in (s)"),
        ("sqai_thermrange", 100.0, 0, 300, 0.1, "Heat fade distance (m)"),
        ("sqai_thermagc", True, "Grain stronger on flat scenes"),
        ("sqai_thermsmear", True, "Moving heat leaves a short trail"),
        ("sqai_thermnuc", True, "Recalibration click every 1-2 minutes"),
        "Night vision",
        ("sqai_nvscene", True, "Leaves the HUD alone"),
    ]),
    ("Items and map", [
        "Items",
        ("sqai_shorty", 2.5, 0, 10, 0.1, "Slayers that spawn as Super Shorties (in 10)"),
        ("sqai_insulated", 2.0, 0, 10, 0.1, "Map Garrison armour as insulated (in 10)"),
        ("sqai_insbattle", 2.0, 0, 10, 0.1, "Map Battle armour as insulated (in 10)"),
        ("sqai_armgoggles", 1.5, 0, 10, 0.1, "Light amp goggles beside map armour (in 10)"),
        "Map",
        ("sqai_midtex", True, "Shots hit the solid parts of grates and bars"),
        "Blood",
        ("sqai_bloodkeep", True, "Blood from wounds stays on the floor"),
        ("sqai_bloodstay", 180.0, 30, 600, 0.1, "Your blood stays for (s)"),
        ("sqai_bloodstaym", 180.0, 30, 600, 0.1, "Human enemies' blood stays for (s)"),
        ("sqai_bloodmax", 400, 50, 2000, 50, "Most blood drops on the floor at once"),
    ]),
    ("Darkness", [
        ("sqai_dark", True, "Monsters see you less far in the dark"),
        "Light levels",
        ("sqai_darklit", 145, 0, 256, 1, "Lit from light level"),
        ("sqai_darkdim", 128, 0, 256, 1, "Dim from light level"),
        ("sqai_darkdark", 96, 0, 256, 1, "Dark from light level (below = pitch black)"),
        "How far monsters see you",
        ("sqai_darkrdim", 50.0, 1, 100, 0.1, "In dim light (m)"),
        ("sqai_darkrdark", 40.0, 1, 100, 0.1, "In the dark (m)"),
        ("sqai_darkrblack", 15.0, 1, 100, 0.1, "In pitch black (m)"),
        ("sqai_darkdemon", 1.0, 1, 5, 0.05, "Demons see farther (x)"),
        ("sqai_darkfast", 1.5, 1, 3, 0.1, "Running (x)"),
        ("sqai_darkcrouch", 0.4, 0.1, 1, 0.1, "Crouched (x)"),
        ("sqai_darkstill", 0.6, 0.1, 1, 0.1, "Standing still (x)"),
        "Light giving you away",
        ("sqai_darkflash", 1.5, 0, 5, 0.1, "Your gun flash shows you for (s)"),
        ("sqai_darklinger", 1.0, 0, 5, 0.1, "Light still counts after it goes (s)"),
        "Aim in the dark",
        ("sqai_darkaimdim", 1.25, 1.0, 3.0, 0.05, "Dim light: monsters' aim error (x)"),
        ("sqai_darkaimdark", 1.45, 1.0, 3.0, 0.05, "In the dark: monsters' aim error (x)"),
        ("sqai_darkaimblack", 1.65, 1.0, 3.0, 0.05, "Pitch black: monsters' aim error (x)"),
        "Marines using the dark",
        ("sqai_darkcover", 30.0, 0, 80, 0.1, "Dark spots pull cover picks (%)"),
        ("sqai_darkflank", 30.0, 0, 80, 0.1, "Dark flank routes count shorter (%)"),
        ("sqai_darksrch", True, "Search dark rooms closer"),
        ("sqai_darksrchslow", 40.0, 0, 80, 0.1, "Slower walking in dark rooms (%)"),
        ("sqai_darksrchlook", 50.0, 0, 200, 0.1, "Longer looks in dark rooms (%)"),
    ]),
    # its weapon rows are added in code (misc/weaponkeys.zs)
    ("Weapon keys", [
        ("sqai_pickslots", False, "Weapon keys in pickup order"),
    ]),
    ("Multiplayer", [
        "What you see of other players",
        ("sqai_laserothers", True, "See other players' laser sights"),
        ("sqai_laserothercol", 0, ["Their own colour"] + [c for c, _ in LASER_COLS] + ["Custom", "Rainbow"], "Other players' laser colour"),
        ("sqai_laserothercustom", "#ff2020", "Custom colour for other players' lasers"),
        ("sqai_laserotherlight", True, "Other players' laser dots light up walls"),
    ]),
]

# AI presets. Everything in AI_MENU before "Other enemies" (marine behaviour, kit, spawns and
# Adaptive Tactics), except per-player rows, is what a preset owns. Values not listed here are reset
# to their AI_MENU defaults when a preset is applied; player-side options are never touched.
# The first table entry is the menu label, the second its overrides, the third its tooltip.
PRESET_SLOTS = 8        # "Your presets" save slots
PRESET_CHUNK = 240      # chars per hidden string cvar (server string cvars are limited to 255)
PRESET_CHUNKS = 16      # chars per saved preset (3840 = roughly 200 changed settings)
PRESETS = [
    ("Standard", {}, "The default Squad Tactics settings."),
    ("Casual", {
        "sqai_sight0": 0.4, "sqai_sight1": 0.55,
        "sqai_qrnormal": 6.0, "sqai_urge": 6.0,
        "sqai_rushchance": 3.0, "sqai_flankchance": 2.0,
        "sqai_topup": 10,
        "sqai_sppinky": 0.3, "sqai_spbig": 0.3, "sqai_spvile": 0.4,
        "sqai_capbfg": 8, "sqai_capsaw": 6, "sqai_capsniper": 8, "sqai_engcap": 8,
        "sqai_campfragchance": 6.0, "sqai_kamichance": 0.5,
        "sqai_adapton": False,
    }, "Slower reactions, fewer rushes, flanks, special marines and grenades. Adaptive Tactics off."),
    ("Guns Only", {
        "sqai_topup": 30,
        "sqai_adapton": False,
        "sqai_mixrocket": 0, "sqai_mixthunder": 0, "sqai_mixsniper": 0,
        "sqai_cgrocket": 0, "sqai_cgthunder": 0, "sqai_cgsniper": 0,
        "sqai_capbfg": 0, "sqai_capsaw": 0, "sqai_capsniper": 0,
        "sqai_nearbfg": 0.0, "sqai_nearsaw": 0.0, "sqai_cellthunder": 0.0, "sqai_boxrocket": 0.0,
        "sqai_zmgl": 0.0, "sqai_smggl": 0.0,
        "sqai_campfragchance": 0.0,
        "sqai_smokecarry": 0.0, "sqai_smokecarrysmg": 0.0, "sqai_smokegroup": 0,
        "sqai_gasmarines": False, "sqai_snsmoke": False, "sqai_engsmoke": False,
        "sqai_tbkami": 0.0, "sqai_kamichance": 0.0, "sqai_blurnade": 0.0,
    }, "Rifle, SMG, shotgun and Vulcanette marines only: no heavy or special marines, grenade launchers, frags, smoke or tear gas. Marine minimum 30%, no Adaptive Tactics."),
    ("Veteran", {
        "sqai_qrnormal": 1.0, "sqai_urge": 2.0,
        "sqai_rushchance": 7.0, "sqai_flankchance": 6.0,
        "sqai_topup": 40,
        "sqai_adaptstart": 1, "sqai_adaptmaps": 4,
        "sqai_mixvulc": 4, "sqai_mixrocket": 2, "sqai_mixthunder": 2, "sqai_mixsniper": 2,
        "sqai_cgvulc": 10, "sqai_cgrocket": 2, "sqai_cgthunder": 2, "sqai_cgsniper": 2,
        "sqai_capbfg": 20, "sqai_capsaw": 20, "sqai_capsniper": 20, "sqai_engcap": 20,
    }, "Faster reactions, more rushes and flanks, more heavy and special marines, marine minimum 40%, faster Adaptive Tactics."),
    ("Overrun", {
        "sqai_topup": 100,
        "sqai_spzombie": 10.0, "sqai_spimp": 10.0, "sqai_spchain": 10.0,
        "sqai_sppinky": 10.0, "sqai_spbig": 10.0, "sqai_spvile": 10.0,
        "sqai_mixzm66": 10, "sqai_mixsmg": 10, "sqai_mixsg": 10, "sqai_mixvulc": 10,
        "sqai_mixrocket": 5, "sqai_mixthunder": 5, "sqai_mixsniper": 5,
        "sqai_cgall": True,
        "sqai_capbfg": 30, "sqai_capsaw": 30, "sqai_capsniper": 30, "sqai_engcap": 30,
        "sqai_adaptstart": 1, "sqai_adaptmaps": 3,
        "sqai_kamichance": 3.0,
    }, "Every natural spawn can be a marine, marine minimum 100%, many heavy and special marines, faster Adaptive Tactics."),
    ("All Marines", {"sqai_topup": 100}, "Every replaceable map-start enemy becomes a marine (marine minimum 100%); otherwise Standard."),
]


# Spawning sliders that used to share one: new cvar -> the one it was split from. Built-in presets, settings
# saved before the split (DEFAULT_COPIES) and older saved presets (presets.zs) all give the new one the shared value.
SPAWN_SPLIT = {"sqai_spshotgun": "sqai_spzombie", "sqai_spspectre": "sqai_sppinky", "sqai_sparach": "sqai_spbig", "sqai_spmanc": "sqai_spbig",
               **{f"sqai_{p}{k}": f"sqai_mix{k}" for p in ("sgmix", "impmix") for k in ("zm66", "smg", "sg", "vulc", "rocket", "thunder", "sniper")}}
for _, _ov, _ in PRESETS:
    _ov.update({n: _ov[o] for n, o in SPAWN_SPLIT.items() if o in _ov})


PRESET_SKIP = {"sqai_custommarines", "sqai_ssmarines", "sqai_shadehum"}  # depends on the other mods loaded, not on how hard marines play


def preset_managed():
    """AI_MENU rows a preset owns: marine behaviour, kit, spawns and Adaptive Tactics (not 'Other enemies' and below)."""
    rows = []
    for item in AI_MENU:
        if isinstance(item, str):
            if item == "Other enemies":
                break
            continue
        rs = [item] if isinstance(item[0], str) and item[0].startswith("sqai_") else item[1]
        for r in rs:
            if isinstance(r, str) or not isinstance(r, tuple) or not r or not isinstance(r[0], str) or not r[0].startswith("sqai_"):
                continue
            if r[0] in AI_MENU_USER or r[0] in PRESET_SKIP:
                continue
            assert not isinstance(r[1], str), f"preset cvar {r[0]} is not numeric"
            rows.append(r)
    assert len(rows) == len({r[0] for r in rows}), "duplicate preset cvar"
    return rows


def preset_value_text(row, v):
    """A preset value in the same form SquadPresets.Snapshot() writes (and validates its slider range)."""
    d = row[1]
    if isinstance(d, bool):
        assert isinstance(v, bool), row[0]
        return "1" if v else "0"
    assert not isinstance(v, bool) and isinstance(v, (int, float)), row[0]
    lo, hi, step = row[2], row[3], row[4]
    assert lo <= v <= hi, f"{row[0]}: {v} outside {lo}..{hi}"
    if isinstance(d, int):
        assert isinstance(v, int), f"{row[0]}: expected int"
        return str(v)
    assert abs((v - lo) / step - round((v - lo) / step)) < 1e-6, f"{row[0]}: {v} not on step {step}"
    return f"{float(v):.6f}"


def preset_data(overrides):
    """Canonical 'v3|name=value;...' snapshot text for a built-in preset's overrides."""
    rows = preset_managed()
    byname = {r[0]: r for r in rows}
    assert set(overrides) <= set(byname), f"preset cvar(s) missing from AI_MENU: {sorted(set(overrides) - set(byname))}"
    out = []
    for r in rows:
        n = r[0]
        if n in overrides:
            assert r[1] != overrides[n], f"{n}: override equals its default"
            out.append(f"{n}={preset_value_text(r, overrides[n])}")
    return "v3|" + ";".join(out)


def ai_preset_lump():
    """Generated ZScript data for presets (zscript/squad_presetdata.zs)."""
    def zs(s):
        return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'
    rows = preset_managed()
    out = ["// Generated by build.py from AI_MENU and PRESETS. Built-in preset data and the cvars a preset owns.",
           "class SquadPresetData{",
           f"\tstatic int Slots(){{return {PRESET_SLOTS};}}",
           f"\tstatic int ChunkSize(){{return {PRESET_CHUNK};}}",
           f"\tstatic int Chunks(){{return {PRESET_CHUNKS};}}",
           "\tstatic const string CVARS[]={"]
    out += [f"\t\t{zs(r[0])}" + ("," if i < len(rows) - 1 else "") for i, r in enumerate(rows)]
    for arr, names in (("SPLIT_NEW", list(SPAWN_SPLIT)), ("SPLIT_OLD", list(SPAWN_SPLIT.values()))):
        out += ["\t};", f"\tstatic const string {arr}[]={{"] + [f"\t\t{zs(n)}" + ("," if i < len(names) - 1 else "") for i, n in enumerate(names)]
    out += ["\t};", "\tstatic const string BUILTIN_NAMES[]={" ]
    out += [f"\t\t{zs(name)}" + ("," if i < len(PRESETS) - 1 else "") for i, (name, _, _) in enumerate(PRESETS)]
    out += ["\t};", "\tstatic const string BUILTIN_TIPS[]={" ]
    out += [f"\t\t{zs(tip)}" + ("," if i < len(PRESETS) - 1 else "") for i, (_, _, tip) in enumerate(PRESETS)]
    out += ["\t};", "\tstatic const string BUILTIN_DATA[]={" ]
    data = [preset_data(ov) for _, ov, _ in PRESETS]
    out += [f"\t\t{zs(d)}" + ("," if i < len(data) - 1 else "") for i, d in enumerate(data)]
    out += ["\t};", "}", ""]
    return "\n".join(out)


# High-ping help: one per-player slider, sqai_pingcomp (that player's ping in ms, 0..LATCOMP_MAX).
# It is not a preset-owned setting: a preset keeps its own values, and SquadLatComp (generated
# zscript/squad_latcomp.zs) adds the help below on top of whatever value the setting has for the
# player the marine is after (SquadLatComp.X(target)).
# LATCOMP lists the value each setting reaches at LATCOMP_REF ms; the build takes the slope from
# the AI_MENU default. Past a setting's own menu range the value simply stops at its limit.
LATCOMP_REF = 150.0
LATCOMP_MAX = 500
LATCOMP = [
    # Reaction to seeing you
    ("sqai_sight0", 0.45), ("sqai_sight1", 0.60), ("sqai_heavysight", 0.20),
    ("sqai_qrnormal", 5.0), ("sqai_holdsight0", 0.45), ("sqai_holdsight1", 0.50),
    ("sqai_urge", 4.0), ("sqai_urgelook", 2.5),
    # Melee and execution timers
    ("sqai_sawleap", 2.0), ("sqai_shove", 3.0), ("sqai_snlocknear", 1.0), ("sqai_snlock", 2.7), ("sqai_downwind", 2.5),
    # Frags and camping
    ("sqai_camproll", 4.5), ("sqai_campchance", 1.5),
    ("sqai_campknow0", 6.0), ("sqai_campknow1", 12.0), ("sqai_bustnade", 1.0),
    ("sqai_kamichance", 0.0), ("sqai_tbkami", 0.0),
    # Your delayed aim and throws still land
    ("sqai_hunternear", 60.0), ("sqai_nadekick", 1.0),
    ("sqai_throwbackreact0", 0.45), ("sqai_throwbackreact1", 0.70),
]
# A base value of 0 here means the feature is off: the help never turns it on.
LATCOMP_ZERO_OFF = {"sqai_urge", "sqai_urgelook"}


def latcomp_name(n):
    return n[len("sqai_"):][:1].upper() + n[len("sqai_") + 1:]


def latcomp_rows():
    """(cvar, default, target at LATCOMP_REF ms, lo, hi, is_int): validated against AI_MENU."""
    rows = {r[0]: r for r in preset_managed()}
    out = []
    for n, target in LATCOMP:
        assert n in rows, f"latcomp cvar {n} is not a preset-owned numeric setting"
        assert n not in [o[0] for o in out], f"duplicate latcomp cvar {n}"
        r = rows[n]
        d = r[1]
        assert not isinstance(d, bool), n
        preset_value_text(r, target)  # inside its range and on its slider step
        assert abs(target - d) > 1e-9, f"{n}: target equals the default"
        out.append((n, d, target, r[2], r[3], isinstance(d, int)))
    return out


def latcomp_lump():
    """Generated ZScript: SquadLatComp.*(target) is the value the code reads for the settings the
    High-ping help slider changes, for the player the marine is after (t's own sqai_pingcomp)."""
    out = ["// Generated by build.py from AI_MENU and LATCOMP. High-ping help, read per target player.",
           "// sqai_pingcomp is that player's ping in ms; each number is a setting's value at " + f"{LATCOMP_REF:g} ms,",
           "// reached by adding the same share of (target - default) times ping / " + f"{LATCOMP_REF:g},",
           "// kept inside the setting's own menu range.",
           "class SquadLatComp{",
           "\tstatic double Pct(actor t){ // the ping setting of the player t is",
           "\t\tif(!t||!t.player)return 0;",
           "\t\tint pn=t.PlayerNumber();",
           "\t\tif(pn<0||pn>=MAXPLAYERS||!playeringame[pn])return 0;",
           "\t\tlet cv=CVar.GetCVar('sqai_pingcomp',players[pn]);",
           f"\t\treturn cv?clamp(cv.GetInt(),0,{LATCOMP_MAX})/{LATCOMP_REF:.1f}:0.0;",
           "\t}"]
    for n, d, target, lo, hi, isint in latcomp_rows():
        fn = latcomp_name(n)
        if isint:
            body = f"return clamp(int(round({n} + ({target!r} - {d!r}) * SquadLatComp.Pct(t))), {lo}, {hi});"
        else:
            body = f"return clamp({n} + ({target!r} - {d!r}) * SquadLatComp.Pct(t), {float(lo)!r}, {float(hi)!r});"
        out.append(f"\tstatic {'int' if isint else 'double'} {fn}(actor t){{")
        if n in LATCOMP_ZERO_OFF:
            out.append(f"\t\tif({n}<=0)return {n};")
        out.append("\t\t" + body)
        out.append("\t}")
    out.append("\tstatic double V(string n,actor t){ // by name, for the gold value drawn on the option row")
    for n, d, target, lo, hi, isint in latcomp_rows():
        out.append(f'\t\tif(n=="{n}")return SquadLatComp.{latcomp_name(n)}(t);')
    out += ["\t\tlet cv=CVar.FindCVar(n);", "\t\treturn cv?cv.GetFloat():0;", "\t}"]
    out.append("\tstatic bool IsKnob(string n){ // a setting the High-ping help slider changes")
    for n, d, target, lo, hi, isint in latcomp_rows():
        out.append(f'\t\tif(n=="{n}")return true;')
    out += ["\t\treturn false;", "\t}", "}", ""]
    return "\n".join(out)


# Defaults saved by older configs. Hidden sqai_defaultsver records the newest set a config has been moved to.
# In each step a value equal to one of the old defaults moves to the current AI_MENU default; anything else is kept.
DEFAULTS_VERSION = 48
DEFAULT_MIGRATIONS = {1: {
    'sqai_adarmourheavy': (1.3,),
    'sqai_adarmourheavy2': (1.2,),
    'sqai_adarmourmix': (1.35, 2.0),
    'sqai_adarmourmix1': (1.15,),
    'sqai_adarmourmix2': (1.25,),
    'sqai_adclosemix': (1.35, 2.0),
    'sqai_adclosemix1': (1.15,),
    'sqai_adclosemix2': (1.25,),
    'sqai_adrobotmix': (1.3, 2.0),
    'sqai_adrobotmix2': (1.2,),
    'sqai_bfgfearless': (0.0,),
    'sqai_bfgpmags0': (5.0,),
    'sqai_bfgpmags1': (5.0,),
    'sqai_campfragchance': (4.0,),
    'sqai_campfrags0': (1.0,),
    'sqai_capbfg': (3.0, 5.0),
    'sqai_capper': (400.0,),
    'sqai_capsaw': (3.0, 5.0),
    'sqai_capsniper': (6.0,),
    'sqai_holddark': (1.0,),
    'sqai_holdfar0': (50.0,),
    'sqai_holdfar1': (140.0,),
    'sqai_holdlit': (0.4,),
    'sqai_holdmid0': (40.0,),
    'sqai_holdmid1': (100.0,),
    'sqai_holdnear0': (15.0,),
    'sqai_holdnear1': (40.0,),
    'sqai_holdsight0': (0.1,),
    'sqai_holdsight1': (0.2,),
    'sqai_jumpmax': (4.0,),
    'sqai_mags0': (4.0,),
    'sqai_mags1': (7.0,),
    'sqai_mrcampt2': (5.0,),
    'sqai_mrphitcool': (2.0, 10.0),
    'sqai_rmrockets0': (5.0,),
    'sqai_rmrockets1': (9.0,),
    'sqai_rocketbattle': (1.5,),
    'sqai_rocketfearless': (0.0,),
    'sqai_rocketpmags0': (5.0,),
    'sqai_rocketpmags1': (5.0,),
    'sqai_rockets1': (5.0,),
    'sqai_sgbattle': (1.5,),
    'sqai_sgfearless': (0.0,),
    'sqai_shadebattle': (1.5,),
    'sqai_shadefearless': (0.0,),
    'sqai_smgbattle': (1.5,),
    'sqai_smgfearless': (0.0,),
    'sqai_smgpmags1': (7.0,),
    'sqai_tbkamirange': (7.0,),
    'sqai_teamgl': (8.0,),
    'sqai_thunderbattle': (1.5,),
    'sqai_thunderfearless': (0.0,),
    'sqai_thunderpmags0': (1.0,),
    'sqai_thunderpmags1': (1.0,),
    'sqai_vulcbattle': (1.5,),
    'sqai_vulcfearless': (0.0,),
    'sqai_wndaway0': (5.0,),
    'sqai_wndaway1': (15.0,),
    'sqai_wndfar': (15.0,),
    'sqai_wndfarhp': (6.0,),
    'sqai_wndflee': (5.0,),
    'sqai_wndnearhp': (7.0,),
    'sqai_zerkrange': (50.0,),
    'sqai_zm66battle': (1.5,),
    'sqai_zm66fearless': (0.0,),
    'sqai_zm66pmags1': (7.0,),
    'sqai_bfghphi': (120.0,),
    'sqai_bfghplo': (90.0,),
    'sqai_rockethphi': (120.0,),
    'sqai_rockethplo': (90.0,),
    'sqai_sghphi': (120.0,),
    'sqai_sghplo': (90.0,),
    'sqai_shadehphi': (120.0,),
    'sqai_shadehplo': (90.0,),
    'sqai_smghphi': (120.0,),
    'sqai_smghplo': (90.0,),
    'sqai_sndist': (30.0,),
    'sqai_snview': (12.0,),
    'sqai_thunderhphi': (120.0,),
    'sqai_thunderhplo': (90.0,),
    'sqai_vulchphi': (150.0,),
    'sqai_zm66hphi': (120.0,),
    'sqai_zm66hplo': (90.0,),
}, 2: {
    'sqai_smokecarrysmg': (5.0,),
}, 3: {
    'sqai_tripset': (2.5,),
}, 4: {
    'sqai_bustsafe': (8.0,),
}, 5: {
    'sqai_bloodstay': (120.0,),
    'sqai_bloodstaym': (60.0,),
}, 6: {
    'sqai_wndrun': (5.0,),
}, 8: {
    'sqai_qrnormal': (0.0,),
}, 9: {}, 10: {
    'sqai_gasfind': (1.0,),
}, 11: {
    'sqai_snlock': (1.5,),
}, 12: {}, 13: {
    'sqai_lasersniper': (5.0,),
    'sqai_laserweapon': (1.5,),
}, 14: {
    'sqai_engfix': (5.0,),
    'sqai_engreplace': (10.0,),
    'sqai_engsetup': (3.0,),
}, 15: {
    'sqai_engcap': (5,),
}, 16: {
    'sqai_vulcflinch': (3.3203125,),
}, 17: {
    'sqai_quietfar': (18.0,),
    'sqai_healhear': (12.0,),
}, 18: {}, 19: {
    'sqai_revjetcool': (8.0,),
}, 20: {
    'sqai_revjetslide': (5.0,),
}, 21: {
    'sqai_painpanicsecs': (6.0,),
}, 22: {
    'sqai_babmashn': (6.0,),
    'sqai_babmashfast': (6.0,),
    'sqai_babflingspd': (30.0,),
    'sqai_babflingkill': (20.0,),
}, 23: {
    'sqai_painordersm': (4.0,),
}, 24: {
    'sqai_ssmarines': (0.0,),
}, 25: {
    'sqai_painchargem': (10.0,),
}, 26: {
    'sqai_adrobotgun2': (10.0,),
}, 27: {
    'sqai_engreplacelo': (4.0,),
    'sqai_engreplace': (6.0,),
    'sqai_engmax': (4,),
}, 28: {
    'sqai_engsmokerange': (18.0,),
}, 29: {
    'sqai_engevery': (60.0,),
}, 30: {
    'sqai_shadehplo': (100.0,),
    'sqai_shadehphi': (130.0,),
}, 31: {
    'sqai_engevery': (60.0,),
}, 32: {
    'sqai_imppouncecool': (8.0,),
}, 33: {
    'sqai_nssaw': (30,),
    'sqai_nshunter': (60,),
    'sqai_nsslayer': (60,),
    'sqai_nszm66': (60,),
    'sqai_nslib': (80,),
    'sqai_nsthunder': (80,),
    'sqai_nsrocket': (80,),
    'sqai_nsbfg': (80,),
    'sqai_nsboss': (90,),
    'sqai_nsvulc': (90,),
    'sqai_nsbronto': (120,),
    'sqai_nsblast': (100,),
    'sqai_nsother': (60,),
}, 34: {
    'sqai_nssmg': (5,),
    'sqai_nspistol': (7,),
    'sqai_nssaw': (40,),
    'sqai_nsbfg': (50,),
    'sqai_nsbronto': (50,),
    'sqai_nslib': (60,),
    'sqai_nsthunder': (60,),
    'sqai_nsrocket': (60,),
    'sqai_nsvulc': (60,),
    'sqai_nsbfghit': (60,),
    'sqai_nsboss': (80,),
    'sqai_nsblast': (80,),
    'sqai_ns355': (14,),
}, 35: {
    'sqai_smokeshot': (1.5,),
}, 36: {
    'sqai_snrunoff': (5.0,),
}, 37: {
    'sqai_shells0': (16,),
    'sqai_shells1': (28,),
}, 38: {
    'sqai_bfgbattle': (10.0,),
}, 39: {
    'sqai_bfghplo': (100.0,),
    'sqai_bfghphi': (130.0,),
    'sqai_rockethplo': (110.0,),
    'sqai_rockethphi': (140.0,),
}, 40: {
    'sqai_fleshhear': (15.0,),
    'sqai_exechear': (20.0,),
    'sqai_pinhear': (15.0,),
}, 41: {
    'sqai_nstele': (True,),
}, 42: {
    'sqai_cellarea': (200.0,),
}, 43: {
    'sqai_engsmokecd': (60.0,),
}, 44: {
    'sqai_snlock': (1.6,),
}, 45: {
    'sqai_boxarea': (50.0,),
    'sqai_boxpilerange': (5.0,),
    'sqai_boxrocket': (1.0,),
    'sqai_cellarea': (50.0,),
    'sqai_cellpilerange': (5.0,),
    'sqai_cellthunder': (1.0,),
}, 46: {
    'sqai_capbfg': (15.0,),
    'sqai_capsaw': (15.0,),
    'sqai_capsniper': (15.0,),
    'sqai_engcap': (15.0,),
}, 47: {
    'sqai_helpchance': (10.0,),
}, 48: {
    'sqai_smokewalk0': (8.0,),
    'sqai_smokewalk1': (4.0,),
}}
# Chances that used to be "1 in N" (or "in 50") and are "in 10" since step 18: name -> (new value from the old v, old defaults).
# Every saved value is converted once, set by the player or not; saved presets too (SquadPresets.Rescale).
RESCALE_STEP = 18
ONE_IN = "v<1?0:max(0.1,round(100./v)*0.1)"
RESCALED = {
    'sqai_fragdropn1': (ONE_IN, (15.0,)), 'sqai_fragdropn2': (ONE_IN, (25.0,)),
    'sqai_smokedropn': (ONE_IN, (10.0,)), 'sqai_smgsmokedropn1': (ONE_IN, (10.0,)), 'sqai_smgsmokedropn2': (ONE_IN, (0.0,)),
    'sqai_gasdropn': (ONE_IN, (10.0,)), 'sqai_engderpdrop': (ONE_IN, (3.0,)), 'sqai_painpanicin': (ONE_IN, (3.0,)),
    'sqai_bustdrop': ("round(v*2)*0.1", (1.0,)),
}
# Steps that also copy a setting into the ones split from it.
DEFAULT_COPIES = {12: SPAWN_SPLIT}
# Same for per-player settings (AI_MENU_USER): every PC moves its own, progress in config-only sqai_userdefaultsver.
USER_DEFAULTS_VERSION = 1
USER_DEFAULT_MIGRATIONS = {1: {
    'sqai_thermglow': (True,),
}}

# Thermal goggles' heat glints (misc/thermal.zs SquadThermalGlint): floor flats that reflect heat like a dull mirror
# (liquids, metal plates, tech tiles, light panels).
THERM_SHINY = (["FWATER%d" % i for i in range(1, 5)] + ["SWATER%d" % i for i in range(1, 5)] + ["NUKAGE%d" % i for i in range(1, 4)]
               + ["BLOOD%d" % i for i in range(1, 4)] + ["SLIME%02d" % i for i in range(1, 17)] + ["GATE%d" % i for i in range(1, 5)]
               + ["FLAT14", "FLAT20", "FLAT22", "FLAT23", "FLOOR4_8", "STEP1", "STEP2", "TLITE6_1", "TLITE6_4", "TLITE6_5",
                  "TLITE6_6", "CONS1_1", "CONS1_5", "CONS1_7", "COMP01"])


def shiny_lump():
    """Generated ZScript: SquadShinyFloors.Shiny(flat) for the heat glints."""
    names = ",".join('"%s"' % n for n in THERM_SHINY)
    return ("// Generated by build.py THERM_SHINY: floors that reflect heat (thermal goggles' glints).\n"
            "class SquadShinyFloors{\n\tstatic const string NAMES[]={" + names + "};\n"
            "\tstatic bool Shiny(TextureID t){\n\t\tif(!t.IsValid())return false;\n\t\tstring n=TexMan.GetName(t).MakeUpper();\n"
            "\t\tfor(int i=0;i<SquadShinyFloors.NAMES.size();i++)if(n==SquadShinyFloors.NAMES[i])return true;\n\t\treturn false;\n\t}\n}\n")

# Menu tooltips (UZDoom shows them under the selected item). Keys: one or more cvar names split by spaces. Every AI_MENU page setting needs one (top-menu ones get none).
_TIPS = {
    "sqai_nsstrict": "Locked doors, switch doors, walls that open later and high ledges count as open when the distance is measured, so enemies behind them only hear shots that carry that far. Off: they hear every shot whose sound reaches them. Enemies in closets you can never get into always do.",
    "sqai_nstele": "Enemies in closets you can never walk into, with a teleporter out, hear a shot as if they stood where the teleporter comes out: they wake when you fire near that spot. Off: they hear every shot whose sound reaches them, however far their exit is from you.",
    "sqai_nssmg": "Straight distance at which enemies hear it, if the shot makes a noise at all. Enemies in places you can't walk to always hear it. 0 = no limit.",
    "sqai_nspistol": "Straight distance at which enemies hear it, if the shot makes a noise at all. Enemies in places you can't walk to always hear it. 0 = no limit.",
    "sqai_ns355": "Straight distance at which enemies hear it, if the shot makes a noise at all. Enemies in places you can't walk to always hear it. 0 = no limit.",
    "sqai_nssaw": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nshunter": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsslayer": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nszm66": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nslib": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsthunder": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsscatter": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsrocket": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsbfg": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsboss": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsvulc": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsbfghit": "Walking distance from where the ball goes off. 0 = no limit.",
    "sqai_nsblast": "Walking distance from the blast. Frags, rockets, launched grenades and door busters. 0 = no limit.",
    "sqai_nsbronto": "Walking distance at which enemies hear it. Always heard within 20 m in a straight line, and by enemies in places you can't walk to. 0 = no limit.",
    "sqai_nsvoice": "Walking distance. Straight distance if an enemy can see you, or if there is no way to walk to it. 0 = no limit.",
    "sqai_nscough": "Walking distance. Straight distance if an enemy can see you, or if there is no way to walk to it. 0 = no limit.",
    "sqai_nsother": "Walking distance. Guns from other mods. A shorter limit of their own still counts. 0 = no limit.",
    "sqai_learn": "Enemies stop walking into a place where others just died. They take another way in, or wait out of sight and go in as a group. Forgotten after 60 s without a death or once you move 15 m away. Babuins, Lost Souls, Revenants, Ninja Pirates, Cyberdemons, Masterminds and Chainsaw marines never learn.",
    "sqai_learnn": "Deaths within 5 m and 60 s before the others stop walking in.",
    "sqai_learnwait0 sqai_learnwait1": "How long they wait before the next group goes in. Starts over with every death there.",
    "sqai_learngroup": "How many go in together after the wait.",
    # First sight
    "sqai_sight0 sqai_sight1": "How long a marine takes to shoot after it first sees you.",
    "sqai_heavysight": "Added to the reaction time of Vulcanette and Rocket marines.",
    "sqai_doorshut": "Marines running from you (hurt, panicking, falling back, or going to cover or to reload) shut the door they came through.",
    "sqai_wake": "Marines that haven't noticed you wake when your bullets land near them or they see a teammate fighting or killed. Off = they only wake the usual way.",
    "sqai_wakebullet": "How close your bullet has to pass or land.",
    "sqai_wakeseen": "Needs a clear line of sight to the teammate.",
    "sqai_qrnormal": "Most marines snap off a quick shot when they spot you. This is the chance one doesn't. Reality has its own setting.",
    "sqai_realqr": "Most marines snap off a quick shot when they spot you. This is the chance one doesn't.",
    "sqai_realaimnear": "How long a marine steadies its aim before firing when you are 2 m away or closer.",
    "sqai_realaimfar": "How long a marine steadies its aim before firing when you are 40 m away. Scales with distance in between.",
    "sqai_realaim100": "How long a marine steadies its aim before firing when you are 100 m away. Rises steadily from the 40 m time.",
    "sqai_realaim200": "How long a marine steadies its aim before firing when you are 200 m away or farther. Rises steadily from the 100 m time.",
    "sqai_aimtrack": "The gun follows you while a marine steadies its aim. Off = it aims at where you were when it started.",
    "sqai_realturn": "Marines turn to face you faster than on other difficulties.",
    "sqai_nadeshoot": "Skips its reaction time, cover and flanking to shoot you.",
    "sqai_urge": "A marine that sees you but holds its fire gets a rising chance to shoot every half second, up to certain after this long. 0 = off.",
    "sqai_urgelook": "Replaces the time above while you look toward the marine.",
    "sqai_urgecone": "How close your view has to point at the marine to count as looking its way.",
    "sqai_urgenear": "Marines within this distance use the times above. Farther ones wait longer.",
    "sqai_urgefar": "Every this many metres past the distance above adds the full wait once more.",
    "sqai_hunternear": "How far off a Hunter marine's aim is when you are closer than 10 m. 100 = same as at longer range, lower = more accurate.",
    # Ambush on hearing you
    "sqai_holddark": "Chance a marine that hears you but can't see you waits in ambush, when it stands in a dark room.",
    "sqai_holdlit": "Chance a marine that hears you but can't see you waits in ambush, when it stands in a lit room.",
    "sqai_holddarklight": "Light runs from 0 (black) to 255 (full).",
    "sqai_holdsight0 sqai_holdsight1": "How fast a waiting marine shoots once you walk into view.",
    "sqai_holdneard": "Distance from you to the waiting marine.",
    "sqai_holdnear0 sqai_holdnear1": "How long it waits before it comes looking, when you are close.",
    "sqai_holdmidd": "Past this distance you count as far away.",
    "sqai_holdmid0 sqai_holdmid1": "How long it waits before it comes looking, when you are further away.",
    "sqai_holdfar0 sqai_holdfar1": "How long it waits before it comes looking, when you are far away.",
    # Rushing you
    "sqai_rushchance": "Chance a marine that hit you charges your position when you duck out of sight.",
    "sqai_rushwindow": "Time after the hit in which ducking out of sight can start a rush.",
    "sqai_rushtime0 sqai_rushtime1": "After this it fights normally again.",
    "sqai_rushspeed": "How fast it runs during a rush.",
    "sqai_rtcover": "With no hiding spot in a straight line, marines go round corners and through doorways to flee, or to reload when you can see them. Off = straight lines only.",
    "sqai_bust": "A marine chasing you while you are hurt, or right after hitting you, can blow up a shut door in its way and rush through. Never key doors or lifts.",
    "sqai_doorbust sqai_doorgas sqai_doornone": "What a chasing marine does at a shut door: blow it up, throw tear gas through it, or just open it. A higher weight is picked more often. High, shaken and broken morale have their own on the Morale tactics page.",
    "sqai_bustcarry": "Rolled for each marine.",
    "sqai_bustdrop": "0 = never.",
    "sqai_bustwindow": "After hitting you, it can blow doors open if you got out of its sight within this long.",
    "sqai_busthp": "At or below this health, marines blow doors open to chase you even without a recent hit.",
    "sqai_bustsafe": "How far it backs away from the door. It waits for teammates to get clear too.",
    "sqai_bustheard": "Sets it off early if it hears you this close to the other side of the door. 0 = off.",
    "sqai_bustmonsters": "Monsters within 10 m that notice a planted buster back off until it goes off. Babuins never notice one.",
    "sqai_bustnade": "Chance it throws a frag through the hole before rushing in.",
    "sqai_huntchance": "Chance a marine that saw you hurt, or just hit you, hunts you down when it loses sight of you. Rolled once each time.",
    "sqai_huntrecruit": "The marine that starts a hunt brings teammates it can see within this distance.",
    "sqai_huntmax": "How many teammates the marine that starts a hunt can bring.",
    "sqai_rttele": "Marines plan their way through teleporters when chasing, flanking or helping. Off = a teleporter is plain floor to them. They don't look for it or walk round it, and get sent if they step on it. Other enemies have their own setting under All enemies.",
    "sqai_rtchase": "When you are out of sight behind walls, it goes through doors, lifts and teleporters to where it last knew you were. Off = it runs straight at that spot.",
    "sqai_rushnocover": "Counts from the end of the rush.",
    "sqai_boomdelay0 sqai_boomdelay1": "Wait before its next grenade or rocket after one hits you.",
    "sqai_shove": "Chance a marine within arm's reach shoves you and follows up with a quick shot. Otherwise it punches.",
    "sqai_shovecd0 sqai_shovecd1": "Wait between shoves.",
    "sqai_shovepunch": "Chance it punches you if you get close again before it can shove. Otherwise it shoves anyway.",
    "sqai_fleshhear": "Walking distance at which marines hear you use Second Flesh.",
    "sqai_fleshchance": "Chance a marine that hears you use Second Flesh rushes you. Chainsaw marines always do.",
    "sqai_exec": "A marine that sees or hears you go down runs in and shoots you up close, if nothing else threatens it.",
    "sqai_exechear": "Walking distance at which marines hear you go down.",
    "sqai_downaim": "A marine that sees you down takes longer to aim, then puts every bullet into your body.",
    "sqai_downwind": "How long it aims at you while you are down before it fires.",
    "sqai_teabag": "Chance after you die.",
    "sqai_rtexec": "When you go down behind walls, it goes through doors, lifts and teleporters to finish you off. Off = it runs straight at you.",
    # Dodging your aim
    "sqai_noback": "While you look within this many degrees of a fighting marine, it keeps facing you. It can still turn to run away, take cover, reload or help a teammate. 0 = off.",
    "sqai_dodgerange": "Marines farther away than this ignore your aim.",
    "sqai_dodgecone": "How close your crosshair has to be to the marine. Higher = it notices more easily.",
    "sqai_dodgedelay": "How long your aim has to stay on it before it notices.",
    "sqai_dodgefirst0 sqai_dodgefirst1 sqai_dodgesmgfirst0 sqai_dodgesmgfirst1":
        "Chance it sidesteps the moment it notices your aim. Each marine rolls its own.",
    "sqai_dodgethen0 sqai_dodgethen1 sqai_dodgesmgthen0 sqai_dodgesmgthen1": "Chance to dodge again every half second while your aim stays on it.",
    "sqai_dodgerise0 sqai_dodgerise1 sqai_dodgesmgrise0 sqai_dodgesmgrise1": "Added to the half-second dodge chance for each second your aim stays on it.",
    "sqai_dodgem0 sqai_dodgem1 sqai_dodgesmgm0 sqai_dodgesmgm1": "How far one dodge moves it.",
    "sqai_dodget0 sqai_dodget1 sqai_dodgesmgt0 sqai_dodgesmgt1": "Shorter = a quicker sidestep.",
    "sqai_dodgewait0 sqai_dodgewait1": "Wait between dodges.",
    # Fighting from cover
    "sqai_coverrange": "How far it looks for cover while fighting you.",
    "sqai_coverengaged": "It doesn't look for cover if it last saw you longer ago than this.",
    "sqai_coverleash": "How far it moves around once in cover.",
    "sqai_coverforgetnm0 sqai_coverforgetnm1": "How long it stays in cover without seeing you before it comes looking, at normal morale.",
    "sqai_coverforgethi0 sqai_coverforgethi1": "How long it stays in cover without seeing you before it comes looking, at high morale.",
    "sqai_coverforgetlow0 sqai_coverforgetlow1": "How long it stays in cover without seeing you before it comes looking, when shaken.",
    "sqai_coverforgetbr0 sqai_coverforgetbr1": "How long it stays in cover without seeing you, when broken. Broken marines don't search for you afterwards.",
    # Searching for you
    "sqai_search": "When your last known spot turns out empty, some marines guard it and the rest check the rooms around it.",
    "sqai_srchgroup": "Marines hunting you this close to your last known spot join the search.",
    "sqai_srchguard": "How many of the group stay to guard your last known spot. At least one always searches.",
    "sqai_srchreach": "How far from your last known spot they check rooms. Once all are checked they go this much farther.",
    "sqai_srchlook": "How long it looks round in each room.",
    "sqai_srchbust": "Follows the same door buster rules as chasing you.",
    "sqai_srchgas": "A searching marine with tear gas throws it into a room with only one way out (doors don't count), waits outside with its gun on the entrance and goes in when the gas is gone. 0 = never.",
    "sqai_srchgascamp": "Added to the chance of a dead end or small room you camped in before or were last seen heading for.",
    "sqai_srchgassm": "A searching marine with tear gas throws it into a small roofed room with more than one way out, then moves on. Nobody searches that room till the gas is gone. 0 = never.",
    "sqai_srchgassmm": "Bigger rooms are never gassed this way. Dead ends have their own limit.",
    "sqai_srchhi0 sqai_srchhi1": "How long a marine with high morale searches before it gives up.",
    "sqai_srch0 sqai_srch1": "How long a marine with normal morale searches before it gives up.",
    "sqai_srchlow0 sqai_srchlow1": "How long a shaken marine searches before it gives up.",
    "sqai_srchstay": "How many stay where the search ended. The rest walk back to where they lost you.",
    "sqai_bloodtrail": "Marines that see your fresh blood follow it from drop to drop. Needs Blood from wounds stays on the floor (Miscellanea > Items and map).",
    "sqai_bloodfresh": "Marines ignore blood older than this.",
    "sqai_bloodsee": "Needs a clear line of sight to the blood.",
    "sqai_srchbody": "A marine that sees the body of a teammate you killed wakes up and searches for you.",
    "sqai_srchrecruit_on": "Idle teammates the searchers see join the search.",
    "sqai_srchrecruit": "How close an idle teammate has to be to be brought along.",
    "sqai_srchsleep": "Off = only awake idle teammates join.",
    "sqai_peek0 sqai_peek1": "How long it waits in cover before peeking out.",
    "sqai_peekrange": "How far it steps out of cover to peek.",
    "sqai_gunside": "Shots come from its gun, so it can lean just the gun round a corner, on either side. Off = shots come from its middle, as in HD.",
    "sqai_wallm": "It holds fire when a wall or ledge this close blocks its shot, and steps up to 3 m toward you to clear it. 0 = off.",
    "sqai_reloadcover": "If you can see it reload, it first runs to a hidden spot this close. 0 = off.",
    "sqai_lone": "A marine in cover with no teammate near stops peeking, rushing and flanking, but shoots if you walk into view. It comes out when other monsters fight you.",
    "sqai_lonenear": "A teammate this close means it isn't alone.",
    "sqai_lonemax": "After this long it fights normally, and won't hide alone again for 20 s.",
    "sqai_lonebrave": "How long you have to fight other monsters in a row before it comes out.",
    "sqai_lonehear": "You or the monster you fight must be this close to the hiding marine.",
    "sqai_sup": "Shooting near a marine makes it run to cover and stay there, only firing if you show up in its view.",
    "sqai_supr": "How close your bullets have to pass or land.",
    "sqai_supbuild": "How long you have to keep firing near it. Pauses over half a second reset it.",
    "sqai_supquiet": "How long it stays pinned after you stop firing near it.",
    "sqai_lof": "Marines out of your sight won't walk into your view while you fire. Fleeing, wounded and berserk ones still do.",
    "sqai_lofquiet": "Covers short pauses between your bursts.",
    "sqai_lofrange": "Marines farther away than this don't wait.",
    "sqai_lofmax": "After this long it walks on, and won't wait again for 10 s.",
    "sqai_tacreload": "In a quiet moment it swaps a part-used mag for its fullest spare. All the conditions below must be met.",
    "sqai_tacunseen": "Time since it last saw you.",
    "sqai_tacquiet": "Time since it last fired.",
    "sqai_tacshot": "Time since you last shot at it.",
    "sqai_tacnear": "Closer than this it doesn't swap mags.",
    "sqai_tacfull": "7.5 = under three quarters full.",
    # Teamwork
    "sqai_tellrange": "A marine shooting at you tells teammates this close where you are. 0 = off.",
    "sqai_tellhops": "1 = only teammates near the shooter are told, 2 = they pass it on once more.",
    "sqai_tellmax": "The most teammates one shout reaches.",
    "sqai_tellcd": "Wait between shouts from the same marine.",
    "sqai_cfrange": "When a teammate reloads, heals or flees, one marine this close fires bursts at your last spot. 0 = off.",
    "sqai_cfgap0 sqai_cfgap1": "Pause between covering fire bursts.",
    "sqai_helprange": "A marine out of your sight goes to help a downed teammate this close. 0 = off.",
    "sqai_helpchance": "Rolled once for each downed teammate. Other morale levels use the Morale tactics page.",
    "sqai_helpwait": "How long it waits before it starts treating.",
    "sqai_helpdose": "How long it treats each wound.",
    "sqai_helpstim": "After treating, it uses one of its own stims to get the teammate up.",
    "sqai_helpgiveup": "Stops the trip if it gets no closer for this long.",
    "sqai_rthelp": "It goes through doors, lifts and teleporters to reach a downed teammate. Off = it runs straight there and gives up at walls.",
    "sqai_flankrange": "A marine goes round to your side while a teammate this close can see you. 0 = off.",
    "sqai_flankchance": "Rolled each time it tries.",
    "sqai_flankwait": "Wait between tries.",
    "sqai_flankwalk": "Longest walk in the open to get round you.",
    "sqai_flankangle": "How far round you it tries to come from, measured from its teammate's line to you.",
    "sqai_flanklast": "After losing you, it still flanks the spot where it last saw you for this long. 0 = off.",
    "sqai_flankshoot": "Rolled about once a second on the way: it stops for a burst when it has a clear shot. 0 = never.",
    "sqai_flankpincer": "The nearest free teammate goes round your other side. Off = only one marine flanks.",
    "sqai_rtflank": "With no way round you in the open, it takes side corridors, doors, lifts and teleporters. Off = open ground only.",
    "sqai_rtflankwalk": "Longest walk round corners and through doors to get to your side.",
    "sqai_sidestep": "Off = it holds fire instead.",
    "sqai_barrel": "Shoots an explosive barrel near you, unless it or a teammate is too close to it.",
    "sqai_barrelr": "How close you have to be to the barrel. The blast reaches 7 m, the fire 3.5 m.",
    "sqai_sidecorpse": "When you hide behind a big corpse (Baron, Cacodemon, Mancubus), it steps aside to shoot past it.",
    "sqai_leash": "While it sees you it stays this close to its spot instead of charging in. 0 = off.",
    "sqai_teamgl": "It won't fire if the shot would land this close to a teammate.",
    "sqai_teamfrag": "It won't throw if the frag would land this close to a teammate.",
    # Wounded marines
    "sqai_wounded": "Off = badly hurt marines fight on.",
    "sqai_wndcool": "Each hit on a badly hurt marine can make it flee or stim. This is the wait between those rolls. A hit in between gets its roll when the wait is over, a light hit doesn't start it.",
    "sqai_wndfar": "Past this distance the You far away settings apply, closer the You close ones.",
    "sqai_wndfarhp": "5 = below half health. Used when you are far away.",
    "sqai_wndflee": "Chance a badly hurt marine runs when you are far away. With nowhere to run it stims instead.",
    "sqai_wndbraven": "With this many teammates close it never runs, only stims and fights.",
    "sqai_wndbraver": "How close those teammates have to be. 0 = off.",
    "sqai_wndfleet0 sqai_wndfleet1": "A panicking marine you can still see after this long stops running and fights.",
    "sqai_wndhidden": "How long it has to be out of your sight to count as escaped.",
    "sqai_wndrun": "Longest it runs before it heals or turns to fight. It only flees if it can reach a hidden spot in this time. 0 = no limit.",
    "sqai_wndcorner": "A fleeing marine that gets no farther from you for this long stops to heal or fight. 0 = never.",
    "sqai_wndshoot": "Rolled once a second while you can see it: it turns, fires one burst and runs on. Panicking marines never do.",
    "sqai_wndaway0 sqai_wndaway1": "How much farther it goes after escaping, before it heals.",
    "sqai_mrshow": "Shown at the top right: green = high, white = normal, yellow = shaken, red = broken. Allies get a second line.",
    "sqai_mrstart": "All marines share one morale. 8 and up is high, 4 and up normal, 2 and up shaken, under 2 broken.",
    "sqai_mrhighdrop sqai_mrhighdropt": "Morale at 8 or above slowly drops back toward normal. Normal morale doesn't drift.",
    "sqai_mrlowrise sqai_mrlowriset": "Morale under 4 slowly climbs back to the map's start level, minus what kill count steps took.",
    "sqai_mrcalm": "After this long with nothing changing it, allied morale drifts back to its starting level.",
    "sqai_mrdrift": "How fast allied morale drifts back after a quiet spell.",
    "sqai_mrkill": "Lost when a tenth of the living marines die in view of another marine. One death costs its share, at most half of this.",
    "sqai_mrkillu": "Lost when a tenth of the living marines die with no other marine seeing it. One death costs its share, at most half of this.",
    "sqai_mrkillpct": "Marine morale drops each time the map's kill count passes another step. 25 = at 25, 50, 75 and 100 percent. 0 = off.",
    "sqai_mrkillpen": "Lost at each step and never regained on this map.",
    "sqai_mrseen": "Needs a clear view of the body.",
    "sqai_mrdown": "Lost when a tenth of the living marines are knocked down. One knockdown costs its share, at most half of this.",
    "sqai_mrnear": "Lost when your bullet or a frag fragment just misses a marine. At most once every half second per marine.",
    "sqai_mrfx": "At high morale marines attack more, shaken and broken ones fight more defensively. Off = morale is only shown.",
    "sqai_mrrush0 sqai_mrrush2 sqai_mrrush3": "Chance to chase you after hitting you, when you duck out of view. Normal morale uses the Rushing you page.",
    "sqai_mrpinrush0 sqai_mrpinrush2 sqai_mrpinrush3": "Chance to rush you when it hears you pull a pin close by, otherwise it runs. Normal morale uses the Grenades page.",
    "sqai_mrflank0 sqai_mrflank2 sqai_mrflank3": "Rolled each time it tries. Normal morale uses the Teamwork page.",
    "sqai_mrhose0 sqai_mrhose2 sqai_mrhose3": "Only for marines with full-auto guns. Normal morale uses the Guns page.",
    "sqai_mrexec": "They shoot you from where they are instead of running up to finish you.",
    "sqai_mrcover2 sqai_mrcover3": "Never less than the normal cover range.",
    "sqai_mrpeek2 sqai_mrpeek3": "How long it peeks with nothing to shoot. Normal morale is 3 s.",
    "sqai_mrpeekswap": "Shaken and broken marines peek from a different side of their cover when they can.",
    "sqai_mrcf2 sqai_mrcf3": "How far away it can give covering fire. Never less than the normal range.",
    "sqai_mrcfn2 sqai_mrcfn3": "The most marines giving covering fire to the same teammate at once.",
    "sqai_mrdbust0 sqai_mrdbustmax sqai_mrdbust2 sqai_mrdbust3 sqai_mrdgas0 sqai_mrdgasmax sqai_mrdgas2 sqai_mrdgas3": "Weights for what a chasing marine does at a shut door, by morale. Normal morale uses the Door busters settings.",
    "sqai_mrhold2 sqai_mrhold3": "Multiplies the chance to wait in ambush.",
    "sqai_mrcamp2 sqai_mrcamp3": "Chance to throw a frag at a spot you stay in. Normal morale uses the Grenades page.",
    "sqai_mrcampt2 sqai_mrcamptx2 sqai_mrcampt3 sqai_mrcamptx3": "How long you have to stay in one spot before they throw.",
    "sqai_mrdodge2 sqai_mrdodge3": "Multiplies the chance to dodge.",
    "sqai_mrrl2 sqai_mrrl3": "How far it runs to reload out of your sight. Never less than the normal range.",
    "sqai_mrfb": "Shaken and broken marines back away to cover while shooting when you push in or kill a teammate near them. They also do this instead of fleeing when hurt or panicking.",
    "sqai_mrfb2 sqai_mrfb3": "Rolled when you get close or a teammate dies near it, at most every 2 s.",
    "sqai_mrfbnear": "It has to see you.",
    "sqai_mrfbkill": "It has to see the teammate die.",
    "sqai_mrfbrange": "How far it looks for cover to fall back to.",
    "sqai_mrfbfar": "How much farther from you the cover has to be than the marine is.",
    "sqai_mrfbteam": "Picks cover this close to a teammate first.",
    "sqai_mrfbwalk": "Longest walk to cover in other rooms when there is none in a straight line. 0 = straight back only.",
    "sqai_mrfbspeed": "How fast it backs away.",
    "sqai_mrfbcool": "Wait between fall backs.",
    "sqai_mryell": "Shaken and broken marines call out while you can see them, or when a teammate dies near them. 0 = never.",
    "sqai_mrrg": "Shaken and broken marines that are alone and out of your sight walk to the nearest teammate.",
    "sqai_mrrgnear": "A teammate this close means it isn't alone.",
    "sqai_mrrgfar": "Longest walk to reach a teammate. Groups of 2 or more are picked first.",
    "sqai_mrrgseen": "It knows where teammates it saw this recently are.",
    "sqai_mrrgshout": "It always knows where teammates this close are.",
    "sqai_mrrgsteps": "Teammates it knows of tell it about the ones they know. 0 = only the ones it saw or heard itself.",
    "sqai_mrhelp0 sqai_mrhelp2 sqai_mrhelp3": "Rolled once for each downed teammate. Normal morale uses the usual setting.",
    "sqai_mrstim0": "Chance a wounded marine stims and keeps fighting.",
    "sqai_mrpanic0 sqai_mrpanic2 sqai_mrpanic3": "Chance to panic when it sees 2 marines die quickly. Normal morale uses the Wounded marines page.",
    "sqai_mrpstep0 sqai_mrpstep2 sqai_mrpstep3": "Added to the panic chance for each further quick kill.",
    "sqai_mrzerk3 sqai_mrzerkv3": "Chance to go berserk when badly hurt. Other morale levels use the Wounded marines page.",
    "sqai_mrminor": "The most morale that close calls, and allies hitting monsters, can move per second.",
    "sqai_mrnearr": "How close to a marine's body the bullet has to pass.",
    "sqai_mrpknock": "Hostile marines gain this when any player is knocked down.",
    "sqai_mrpdead": "Hostile marines gain this when any player dies.",
    "sqai_mrphit": "Hostile marines gain this when any monster's hit gives you a bleeding wound or burn.",
    "sqai_mrphitarmor": "Hostile marines gain this when any monster hits you without wounding you.",
    "sqai_mrphitcool": "Further hits on you count again after this long.",
    "sqai_mrallypdown": "Allied marines lose this when you are knocked down or die.",
    "sqai_mrallyhit": "Counts at most once every half second.",
    "sqai_wild": "Chance a marine hit while shooting holds the trigger down as its gun swings to one side. It can hit teammates. 0 = off.",
    "sqai_wild0": "Shortest time a wild spray lasts.",
    "sqai_wild1": "Longest time a wild spray lasts.",
    "sqai_wildarc": "The most the gun swings during a spray.",
    "sqai_panic": "Chance a marine that sees 2 others die quickly runs away or to cover. Fearless and selfish marines never do. 0 = off.",
    "sqai_panicstep": "Added for each further quick kill.",
    "sqai_panicwin": "Longest time between kills.",
    "sqai_panicr": "It has to see the body.",
    "sqai_wndnearhp": "5 = below half health. Used when you are close.",
    "sqai_wndstim": "Chance a badly hurt marine stims and keeps fighting when you are close.",
    "sqai_wndfearstim": "Fearless marines only, at any distance.",
    "sqai_wndwait": "How long it has to go without seeing you, hearing you come closer or being hit by you or your robots. One that ran heals as soon as it is there. Also how long a healing pause lasts. It stims if it would bleed out first.",
    "sqai_quiethp": "A wound that stopped bleeding is only treated below this health. 5 = half.",
    "sqai_quietfar": "If you are closer than this, it moves away out of your sight before healing.",
    "sqai_healhear": "It stops healing, moves farther away out of your sight and goes on there. Stays only if it would bleed to death on the way. 0 = off.",
    "sqai_healdeath": "Same as hearing you. Farther deaths in view, or unseen within 5 m, only make it pause. 0 = off.",
    "sqai_stims": "Each marine carries this many.",
    "sqai_stimheal": "Health per second.",
    "sqai_stimtime": "How long one stim heals.",
    "sqai_stimnopain": "How long a stimmed marine doesn't flinch when hit.",
    "sqai_zerkhp": "A bleeding marine below this health may go berserk: it drops its guns, heals to full and charges you with its fists. 5 = half.",
    "sqai_zerkrange": "It also has to see you.",
    "sqai_zerkroll": "Wait between berserk rolls.",
    "sqai_zerkchance": "Per roll, for all but Vulcanette, Rocket and BFG marines. BFG marines never go berserk.",
    "sqai_zerkchance2": "Per roll.",
    "sqai_zerktime0 sqai_zerktime1": "A berserk marine dies after this long.",
    "sqai_zerkpunch": "How hard its punches hit.",
    # Grenades
    "sqai_fp": "When you stay somewhere it can't easily walk to, it goes to a spot nearby where it can shoot at you.",
    "sqai_fpfar": "You count as out of reach when the walk to you is this much longer than the straight line, or there is no way on foot.",
    "sqai_fpafter": "How long you have to stay put before it looks for a firing spot.",
    "sqai_fpwalk": "Longest walk to a firing spot.",
    "sqai_fpmaxt": "It only picks firing spots it can run to within this long.",
    "sqai_fpstagger": "Marines near each other go one at a time, this long apart. 0 = all at once.",
    "sqai_fpcover": "How long it stays in cover without a shot at you before it moves to a firing spot. 0 = never. Other morale levels are on the Morale tactics page.",
    "sqai_mrfpcover0": "How long it stays in cover without a shot at you. 0 = never leaves for a firing spot.",
    "sqai_fphide": "At normal morale it only walks to a firing spot in your view if there is no hidden way to one. High morale always takes the best spot.",
    "sqai_mrfphide": "If the way there is in your view they stay where they are.",
    "sqai_mrfpcover2 sqai_mrfpcover3": "How long it stays in cover without a shot at you. 0 = never leaves for a firing spot.",
    "sqai_mrfpburst": "Shaken and broken marines in cover now and then fire a burst at where they last saw you.",
    "sqai_fphold": "Leaves its firing spot after this long without seeing you.",
    "sqai_fpgap0 sqai_fpgap1": "How often it fires at where it last saw you from its firing spot.",
    "sqai_campfragchance": "Chainsaw and BFG marines never carry frags. Engineers always carry 2, unless this is 0.",
    "sqai_gasmarines": "Some marines carry a tear gas grenade instead of frags and throw it when you camp or hide behind a door. Needs tear gas grenades on.",
    "sqai_gascarry": "For marines that carry grenades. Shotgun and SMG marines have their own chance below.",
    "sqai_gascarrysg": "Shotgun marines use this instead of the chance above.",
    "sqai_gascarrysmg": "SMG marines use this instead of the chance above.",
    "sqai_gasmin sqai_gasmax": "Distance from the marine to your spot.",
    "sqai_smokecarry": "For marines that carry grenades. SMG marines have their own chance below. Needs smoke grenades on.",
    "sqai_smokecarrysmg": "SMG marines use this instead of the chance above.",
    "sqai_smokeuse": "They throw smoke to run away, to hide a fleeing teammate, and before rushing you. Off = they carry and drop it but never throw it.",
    "sqai_smokeflee": "Chance it throws smoke toward you when it starts running away in your view.",
    "sqai_smokecover": "Chance it throws smoke between you and a teammate running away in your view. It must be within covering fire range.",
    "sqai_smokerush": "Chance it throws smoke in front of you and waits 2 s for it before rushing. Only when you are 10 m or more away.",
    "sqai_smokemin": "Marines closer to you than this don't throw smoke.",
    "sqai_smokewalkm": "Marines farther than this from the smoke can hiding you don't roll to walk in. After wounding you they come from any distance.",
    "sqai_smokewalk0 sqai_smokewalk1": "Chance a marine that lost you in smoke walks through it after you, or goes in to look while searching (one at a time). Rolled every 5 s. Shaken and broken marines never do.",
    "sqai_smokeboom": "Chance shaken and broken marines that lost you in smoke fire a grenade or rocket, or throw a frag, at your last known spot. Rolled every 3 s.",
    "sqai_smokeshot": "Chance per second that a marine fires a blind burst into the smoke at your last known spot.",
    "sqai_smokeshothear": "Same chance for 2 s after a marine heard your footsteps or shots. Used when it is higher than the one above.",
    "sqai_smokehunt": "While you are bleeding or under half health, marines that saw you hurt in the last 10 s walk through smoke after you at any morale.",
    "sqai_smokegroup sqai_smokegroupr": "At map start, a group of at least this many marines always has one smoke grenade. 0 = off.",
    "sqai_fragdropn1": "Only frags it hasn't thrown.",
    "sqai_fragdropn2": "Only frags it hasn't thrown. It drops one or two, never three.",
    "sqai_smokedropn": "Only if it hasn't thrown it. 0 = never. SMG and sniper marines have their own settings.",
    "sqai_smgsmokedropn1": "Only if it hasn't thrown it. 0 = never.",
    "sqai_smgsmokedropn2": "Even if it threw its own. 0 = never.",
    "sqai_gasdropn": "Only if it hasn't thrown it. 0 = never.",
    "sqai_campfrags0 sqai_campfrags1": "For marines that carry frags.",
    "sqai_camprad": "You count as camping while you stay this close to one spot.",
    "sqai_campouter": "A spot you leave stays remembered while you are within this distance of it.",
    "sqai_camplinger": "How long a spot is remembered once you are past the outer circle. Come back in time and your camping time there carries on.",
    "sqai_campknow0 sqai_campknow1": "How long you have to camp before it starts rolling to throw a frag.",
    "sqai_camproll": "Wait between throw rolls.",
    "sqai_campchance": "Chance per roll.",
    "sqai_campmin": "It won't throw from closer than this.",
    "sqai_campmax": "It won't throw from farther than this.",
    "sqai_blurnade": "Chance per roll to throw a frag at where it last glimpsed you while you are blurred.",
    "sqai_blurroll": "Wait between throw rolls at blurred you.",
    "sqai_tripwire": "Marines running from you or waiting in cover may set a tripwire across a doorway or narrow corridor, using a frag or a tear gas grenade.",
    "sqai_tripset": "Rolled once per narrow spot (under 4.5 m wide), door or cover spot. Shaken and broken marines add to it on the Morale tactics page.",
    "sqai_tripmax": "Counts every marine's tripwires on the map.",
    "sqai_mrtripadd2 sqai_mrtripadd3": "Added to the tripwire chance on the Grenades page.",
    "sqai_tripdoorr": "A fleeing marine that passes its tripwire roll runs to a door this close, shuts it behind it and wires it. 0 = never.",
    "sqai_tripsee": "How close other marines have to be to notice a wire. The one that set it always knows. 0 = only the setter knows.",
    "sqai_tripmiss": "Rolled each time a wire comes into its view. If it misses it, it walks into the wire.",
    "sqai_tripclear": "Marines don't stand this close to the frag of a wire they know of, unless a wall is between.",
    "sqai_tripmonsters": "They keep away from wires they notice, but walk through one that blocks their way for 5 s. Babuins never notice one. Off = only marines notice them.",
    "sqai_tripmissmon": "Rolled each time a marine's tripwire or door buster comes into its view.",
    "sqai_fragbank": "When it has no direct throw at you, it bounces the frag off a wall.",
    "sqai_bankreach": "It only throws if the frag should stop this close to you.",
    "sqai_blurfresh": "It only throws if you were glimpsed within this long.",
    "sqai_kamihealth": "A marine with frags below this health may pull a pin and run at you. 2.5 = a quarter.",
    "sqai_kamirange": "It only starts while you are this close.",
    "sqai_kamiroll": "Wait between kamikaze rolls.",
    "sqai_kamichance": "Chance per roll.",
    "sqai_pinhear": "Walking distance at which marines hear you pull a grenade pin.",
    "sqai_pinrush": "Closer than this it may rush you before you can throw. Farther away it runs.",
    "sqai_pinrushchance": "Rolled once per pin. If it fails the marine runs. Fearless marines always rush. Other morale levels are on the Morale tactics page.",
    "sqai_pinrushtime": "Longest that rush lasts.",
    "sqai_pinfleespeed": "How fast it runs from your grenade.",
    "sqai_nadecover": "Off = it runs from your frag even when its cover blocks the blast.",
    "sqai_throwbackr": "Marines this close to your frag try to throw it back at you. 0 = off.",
    "sqai_throwbackreact0 sqai_throwbackreact1": "How long it takes before it grabs your frag.",
    "sqai_fuzeguess0 sqai_fuzeguess1": "How well it judges the time left on your frag. Under 1 = plays safe and runs, over 1 = may hold it too long.",
    "sqai_nadekick": "Chance it kicks your frag back instead of throwing it.",
    "sqai_nadekickd0 sqai_nadekickd1": "How far a clean kick sends your frag.",
    "sqai_nadekickspread": "The most a clean kick misses its aim by.",
    "sqai_nadecurve": "Chance a kicked frag bends sideways in the air. Doubled on a scuffed kick.",
    "sqai_nadecurvem": "The most a curl bends the frag over a long kick.",
    "sqai_nadehitspeed": "A kicked frag that hits you slower than this does no harm.",
    "sqai_nadekickscuff": "Chance the kick sends your frag off to the side.",
    "sqai_zapavoid": "Marines stay out of the arcs a Thunder Buster blast leaves behind for a short while. Off = they walk through them.",
    "sqai_zapavoid0 sqai_zapavoid1": "After this long they walk through even if it still zaps.",
    "sqai_fireavoid": "Marines walk out of fire and go round it until it stops being hot enough to hurt. Off = they walk through it.",
    "sqai_nadekickwhiff": "The frag stays where it is.",
    # DERPs and HERPs
    "sqai_kickr": "Marines this close to your DERP kick it.",
    "sqai_kickkill": "When it isn't passed to a teammate.",
    "sqai_kickpass": "The teammate kicks it on.",
    "sqai_passr": "How close the teammate has to be.",
    "sqai_kickdist0 sqai_kickdist1": "How far a kick sends your DERP.",
    "sqai_derprush": "Marines this close run at a DERP that is shooting a teammate. 0 = off.",
    "sqai_derpgroup": "Marines this close to the teammate under fire go first.",
    "sqai_derprushtime": "Longest it runs at the DERP.",
    "sqai_dshoot": "Only when you are out of its view or farther away than the DERP. 0 = off.",
    "sqai_xfcover": "Chance it runs to cover from both when you aim at it while your DERP shoots it.",
    "sqai_xfsecs": "Longest run to that cover.",
    "sqai_herp": "Marines hide from your HERP and use grenades or rockets on it.",
    "sqai_herpsee": "How far away marines spot your HERP.",
    "sqai_herpretry0 sqai_herpretry1": "Wait between explosives at your HERP.",
    "sqai_herpfrag": "It won't throw while a teammate is this close to the HERP.",
    "sqai_herpunhit": "It comes out once your HERP hasn't hit it for this long.",
    "sqai_herpgiveup": "Longest it hides from your HERP.",
    # Jumping, ladders, falls and teleporters
    "sqai_rtledge": "It takes stairs, doors, lifts or a longer way round before using a ladder or jump. Off = whichever is quicker.",
    "sqai_rtledgemax": "If walking is longer than the ladder or jump by more than this, it takes the ladder or jump. 100 = always walks if it can.",
    "sqai_rtjump": "It plans ladders, jumps and climbs as part of longer routes. Off = it only uses ones near where it stands.",
    "sqai_gap": "Widest gap a marine jumps while chasing you.",
    "sqai_gaplight": "Widest gap for SMG and Chainsaw marines.",
    "sqai_gapheavy": "Widest gap for Vulcanette, Rocket and BFG marines.",
    "sqai_gapcd0 sqai_gapcd1": "Wait between gap jumps.",
    "sqai_ladmin": "Lowest platform it puts up a ladder to.",
    "sqai_ladheight": "Highest platform it puts up a ladder to.",
    "sqai_ladrange": "How far away the platform can be.",
    "sqai_crowdspace": "Higher = fewer marines on each platform. Always room for at least one.",
    "sqai_crowdcool": "How long a marine waits before trying a full platform or busy ladder again.",
    "sqai_ladcool": "Counts from when its ladder falls or is taken.",
    "sqai_falldmg": "0 = falls never hurt marines.",
    "sqai_jumpmax": "For taller drops it uses a ladder. 0 = never jumps down.",
    "sqai_sawjumpmax": "0 = never jumps down.",
    "sqai_fumble": "Chance it drops its gun on a hard landing.",
    "sqai_fumbletime": "How long it goes without its gun.",
    # Health, armour, fear (one set per marine type)
    "sqai_saves": "How many times a killing hit can leave a marine on 5 health instead. Refills once it heals over half health.",
    **{k: t for kind in "zm66 smg sg rocket thunder vulc bfg saw shade sn".split() for k, t in (
        (f"sqai_{kind}hplo", "Each marine rolls its health between lowest and highest."),
        (f"sqai_{kind}hphi", "Each marine rolls its health between lowest and highest."),
        (f"sqai_{kind}flinch", "A flinch interrupts what it is doing."),
        (f"sqai_{kind}armour", "Rolled when it spawns."),
        (f"sqai_{kind}battle", "Otherwise it wears " + ("insulated" if kind == "bfg" else "garrison") + " armour."),
        (f"sqai_{kind}fearless", "Fearless marines rush or throw back your grenades and never run from fire."))},
    # Guns
    "sqai_zmgl": "Fitted to its rifle.",
    "sqai_zmgunburst": "Otherwise it fires full auto.",
    "sqai_smggl": "Chance an SMG marine carries a grenade launcher.",
    "sqai_smgglsmg": "Otherwise it carries a separate Blooper.",
    "sqai_smgburst": "Chance an SMG marine fires in bursts.",
    "sqai_slayer": "Otherwise it carries a Hunter.",
    "sqai_hunterauto": "Chance a shotgun marine's Hunter is set to full auto.",
    "sqai_hose": "Chance a marine stands still and keeps firing while it sees you.",
    "sqai_hose0 sqai_hose1": "Pause between its bursts.",
    "sqai_vburst0 sqai_vburst1": "Vulcanette burst length up close.",
    "sqai_vlong0": "Vulcanette bursts get longer past this distance.",
    "sqai_vlong1": "Vulcanette bursts are longest from this distance.",
    "sqai_vlongx": "Compared to a burst up close.",
    # Reload times
    "sqai_rlmag0 sqai_rlmag1 sqai_rlpis0 sqai_rlpis1 sqai_rlgl0 sqai_rlgl1 sqai_rlthun0 sqai_rlthun1 sqai_rlbfg0 sqai_rlbfg1 sqai_rlrock0 sqai_rlrock1 sqai_rlrock60 "
    "sqai_rlrock61 sqai_rlhunt0 sqai_rlhunt1 sqai_rlslay0 sqai_rlslay1 sqai_rlvulc0 sqai_rlvulc1":
        "How long this reload takes a marine. 0 = HD's own speed.",
    # Ammo and drops
    "sqai_mags0 sqai_mags1": "Spare mags each ZM66 marine spawns with.",
    "sqai_smgmags0 sqai_smgmags1": "Spare mags each SMG marine spawns with.",
    "sqai_shells0 sqai_shells1": "Spare shells each shotgun marine spawns with.",
    "sqai_rockets0 sqai_rockets1": "For marines with a grenade launcher.",
    "sqai_rmrockets0 sqai_rmrockets1": "Rockets each Rocket marine spawns with.",
    "sqai_tbbat0 sqai_tbbat1": "Spare batteries each Thunder Buster marine spawns with.",
    "sqai_bfgbat0 sqai_bfgbat1": "Counts the two in the BFG. Every shot uses two.",
    "sqai_snclips0 sqai_snclips1": "Spare 10-round clips each sniper marine spawns with.",
    " ".join(f"sqai_{k}pmags{i}" for k in ("zm66", "smg", "rocket", "thunder", "bfg", "sn") for i in (0, 1)):
        "Spare pistol mags this marine spawns with.",
    "sqai_sparedrop": "Rolled when a marine dies or goes down. Always drops one if it dies mid-reload.",
    # Special marines
    "sqai_tbkami": "Chance a Thunder Buster marine runs at you and blows itself up.",
    "sqai_tbkamirange": "It only does it while you are this close.",
    "sqai_shove0 sqai_shove1": "Wait between shoves for Thunder Buster, BFG and rocket marines.",
    "sqai_bfgcrowd": "It takes cover instead while this many teammates are in the ball's path. 0 = always fires.",
    "sqai_bfgnext0 sqai_bfgnext1": "Wait between BFG shots.",
    "sqai_sawleap": "Chance a chainsaw marine leaps at you.",
    "sqai_sawleaprange": "It only leaps while you are this close.",
    "sqai_sawjump": "Highest ledge it jumps up while chasing you. 0 = off.",
    "sqai_shadesphere": "Chance when it dies.",
    "sqai_shadehum": "Static that swells and fades around it, heard within about 16 m. It crackles when it shoots. 0 = off.",
    "sqai_snlocknear": "How long a sniper keeps its laser on you before firing at 15 m or closer. Breaking its line of sight for half a second makes it start over.",
    "sqai_snlock": "How long a sniper keeps its laser on you before firing at 100 m or farther. Breaking its line of sight for half a second makes it start over.",
    "sqai_snclose": "Closer than this a sniper fires in about a third of a second instead of holding its aim. 0 = always takes the full aim.",
    "sqai_sndist": "A sniper that would start closer than this becomes another marine type.",
    "sqai_snview": "A sniper needs a view at least this long from its spot, else it becomes another marine type.",
    "sqai_snmove": "How far a sniper in a bad starting spot can be moved to a better one. 0 = off.",
    "sqai_snsmoke": "It only throws smoke when it sees you closing in. Needs smoke grenades on.",
    "sqai_snthru": "Only for its careful shots, never the quick hip ones. Smoke from you, other marines or other snipers still hides you from it, and so does tear gas.",
    "sqai_snthruadd": "Added to the time it holds the laser on you whenever its own smoke is between you.",
    "sqai_snsmokerange": "When it sees you coming closer than this it throws smoke over its way out, if it has one ready, and sprints to a new spot farther from you.",
    "sqai_snselfish": "Rolled when it spawns. Selfish ones do no teamwork: they don't help or cover teammates, don't pass on where you are, and get no help up either.",
    "sqai_engselfish": "Rolled when he spawns. Selfish ones do no teamwork: they don't help or cover teammates, don't pass on where you are, and get no help up either.",
    "sqai_snpost": "Its post is where it spawned, or the last spot it moved to when you closed in. It changes places around it and never chases you. 0 = it hunts you like other marines.",
    "sqai_snsprint": "Your own healthy sprint is about 6 m/s.",
    "sqai_snrunchance": "Rolled every second while it sprints to a new post. It fires if you are in its sight, without slowing down. 0 = never.",
    "sqai_snrunm": "Farther away than this it only runs.",
    "sqai_snrunoff": "Fired from the hip. 8 degrees is about 1.4 m to any side at 10 m. 0 = dead on.",
    "sqai_snsmokedrop1": "Even if it threw its own.",
    "sqai_snsmokedrop2": "Even if it threw its own. It drops one or two, never three.",
    "sqai_snsmokecd": "Wait between its two smoke grenades.",
    "sqai_snhand": "If a sniper has no good spot near, another Zombieman, Shotgun Guy or Chaingunner with one becomes the sniper instead.",
    "sqai_capsniper": "10 per 100 enemies = 10 on a 100-enemy map, 40 on a 400-enemy map. 0 = none.",
    "sqai_snarc": "How wide the open view from a sniper's spot has to be. 0 = a single open line is enough.",
    # Spawning
    "sqai_ssmarines": "Uses the Zombieman marine mix. Restart the level to apply.",
    "sqai_custommarines": "Uses the Zombieman marine mix. Restart the level to apply.",
    "sqai_spzombie sqai_spshotgun": "Chance each one on a map spawns as a marine instead.",
    "sqai_spimp": "Chance each one on a map spawns as a marine instead.",
    "sqai_spchain": "Chance each one on a map spawns as a marine from the Chaingunner mix below.",
    "sqai_sppinky sqai_spspectre": "Chance each one on a map spawns as a chainsaw marine instead.",
    "sqai_sparach sqai_spmanc sqai_spbig sqai_spvile": "Chance each one on a map gets a BFG marine near it. The marine takes the place of an enemy no bigger than a Ninja Pirate. When a big enemy arrives later in the map, only an enemy you can't see is replaced.",
    "sqai_bigapart": "The replaced enemy is at least this far from every other BFG marine spawned for a big enemy, near its own big enemy if possible, else anywhere on the map. BFG marines by a map BFG don't count. 0 = no distance, only near the big enemy.",
    "sqai_bigapartmin": "Used when no enemy on the map is far enough for the distance above. With none this far either, no BFG marine spawns.",
    "sqai_bigrange": "How far from the big enemy the replaced one can be. With no fitting enemy that close, one anywhere on the map is replaced instead.",
    "sqai_mixzm66 sqai_mixsmg sqai_mixsg sqai_mixvulc sqai_mixrocket sqai_mixthunder sqai_mixsniper sqai_sgmixzm66 sqai_sgmixsmg sqai_sgmixsg sqai_sgmixvulc sqai_sgmixrocket sqai_sgmixthunder sqai_sgmixsniper sqai_impmixzm66 sqai_impmixsmg sqai_impmixsg sqai_impmixvulc sqai_impmixrocket sqai_impmixthunder sqai_impmixsniper sqai_cgvulc sqai_cgrocket sqai_cgthunder sqai_cgsniper":
        "How often this type is picked compared to the others in this section. 0 = never.",
    "sqai_cgall": "Chaingunners can turn into any marine type, using the sliders below. Off = only Vulcanette, Rocket, Thunder Buster and Sniper marines.",
    "sqai_cgazm66 sqai_cgasmg sqai_cgasg sqai_cgavulc sqai_cgarocket sqai_cgathunder sqai_cgasniper sqai_cgasaw sqai_cgabfg":
        "How often this type is picked compared to the others in this list. 0 = never.",
    "sqai_capbfg": "10 per 100 enemies = 10 on a 100-enemy map, 40 on a 400-enemy map.",
    "sqai_capsaw": "10 per 100 enemies = 10 on a 100-enemy map, 40 on a 400-enemy map.",
    "sqai_capper": "The BFG, chainsaw, sniper and engineer limits are per this many enemies.",
    "sqai_topup": "If a map starts with fewer, random zombies and imps turn into marines. Never on MAP07. 0 = off.",
    "sqai_nearbfg": "Chance a monster near a BFG on the map turns into a BFG marine. Flying ones never do.",
    "sqai_nearbfgrange": "Distance from the monster to the BFG.",
    "sqai_nearbfgmax": "The size of an area is set below. BFG marines spawned for big enemies don't count.",
    "sqai_nearbfgarea": "Used by the limit above.",
    "sqai_nearsaw": "Chance a monster near a chainsaw on the map turns into a chainsaw marine. Flying ones never do.",
    "sqai_nearsawrange": "Distance from the monster to the chainsaw.",
    "sqai_cellthunder": "Chance a Thunder Buster marine spawns at a pile of cells on the map.",
    "sqai_cellpile": "Smaller piles don't count.",
    "sqai_boxrocket": "Chance a Rocket marine spawns at a pile of rocket boxes on the map. Single rocket grenades don't count.",
    "sqai_boxpile": "Smaller piles don't count.",
    "sqai_engchance": "Chance each enemy HERP on the map has an engineer marine next to it. 0 = none beside HERPs.",
    "sqai_engnearwep": "Chance each weapon placed in the map has an engineer marine next to it. 0 = none, also when Adaptive Tactics answers your robots.",
    "sqai_engnearkey": "Chance each keycard or skull key on the map has an engineer marine next to it.",
    "sqai_engneardoor": "Chance each door that needs a key has an engineer marine next to it, on either side.",
    "sqai_engspotmax": "Keeps engineers from piling up where a map puts many weapons, keys or key doors together. Engineers beside HERPs count too, but are never held back by this.",
    "sqai_engspotrange": "Distance from the weapon, key or key door in which its engineers are counted.",
    "sqai_engapart": "Engineers by weapons, keys and key doors keep at least this distance from every other engineer when they spawn. 0 = off.",
    "sqai_engcap": "10 per 100 enemies = 10 on a 100-enemy map, 40 on a 400-enemy map. 0 = none.",
    "sqai_engrepair": "They fix damage, reload empty HERPs and switch them back on, while no player sees them.",
    "sqai_engfix": "For a HERP close to destroyed. Lighter damage takes less.",
    "sqai_engplace": "They replace destroyed HERPs and add more over time.",
    "sqai_engfirst": "The first time he sees or hears you, he puts a HERP down aimed right at you before he shoots. Not if he already has one, like the one he spawned next to. 0 = off.",
    "sqai_engreplacelo": "Counted from when it was destroyed, setting the new one up included. Random between fastest and slowest each time. He does this even while you see him, unless he is busy staying alive.",
    "sqai_engreplace": "Counted from when it was destroyed, setting the new one up included. Random between fastest and slowest each time.",
    "sqai_engeverylo": "Random between fastest and slowest each time, until he has the most HERPs he may have standing.",
    "sqai_engevery": "Starts once the engineer is alerted. Random between fastest and slowest each time. He does this even while you see him, unless he is busy staying alive.",
    "sqai_engaway": "This far from his nearest HERP but still in the area he guards, he sets up another right there. 0 = never.",
    "sqai_engboom": "Pick up a HERP an engineer put down while he is alive and it explodes on you. Armour does not help. Kill him first and it is safe to take. 0 = never explodes.",
    "sqai_engderp": "Each time he starts running away, goes on the defensive against a heavy weapon or goes to help a downed teammate.",
    "sqai_engderpmax": "Destroyed, taken and empty ones don't count.",
    "sqai_engderpdrop": "A working one you can pick up. 0 = never. He always drops one broken HERP.",
    "sqai_engmax": "At this many, the engineer only replaces destroyed ones.",
    "sqai_engsetup": "Killing or driving off the engineer during this stops it.",
    "sqai_engleash": "He guards the weapon, key, door or HERP he spawned by: never rushes, flanks, hunts or searches for you, and only puts HERPs down here. He still runs from danger and helps downed teammates, then walks back. 0 = goes anywhere.",
    "sqai_engsmoke": "Orange smoke that hides him where he stands, when you close in, hurt him or destroy one of his HERPs. He carries 2 smokes and keeps them when there is no clear throw. Needs smoke grenades on.",
    "sqai_engsmokerange": "Only when he sees you coming closer than this.",
    "sqai_engsmokecd": "Only for smoke when you close in. Hurting him or destroying a HERP can make him throw one sooner.",
    "sqai_engsmkhurt": "Rolled once for every shot of yours that hurts him. Bleeding and burning don't count. 0 = never.",
    "sqai_engsmkherp": "Only when you destroyed it yourself. 0 = never.",
    "sqai_engmove": "Rolled once his smoke hides him. He runs to a spot farther from you and out of your view, guards it from then on and puts new HERPs up there. Otherwise, or with no such spot, he stays and fights from inside the smoke.",
    "sqai_engthru": "Only for aimed shots, which take 0.65 seconds longer. Smoke from you, other marines or other engineers still hides you from him, and his HERPs can't see through any of it.",
    "sqai_cellpilerange": "Cells this close together count as one pile.",
    "sqai_cellmax": "The size of an area is set below.",
    "sqai_cellarea": "Used by the limit above.",
    "sqai_boxpilerange": "Boxes this close together count as one pile.",
    "sqai_boxmax": "The size of an area is set below.",
    "sqai_boxarea": "Used by the limit above.",
    # Adaptive Tactics
    "sqai_adapton": "Marines learn how you play over a playthrough and change their mix and tactics to counter it.",
    "sqai_adapt": "How far they can go in countering you. Under 7 never gets past medium, under 4 never past a little, 0 = off. Anything set to 0 (off) on other pages stays off.",
    "sqai_adaptstart": "Maps of heavy use of a tactic before marines answer it.",
    "sqai_adaptmaps": "Maps of heavy use of a tactic before marines answer it fully.",
    "sqai_adaptdecay": "How fast they forget a tactic you stop using. 2 = twice as fast as they learned it.",
    "sqai_adaptreport": "Shows which of your tactics they are answering at the start of each level.",
    "sqai_adclosemix1 sqai_adclosemix2 sqai_adclosemix sqai_adrobotmix1 sqai_adrobotmix2 sqai_adrobotmix sqai_adlongsniper1 sqai_adlongsniper2 sqai_adlongsniper sqai_adarmourmix1 sqai_adarmourmix2 "
    "sqai_adarmourmix sqai_adarmourheavy1 sqai_adarmourheavy2 sqai_adarmourheavy":
        "How many more of these marines spawn, by how strongly they are answering this tactic.",
    "sqai_adlongsnguar1 sqai_adlongsnguar2 sqai_adlongsnguar":
        "How many of the map's good sniper spots always get a sniper, by how strongly they are answering this tactic. The sniper limit still applies.",
    "sqai_adlongsnipercap1 sqai_adlongsnipercap2 sqai_adlongsnipercap":
        "Added to the sniper limit on the Spawning page, by how strongly they are answering this tactic. A limit of 0 stays off.",
    "sqai_adclosecover1 sqai_adclosecover2 sqai_adclosecover sqai_adlongcover1 sqai_adlongcover2 sqai_adlongcover": "How much farther marines look for cover.",
    "sqai_adlongdodge1 sqai_adlongdodge2 sqai_adlongdodge": "How much more often marines dodge your aim.",
    "sqai_adlonghold1 sqai_adlonghold2 sqai_adlonghold": "How much longer marines stay in cover after losing you.",
    "sqai_adlongflank1 sqai_adlongflank2 sqai_adlongflank": "Added to the flank chance.",
    "sqai_adboomreach1 sqai_adboomreach2 sqai_adboomreach": "How much farther away marines go for your grenades.",
    "sqai_adboomreact1 sqai_adboomreact2 sqai_adboomreact": "Under 1 = faster.",
    "sqai_adboomfear1 sqai_adboomfear2 sqai_adboomfear": "Added to every marine type's fearless chance.",
    "sqai_adboomrl1 sqai_adboomrl2 sqai_adboomrl": "Chance a Rocket marine lobs a grenade that bursts into fragments near you instead of firing a rocket.",
    "sqai_adboomfrags1 sqai_adboomfrags2 sqai_adboomfrags": "Added for each marine that carries frags.",
    "sqai_adboomuse1 sqai_adboomuse2 sqai_adboomuse": "Multiplies the chance to throw a frag at your camping spot and to go kamikaze.",
    "sqai_adinsul1 sqai_adinsul2 sqai_adinsul": "Chance a marine in garrison armour gets insulated armour instead. Battle armour is never swapped.",
    "sqai_adrobotherp1 sqai_adrobotherp2 sqai_adrobotherp":
        "Replaces the chance on the Spawning page when higher, by how strongly they are answering this tactic. The engineer limit still applies.",
    "sqai_adrobotgun1 sqai_adrobotgun2 sqai_adrobotgun":
        "Replaces the chance on the Spawning page when higher, by how strongly they are answering this tactic. The engineer limit still applies.",
    "sqai_adrobotstart": "Map weapons, keys and key doors this close to where a player starts get no engineer if that player could see them by turning around. Behind walls they still can. 0 = off.",
    "sqai_adderpboom1 sqai_adderpboom2 sqai_adderpboom": "Chance a marine that has explosives uses them on your DERP.",
    "sqai_adderpgun1 sqai_adderpgun2 sqai_adderpgun": "Chance a marine shoots your DERP instead of kicking it.",
    "sqai_adherpsee1 sqai_adherpsee2 sqai_adherpsee": "How much farther away marines spot your HERP.",
    "sqai_adherpretry1 sqai_adherpretry2 sqai_adherpretry": "Under 1 = sooner.",
    "sqai_adblur1 sqai_adblur2 sqai_adblur": "How much farther marines tell teammates where you are.",
    "sqai_adcampgas1 sqai_adcampgas2 sqai_adcampgas": "How much more often marines with grenades carry tear gas instead of frags.",
    "sqai_adcampnade1 sqai_adcampnade2 sqai_adcampnade": "Multiplies the chance to throw a frag or tear gas at your camping spot.",
    "sqai_adblurnade1 sqai_adblurnade2 sqai_adblurnade": "Multiplies the chance to throw a frag at where a marine last glimpsed you while blurred.",
    "sqai_adbattle1 sqai_adbattle2 sqai_adbattle": "Raises the chance that a marine's armour is battle armour to this.",
    "sqai_adtopup1 sqai_adtopup2 sqai_adtopup": "Added to the marine minimum at map start.",
    "sqai_adurge1 sqai_adurge2 sqai_adurge": "Under 1 = sooner.",
    "sqai_adcfrange1 sqai_adcfrange2 sqai_adcfrange": "How much farther away marines give covering fire.",
    "sqai_adcfgap1 sqai_adcfgap2 sqai_adcfgap": "Under 1 = more often.",
    # Squad Tactics Miscellanea
    "sqai_midtex": "Bullets and the Thunder Buster still pass through the gaps. Off = they fly through all of it.",
    "sqai_thermal": "Hold Zoom and press use with the light amp goggles on to switch to thermal.",
    "sqai_thermstart": "Off = new goggles start in night vision.",
    "sqai_thermglow": "On = the map is dark, and fire and lamps light up nearby walls. Off = looks like a real thermal camera.",
    "sqai_thermbright": "Off = darker walls that dim further while something hot is in view.",
    "sqai_thermpal": "Iron = purple to yellow. Red hot = gray with the hottest in red. Black hot = gray with hot things black.",
    "sqai_thermrange": "640-class: heat fades to half at this distance. Classic: one step cooler every this many metres. 0 = no fade.",
    "sqai_thermsensor": "640-class = sharp with almost no grain. Classic = coarse 240-line picture.",
    "sqai_thermagc": "Most grain when everything in view is the same temperature, least with something hot in view.",
    "sqai_thermsmear": "Moving monsters, fire and fast turns leave a short fading trail.",
    "sqai_thermnuc": "The picture freezes flat for 0.4 s, which clears the sensor's stripes until they build up again.",
    "sqai_bloodkeep": "Blood dripping from your wounds and human enemies' stays instead of fading in a few seconds.",
    "sqai_bloodstay": "Time before a drop fades.",
    "sqai_bloodstaym": "Time before a drop fades.",
    "sqai_bloodmax": "Past this many the oldest fade early. Lower it if long fights slow the game down.",
    "sqai_thermcool": "How long a body takes to go cold.",
    "sqai_thermreal": "Off = sharp and clean.",    "sqai_thermdrain": "3 = about 10 minutes per bar.",
    "sqai_nvscene": "Night vision colours only the view. Off = the whole screen, like HD.",
    "sqai_magfast": "Loads and unloads mags twice as fast.",
    "sqai_packfast": "Moves items faster while you hold the key.",
    "sqai_vulcstrap": "Altfire puts on a harness that steadies the gun. Off = altfire switches fire speed, like HD.",
    "sqai_deathdrop": "When you die, the gun in your hands falls to the floor.",
    "sqai_nowepmax": "Only while HD's Encumbrance setting is under 1.",
    "sqai_pickslots": "Guns go on keys 1, 2, 3 and so on in the order you picked them up. Off = HD's fixed keys.",
    "sqai_glimpact": "Launcher grenades that hit an enemy before they arm still do damage.",
    "sqai_rollfumble": "How often rolling drops your gun. HD's chance is about 1 roll in 4. 0 = never.",
    "sqai_pushkept": "How much knockback you take when carrying 1500 bulk or more. Full knockback up to 600 bulk. 10 = always full.",
    "sqai_tbscope": "Scattershot mode gets the same scope as detonator mode. Its range number shows scattershot's own reach, 54 m. Off = iron sights only.",
    "sqai_bfgnomove": "The ball flies straight where you aim. Off = your movement adds to it.",
    "sqai_laser": "Use a laser sight with a gun in hand to mount it. Zoom + Mag Manager switches it on/off, Use + Mag Manager takes it off. Setting your own key for either one under Squad Tactics in Controls turns off its combo. Off = no beams and none to find.",
    "sqai_lasercolor": "Colour of your own laser. Rainbow cycles through every colour.",
    "sqai_laserothercol": "Their own colour = the one each player picked. Any other choice only changes your screen.",
    "sqai_laserreload": "Off = your laser goes out until the gun is ready again.",
    "sqai_laserlight": "Off = only the dot and beam show. Your screen only.",
    "sqai_log": "Goes to a log file only. Type logfile squadtactics in the console, or start the game with +logfile squadtactics. Then send log-squadtactics.txt from the game's folder with your report.",
    "sqai_laserotherlight": "Off = only their dots and beams show. Your screen only.",
    "sqai_snlight": "Off = only the dot and beam show. Your screen only.",
    "sqai_sncolor": "Your screen only. Rainbow cycles through every colour.",
    "sqai_sncustom": "Used when Sniper laser colour is set to Custom.",
    "sqai_lasercustom": "Used when Laser sight colour is set to Custom.",
    "sqai_laserothercustom": "Used when Other players' laser colour is set to Custom. Your screen only.",
    "sqai_smokecustom": "Used when the smoke grenade's firemode pick is on Custom.",
    "sqai_laserothers": "Off = you only see your own laser. Marines still notice everyone's.",
    "sqai_laserseen": "Marines that see your laser dot within 50 m, or the beam within 15 m, know where you are. Sleeping ones wake up.",
    "sqai_lasersniper": "Chance a dead sniper's rifle still has its laser sight.",
    "sqai_smoke": "Thrown like frags (slot 0). Monsters can't see you through the cloud but still hear you. Thermal goggles see through it. Off = none to find, clouds block nothing.",
    "sqai_smokefind": "Chance each frag on the map is a smoke grenade instead.",
    "sqai_smokesecs": "The last of the smoke drifts off after this.",
    "sqai_gas": "Thrown like frags (slot 0). Anyone breathing the gas coughs, shoots wide and sees less far. No effect on robots, skeletons, Lost Souls, ghosts, the Cyberdemon and the Spider Mastermind. A radsuit protects you. Off = none to find, clouds do nothing.",
    "sqai_gasfind": "Chance each frag on the map is a tear gas grenade instead. With this and smoke both at 2, 6 in 10 stay frags.",
    "sqai_gassecs": "The last of the gas drifts off after this.",
    "sqai_gassize": "From end to end. It is thickest at the can.",
    "sqai_gasrate": "How fast the gas builds up in you at the can, slower farther away. 100 is the worst dose, under 25 is light, over 60 heavy.",
    "sqai_gaslight": "How long a light dose takes to wear off outside the cloud.",
    "sqai_gasheavy": "How long a full dose takes to wear off outside the cloud.",
    "sqai_gasstim": "How much sooner the gas wears off while a stim is working.",
    "sqai_gasshake": "How much your aim sways with a medium or heavy dose. 1 = up to 2 degrees.",
    "sqai_gascough": "Monsters can hear you cough.",
    "sqai_gasaim": "Extra spread on a monster's shots at a full dose.",
    "sqai_smokesize": "From end to end. Shorter and wider indoors or against a wall.",
    "sqai_smokeold": "How it used to work: all the smoke blows one way from the grenade, with the wind, and once it burns out the rest is blown away in about 15 s. Off = it spreads both ways, a bit farther with the wind, then hangs in place, and takes about 50 s to clear once it burns out. Tear gas follows this too (about 30 s). Applies to the next grenade.",
    "sqai_laserweapon": "Chance a gun found in the map already has a laser sight mounted. Rolled for each gun at map start. Guns from other mods get one lying next to them instead.",
    "sqai_laserammo": "Rolled for each Ammo Box at map start.",
    "sqai_slayertoggle": "Tap firemode to switch between one and both barrels. Off = hold firemode, like HD.",
    "sqai_shorty": "Rolled for each Slayer on the map.",
    "sqai_insulated": "Rolled for each Garrison armour on the map.",
    "sqai_insbattle": "Rolled for each Battle armour on the map.",
    "sqai_armgoggles": "Rolled for each Garrison, Battle and insulated armour on the map.",
    "sqai_dronemissile": "They shoot at missiles that come near them.",
    "sqai_herplaser": "Red on enemy HERPs, orange on engineers' HERPs. Yours use your laser sight colour.",
    "sqai_herplaseralways": "On = the laser shows as long as the HERP is switched on. Off = only while it has a target, and enemy HERPs only show it when they aim at you.",
    "sqai_hacksecret": "DERPs and HERPs hacked to fight you stay hidden until they open fire.",
    "sqai_derphum": "The noise can draw monsters to them. Off = HD's sounds.",
    "sqai_bonerloiter": "A Revenant missile that hovers in one spot blows up.",
    "sqai_blastboner": "The distance is set below.",
    "sqai_blastbonerm": "Distance from the explosion to the missile.",
    "sqai_revjet": "They take off now and then to strafe around you or fly up to you. Every flight they fire a missile, and missiles fired in the air don't home in. Off = HD's Revenants.",
    "sqai_revjetn": "Rolled when a Revenant spawns, so a change counts for new ones only. 10 = all of them.",
    "sqai_revjettime": "Shorter where there is less room.",
    "sqai_revjetcool": "They walk in between. Flying away from you doesn't wait for this.",
    "sqai_revjetspd": "Speed in the air.",
    "sqai_revjetaway": "They also fire missiles from up close. With no room to fly off, or at 0, they act like other Revenants: they come to punch you.",
    "sqai_revjetslide": "It comes down at full speed, slides on over the floor and starts running at once. Otherwise it stops in the air and drops straight down. It never does this where it would end up on a harmful floor or in a deep pit.",
    "sqai_revjetdrop": "You can wear the jetpack it drops. 0 = never.",
    "sqai_soundfade": "How long they remember where they heard you. 0 = never forget.",
    "sqai_pirate": "Hurt Ninja Pirates run off for 3 to 5 s, then come back. Off = they keep running.",
    "sqai_piratestalk": "They walk around you, wait behind your back and attack when you shoot, reload or face another enemy. Alone with you they don't wait. They attack at once if you look at them from close by or hit them.",
    "sqai_piratestalkn": "The others come at you as usual. Counted for each player.",
    "sqai_piratewait": "Then they attack anyway.",
    "sqai_healbody": "Only while they can't see you. They pick the strongest one, and two Healers never go for the same one.",
    "sqai_healbodym": "How far away the corpse can be.",
    "sqai_healbodynear": "Counts from where they last knew you to be, for the way there too. They still go if a Fighter Imp or a bigger monster stands in between, or if no other enemy is alive near them. 0 = off.",
    "sqai_healback": "They keep a Fighter Imp or a bigger monster between you and them. With none around they run out of your sight. When others are sent after you, they follow behind them.",
    "sqai_healbackm": "How far away the friend can be.",
    "sqai_healhide": "Then they fight as normal for at least 15 s.",
    "sqai_healshield": "They throw a shield ball in front of a friend that you hurt or that charges you. It stops the shot that hits it.",
    "sqai_healshieldm": "How far away the friend can be.",
    "sqai_healshieldsecs": "For each Healer. A throw takes about 1 s.",
    "sqai_healcover": "Shield balls float beside them while they raise a corpse. Each one stops the shot that hits it.",
    "sqai_healcoverin": "Rolled for each corpse. 0 = never.",
    "sqai_healhovern": "Fewer where there is no room.",
    "sqai_imppounce": "They hiss first, then jump and turn after you in the air. A hit does the same damage as their claws.",
    "sqai_imppounceopen": "Rolled once each time you start a reload or look away. 0 = never.",
    "sqai_imppouncein": "Rolled again and again while you are in range. 0 = never.",
    "sqai_imppouncem": "Never closer than 4 m.",
    "sqai_imppouncespd": "Faster leaves you less time to get away.",
    "sqai_imppounceturn": "0 = they jump straight at where you stood.",
    "sqai_imppounceevery": "How often they roll for a leap while you neither reload nor look away.",
    "sqai_imppouncewarn": "They stand still with their arms raised. Hurt them now and they don't jump.",
    "sqai_imppouncecool": "Several Fighters can still leap at the same time.",
    "sqai_impduck": "Only while you aim at them. They come out again after 1 to 3 s, on the other side if they can.",
    "sqai_impduckin": "Rolled after each throw. 0 = never.",
    "sqai_impduckm": "With no corner this close they strafe as usual.",
    "sqai_magekeep": "They keep throwing while they back off. Without room they stand and fight.",
    "sqai_magenear": "They back off when you are closer than this.",
    "sqai_magefar": "They walk up to you when you are farther away than this.",
    "sqai_mageflush": "They throw homing fireballs at where they last saw you if you hide within 8 m of there, 3 times at most.",
    "sqai_mageflushsecs": "How long you must be out of their sight.",
    "sqai_mageflushn": "They come at that spot from the side. 0 = none.",
    "sqai_mobways": "Enemies on foot that lost sight of you or can't get closer walk round walls and ledges to where they last saw or heard you. Off = HD's behaviour.",
    "sqai_mobtele": "Enemies that are not marines plan their way through teleporters that work for monsters. Off = a teleporter is plain floor to them. They don't look for it or walk round it, and get sent if they step on it. Marines have their own setting under Jumping, ladders, falls and teleporters.",
    "sqai_mobwaylane": "Each enemy keeps up to 2.5 m to its own side of the way round and away from others beside it, where there is room. Off = they all walk the same line.",
    "sqai_mobwayweave": "In open places they walk 10 to 40 degrees off the straight line, as in HD. Off = straight there.",
    "sqai_mobwaywait": "After losing sight of you each enemy waits 0 to 4 seconds before it takes the way round, and moves as in HD until then.",
    "sqai_mobwayalt": "Some enemies take another way to you, if there is one that isn't much longer. One stuck behind others in a doorway tries it too. Off = all take the shortest way.",
    "sqai_mobwayaltn": "Chance for each enemy to go for the second way in from the start, rolled again when you turn up 15 m from there. 0 = never, 10 = always. One stuck behind others can still switch to it.",
    "sqai_mobwayclimb": "Their way round can go up a ledge, for those that climb in HD and only as high as they can there. Each picks its own place along the ledge. Off = they only climb what is right in front of them, as in HD.",
    "sqai_mobwayclimbn": "Chance for each enemy to climb when there is also a way without a climb, rolled again when you turn up 15 m from there. 0 = only if there is no other way, 10 = always if it is shorter.",
    "sqai_mobledge": "An enemy whose own ledge blocks its shot walks up to 3 m toward you to clear it. Marines always do. Off = HD's behaviour.",
    "sqai_mobblood": "Enemies that can't see you follow your blood from drop to drop. Marines and Babuins have their own settings. Revenants, Mancubi, Arachnotrons, Cyberdemons, Spider Masterminds and everything that flies never do. Needs Blood from wounds stays on the floor (Miscellanea > Items and map).",
    "sqai_mobbloodm": "Walls and shut doors hide it.",
    "sqai_mobbloodfresh": "They ignore blood older than this.",
    "sqai_paincharge": "Pain Lords and Knaves run at you to claw, without shooting. Only if they can walk to you in time.",
    "sqai_painchargen": "Chance each time a Pain Lord's or Knave's shield breaks. Otherwise it fights on, or a Knave may fall back. 0 = never, 10 = always.",
    "sqai_painchargem": "Farther away than this they carry on as normal when their shield breaks.",
    "sqai_painchargesecs": "Then they go back to normal.",
    "sqai_painshove": "Imps, Babuins, zombies, marines and the like. It doesn't hurt them. Off = they walk around them.",
    "sqai_painwalk": "Chance for each smaller monster in a walking Knave's way to be shoved aside. Otherwise it walks around. 0 = never.",
    "sqai_painback": "When a Knave's shield breaks and it doesn't charge. It hides until the shield is back, 20 s at most. Pain Lords never fall back.",
    "sqai_painbackm": "A Knave never falls back with another Knave or Pain Lord this close.",
    "sqai_paincorner": "Up to 2 exploding shots at the edge you went behind. Moving away from the corner keeps you safe.",
    "sqai_paincornerm": "How far away the corner can be.",
    "sqai_painroom": "They cover the way you went instead of roaming, then come to look.",
    "sqai_painhold": "After this they walk to where they last saw you.",
    "sqai_painorder": "A Pain Lord that sees you sends Knaves, Imps and Babuins to where you are at that moment, at most every 30 s.",
    "sqai_painorderm": "How close to the Pain Lord they must be.",
    "sqai_painorderkn": "0 = none.",
    "sqai_painordersm": "0 = none.",
    "sqai_painrallysm": "A Knave that sees you sends them to where you are at that moment, at most every 30 s. 0 = none.",
    "sqai_painrallym": "How close to the Knave they must be.",
    "sqai_painpanic": "Imps, Babuins, Shotgunners and Zombiemen near a dying Pain Lord or Knave may run away without attacking.",
    "sqai_painpanicin": "Each one rolls for itself. 0 = never.",
    "sqai_painpanicm": "How close to the dying one they must be.",
    "sqai_painpanicsecs": "Each one a quarter shorter or longer: 4 = 3 to 5 s. Then they fight again.",
    "sqai_babscent": "Babuins that can't see you follow your blood from drop to drop, even in the dark. Needs Blood from wounds stays on the floor (Items and map).",
    "sqai_babsmell": "Walls and shut doors block the smell.",
    "sqai_babfresh": "Babuins ignore blood older than this.",
    "sqai_babcircle": "Only while another enemy is looking at you, two Babuins at most. One attacks once you look away, reload, bleed, are badly hurt, come close or hurt it.",
    "sqai_babcirclechance": "Rolled once per fight. The rest charge right away.",
    "sqai_babring": "Distance it keeps while circling.",
    "sqai_babcirctime": "After this long it attacks anyway.",
    "sqai_babfeed": "Babuins with nothing to fight eat for 20 to 60 s and see only what is right in front of them. Disturbed, they attack at once.",
    "sqai_babfeedm": "Needs a clear line of sight to the corpse.",
    "sqai_babfeedn": "Any others look for another corpse.",
    "sqai_babfeedgib": "The time of all Babuins eating it adds up. Monsters that can't be gibbed stay whole. 0 = never.",
    "sqai_babfeedhear": "They miss noises from farther away while they eat.",
    "sqai_bablower": "You can't shoot or reload until it is off you. Fists, grenades and tripwires stay in hand.",
    "sqai_babmash": "Turning no longer shakes them off. Use does nothing else while one hangs on you. Off = turn fast to shake them off.",
    "sqai_tips": "When you spawn or start a map, and when you die if you can respawn. They take the place of HD's own tips, whatever its Help text option says. Off = HD's tips.",
    "sqai_babtip": "On your screen while a Babuin hangs on you.",
    "sqai_babmashn": "Several on you share them: with 12, two take 6 each, one after the other. Stop for more than 1 s and you start over on that one.",
    "sqai_babmashless": "If anything hung on you a moment ago, the next one takes this many fewer presses, and fewer still the time after. Each extra one on you adds this many again, never above the full number. 0 = always the full number.",
    "sqai_babmashmin": "It never drops below this for one Babuin.",
    "sqai_babmashsecs": "Counted from when the last one came off you, and starts over each time.",
    "sqai_babmashfast": "Mash slower and they fly off slower: at half this rate, half the speed.",
    "sqai_skullgrip": "Off = turn fast to shake them off, and nothing else on this page does anything.",
    "sqai_skulllower": "You can't shoot or reload until it is off you. Fists, grenades and tripwires stay in hand.",
    "sqai_skullmash": "Turning no longer shakes them off. Use does nothing else while one hangs on you. Off = turn fast to shake them off.",
    "sqai_skulltip": "On your screen while a Lost Soul hangs on you.",
    "sqai_skullmashn": "Several on you share them: with 12, two take 6 each, one after the other. Stop for more than 1 s and you start over on that one.",
    "sqai_skullmashless": "If anything hung on you a moment ago, the next one takes this many fewer presses, and fewer still the time after. Each extra one on you adds this many again, never above the full number. 0 = always the full number.",
    "sqai_skullmashmin": "It never drops below this for one Lost Soul.",
    "sqai_skullmashsecs": "Counted from when the last one came off you, and starts over each time.",
    "sqai_skullmashfast": "Mash slower and they fly off slower: at half this rate, half the speed.",
    "sqai_skullfling": "Rolled for every Lost Soul hanging on you, each time you start a roll. 0 = never.",
    "sqai_skullflingspd": "It flies the way you roll, or straight away from you when you mash Use.",
    "sqai_skullweight": "They drop, skid and get hurt by walls like Babuins. Off = they drift away through the air and walls don't hurt them.",
    "sqai_skullflingkill": "Only when they can die on walls. From this speed the impact can kill a healthy one, and the faster the likelier.",
    "sqai_babfling": "Rolled for every Babuin hanging on you, each time you start a roll. 0 = never.",
    "sqai_babflingspd": "It flies the way you roll, or straight away from you when you mash Use.",
    "sqai_babflingkill": "From this speed the impact can kill a healthy one, and the faster the likelier. Slower impacts only hurt it.",
    "sqai_babflinghit": "Health an enemy loses at 25 m/s, more when it flies faster and less when slower. Enemies are shoved too. 0 = never hurts them.",
    "sqai_babflinghitspd": "Slower than this it just bumps into them.",
    "sqai_scavenge": "Raised zombies and marines without a gun look around for one.",
    "sqai_dark": "Lamps, fires and glowing things near you light you up. Off = they see you in the dark as in daylight.",
    "sqai_darklit": "From this light level up, monsters see you as far as normal. Light runs from 0 (black) to 255 (full).",
    "sqai_darkdim": "From this up to the lit level counts as dim.",
    "sqai_darkdark": "From this up to the dim level counts as dark.",
    "sqai_darkrdim": "How far monsters see you in dim light.",
    "sqai_darkrdark": "How far monsters see you in the dark.",
    "sqai_darkrblack": "How far monsters see you in pitch black.",
    "sqai_darkdemon": "How much farther than humans demons see you in the dark. 1 = the same.",
    "sqai_darkfast": "Multiplies how far monsters see you in the dark while you run or sprint.",
    "sqai_darkcrouch": "Multiplies how far monsters see you in the dark while you crouch, moving or not.",
    "sqai_darkstill": "Multiplies how far monsters see you in the dark while you stand still.",
    "sqai_darkflash": "After each shot monsters see you as if you stood in full light for this long.",
    "sqai_darklinger": "How long monsters keep seeing you as before after you step out of light or your gun flash ends.",
    "sqai_darkaimdim": "How much wider monsters shoot at you while you stand in dim light. 1 = normal aim.",
    "sqai_darkaimdark": "How much wider monsters shoot at you while you stand in the dark. 1 = normal aim.",
    "sqai_darkaimblack": "How much wider monsters shoot at you while you stand in pitch black. 1 = normal aim.",
    "sqai_darkcover": "How much nearer a pitch black spot counts when marines pick cover and firing spots. Less for dark and dim ones. 0 = light doesn't matter.",
    "sqai_darkflank": "How much shorter a pitch black way round counts when marines flank. Less for dark and dim ones. 0 = light doesn't matter.",
    "sqai_darksrch": "Searching marines walk slower through dark rooms, look round longer and check the far side too.",
    "sqai_darksrchslow": "How much slower marines walk to and through a dark room while searching.",
    "sqai_darksrchlook": "How much longer each look round lasts.",
    "sqai_hv": "Marines that know you have a Thunder Buster, Vulcanette or BFG hold protected spots, spread out and come out one at a time. Seeing you with another gun for 3 s relaxes them.",
    "sqai_hvmem": "Counted from the last time they saw or heard the gun, or a teammate told them. Until then your footsteps alone put them on guard.",
    "sqai_hvnade": "While holding, a squad may throw a frag at you if you keep closing in.",
    "sqai_hvnadechance": "Rolled every 3 s while you close in, at steady morale. Shaken adds 1, broken adds 2.",
    "sqai_hvnadecool": "Wait between these frags from the same squad.",
}
TIPS = {n: t for k, t in _TIPS.items() for n in k.split()}

# rows shown only while a switch is on/off: name -> (switch cvar, value that hides the row)
MENU_HIDE = {**{f"sqai_cg{k}": ("sqai_cgall", 1) for k in ("vulc", "rocket", "thunder", "sniper")},
             **{f"sqai_cga{k}": ("sqai_cgall", 0) for k in ("zm66", "smg", "sg", "vulc", "rocket", "thunder", "sniper", "saw", "bfg")}}

# per-page reset button label and the SquadAIMenu alias (its own rows: sqai_log + the Adaptive Tactics switch)
PAGE_RESET = "Reset everything in this page to default"


def ai_menu_lumps():
    """CVARINFO, MENUDEF, KEYCONF (all-pages + per-page reset aliases) from AI_MENU."""
    cv, menus, subs, names, vals = [], [], [], [], []
    pages = []  # (title, alias, page cvars) for the per-page reset buttons

    def row(r, tips=True):
        if isinstance(r, str):
            return ['\tStaticText " "', f'\tStaticText "{r}", 1']
        n, d = r[0], r[1]
        assert n not in names, n
        names.append(n)
        scope = "user" if n in AI_MENU_USER else "server"
        assert not tips or n in TIPS and '"' not in TIPS[n], f"{n}: add a tooltip to _TIPS"
        tip = [f'\tTooltip "{TIPS[n]}"'] if tips else []  # must follow its item directly
        if isinstance(d, bool):
            cv.append(f"{scope} bool {n}={str(d).lower()};")
            return [f'\tSquadOption "{r[2]}", "{n}", "OnOff"'] + tip + [f'\tStaticText "{t}"' for t in r[3:]]  # gold when changed (quickreact.zs)
        if isinstance(d, str) and d.startswith("#"):  # colour picker (Player Setup's sliders): (name, "#rrggbb", label)
            cv.append(f'{scope} color {n}="{d[1:3]} {d[3:5]} {d[5:7]}";')
            return [f'\tColorPicker "{r[2]}", "{n}"'] + tip
        if isinstance(r[2], list):  # choice: (name, default index, [value names], label)
            cv.append(f"{scope} int {n}={d};")
            vals.append(f'OptionValue "{n}"{{' + "".join(f'\n\t{i}, "{v}"' for i, v in enumerate(r[2])) + "\n}\n")
            item = "SquadColour" if n in ("sqai_lasercolor", "sqai_laserothercol", "sqai_sncolor") else "SquadOption"  # colour square (quickreact.zs)
            return [f'\t{item} "{r[3]}", "{n}", "{n}"'] + tip
        lo, hi, st, label, *sub = r[2:]
        assert lo <= d <= hi, n
        cv.append(f"{scope} {'int' if isinstance(d, int) else 'float'} {n}={d};")
        dec = len(f"{st:g}".partition(".")[2])
        hide = MENU_HIDE.get(n)  # (cvar, value): row hidden while that cvar has that value (UZDoom graycheck 'Hide')
        hide = f', "{hide[0]}", {hide[1]}, "Hide"' if hide else ""
        return [f'\tSquadSlider "{label}", "{n}", {lo}, {hi}, {st}, {dec}{hide}'] + tip + [f'\tStaticText "{t}"' for t in sub]

    ai_subs, ai_names = None, None  # "Everything else" and below go to their own menu (Squad Tactics Miscellanea)
    for item in AI_MENU:
        if item == "Everything else":
            ai_subs, ai_names, subs = subs, list(names), []
            continue
        if isinstance(item, str):  # top-menu heading over the pages below it
            subs += ['\tStaticText " "', f'\tStaticText "{item}", 1']
            continue
        if isinstance(item[0], str) and item[0].startswith("sqai_"):  # a setting shown on the top menu itself
            subs += row(item, tips=item[0] in TIPS)
            if item[0] == "sqai_log":  # its key (SquadMobLog, moblog.zs)
                subs += ['\tControl "Mark this moment in the log", "squad_logmark"',
                         '\tTooltip "Press it when an enemy does something odd: logs every enemy within 30 m, what it is doing and what blocks it. Look at the odd one to put it first. Needs the log on."']
            continue
        title, rows = item
        mn = "SquadAI_" + re.sub(r"\W", "", title)
        if title == "Weapon keys":  # bindable weapon rows filled in code (misc/weaponkeys.zs)
            mn = "SquadWeaponKeys"
        if title == "Adaptive Tactics":  # its own section: switch in the main menu, sliders on the page
            subs += ['\tStaticText " "', '\tStaticText "Adaptive Tactics", 1', '\tSquadOption "On", "sqai_adapton", "OnOff"',
                     f'\tSubmenu "Counter-doctrine settings", "{mn}"']
        else:
            subs.append(f'\tSubmenu "{title}", "{mn}"')
        m = [f'OptionMenu "{mn}"{{', f'\tTitle "{title}"']
        if title == "Weapon keys":
            m.insert(1, '\tClass "SquadWeaponKeysMenu"')
        before = len(names)
        for r in rows:
            m += row(r)
        alias = "sqai_reset_" + re.sub(r"\W", "", title).lower()
        pages.append((title, alias, names[before:]))
        if title != "Weapon keys":  # that page adds its rows and its reset button in SquadWeaponKeysMenu.Init
            m += ['\tStaticText " "', f'\tSafeCommand "{PAGE_RESET}", "{alias}"']
        menus.append("\n".join(m) + "\n}\n")
    assert AI_MENU_USER <= set(names), f"AI_MENU_USER: no such row {sorted(AI_MENU_USER - set(names))}"
    assert not set(TIPS) - set(names), f"tooltips for missing settings: {sorted(set(TIPS) - set(names))}"
    assert len({a for _, a, _ in pages}) == len(pages), "duplicate page reset alias"
    menu_resets = {"sqai_reset", "sqai_reset_ai", "sqai_reset_misc"}
    assert not ({a for _, a, _ in pages} | menu_resets) & set(names)
    assert not menu_resets & {a for _, a, _ in pages}, "page reset alias clashes with a menu reset alias"
    assert ai_subs is not None, 'AI_MENU: "Everything else" heading missing'
    misc_names = [n for n in names if n not in ai_names]
    reset_all = "Reset everything in all pages to default"
    top = ('AddOptionMenu "HDOptionsMenu"{\n\tSquadAIEntry "Squad Tactics AI", "SquadAIMenu"\n'  # both move below HD's add-on menu (quickreact.zs)
           '\tSquadAIEntry "Squad Tactics Miscellanea", "SquadMiscMenu"\n}\n'
           'OptionMenu "SquadAIMenu"{\n\tTitle "Squad Tactics AI"\n\tStaticText "Changes apply at once. Loadouts, health, armour: newly spawned marines.", 1\n'
           '\tStaticText " "\n\tSubmenu "Presets...", "SquadPresetMenu"\n'
           '\tSquadSlider "High-ping help: my ping (ms)", "sqai_pingcomp", 0, 500, 1, 0\n'
           '\tTooltip "For online play: marines and other monsters targeting you react and aim slower to make up for your ping. 0 = off."\n'
           + "\n".join(ai_subs)
           + f'\n\tStaticText " "\n\tSafeCommand "{reset_all}", "sqai_reset_ai"\n}}\n'
           'OptionMenu "SquadMiscMenu"{\n\tTitle "Squad Tactics Miscellanea"\n\tStaticText "Changes apply at once.", 1\n\tStaticText " "\n'
           + "\n".join(subs)
           + f'\n\tStaticText " "\n\tSafeCommand "{reset_all}", "sqai_reset_misc"\n}}\n'
           'OptionMenu "SquadPresetMenu"{\n\tTitle "Presets"\n\tClass "SquadPresetMenu"\n}\n'
           'OptionMenu "SquadPresetDeleteMenu"{\n\tTitle "Delete a saved preset"\n\tClass "SquadPresetDeleteMenu"\n}\n')
    aliases = [("sqai_reset", names), ("sqai_reset_ai", ai_names), ("sqai_reset_misc", misc_names)] + [(a, ns) for _, a, ns in pages]
    # every reset is a net command and the engine's buffer holds about 700 per tic (it quits the game past that): batches of 100, a tic apart
    keyconf = "".join(f'alias {a} "' + ";wait 1;".join(";".join("resetcvar " + n for n in ns[i:i + 100]) for i in range(0, len(ns), 100)) + '"\n' for a, ns in aliases)
    # toggle flips HD's hd_noscope 0 (scope always) <-> 1 (scope only while Zoom held); other values go to 0
    keyconf += ('alias squad_scope "toggle hd_noscope"\n'
                'addkeysection "Squad Tactics" "SquadTacticsKeys"\naddmenukey "Toggle scope view" squad_scope\n'
                'alias squad_laser "netevent sqlaser_toggle"\nalias squad_laseroff "netevent sqlaser_remove"\n'
                'addmenukey "Laser sight on/off (no key = Zoom + Mag Manager)" squad_laser\naddmenukey "Take laser sight off (no key = Use + Mag Manager)" squad_laseroff\n'
                'alias squad_logmark "netevent sqlog_mark"\naddmenukey "Mark this moment in the AI log" squad_logmark\n')
    cv.append("server int sqai_defaultsver=0;")  # hidden: default-migration progress, never reset by sqai_reset
    cv.append("user int sqai_pingcomp=0;")  # high-ping help: each player's own ping in ms, not owned by presets (SquadLatComp, generated)
    cv.append("nosave int sqai_userdefaultsver=0;")  # hidden: same for per-player settings, this computer only
    # hidden: saved user presets, config-only (not sent to other players) and local to this computer.
    # String cvars hold at most 255 chars, so each preset is split into chunks. "nosave" here means
    # CVAR_CONFIG_ONLY (still saved to the config file), not a forgetful cvar; it also makes
    # SetString take effect at once instead of waiting for the server-cvar change queue.
    for i in range(PRESET_SLOTS):
        cv.append(f'nosave string sqai_up_name{i}="";')
        for c in range(PRESET_CHUNKS):
            cv.append(f'nosave string sqai_up_data{i}_{c}="";')
    cv.append('user string sqai_presetname="My preset";')  # hidden: name typed in the Save row (kept per player, not reset)
    return "\n".join(cv) + "\n", "\n".join(vals) + top + "\n".join(menus), keyconf


def ai_defaults_lump():
    """Generated ZScript: move old saved defaults to the current defaults once, keeping values the player set."""
    rows = {}
    for item in AI_MENU:
        if isinstance(item, str):
            continue
        rs = [item] if isinstance(item[0], str) and item[0].startswith("sqai_") else item[1]
        for r in rs:
            if not isinstance(r, str) and isinstance(r[0], str) and r[0].startswith("sqai_"):
                d = r[1]
                rows[r[0]] = ("bool" if isinstance(d, bool) else "int" if isinstance(d, int) else "float" if isinstance(d, float) else "str", d)
    assert DEFAULTS_VERSION == max(DEFAULT_MIGRATIONS), "sqai_defaultsver version does not match the migration steps"
    out = ["// Generated by build.py from AI_MENU and DEFAULT_MIGRATIONS: moves untouched old defaults once.",
           "// A value that differs from every old default in its step was set by the player and is kept.",
           "class SquadDefaultsHandler:StaticEventHandler{"]
    for ver in sorted(DEFAULT_MIGRATIONS):
        out.append(f"\tvoid Move{ver}(){{")
        for n, olds in sorted(DEFAULT_MIGRATIONS[ver].items()):
            assert n in rows, n
            assert n not in AI_MENU_USER, n
            kind, now = rows[n]
            assert kind != "str", n
            for old in olds:
                if kind == "bool":
                    o = "true" if old else "false"
                    w = "true" if now else "false"
                    out.append(f'\t\t{{ let cv=CVar.FindCVar("{n}"); if(cv&&cv.GetBool()=={o})cv.SetBool({w}); }}')
                elif kind == "int":
                    out.append(f'\t\t{{ let cv=CVar.FindCVar("{n}"); if(cv&&abs(cv.GetFloat()-{float(old)!r})<0.0001)cv.SetInt({int(now)}); }}')
                else:
                    out.append(f'\t\t{{ let cv=CVar.FindCVar("{n}"); if(cv&&abs(cv.GetFloat()-{float(old)!r})<0.0001)cv.SetFloat({float(now)!r}); }}')
        for n, src in DEFAULT_COPIES.get(ver, {}).items():
            assert rows[n] == rows[src], n
            out.append(f'\t\t{{ let cv=CVar.FindCVar("{n}"),o=CVar.FindCVar("{src}"); if(cv&&o)cv.SetFloat(o.GetFloat()); }}')
        out.append("\t}")
    out.append("\tclearscope static double Rescale(string n,double v){ // a value saved on the old scale; -1 = this setting has only one scale")
    for n, (expr, olds) in RESCALED.items():
        assert rows[n][0] == "float", n
        out.append(f'\t\tif(n=="{n}")return ' + "".join(f"v=={o!r}?{float(rows[n][1])!r}:" for o in olds) + f"clamp({expr},0.,10.);")
    out += ["\t\treturn -1;", "\t}", "\tvoid RescaleOne(string n,double olddef,int from){",
            "\t\tlet cv=CVar.FindCVar(n);if(!cv)return;",
            "\t\tdouble v=cv.GetFloat();",
            "\t\tif(from<1&&v!=olddef&&v<=10)return; // a new config: already on the new scale",
            "\t\tif(v!=round(v)||(from<9&&v==1&&olddef==10))return; // not saved before: starts at the new default",
            "\t\tif(from<9&&v==15&&olddef==10)v=10; // its default before step 9",
            "\t\tcv.SetFloat(Rescale(n,v));", "\t}", "\tvoid RescaleAll(int from){"]
    out += [f'\t\tRescaleOne("{n}",{olds[0]!r},from);' for n, (_, olds) in RESCALED.items()]
    out.append("\t}")
    for ver in sorted(USER_DEFAULT_MIGRATIONS):
        out.append(f"\tvoid MoveUser{ver}(){{")
        for n, olds in sorted(USER_DEFAULT_MIGRATIONS[ver].items()):
            assert n in rows and n in AI_MENU_USER, n
            kind, now = rows[n]
            assert kind == "bool", n
            for old in olds:
                out.append(f'\t\t{{ let cv=CVar.FindCVar("{n}"); if(cv&&cv.GetBool()=={"true" if old else "false"})cv.SetBool({"true" if now else "false"}); }}')
        out.append("\t}")
    assert USER_DEFAULTS_VERSION == max(USER_DEFAULT_MIGRATIONS)
    out += ["\tvoid RunUser(){",
            '\t\tlet v=CVar.FindCVar("sqai_userdefaultsver");',
            f"\t\tif(!v||v.GetInt()>={USER_DEFAULTS_VERSION})return;",
            "\t\tint old=v.GetInt();"]
    for ver in sorted(USER_DEFAULT_MIGRATIONS):
        out.append(f"\t\tif(old<{ver})MoveUser{ver}();")
    out += [f"\t\tv.SetInt({USER_DEFAULTS_VERSION});", "\t}"]
    out += ["\tvoid Run(bool tick=false){",
            "\t\tRunUser(); // every PC: its own per-player settings",
            "\t\tif(multiplayer&&(consoleplayer>0||!tick))return; // the host owns server cvars; only once the game runs, before that the change would stay on its PC",
            '\t\tlet v=CVar.FindCVar("sqai_defaultsver");',
            f"\t\tif(!v||v.GetInt()>={DEFAULTS_VERSION})return;",
            "\t\tint old=v.GetInt();",
            f"\t\tif(old<{RESCALE_STEP})RescaleAll(old);"]
    for ver in sorted(DEFAULT_MIGRATIONS):
        out.append(f"\t\tif(old<{ver})Move{ver}();")
    out += [f"\t\tv.SetInt({DEFAULTS_VERSION});",
            "\t}",
            "\toverride void OnRegister(){Run();}",
            "\toverride void NewGame(){Run();}",
            "\toverride void WorldLoaded(WorldEvent e){Run();}",
            "\toverride void WorldTick(){Run(true);}",
            "}",
            ""]
    return "\n".join(out)


# Sniper laser beam piece: a 1x1x1 box round its middle, stretched by MODELDEF to 100 long, 1 thick (actor scale sets the real size)
SNBEAM_OBJ = "".join(f"v {x} {y} {z}\n" for x in (-.5, .5) for y in (-.5, .5) for z in (-.5, .5)) + "vt 0.5 0.5\n" + "".join(
    "f " + " ".join(f"{i}/1" for i in q) + "\n" for q in ((1, 2, 4, 3), (5, 7, 8, 6), (1, 5, 6, 2), (3, 4, 8, 7), (1, 3, 7, 5), (2, 6, 8, 4)))
# one Model block per frame: with several models in one block UZDoom draws them all at once, every colour on top of the others = a white beam
def snbeam_model(frame, path, obj, skin):
    return f'Model SquadSnBeam{{\n\tPath "{path}"\n\tModel 0 "{obj}"\n\tSkin 0 "{skin}"\n\tScale 100 1 1\n\tUSEACTORPITCH\n\tFrameIndex SQLB {frame} 0 0\n}}\n'
SNBEAM_MODELDEF = ("".join(snbeam_model(chr(65 + i), "models/sqbeam", "sqbeam.obj", f"sqbeam{i}.png") for i in range(len(LASER_COLS)))
                   # Custom colour: one canvas texture per player (SQLCAN<n>, painted by SquadLaserHandler.RenderOverlay), frame SQLB I + n
                   + "".join(snbeam_model(chr(73 + i), "", "models/sqbeam/sqbeam.obj", f"SQLCAN{i}") for i in range(17)))
LASER_ANIMDEFS = "".join(f"canvastexture SQLCAN{i} 4 4\n" for i in range(17))  # custom laser colour beam skins (16 = sniper marines)


def black_png(w, h, rgb=b"\0\0\0"):
    """Solid RGB PNG, black by default (thermal goggles' sky; sniper laser beam skin)."""
    import struct, zlib
    def chunk(k, d):
        return struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d) & 0xffffffff)
    raw = (b"\0" + rgb * w) * h
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")


def install(src, dst):
    # Never rewrite in place: a running game reads lumps lazily from the old bytes -> "corrupt zlib".
    # The swap fails while the game has the pk3 open, so a running game is left untouched.
    tmp = dst + ".new"
    with open(src, "rb") as f, open(tmp, "wb") as g:
        g.write(f.read())
    try:
        os.replace(tmp, dst)
    except PermissionError:
        os.remove(tmp)
        sys.exit(f"NOT installed: the game has {os.path.basename(dst)} open. Close it and rerun build.py.")
    print("installed", dst)
    mods = os.path.dirname(dst)
    for f in os.listdir(mods):  # older versions would load twice
        if (f == "SquadTactics.pk3" or f.startswith(("Squad Tactics v", "Squad_Tactics_v"))) and f != os.path.basename(dst):
            os.remove(os.path.join(mods, f))


def known_lump(hd, root, here):
    """Generated ZScript: every class name of HD and ours. A monster of any other class comes from another mod (misc/customs.zs)."""
    texts = [hd.read(n).decode("utf8", "replace") for n in hd.namelist() if n.startswith(root)
             and (n.lower().endswith(".zs") or "/actors/" in n.lower() or "decorate" in n.lower()) and not n.endswith("/")]
    texts += [open(f, encoding="utf-8").read() for f in glob.glob(os.path.join(here, "zscript", "*", "*.zs"))]
    names = {m.lower() for t in texts for m in re.findall(r"\b(?:class|actor)\s+(\w+)\s*(?=[:{]|replaces\b|abstract\b|play\b)", t, re.I)}
    assert {"hdmobbase", "vulcanettezombie", "plutochaingunner", "zm66marine"} <= names, "known_lump: class scan broken"
    return ("// Generated by build.py.\nclass SquadKnownClasses{\n\tstatic const name NAMES[]={\n"
            + ",\n".join(f"\t\t'{n}'" for n in sorted(names))
            + "\n\t};\n\tstatic bool Has(name n){for(int i=0;i<SquadKnownClasses.NAMES.size();i++)if(SquadKnownClasses.NAMES[i]==n)return true;return false;}\n}\n")


def main():
    hd = zipfile.ZipFile(HD_ZIP)
    root = hd.namelist()[0].split("/")[0] + "/"  # zip's single top folder, stripped by the engine
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as out:
        for path in {**PATCHES, **AMMO, **SPAWNS}:
            hdpath = RELEASE_PATH.get(path, path) if RELEASE else path
            out.writestr(hdpath, patched(hd, root, hdpath, PATCHES.get(path, []) + AMMO.get(path, []) + SPAWNS.get(path, [])))
        if PLUTO_CHAIN not in hd.read(root + "filter/doom.id.doom2.plutonia/decorate.txt").decode("utf8").replace("\r\n", "\n"):
            sys.exit("Plutonia chaingunner replacer changed in HD: update SquadPlutoChaingunner in bfgmarine.zs + PLUTO_CHAIN")
        out.write(os.path.join(os.path.dirname(os.path.abspath(__file__)), "README.txt"), "README.txt")
        art = os.path.join(os.path.dirname(os.path.abspath(__file__)), "sprites")  # gunart.py, pistolart.py, sgzmart.py, marineart.py
        for f in sorted(os.listdir(art)):
            out.write(os.path.join(art, f), "sprites/" + f)
        here = os.path.dirname(os.path.abspath(__file__))
        for f in sorted(glob.glob(os.path.join(here, "zscript", "*", "*.zs"))):  # our code: zscript/ai, marines, misc
            out.write(f, "zscript/squad_" + os.path.basename(f))
        for i in (1, 2, 3):  # BFG marine laughs (cut + faded from a video clip)
            out.write(os.path.join(here, "sounds", f"sqbfglf{i}.ogg"), f"sounds/sqbfglf{i}.ogg")
        for s in ("sqshade", "sqshade2", "sqshade3", "sqshadec"):  # ShellShade static: three 3 s loops (1, 2 generated, 3 from a CC0 recording) + the crackle when it shoots (generated)
            out.write(os.path.join(here, "sounds", s + ".ogg"), f"sounds/{s}.ogg")
        out.writestr("LANGUAGE", LANGUAGE)
        out.writestr("zscript/squad_presetdata.zs", ai_preset_lump())  # generated: built-in presets + preset-owned cvars
        bleedhp = "if(bloodloss<blhlth)return 1;" not in hd.read(root + "zscript/mob_damage.zs").decode("utf8")  # HD main: bleeding lowers monster health; HD's release: kills at a blood loss limit
        out.writestr("zscript/squad_latcomp.zs", latcomp_lump() + f"\nconst SQHD_BLEEDHP={int(bleedhp)}; // 1: bleeding lowers monster health\n")  # generated: high-ping help, read on top of any preset
        out.writestr("zscript/squad_known.zs", known_lump(hd, root, here))
        lumps = ai_menu_lumps()
        for lump, text in zip(("CVARINFO", "MENUDEF", "KEYCONF"), lumps):  # marine AI menu
            out.writestr(lump, text)
        out.writestr("zscript/squad_ailog.zs", ailog.zs(here, lumps[0], VERSION) + "\n" + ai_defaults_lump() + "\n" + shiny_lump())  # AI log + default migration + shiny floors
        out.writestr("TRNSLATE", TRNSLATE)
        out.write(os.path.join(here, "shaders", "squadthermal.fp"), "shaders/squadthermal.fp")  # thermal goggles (misc/thermal.zs)
        _cam = open(os.path.join(here, "shaders", "squadthermcam.fp"), encoding="utf-8").read()  # thermal scopes: clean + sensor look
        for _i, _p in enumerate(THERMAL_PALS):  # one shader per look x colours (sqai_thermpal)
            out.writestr(f"shaders/squadthermcamc{_p.lower()}.fp", f"#define SQPAL {_i}\n" + _cam)
            out.writestr(f"shaders/squadthermcamr{_p.lower()}.fp", f"#define SQREAL 1\n#define SQPAL {_i}\n" + _cam)
            out.writestr(f"shaders/squadthermcams{_p.lower()}.fp", f"#define SQREAL 1\n#define SQ640 1\n#define SQPAL {_i}\n" + _cam)
            out.writestr(f"shaders/squadthermcamd{_p.lower()}.fp", f"#define SQ640 1\n#define SQPAL {_i}\n" + _cam)
        out.writestr("ANIMDEFS", THERMAL_ANIMDEFS + LASER_ANIMDEFS)
        out.write(os.path.join(here, "shaders", "squadteargas.fp"), "shaders/squadteargas.fp")  # tear gas on your eyes (misc/teargas.zs)
        out.writestr("GLDEFS", 'HardwareShader PostProcess scene{\n\tName "SquadTearGas"\n\tShader "shaders/squadteargas.fp" 330\n\tUniform float u_dose\n\tUniform float u_time\n}\n' + NVSCENE_GLDEFS + 'HardwareShader PostProcess scene{\n\tName "SquadThermal"\n\tShader "shaders/squadthermal.fp" 330\n\tUniform float u_gain\n\tUniform float u_time\n\tUniform float u_real\n\tUniform float u_glow\n\tUniform float u_pal\n\tUniform float u_agc\n\tUniform float u_bright\n\tUniform float u_dim\n\tUniform float u_sky\n\tUniform float u_tx\n\tUniform float u_ty\n\tUniform float u_shut\n\tUniform float u_fpn\n\tUniform float u_s640\n\tUniform float u_range\n}\n' + THERMAL_CAMGLDEFS)
        out.writestr("textures/sqthsky.png", black_png(64, 64))  # thermal sky
        out.writestr("models/sqbeam/sqbeam.obj", SNBEAM_OBJ)  # sniper laser beam piece (marines/sniper.zs SquadSnBeam)
        for _i, (_c, _rgb) in enumerate(LASER_COLS):  # beam skin per laser colour (frame SQLB A + n)
            out.writestr(f"models/sqbeam/sqbeam{_i}.png", black_png(4, 4, _rgb))
        out.writestr("MODELDEF", SNBEAM_MODELDEF)
        lt = os.path.join(here, "laser_textures.txt")  # laserart.py: floor guns with the laser built in (HD sprite + laser patch)
        out.writestr("TEXTURES", TEXTURES + (open(lt).read() if os.path.exists(lt) else ""))
        out.writestr("filter/doom.id/textures.squadarmour", TEXTURES_ID)  # loaded after the root TEXTURES
        lt = os.path.join(here, "laser_textures_fd.txt")  # the same on FreeDoom for guns with other art there (loaded after the root TEXTURES)
        if os.path.exists(lt):
            out.writestr("filter/doom.freedoom/textures.squadlaser", open(lt).read())
        out.writestr("MAPINFO", reality_skills(hd, root) + 'GameInfo{\n\tAddEventHandlers="SquadInsulatedHandler","SquadBabTip","SquadImpHandler","SquadCustomTip","SquadCustomHandler","SquadMarineCapHandler","SquadNoise","SquadRushHandler","SquadHuntHandler","SquadLadderHandler","SquadAdaptHandler","SquadMoraleHandler","SquadCrushHandler","SquadBlastHandler","SquadHeavyHandler","SquadRouteHandler","SquadSearchHandler","SquadAILog","SquadMobLog","SquadGasHandler","SquadZapHandler","SquadFireHandler","SquadBustHandler","SquadDarkHandler","SquadPickSlotHandler","SquadMidTex","SquadThermalHandler","SquadWarmHandler","SquadLaserHandler","SquadSmokeHandler","SquadBloodHandler","SquadObitHandler","SquadDefaultsHandler"\n}\n')
        out.writestr("SNDINFO", "squad/coughoof dsoof\nsquad/coughnoway dsnoway\nsquad/coughpain dsplpain\n" + "".join(f"$rolloff squad/cough{s} 100 1000\n" for s in ("oof", "noway", "pain"))  # tear gas coughs (coughart.py)
                     + "".join(f"squad/{a} sounds/{b}.ogg\n$rolloff squad/{a} {near} 592\n$limit squad/{a} 4\n" for a, b, near in (("shadehum0", "sqshade", 220), ("shadehum1", "sqshade2", 220), ("shadehum2", "sqshade3", 220), ("shadecut", "sqshadec", 220)))  # gone by 16 m
                     + "squad/kamikaze dspdiehi\nsquad/sawidle dssawidl\nsquad/sawfull dssawful\nsquad/sawhit dssawhit\n"
                     + "".join(f"squad/bfglaugh{i} sounds/sqbfglf{i}.ogg\n$rolloff squad/bfglaugh{i} 100 550\n" for i in (1, 2, 3)))  # BFG marine laughs: full volume, fade out by ~15 m  # kamikaze = Thunder Marine battle cry + chainsaw marine scream (Doom's own lump)
    if BROKEN:
        sys.exit(f"{len(BROKEN)} patch(es) no longer fit HD, NOT installed:\n\n" + "\n\n".join(BROKEN))
    print("built", OUT)
    if "--no-install" not in sys.argv and not RELEASE:  # the game plays HD main: a release build stays in build/release/
        install(OUT, INSTALL)


if __name__ == "__main__":
    main()
