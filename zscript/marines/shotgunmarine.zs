//Squad Tactics: shotgun marine (packed as zscript/squad_shotgunmarine.zs, included from mob_zomshotgun.zs).
//Own hostile class ShotgunMarine (ZombieShotgunner subclass, Doomguy body like the helmeted jackboot): 70% Hunter, 30% Slayer, full side saddles.
//Slayer: both barrels 1 in 5 (HD 1 in 6). Full auto: 1 in 5 attacks = 3 shots 6 tics apart (the player's auto rate).
//Hunter marines pace their shots like the ZM66 marine (SquadAfterShot below); when hosing, semi/auto waits 7-13 tics between shots. Fire mode never flips (HD's shotgunners flip semi/pump).
//The fire-mode checks sit in HD's ZombieShotgunner states (SHOTGUN_MARINE in build.py); squadsg 0 = HD's shotgunners, vanilla.
extend class ZombieShotgunner{
	int squadsg; //shotgun marine gun, 0 HD's, 1 pump, 2 semi, 3 auto, 4 Slayer
	int squadsgburst; //auto shots left in this burst
	//shot while firing (SquadCover.SquadWildPain): ZM66 auto, Hunter semi/auto on, pump one shot, Slayer barrel by barrel
	override int SquadWildShot(bool check){
		bool pump=squadsg==1||!squadsg&&!semi;
		if(jammed||gunloaded<1||wep==0&&pump&&gunspent>0)return 0;
		if(check)return 1;
		if(wep==0&&gunspent>0){gunloaded--;gunspent=0;SquadWildShell();if(gunloaded<1)return 0;} //semi/auto: the shot just fired cycles first (HD does it a frame later)
		if(wep==-1){
			gunloaded--;gunspent++;
			A_StartSound("weapons/rifle",CHAN_WEAPON);
			HDBulletActor.FireBullet(self,"HDB_426");
			return 2;
		}
		if(wep==1){
			gunloaded--;gunspent++;
			A_StartSound("weapons/slayersingle",CHAN_WEAPON);
			Slayer.Fire(self,1,(choke>>3));
			return gunloaded>0?random(3,5):-1;
		}
		Hunter.Fire(self,choke);
		if(pump){gunspent=1;return -1;} //pump: chambers after the flinch
		gunloaded--;gunspent=0;
		SquadWildShell();
		return squadsg==3?3:random(4,7);
	}
	int lastinginjury,squadsaves; double squadinj; //shotgun marine limp + aim shake like HD's operators (ShotgunMarine only)
	//AI log (sqai_log): the last A_StartAim throw applied and the Hunter pellet numbering for the diagnostics
	int squadhaimat,squadhseq,squadhthrowat; double squadhup,squadhright,squadhbound;
	void SquadHAimBegin(){squadhthrowat=0;squadhup=0;squadhright=0;squadhbound=0;}
	void SquadHAimThrown(double bound,double up,double right){squadhbound=bound;squadhup=up;squadhright=right;squadhthrowat=level.time;}
	int SquadHNext(){return ++squadhseq;}
	//Hunter marine after a shot (build.py SHOTGUN_MARINE): what the ZM66 marine does after a burst (HD's A_CheckKeepShooting):
	//you in view = back to chasing; else 60% fires again at your last spot; Slayer and HD's shotgunners keep HD's flow
	void SquadAfterShot(){
		if(squadsg<1||squadsg>3)return;
		if(threat||CheckTargetInSight()||!target||gunloaded<1||frandom(0,1)>=0.6)setstatelabel("see");
		else setstatelabel("shoot");
	}
}
//Close-range Hunter aim (build.py DOWN_AIM): HD's A_StartAim leaves more of its 13-degree throw-off at close range because
//a big, near target needs fewer settling tics. Keep the same settling and random lead, but scale the residual throw alone.
//sqai_hunternear is a percentage of HD's own error (100 = unchanged); no change at 10 m or farther.
class SquadHunterAim play{
	static void Begin(actor a){
		let h=ZombieShotgunner(a);
		if(!h||!(h is "ShotgunMarine")||h.squadsg<1||h.squadsg>3)return;
		h.SquadHAimBegin();
	}
	static double Cap(actor a,double bound){
		let h=ZombieShotgunner(a);
		if(!h||!(h is "ShotgunMarine")||h.squadsg<1||h.squadsg>3||h.lasttargetdist>=10*HDCONST_ONEMETRE)return bound;
		return bound*SquadLatComp.Hunternear(h.target)/100.;
	}
}
extend class HDBulletActor{ //handler diagnostics only; set while sqai_log is on
	actor squadhshooter,squadhgoal; int squadhid; bool squadhactorhit,squadhdamagehit,squadhworldhit;
	void SquadHPellet(actor shooter,actor goal,int id){squadhshooter=shooter;squadhgoal=goal;squadhid=id;}
	bool SquadHMarkDamage(){if(squadhdamagehit)return false;squadhdamagehit=true;return true;}
	bool SquadHMarkOther(){if(squadhactorhit)return false;squadhactorhit=true;return true;}
	bool SquadHMarkWorld(){if(squadhworldhit)return false;squadhworldhit=true;return true;}
}
class ShotgunMarine:ZombieShotgunner{ //(summon)
	default{maxdropoffheight 64; //HD wall climb limit (CheckClimb reads the default)
		//$Category "Monsters/Hideous Destructor"
		//$Title "Shotgun Marine"
		//$Sprite "ALY5A1"
		accuracy 1;
		health 100; //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
		painchance 100;
	}
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; //attack first on sight (quickreact.zs)
	//HD's operator lasting injury (mob_operator.zs damagemobj): a hit that would kill may leave it on 5 health with an injury instead
	override int damagemobj(actor inflictor,actor source,int damage,name mod,int flags,double angle){
		if(
			health>0
			&&!(flags&DMG_FORCED)
			&&damage<TELEFRAG_DAMAGE
			&&damage>=health
			&&mod!="raisedrop"
			&&mod!="spawndead"
			&&damage<random(12,300-(lastinginjury<<1))
			&&((mod=="bleedout"&&random(0,12))||random(0,2))
			&&squadsaves++<CVar.FindCVar("sqai_saves").GetInt() //death save limit, menu sqai_saves
		){
			lastinginjury+=max((mod=="bashing"?0:1),(damage>>5));
			squadinj=max(squadinj,frandom(0,1));
			damage=health-5;
		}
		return super.damagemobj(inflictor,source,damage,mod,flags,angle);
	}
	//operator limp scaled to this body's speed (HD operator 16, floor 13 down to 8 for tough marines); heals like theirs, per chase call
	void SquadLimp(){
		if(lastinginjury<1)return;
		double f=default.speed/16.;
		speed=min(speed,max((13.-5*squadinj)*f,default.speed-lastinginjury*frandom(0.5,1.)*f));
		if(!random(0,50+lastinginjury))lastinginjury--;
	}
	override void beginplay(){
		super.beginplay();
		wep=!(self is "ShellShadeMarine")&&!(self is "EngineerHunterMarine")&&SquadAI.Roll(sqai_slayer)?1:0; //30% Slayer, 70% Hunter; ShellShade and engineer marines: Hunter only
		squadsg=wep?4:SquadAI.Roll(sqai_hunterauto)?3:random(1,2); //Hunter: 1 in 5 full auto, else pump or semi 50/50
		squadhose=(squadsg==2||squadsg==3)&&SquadHoseRoll(); //semi or full-auto Hunter
		if(squadsg<4)minmissilechance=24; //Hunter: shoots as readily as the ZM66 marine (HD operator value)

		SquadStockFrags();
	}
	override void SquadSkinFix(){
		if(squadskinspr)return;
		if(squadzerkend)squadskinspr=GetSpriteIndex("ALY1");
		else if(squadraised)SquadDrawGun();
		else squadskinspr=GetSpriteIndex(wep?"AL11":"ALY5");
	}
	override void postbeginplay(){
		super.postbeginplay();
		semi=squadsg==2||squadsg==3;
		squadskinspr=GetSpriteIndex(wep?"AL11":"ALY5"); //Allied Marines shotgun / SSG marine, forced every tic by HDHumanoid.Tick
		sprite=squadskinspr;
		int m=random(1,3);
		A_SetTranslation(m==1?"WhiteEnforcer":m==3?"BlackEnforcer":"BrownEnforcer"); //HD's Hunter operator colours
		givearmour(1.,0.12,0.6); //like our other marines
	}
	states{
	gib:
		#### O 0;
		goto gib2; //Doomguy-body gib frames, like the helmeted jackboot
	}
	override void Tick(){
		super.Tick();
		if(squadsaves&&health>SpawnHealth()>>1)squadsaves=0; //healed over half: death saves refill
	}
}
//ShellShade marine: takes every HD ShellShade spawn (SquadMarineCapHandler.CheckReplacement), so HD's odds stay.
//A Hunter marine with HD's ShellShade invisibility; selfish (squadselfish): no cover, no helping teammates, no ladders,
//no DERP kicks, no rushes. Still steps out of teammates' line of fire.
class ShellShadeMarine:ShotgunMarine{ //(summon)
	default{
		//$Category "Monsters/Hideous Destructor"
		//$Title "Shellshade Marine"
		//$Sprite "ALY5A1"
		tag "$TAG_BLURSPHEREZOMBIE";
	}
	int invisticker;
	const SHADEHUM=26; //own sound slots: the static
	const SHADECUT=27; //the crackle
	bool shadehumon,shadehumcut;int shadehumkind,shadehumt,shadehumlen;double shadehumvol,shadehumfade; //shadehumt: below 0 = quiet, 0 up = tics into a swell
	//Static that swells for 3-4 s, then stays quiet for 3-6 s; a crackle on top when a shot shows it. Sound only: cfrandom/crandom.
	void ShadeHumTick(){
		double vol=min(1.,sqai_shadehum*0.75);
		if(health<1||!bshadow||vol<=0){
			if(!shadehumon)return;
			if(vol>0&&shadehumvol>0){ //dead: fades out over 2 s from where it was
				if(shadehumfade<=0)shadehumfade=shadehumvol/(2*TICRATE);
				shadehumvol-=shadehumfade;
				if(shadehumvol>0.0001){A_SoundVolume(SHADEHUM,shadehumvol);return;}
			}
			A_StopSound(SHADEHUM);shadehumon=false;shadehumvol=shadehumfade=0;
			return;
		}
		if(!shadehumon){
			shadehumon=true;shadehumt=-crandom(1,210);shadehumlen=crandom(105,140);
			A_StartSound(shadehumkind==1?"squad/shadehum1":shadehumkind==2?"squad/shadehum2":"squad/shadehum0",SHADEHUM,CHANF_LOOPING,vol*0.3,pitch:cfrandom(0.96,1.04));
		}
		if(invisticker>0){
			if(!shadehumcut)A_StartSound("squad/shadecut",SHADECUT,CHANF_DEFAULT,vol,pitch:cfrandom(0.94,1.06));
			shadehumcut=true;
		}else shadehumcut=false;
		if(++shadehumt>=shadehumlen){shadehumt=-crandom(105,210);shadehumlen=crandom(105,140);}
		double up=0;
		if(shadehumt>0){
			double u=double(shadehumt)/shadehumlen;
			up=u<0.45?sin(90*u/0.45):cos(90*(u-0.45)/0.55);
		}
		shadehumvol=vol*(0.3+0.7*up*up);
		A_SoundVolume(SHADEHUM,shadehumvol);
	}
	override void beginplay(){squadselfish=true;super.beginplay();squadhose=false;} //no standing full-auto fire
	override void postbeginplay(){super.postbeginplay();bshadow=true;shadehumkind=random(0,2);} //one of three kinds of static, kept for life
	override void deathdrop(){ //HD's ShellShade: its Blur Sphere drops (HD 3 in 4, menu sqai_shadesphere)
		super.deathdrop();
		A_SetRenderStyle(1,STYLE_Normal);bspecialfiredamage=false;
		if(bshadow){
			if(SquadAI.Roll(sqai_shadesphere))A_DropItem("HDBlurSphere");
			bshadow=false;
		}
	}
	override void Tick(){ //HD's ShellShade flicker (1 tic in 8 on the move), also 1 tic in 16 standing still; shows for 12 tics (350 ms) after a shot (frame F)
		super.Tick();
		if(bdestroyed||isFrozen())return;
		if(bshadow){
			if(frame==5)invisticker=12;
			else if(invisticker>0)invisticker--;
		}
		ShadeHumTick();
		if(!bshadow)return;
		bool invis=!invisticker&&(level.time&(1|2|4));
		if(!invisticker&&frame<5&&abs(vel.x)<2&&abs(vel.y)<2)invis=(level.time&15)!=0;
		bspecialfiredamage=invis;
		if(invis)A_SetRenderStyle(0,STYLE_None);
		else A_SetRenderStyle(1,STYLE_Fuzzy);
	}
}
