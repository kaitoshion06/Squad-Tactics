//Squad Tactics: our additions to HD's HDOperator (packed as zscript/squad_operator.zs, included from mob_operator.zs)
//and the marines built on it. HD's own file only gets one-line hooks (OPERATOR/AMMO_OPERATOR in build.py).
extend class HDOperator{
	//shot while firing (SquadCover.SquadWildPain): ZM66, SMG, Hunter or pistol; rockets, Thunder Buster, BFG never spray
	override int SquadWildShot(bool check){
		if(squadraised)return 0;
		int w=abs(wep);
		bool gun=wep>0&&gunloaded>0&&(w==HDMW_ZM66||w==HDMW_SMG||w==HDMW_HUNTER||w==HDMW_BOSS);
		bool pis=!gun&&pistolloaded>0&&(wep<0||gunloaded<1);
		if(!gun&&!pis||jammed&&gun&&w==HDMW_ZM66)return 0;
		if(check)return 1;
		if(pis){
			pistolloaded--;
			A_StartSound("weapons/pistol",CHAN_WEAPON);
			HDBulletActor.FireBullet(self,"HDB_9",spread:4.,speedfactor:frandom(0.97,1.03));
			A_EjectPistolCasing();
			return random(4,6);
		}
		gunloaded--;
		if(w==HDMW_ZM66){
			A_StartSound("weapons/rifle",CHAN_WEAPON);
			HDBulletActor.FireBullet(self,"HDB_426");
			return 2;
		}
		if(w==HDMW_SMG){
			A_StartSound("weapons/smg",CHAN_WEAPON,volume:0.7);
			HDBulletActor.FireBullet(self,"HDB_9",speedfactor:1.1);
			A_EjectSMGCasing();
			return 3;
		}
		if(w==HDMW_BOSS){ //one 7.76 round, then the bolt
			A_StartSound("weapons/bigrifle2",CHAN_WEAPON,CHANF_OVERLAP,pitch:1.1);
			HDBulletActor.FireBullet(self,"HDB_776",speedfactor:1.07);
			return 30;
		}
		Hunter.Fire(self);
		SquadWildShell();
		return random(4,6);
	}
	virtual bool SquadRocketPick(double d){return false;} //rocket launcher pick in CanDoMissile (build.py), SquadRocketRules classes
	bool SquadRL(){return !squadraised&&abs(wep)==HDMW_ROCKET&&(self is "RocketMarine"||squadally);} //rocket marine range rules: our rocket marine + allied rocket launcher operators
	//Squad Tactics pistol carriers: 3 in 10 on death (build.py OPERATOR hook at HD's HDPistol drop). Not a death = HD's drop as before.
	bool SquadDeathPistolDrop(){
		if(squadnopistol)return false;
		if(health>0||!SquadLadder.IsMarine(self))return true;
		return SquadAI.Roll(3);
	}
	SpriteID squadspr[10]; //0 PLAY, Allied Marines 1 fists, 2 pistol, 3 ZM66/SMG, 4 Hunter, 5 rocket, 6 Slayer, 7 Thunder Buster, 8 BFG, 9 boss rifle
	bool squadnogl; //ZM66/SMG marine without a grenade launcher
	bool squadsmggl; //SMG marine with the launcher: carries the GL SMG instead of a Blooper
	int squadzmfire; //ZM66/SMG marine fire mode, 0 HD's, 1 ZM66 auto bursts, 2 3-round burst
	int squadsmgburst; //SMG marine rounds fired this burst
	double squadinj; //tough marine injury strength 0-1
	int squadnoboomat; //last time a teammate near the blast spot sent it to the pistol (AI log)
	int squadsaves; //HD's lasting-injury death saves used (build.py TOUGH_OPERATOR hook)
	bool SquadSave(){return !SquadTough()||squadsaves++<CVar.FindCVar("sqai_saves").GetInt();}

	//raised after dropping its guns = scavenger (HDHumanoid squad* code); a map corpse never dropped one
	override void SquadRaise(){
		if(bhasdropped&&!squadorig){
			int w=abs(wep);
			squadorigtype=w==HDMW_ZM66?SHG_ZM66:w==HDMW_HUNTER?SHG_HUNTER:w==HDMW_SMG?SHG_SMG:SHG_PISTOL;
			squadorig=SquadAmmoKind(squadorigtype);
		}
		super.SquadRaise();
	}
	void SquadSprInit(){ //end of beginplay
		string s="PLAYALY1ALY2ALY3ALY5ALY9AL11ALY8AL10AL17";
		for(int i=0;i<10;i++)squadspr[i]=GetSpriteIndex(name(s.mid(i*4,4)));
	}
	//states re-set PLAY (spawn, raise): show the held gun; POSS (turning zombie) and PLYC corpses stay untouched
	void SquadSprTick(){
		if(squadsaves&&health>SpawnHealth()>>1)squadsaves=0; //healed over half: death saves refill
		if(!bplayingid)return;
		int k=-1;
		for(int i=0;i<10;i++)if(sprite==squadspr[i])k=i;
		if(k<0)return;
		static const int WEPSET[]={2,3,4,3,5,7,8,9}; //HDMW_* (0 = pistol out)
		static const int SCAVSET[]={1,2,3,3,3,4,6}; //SHG_*: raised scavenger's held gun
		int w=wep;
		if(w>0&&(InStateSequence(curstate,ResolveState("shootpistol"))||InStateSequence(curstate,ResolveState("firepistol"))))w=0; //HD fires the pistol with the main gun still picked when it is empty
		if(w<0&&abs(w)==HDMW_ZM66&&SquadJammed())w=-w; //ZM66 jammed: HD picks the pistol sprite (negative wep), but the gun is still in hand
		sprite=squadspr[squadzerkend?1:squadraised?SCAVSET[squadgun?squadtype:SHG_NONE]:WEPSET[clamp(w,0,7)]];
		if(frame<=22&&SquadBarePose())sprite=squadspr[1]; //down, dead or being raised: weaponless set
	}
	void SquadSprBare(){
		if(!bplayingid)return;
		for(int i=0;i<10;i++)if(sprite==squadspr[i]){sprite=squadspr[1];return;}
	}
	//explosives vs teammates (our marines only, SquadBlastTeam is false on HD's): a live monster on its side within sqai_teamgl m of the
	//GL grenade / rocket spot = gun, else pistol, else no shot
	//Adaptive Tactics, explosives: a hostile rocket marine's launcher shot goes in grenade mode (HD's shootgl: lobbed at the ground by you,
	//no rocket motor) sqai_adboomrl* in 10; a burst that goes on rolls again from rocket mode
	bool squadrllob;
	void SquadRLGren(){
		squadrllob=false;
		if(bfriendly||wep!=HDMW_ROCKET||!(self is "RocketMarine")||!SquadAI.Roll(SquadAdapt.BoomRL()))return;
		squadrllob=true;
		setstatelabel("shootgl");
	}
	void SquadRLGrenEnd(){
		if(!squadrllob)return;
		squadrllob=false;
		if(!A_CheckKeepShooting("shootrl"))setstatelabel("see");
	}
	void SquadNoBoom(){
		if(!SquadBlastTeam(lasttargetpos,sqai_teamgl*HDCONST_ONEMETRE))return;
		if(gunloaded>0&&wep==HDMW_ZM66)setstatelabel("shootzm66");
		else if(gunloaded>0&&wep==HDMW_SMG)setstatelabel("shootsmg");
		else if(gunloaded>0&&wep==HDMW_HUNTER)setstatelabel("shootsg");
		else if(pistolloaded>0){if(wep==HDMW_ROCKET)wep=-wep;squadnoboomat=level.time;setstatelabel("shootpistol");}
		else setstatelabel("see");
	}

	//enemy ammo reserves: 5-6 ZM66 / 4-7 SMG spare mags (16-28 shells) for the main gun, 2-3 rocket grenades for the launcher (6-10 for the rocket launcher marine), pistol mags per marine type (AI menu, Loadouts page)
	void SquadStockOperator(){
		if(self is "BotBot"){
			squadinf=true;
			return;
		}
		int w=abs(wep);
		if(w==HDMW_THUNDER){ //Thunderbuster marine: 2-3 spare batteries, 4 spare pistol mags, no grenade launcher
			SquadStockMags("HDBattery",SquadAI.Rnd(sqai_tbbat0,sqai_tbbat1),20);
			SquadStockMags("HD9mMag15",SquadAI.Rnd(sqai_thunderpmags0,sqai_thunderpmags1),15);
			glloaded=false;
			return;
		}
		if(w==HDMW_BOSS){ //sniper marine: spare boss rifle clips (HD's clip count: 1010 = 10 fresh rounds), pistol mags
			SquadStockMags("HD7mClip",SquadAI.Rnd(sqai_snclips0,sqai_snclips1),1010);
			SquadStockMags("HD9mMag15",SquadAI.Rnd(sqai_snpmags0,sqai_snpmags1),15);
			glloaded=false;
			return;
		}
		if(w==HDMW_BFG){ //BFG marine: 6-8 batteries counting the two in the gun, 4 pistol mags, no grenade launcher
			SquadStockMags("HDBattery",SquadAI.Rnd(sqai_bfgbat0,sqai_bfgbat1)-2,20);
			SquadStockMags("HD9mMag15",SquadAI.Rnd(sqai_bfgpmags0,sqai_bfgpmags1),15);
			glloaded=false;
			return;
		}
		if(w==HDMW_ZM66)SquadStockMags("HD4mMag",SquadAI.Rnd(sqai_mags0,sqai_mags1),50);
		else if(w==HDMW_SMG)SquadStockMags("HD9mMag30",SquadAI.Rnd(sqai_smgmags0,sqai_smgmags1),30);
		else if(w==HDMW_HUNTER)SquadPocket("HDShellAmmo",SquadAI.Rnd(sqai_shells0,sqai_shells1));
		bool rm=self is "RocketMarine";
		if(!squadnogl)SquadPocket("HDRocketAmmo",rm?SquadAI.Rnd(sqai_rmrockets0,sqai_rmrockets1):SquadAI.Rnd(sqai_rockets0,sqai_rockets1)); //ZM66 marine without a launcher: no rocket grenades
		SquadStockMags("HD9mMag15",rm?SquadAI.Rnd(sqai_rocketpmags0,sqai_rocketpmags1):self is "SMGMarine"?SquadAI.Rnd(sqai_smgpmags0,sqai_smgpmags1):SquadAI.Rnd(sqai_zm66pmags0,sqai_zm66pmags1),15); //HD's own operators use the ZM66 numbers
	}
	class<HDAmmo> SquadMainAmmo(){
		int w=abs(wep);
		if(w==HDMW_ZM66)return "HD4mMag";
		if(w==HDMW_SMG)return "HD9mMag30";
		if(w==HDMW_HUNTER)return "HDShellAmmo";
		if(w==HDMW_THUNDER||w==HDMW_BFG)return "HDBattery";
		if(w==HDMW_BOSS)return "HD7mClip";
		return "HDRocketAmmo";
	}
	int SquadBfgNeed(){return gunloaded==-3?0:gunloaded==-2?1:2;} //fresh batteries still missing from the open BFG (stages: bfgmarine.zs)
	//what the pockets can still reload (the reload state's own choices)
	bool SquadCanMain(){
		int w=abs(wep);
		if(SquadNoMain())return false; //main gun knocked away by a fall
		if(w==HDMW_BFG)return gunloaded<1&&SquadHas("HDBattery")>=SquadBfgNeed();
		return gunloaded<((w==HDMW_ZM66||w==HDMW_SMG||w==HDMW_THUNDER)?1:gunmax)&&SquadHas(SquadMainAmmo())>0; //boss rifle: tops up from a clip
	}
	bool SquadCanGL(){return abs(wep)<HDMW_ROCKET&&!SquadNoMain()&&!glloaded&&!squadnogl&&SquadHas("HDRocketAmmo")>0;}
	bool SquadCanReload(){
		return (pistolloaded<15&&SquadBestMag("HD9mMag15")>pistolloaded)||SquadCanMain()||SquadCanGL();
	}
	override bool SquadAllDry(){
		return gunloaded<1&&(SquadNoMain()||SquadHas(SquadMainAmmo())<(abs(wep)==HDMW_BFG?SquadBfgNeed():1))&&pistolloaded<1&&SquadHas("HD9mMag15")<1;
	}
	//a ZM66 jam is cleared by HD's unjam state itself (its own roll every 10 tics): HD's ReloadNow would jump to reload -> reloadmag every few tics and click in a loop, so no reload start while jammed or unjamming
	bool SquadJammed(){return jammed||InStateSequence(curstate,ResolveState("unjam"));}
	bool ReloadNow(double dist){return !SquadJammed()&&ReloadNowHD(dist)&&SquadCanReload();} //HD's renamed ReloadNowHD
	bool LeaveToReload(double dist){return !SquadJammed()&&LeaveToReloadHD(dist)&&SquadCanReload();}
	//in A_HDChase before HD's reload: a gun dry with nothing for it in the pockets = go look for its ammo
	//(target out of view, or every gun dry). True = resupply started, the chase call ends there
	bool SquadResupply(bool canmelee){
		if(
			squadraised
			||squadinf
			||!canmelee
			||level.time<squadrestil
			||InStateSequence(curstate,ResolveState("squadresupply"))
		)return false;
		class<HDAmmo> m=SquadMainAmmo();
		if(!SquadNoMain()&&gunloaded<1&&SquadHas(m)<(abs(wep)==HDMW_BFG?SquadBfgNeed():1)&&squadneeds.find(m)==squadneeds.size())squadneeds.push(m);
		class<HDAmmo> p="HD9mMag15";
		if(!squadnopistol&&pistolloaded<1&&SquadHas(p)<1&&squadneeds.find(p)==squadneeds.size())squadneeds.push(p);
		class<HDAmmo> r="HDRocketAmmo";
		if(abs(wep)<HDMW_ROCKET&&!SquadNoMain()&&!glloaded&&!squadnogl&&SquadHas(r)<1&&squadneeds.find(r)==squadneeds.size())squadneeds.push(r);
		if(squadneeds.size()&&(SquadAllDry()||!SquadTargetInView())){
			A_SquadStartResupply();
			return true;
		}
		return false;
	}
}

