// Allied bots with the marine AI: every HD friendly operator class (map squadmates, the rifleman HD puts in for an added bot) is swapped
// for a copy with the marine mixins at spawn (SquadMarineCapHandler.CheckReplacement finds SquadAlly<class> by name). The AI aims it at monsters (HDMobBase.SquadFoe).
// Looks, weapons and stats stay HD's.

class SquadAllyHDOperator:HDOperator{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyRifleman:Rifleman{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBlackRifleman:BlackRifleman{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBrownRifleman:BrownRifleman{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyWhiteRifleman:WhiteRifleman{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyRifleFistman:RifleFistman{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyRifleChaingunman:RifleChaingunman{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyEnforcer:Enforcer{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBlackEnforcer:BlackEnforcer{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBrownEnforcer:BrownEnforcer{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyWhiteEnforcer:WhiteEnforcer{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyEnforcerShot:EnforcerShot{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyEnforcerSuperShot:EnforcerSuperShot{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyEnforcerNoShot:EnforcerNoShot{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyInfiltrator:Infiltrator{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBlackInfiltrator:BlackInfiltrator{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBrownInfiltrator:BrownInfiltrator{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyWhiteInfiltrator:WhiteInfiltrator{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyInfiltratorPistol:InfiltratorPistol{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyInfiltratorChainsaw:InfiltratorChainsaw{mixin SquadQuickReact;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyRocketeer:Rocketeer{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBlackRocketeer:BlackRocketeer{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBrownRocketeer:BrownRocketeer{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyWhiteRocketeer:WhiteRocketeer{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyRRocketeer:RRocketeer{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBFuglyteer:BFuglyteer{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyPlasmateer:Plasmateer{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyRailgunteer:Railgunteer{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}
class SquadAllyBotBot:BotBot{mixin SquadQuickReact;mixin SquadRocketRules;mixin SquadNades;mixin SquadSmokeUse;mixin SquadCover;mixin SquadSearch;mixin SquadHerp;mixin SquadDerp;mixin SquadGap;mixin SquadQuickChase;mixin SquadMeleeState; override void beginplay(){squadally=true;super.beginplay();}}


// Friendly revived marines (soulsphere, friendly raises): scavenge like any raised marine till they hold a loaded gun their own
// gun code fires, then they are marines again (SquadRushHandler.WorldTick, once a second): own gun code, full marine AI.
extend class HDHumanoid{
	SpriteID squadbarefor,squadbarespr; //skin last checked, its weaponless swap (0 = not a Doomguy-body gun set)
	//forced skin: an Allied Marines gun set while down, dead or being raised shows the weaponless set (ALY1)
	SpriteID SquadBareSkin(){
		if(frame>22||!SquadBarePose())return squadskinspr;
		if(squadbarefor!=squadskinspr){
			squadbarefor=squadskinspr;
			squadbarespr=0;
			static const name ARMED[]={"ALY2","ALY3","ALY5","AL11"};
			for(int i=0;i<4;i++)if(squadskinspr==GetSpriteIndex(ARMED[i]))squadbarespr=GetSpriteIndex("ALY1");
		}
		return squadbarespr?squadbarespr:squadskinspr;
	}
	//a hit can knock down/kill after this tic's Tick ran: swap at once (the gun sets have no frames past G)
	override int DamageMobj(actor inflictor,actor source,int damage,name mod,int flags,double angle){
		int r=super.DamageMobj(inflictor,source,damage,mod,flags,angle);
		if(!self||frame>22||!SquadBarePose())return r;
		if(squadskinspr)sprite=SquadBareSkin();
		let op=HDOperator(self);if(op)op.SquadSprBare();
		return r;
	}
	virtual bool SquadNative(){return false;} //held gun moved into the class's own gun fields: true
	//save from before the forced sprite was saved by name (loads as 0): set it again
	virtual void SquadSkinFix(){
		if(squadskinspr||!bplayingid)return;
		if(squadraised)SquadDrawGun();
		else if(bhashelmet&&self is "ZombieShotgunner")squadskinspr=GetSpriteIndex("ALY3");
	}
	void SquadUnraise(){
		for(int i=0;i<squadspare.size();i++)if(squadammo&&squadspare[i]>0)SquadPocket(squadammo,squadspare[i]);
		squadspare.clear();
		squadgun=null;squadtype=SHG_NONE;squadgoal=null;squadhurry=false;
		squadraised=false;squaddried=false;
		bhasdropped=false; //its next death drops the gun again
		if(SquadInOwnStates())setstatelabel("see");
	}
}
extend class HDOperator{
	override bool SquadNative(){
		if(self is "ThunderMarine"||self is "BFGMarine")return false; //own chase code built round their own guns: stay scavengers
		int w=squadtype==SHG_ZM66?HDMW_ZM66:squadtype==SHG_SMG?HDMW_SMG:squadtype==SHG_HUNTER?HDMW_HUNTER:0;
		if(!w)return false;
		wep=w;gunmax=w==HDMW_ZM66?50:w==HDMW_SMG?30:8;
		gunloaded=min(squadmag,gunmax);gunspent=0;jammed=false;squadsmggl=false;
		squadnogl=w!=HDMW_ZM66||(squadws[0]&ZM66F_NOLAUNCHER);glloaded=!squadnogl&&(squadws[0]&ZM66F_GRENADELOADED); //the gun it holds now, not its first one
		return true;
	}
}
extend class ShotgunMarine{
	override bool SquadNative(){
		if(squadtype!=SHG_HUNTER&&(squadtype!=SHG_SLAYER||self is "ShellShadeMarine"))return false;
		wep=squadtype==SHG_SLAYER?1:0;
		gunloaded=squadmag;gunspent=0;
		if(wep)squadsg=4;else if(squadsg>3)squadsg=1;
		semi=squadsg==2||squadsg==3;
		squadskinspr=GetSpriteIndex(wep?"AL11":"ALY5");
		return true;
	}
}
extend class VulcanetteMarine{
	override bool SquadNative(){
		if(squadtype!=SHG_VULC)return false;
		thismag=max(0,squadws[VULCS_MAG1]);
		mags=squadspare.size();
		for(int i=VULCS_MAG2;i<=VULCS_MAG5;i++)if(squadws[i]>0)mags++;
		squadspare.clear();
		return true;
	}
}
