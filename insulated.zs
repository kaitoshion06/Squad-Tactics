// Squad Tactics insulated armour: worn bulk 10, carried 70, stops no bullets or claws; fire does 20% (incl. burning and
// imp balls, which HD deals as "electrical"), electricity 70%, burning lasts 40% less. Packed as
// zscript/squad_insulated.zs, included from armour.zs. Looks = garrison sprite ARMSA0 tinted dark orange tan
// (translation SquadInsulated; HUD icons ARMFA0/ARMFB0 = the same tint in TEXTURES, build.py). Loadout ari / awi.
// 1 in 5 map armours (garrison or battle) get one beside them.

class SquadInsulatedArmour:HDArmour{
	default{
		-hdpickup.droptranslation //always tan, never the wearer's colours
		hdmagammo.maxperunit HDCONST_GARRISONARMOUR;
		hdmagammo.magbulk 70; //carried spare (garrison 360)
		inventory.icon "ARMFB0";
		inventory.pickupmessage "$PICKUP_SQUADINSULATED";
		tag "$TAG_SQUADINSULATED";
		HDPickup.refid "ari";
	}
	override void postbeginplay(){
		super.postbeginplay();
		A_SetTranslation("SquadInsulated");
	}
	//putting on (use or quick-wear) and taking off (runs on the tossed pickup): 30% of HD's stun and strip lock
	override void onArmourChange(actor owner,int delay,int tostun,bool blackout){
		super.onArmourChange(owner,int(delay*0.3),int(tostun*0.3),blackout);
	}
	states{
	spawn:
		ARMS A -1;
		stop;
	}
}
class SquadInsulatedArmourWorn:HDArmourWorn{
	default{
		tag "$TAG_SQUADINSULATEDWORN";
		HDPickup.bulk 10; //worn (garrison 36)
		HDArmourWorn.durability HDCONST_GARRISONARMOUR;
		HDArmourWorn.armoursprite "ARMFA0";
		HDArmourWorn.armourback "ARMER0";
		HDArmourWorn.thickness 1;
		HDArmourWorn.hindrance 3.;
		HDPickup.refid "awi";
	}
	//HD's version with the player-colour translation dropped, so the icon stays tan
	override void DrawHudStuff(hdstatusbar sb,hdplayerpawn hpl,int hdflags,int gzflags){
		vector2 coords=
			(hdflags&HDSB_AUTOMAP)?(4,86):
			(hdflags&HDSB_MUGSHOT)?((sb.hudlevel==1?-85:-55),-4):
			(0,-sb.mIndexFont.mFont.GetHeight()*2)
		;
		sb.drawbar(armoursprite,armourback,durability,default.durability,coords,-1,sb.SHADER_VERT,gzflags);
		sb.drawstring(
			sb.pnewsmallfont,sb.FormatNumber(durability),
			coords+(10,-7),gzflags|sb.DI_ITEM_CENTER|sb.DI_TEXT_ALIGN_RIGHT,
			Font.CR_DARKGRAY,scale:(0.5,0.5)
		);
	}
	//burning: HD's own per-tic change (cooling, rolling, water, flare-ups) runs 1/0.6 as fast = on fire 40% shorter.
	//jumps over 3 are new fire (hits, Heat.Inflict), left alone; flare-ups are at most +3 a tic.
	double lastheat;
	override void DoEffect(){
		super.DoEffect();
		let h=owner?Heat(owner.findinventory("Heat")):null;
		if(!h){lastheat=0;return;}
		if(h.realamount<=lastheat+3.)h.realamount=lastheat+(h.realamount-lastheat)/0.6;
		lastheat=h.realamount;
	}
	static double Kept(name mod,actor inflictor){
		if(mod=='hot'||mod=='balefire'||inflictor is "HDImpBall")return 0.2;
		return mod=='electrical'?0.7:1.;
	}
	//burn ticks come flagged DMG_NO_ARMOR: still cut, the suit is for exactly that
	override int,name,int,double,int,int,int HandleDamage(
		int damage,name mod,int flags,actor inflictor,actor source,
		double towound,int toburn,int tostun,int tobreak
	){
		double keep=Kept(mod,inflictor);
		if(keep<1.&&owner&&damage>0){
			double d=damage*keep;
			int kept=int(d);
			if(frandom(0,1)<d-kept)kept++; //1-point burn ticks still average 20%
			doDamageArmour(random(0,(damage-kept)>>2)); //soaking it wears the suit
			damage=kept;
			if(durability<1)destroy();
		}
		return damage,mod,flags,towound,toburn,tostun,tobreak;
	}
	override double,double OnBulletImpact(
		HDBulletActor bullet,double pen,double penshell,double hitangle,
		double deemedwidth,vector3 hitpos,vector3 vu,bool hitactoristall
	){
		return pen,penshell; //no bullet protection, no bullet wear
	}
}

class SquadInsulatedHandler:EventHandler{
	array<actor> armours;
	override void WorldThingSpawned(WorldEvent e){
		name n=e.thing.getclassname();
		if(level.maptime<35&&(n=='GarrisonArmour'||n=='BattleArmour'))armours.push(e.thing); //map armour only, not dropped or tossed later
	}
	override void WorldTick(){
		for(int i=0;i<armours.size();i++){
			let a=Inventory(armours[i]);
			if(a&&!a.owner&&SquadAI.Roll(sqai_insulated))SpawnBeside(a); //loadout ones have an owner by now
		}
		armours.clear();
	}
	//both sprites are ~36 wide and centred: 37 apart just clears them. Random side, else the other, else none.
	static actor SpawnBeside(actor a){
		int side=randompick(-1,1);
		for(int t=0;t<2;t++){
			double ang=a.angle+90*side;
			vector2 p=a.pos.xy+actor.AngleToVector(ang,37);
			side=-side;
			if(a.LineTrace(ang,37,0,TRF_THRUACTORS,16))continue; //wall or high step between
			let it=actor.Spawn("SquadInsulatedArmour",(p,level.PointInSector(p).floorplane.ZatPoint(p)));
			if(it.TestMobjLocation())return it;
			it.destroy();
		}
		return null;
	}
}
