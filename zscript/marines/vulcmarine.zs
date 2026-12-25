// Squad Tactics: Vulcanette marine (summon VulcanetteMarine). HD's Chaingunner AI/gun/drops, Allied Marines ALY6 (minigun marine) art, red suit.
// build.py hooks in mob_zomvulc.zs / mob_ai.zs: faster aim turn (SquadAimTurn), aim settle from distance (SquadAimLag), 4 spare mags, never sprints, spread grows past 20 m.
//burst end check (build.py VULC_MARINE hook in A_VulcZombieShot): HD's own rule unless overridden
extend class VulcanetteZombie{
	int squadvshots; //rounds fired this burst
	bool squadvlong; //this burst was already stretched
	virtual bool SquadVulcEnd(){return burstcount<1;}
	virtual bool SquadVulcHold(){return false;} //true = no burst now
	virtual int SquadVulcBurst(){return random(3,5);} //next burst's rounds
	//shot while firing (SquadCover.SquadWildPain): rounds already chambered, cycled from the mag like HD's A_VulcZombieShot
	override int SquadWildShot(bool check){
		if(chambers<1)return 0;
		if(check)return 1;
		A_StartSound("weapons/vulcanette",CHAN_WEAPON,CHANF_OVERLAP);
		HDBulletActor.FireBullet(self,"HDB_426",spread:2,distantsound:"world/vulcfar");
		chambers--;
		if(chambers<5&&thismag>0){thismag--;chambers++;A_StartSound("weapons/rifleclick2",8);}
		return 2;
	}
}
class VulcanetteMarine:VulcanetteZombie{
	default{
		//$Category "Monsters/Hideous Destructor"
		//$Title "Vulcanette Marine"
		//$Sprite "ALY6A1"
		health 130; //real health + painchance rolled at spawn from the menu (SquadStats, quickreact.zs)
		painchance 84;
	}
	mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; //attack first on sight (quickreact.zs)
	SpriteID squadcpos,squadaly6,squadvbrs,squadaly1;bool squadvdown;
	override void postbeginplay(){
		super.postbeginplay();
		A_SetTranslation("SquadVulcRed");
		givearmour(1.,0.12,-0.4); //12% battle on any IWAD, like our other marines (HD gives its Vulcanette zombie 6% on Doom)
		SquadStockFrags();
		squadcpos=GetSpriteIndex("CPOS");
		squadaly6=GetSpriteIndex("ALY6");
		squadvbrs=GetSpriteIndex("VBRS");
		squadaly1=GetSpriteIndex("ALY1");
	}
	//HD's states draw CPOS (VBRS when raised unarmed): swap to the Doomguy-body sets, frames by the state's letter
	override void Tick(){
		super.Tick();
		SquadVulcSpr();
	}
	//a hit switches to pain/death after this tic's Tick ran: swap at once, else the raw pain letter G shows ALY6's flash for a tic
	override int DamageMobj(actor inflictor,actor source,int damage,name mod,int flags,double angle){
		int r=super.DamageMobj(inflictor,source,damage,mod,flags,angle);
		SquadVulcSpr();
		return r;
	}
	void SquadVulcSpr(){
		if(!self||!curstate)return;
		//CPOS A-T -> ALY6: E aim = F, F flash = G, G pain = H, death H-N = I-O, gib O-S = P-T, gib corpse T = X
		static const int TOALY6[]={0,1,2,3,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,23};
		int f=min(curstate.frame,19);
		bool dn=SquadBarePose();
		if(dn&&(sprite==squadcpos||sprite==squadaly6)){sprite=squadaly1;squadvdown=true;} //down, dead or being raised: weaponless Doomguy set (CPOS death letters match, gib corpse T = W below)
		else if(!dn&&squadvdown){squadvdown=false;if(sprite==squadaly1)sprite=squadaly6;} //HD's states after it keep the sprite (####): back to its own set
		if((squadzerkend||(squadraised&&!squadgun))&&(sprite==squadcpos||sprite==squadaly6))sprite=squadvbrs; //last stand berserk, or raised and still gunless: unarmed set
		if(sprite==squadcpos||sprite==squadaly6){sprite=squadaly6;frame=TOALY6[f];}
		else if(sprite==squadvbrs||sprite==squadaly1){sprite=squadaly1;frame=f==19?22:f;} //Doomguy layout: gib corpse = W
	}
	//longer bursts at range: at the burst's end, adds shots so it runs 1x its length at sqai_vlong0 m up to sqai_vlongx times at sqai_vlong1 m and beyond
	override bool SquadVulcEnd(){
		if(burstcount>0&&!noammo())return false;
		if(!squadvlong&&burstcount<1&&!noammo()&&target){
			double d0=sqai_vlong0*HDCONST_ONEMETRE,d1=max(d0+1,sqai_vlong1*HDCONST_ONEMETRE);
			double t=clamp((distance3d(target)-d0)/(d1-d0),0,1);
			int extra=int(squadvshots*(sqai_vlongx-1)*t+0.5);
			if(extra>0){squadvlong=true;burstcount=extra;return false;}
		}
		squadvlong=false;squadvshots=0;
		return true;
	}
	//a burst about to start: a teammate that stepped into the line while it aimed stops it (HD only looks before the aiming)
	int squadvfireat; //level.time of the last round's check, a gap = new burst
	override bool SquadVulcHold(){
		bool fresh=level.time-squadvfireat>10;
		squadvfireat=level.time;
		if(!fresh||!target||noammo())return false;
		vector3 eye=pos+SquadGunPos();
		double l=max(level.Vec3Diff(pos,lasttargetpos).length(),HDCONST_ONEMETRE);
		if(SquadLineFrom(eye,eye+(cos(angle)*cos(pitch),sin(angle)*cos(pitch),-sin(pitch))*l,target,0.5*HDCONST_ONEMETRE)!=1)return false;
		squadforcehp=0;squadvfireat=0; //the first attack isn't used up
		SquadAILog.Every(self,"vulchold",5,"holds fire: a teammate stepped into its line");
		return true;
	}
	override int SquadVulcBurst(){return SquadAI.Rnd(sqai_vburst0,sqai_vburst1);}
	states{
	reload: //HD's reload runs on plain A_Chase (not ours): reload run check first (marinecover.zs)
		#### A 0{SquadReloadDuck();}
		goto super::reload;
	squadvmsprites: //never entered: makes GetSpriteIndex find them
		ALY6 A 0;
		ALY1 A 0;
		stop;
	}
}
