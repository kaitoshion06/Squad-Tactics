// Squad Tactics: Vulcanette marine (summon VulcanetteMarine). HD's Chaingunner AI/gun/drops, Allied Marines ALY6 (minigun marine) art, red suit.
// build.py hooks in mob_zomvulc.zs / mob_ai.zs: +300 ms aim, 4 spare mags, never sprints, spread grows past 20 m.
class VulcanetteMarine:VulcanetteZombie{
	default{
		//$Category "Monsters/Hideous Destructor"
		//$Title "Vulcanette Marine"
		//$Sprite "ALY6A1"
		health 240; //tough marine: 2x HD's Chaingunner, half its painchance
		painchance 85;
	}
	mixin SquadQuickReact;mixin SquadNades;mixin SquadCover;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase; //attack first on sight (quickreact.zs)
	SpriteID squadcpos,squadaly6,squadvbrs,squadaly1;
	override void postbeginplay(){
		super.postbeginplay();
		A_SetTranslation("SquadVulcRed");
		givearmour(1.,0.15,-0.4); //15% battle on any IWAD, like our other marines (HD gives its Vulcanette zombie 6% on Doom)
		SquadStockFrags();
		squadcpos=GetSpriteIndex("CPOS");
		squadaly6=GetSpriteIndex("ALY6");
		squadvbrs=GetSpriteIndex("VBRS");
		squadaly1=GetSpriteIndex("ALY1");
	}
	//HD's states draw CPOS (VBRS when raised unarmed): swap to the Doomguy-body sets, frames by the state's letter
	override void Tick(){
		super.Tick();
		if(!self||!curstate)return;
		//CPOS A-T -> ALY6: E aim = F, F flash = G, G pain = H, death H-N = I-O, gib O-S = P-T, gib corpse T = X
		static const int TOALY6[]={0,1,2,3,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,23};
		int f=min(curstate.frame,19);
		if(squadzerkend&&(sprite==squadcpos||sprite==squadaly6))sprite=squadvbrs; //last stand berserk: unarmed set
		if(sprite==squadcpos||sprite==squadaly6){sprite=squadaly6;frame=TOALY6[f];}
		else if(sprite==squadvbrs||sprite==squadaly1){sprite=squadaly1;frame=f==19?22:f;} //Doomguy layout: gib corpse = W
	}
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
