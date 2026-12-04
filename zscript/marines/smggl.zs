// ------------------------------------------------------------
// SMG with an underbarrel grenade launcher (Squad Tactics)
// HD's SMG + the ZM66's launcher handling: alt-fire toggles GL mode,
// alt-reload loads a rocket grenade, firemode in GL mode sets airburst.
// ------------------------------------------------------------
enum SquadSMGGLStatus{
	SGLF_GLMODE=4,
	SGLF_GRENADELOADED=8,
	SGLF_UNLOADONLY=16,
}
class SquadSMGGL:HDSMG{
	default{
		//$Category "Weapons/Hideous Destructor"
		//$Title "SMG (GL)"
		//$Sprite "SGLNA0"
		inventory.pickupmessage "You got the SMG with a grenade launcher!";
		tag "SMG (GL)";
		inventory.icon "SGLNA0";
		hdweapon.refid "sgl";
		hdweapon.ammo2 "HDRocketAmmo",1;
	}
	static class<Actor> SquadWorldSMG(){ //HDSMGRandom (map SMG spawns), not marine drops
		if(random(0,3))return "HDSMG";
		return "SquadSMGGL";
	}
	override void postbeginplay(){
		super.postbeginplay();
		barrelwidth=1; //same as the ZM66 with its launcher
		barreldepth=3;
		bobrangex*=1.05;
		bobrangey*=1.2;
	}
	override double gunmass(){
		return super.gunmass()+1.5+((weaponstatus[0]&SGLF_GRENADELOADED)?1.:0.);
	}
	override double weaponbulk(){
		return super.weaponbulk()+25+((weaponstatus[0]&SGLF_GRENADELOADED)?ENC_ROCKETLOADED:0);
	}
	override void DropOneAmmo(int amt){
		if(!owner)return;
		owner.angle+=10;
		super.DropOneAmmo(amt);
		owner.angle-=20;
		owner.A_DropInventory("HDRocketAmmo",clamp(amt,1,10));
		owner.angle+=10;
	}
	override void ForceBasicAmmo(){
		super.ForceBasicAmmo();
		owner.A_SetInventory("HDRocketAmmo",1);
	}
	override void Consolidate(){
		super.Consolidate();
		ConsolidateGL(SGLF_GRENADELOADED);
	}
	override void initializewepstats(bool idfa){
		super.initializewepstats(idfa);
		weaponstatus[0]|=SGLF_GRENADELOADED;
	}
	override string,double getpickupsprite(bool usespare){
		string spr;double scl;
		[spr,scl]=super.getpickupsprite(usespare);
		return "SGL"..((spr.mid(2,1)=="S")?"S":"N")..spr.mid(4),scl;
	}
	override void DrawHUDStuff(HDStatusBar sb,HDWeapon hdw,HDPlayerPawn hpl){
		super.DrawHUDStuff(sb,hdw,hpl);
		if(sb.hudlevel==1){
			sb.drawimage("ROQPA0",(-62,-4),sb.DI_SCREEN_CENTER_BOTTOM,scale:(0.6,0.6));
			sb.drawnum(hpl.countinv("HDRocketAmmo"),-56,-8,sb.DI_SCREEN_CENTER_BOTTOM);
		}
		if(hdw.weaponstatus[0]&SGLF_GRENADELOADED)sb.drawrect(-20,-14,4,2.6);
		if(hdw.weaponstatus[0]&SGLF_GLMODE)DrawRifleGrenadeStatus(sb,hdw);
	}
	override string gethelptext(){
		bool glmode=weaponstatus[0]&SGLF_GLMODE;
		LocalizeHelp();
		return
		LWPHELP_FIRESHOOT
		..LWPHELP_ALTFIRE..StringTable.Localize(glmode?"$ZMWH_ALTFIRE1":"$ZMWH_ALTFIRE2")
		..LWPHELP_RELOAD..StringTable.Localize("$SMGWH_FIRE")
		..LWPHELP_USE.."+"..LWPHELP_RELOAD..StringTable.Localize("$SMGWH_UPRELOAD")
		..LWPHELP_ALTRELOAD..StringTable.Localize("$ZMWH_ALTRELOAD")
		..(glmode?(LWPHELP_FIREMODE.."+"..LWPHELP_UPDOWN..StringTable.Localize("$ZMWH_FMODPUD"))
			:(LWPHELP_FIREMODE..StringTable.Localize("$SMGWH_FMODE")))
		..LWPHELP_MAGMANAGER
		..LWPHELP_UNLOAD..StringTable.Localize("$ZMWH_UNLOAD")..StringTable.Localize(glmode?"$ZMWH_GL":"$ZMWH_MAG")
		;
	}
	override void DrawSightPicture(
		HDStatusBar sb,HDWeapon hdw,HDPlayerPawn hpl,
		bool sightbob,vector2 bob,double fov,bool scopeview,actor hpc
	){
		if(hdw.weaponstatus[0]&SGLF_GLMODE)sb.drawgrenadeladder(hdw.airburst,bob);
		else super.DrawSightPicture(sb,hdw,hpl,sightbob,bob,fov,scopeview,hpc);
	}
	states{
	select0:
		---- A 0{if(!countinv("NulledWeapon"))invoker.weaponstatus[0]&=~SGLF_GLMODE;}
		goto super::select0;
	fire:
		---- A 0 A_JumpIf(invoker.weaponstatus[0]&SGLF_GLMODE,"firefrag");
		goto super::fire;
	hold:
		---- A 0 A_JumpIf(invoker.weaponstatus[0]&SGLF_GLMODE,"nope");
		goto super::hold;
	user2:
	firemode:
		---- A 0 A_JumpIf(invoker.weaponstatus[0]&SGLF_GLMODE,"abadjust");
		goto super::firemode;
	altfire: //the SMG's manual chamber still happens on fire/reload with an empty chamber
		---- A 1 offset(0,34){
			invoker.weaponstatus[0]^=SGLF_GLMODE;
			invoker.airburst=0;
			A_SetCrosshair(21);
			A_SetHelpText();
		}goto nope;
	user4:
	unload:
		---- A 0{
			if(!(invoker.weaponstatus[0]&SGLF_GLMODE))return;
			invoker.weaponstatus[0]|=SGLF_UNLOADONLY;
			setweaponstate("unloadgrenade");
		}goto super::unload;
	firefrag:
		#### B 2{
			if(!(invoker.weaponstatus[0]&SGLF_GRENADELOADED)){
				setweaponstate("nope");
				return;
			}
			A_FireHDGL();
			invoker.weaponstatus[0]&=~SGLF_GRENADELOADED;
			A_StartSound("weapons/grenadeshot",CHAN_WEAPON);
		}
		#### B 3{
			A_ZoomRecoil(0.95);
			A_MuzzleClimb(
				0,0,0,0,
				-1.2,-3.,
				-1.,-2.8
			);
		}
		goto nope;
	altreload:
		---- A 0{
			invoker.weaponstatus[0]&=~SGLF_UNLOADONLY;
			if(
				!(invoker.weaponstatus[0]&SGLF_GRENADELOADED)
				&&countinv("HDRocketAmmo")
			)setweaponstate("unloadgrenade");
		}goto nope;
	unloadgrenade:
		#### B 0{
			A_SetCrosshair(21);
			A_MuzzleClimb(-0.3,-0.3,wepdot:false);
		}
		#### B 2 offset(0,34);
		#### B 1 offset(4,38) A_MuzzleClimb(-0.3,-0.3,wepdot:false);
		#### B 2 offset(8,48){
			A_StartSound("weapons/grenopen",CHAN_WEAPON,CHANF_OVERLAP);
			A_MuzzleClimb(-0.3,-0.3,wepdot:false);
			if(invoker.weaponstatus[0]&SGLF_GRENADELOADED)A_StartSound("weapons/grenreload",CHAN_WEAPON);
		}
		#### B 10 offset(10,49){
			if(!(invoker.weaponstatus[0]&SGLF_GRENADELOADED)){
				if(!(invoker.weaponstatus[0]&SGLF_UNLOADONLY))A_SetTics(3);
				return;
			}
			invoker.weaponstatus[0]&=~SGLF_GRENADELOADED;
			if(
				!PressingUnload()
				||A_JumpIfInventory("HDRocketAmmo",0,"null")
			){
				A_SpawnItemEx("HDRocketAmmo",
					cos(pitch)*10,0,gunheight()-2-10*sin(pitch),vel.x,vel.y,vel.z,0,
					SXF_ABSOLUTEMOMENTUM|SXF_NOCHECKPOSITION|SXF_TRANSFERPITCH
				);
			}else{
				A_StartSound("weapons/pocket",CHAN_WEAPON,CHANF_OVERLAP);
				A_GiveInventory("HDRocketAmmo",1);
				A_MuzzleClimb(frandom(0.8,-0.2),frandom(0.4,-0.2),wepdot:false);
			}
		}
		#### B 0 A_JumpIf(invoker.weaponstatus[0]&SGLF_UNLOADONLY,"greloadend");
	loadgrenade:
		#### B 4 offset(10,50) A_StartSound("weapons/pocket",CHAN_WEAPON,CHANF_OVERLAP);
		#### BBB 8 offset(10,50) A_MuzzleClimb(frandom(-0.2,0.8),frandom(-0.2,0.4),wepdot:false);
		#### B 18 offset(8,50){
			if(!countinv("HDRocketAmmo"))return;
			A_TakeInventory("HDRocketAmmo",1,TIF_NOTAKEINFINITE);
			invoker.weaponstatus[0]|=SGLF_GRENADELOADED;
			A_StartSound("weapons/grenreload",CHAN_WEAPON);
		}
	greloadend:
		#### B 4 offset(4,44) A_StartSound("weapons/grenopen",CHAN_WEAPON);
		#### B 1 offset(0,40);
		#### A 1 offset(0,34) A_MuzzleClimb(frandom(-2.4,0.2),frandom(-1.4,0.2),wepdot:false);
		goto nope;
	spawn:
		TNT1 A 1;
		SGLN AC -1{
			bool typecheck;
			if(invoker.weaponstatus[SMGS_SWITCHTYPE]!=1){
				frame=2;
				typecheck=true;
			}
			if(invoker.weaponstatus[SMGS_MAG]<0)frame=typecheck?3:1;
			if(invoker.weaponstatus[0]&SMGF_REFLEXSIGHT)invoker.sprite=getspriteindex("SGLSA0");
		}
		SGLS # -1;
		stop;
	}
}