//rocket launcher marine: rocket mode only (straight shot, never lobbed), 300 ms more aim, HD's brown Rocketeer suit (Rocketeer checks in mob_operator.zs)
class RocketMarine:Rocketeer{ //(summon)
	default{-friendly; maxdropoffheight 48; health 130; painchance 120;} //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; //attack first on sight (quickreact.zs)
	mixin SquadRocketRules; //range rules, shared with allied rocket marines
	override void beginplay(){super.beginplay();SquadStockFrags();}
}
//ZM66 marine: 1 in 5 has the grenade launcher; fire: 1 in 5 the gun's 3-round burst, rest auto bursts of 3 (half), 5 (3 in 8) or 10 (1 in 8) rounds, never semi
class ZM66Marine:HDOperator{ //(summon)
	default{-friendly; hdoperator.user_weapon HDMW_ZM66; health 100; painchance 120;} //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState;mixin SquadTeabag;
	override void beginplay(){
		squadnogl=!SquadAI.Roll(sqai_zmgl); //rolled first: super.beginplay stocks the pockets
		squadzmfire=SquadAI.Roll(sqai_zmgunburst)?2:1;
		squadhose=squadzmfire==1&&SquadHoseRoll(); //full auto only (marinecover.zs hose)
		super.beginplay();
		if(squadnogl)glloaded=false;
		SquadStockFrags();
	}
}
//SMG marine: 1 in 4 has a grenade launcher, half of those as the GL SMG instead of a Blooper; 3 in 10 fire 3-round bursts (squadzmfire 2), rest HD's own SMG operator fire
class SMGMarine:Infiltrator{ //(summon)
	default{-friendly; health 100; painchance 120;} //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState;mixin SquadTeabag;
	override void beginplay(){
		squadnogl=!SquadAI.Roll(sqai_smggl); //rolled first: super.beginplay stocks the pockets
		squadsmggl=!squadnogl&&SquadAI.Roll(sqai_smgglsmg);
		squadzmfire=SquadAI.Roll(sqai_smgburst)?2:0;
		squadhose=!squadzmfire&&SquadHoseRoll(); //full auto only
		super.beginplay();
		if(squadnogl)glloaded=false;
		SquadStockFrags();
	}
}

//rocket launcher range rules (quickreact.zs SquadRLSafeShot): RocketMarine + allied operators that can carry the launcher (allies.zs)
mixin class SquadRocketRules{
	//CanDoMissile hook (build.py): HD's launcher/pistol pick replaced by the range rules (quickreact.zs SquadRLSafeShot); true = hold fire
	override bool SquadRocketPick(double d){
		if(!SquadRL())return false; //HD's pick
		if(d>HDCONST_ONEMETRE*8){wep=HDMW_ROCKET;return false;}
		if((d<=HDCONST_ONEMETRE*6||squadrlpistol)&&SquadRLPistolOK()){wep=-HDMW_ROCKET;meleethreshold=0;return false;} //pistol: no launcher hold-fire gate
		wep=HDMW_ROCKET;
		return true; //launcher never fires within 8 m
	}
	bool SquadRLPistolOK(){return pistolloaded>0||SquadHas("HD9mMag15")>0;} //no pistol ammo at all = launcher held, backs off to 8 m
	override void Tick(){
		super.Tick();
		if(isfrozen()||health<1||!SquadRL())return;
		if(sprite!=squadspr[5])squadrlupat=0;else if(!squadrlupat)squadrlupat=level.time; //launcher in view since
		SquadRLFace();
		if(squadrlclose&&(InStateSequence(curstate,ResolveState("shootpistol"))||InStateSequence(curstate,ResolveState("firepistol"))))SquadRLSafeShot("missile"); //past 8 m mid pistol burst: rocket now
	}
}
