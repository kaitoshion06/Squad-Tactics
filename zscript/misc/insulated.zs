// Squad Tactics insulated armour: radiation suit hazard protection + Garrison level kevlar. Durability 80, carried 560,
// worn 74 (Garrison 36, Battle 112), speed cap 2.5. Fire/cold (burning too): small hits stopped, the rest cut to an eighth;
// electricity (imp balls too) cut to a thirtieth; nukage goes through. Everything else = HD's armour code at
// Garrison thickness. Packed as zscript/squad_insulated.zs, included from armour.zs. Looks = garrison sprite ARMSA0
// tinted dark orange tan (translation SquadInsulated; HUD icons ARMFA0/ARMFB0 = the same tint in TEXTURES, build.py).
// Loadout ari / awi. Map Garrison armour is this instead 2 in 10 (sqai_insulated); 2 in 10 map Battle armours get
// one beside them (sqai_insbattle).
const SQUADCONST_INSULATED=80;

class SquadInsulatedArmour:HDArmour{
	default{
		-hdpickup.droptranslation //always tan, never the wearer's colours
		hdmagammo.maxperunit SQUADCONST_INSULATED;
		hdmagammo.magbulk 560; //carried spare, between Garrison (360) and Battle (700)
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
		HDPickup.bulk 74; //worn, between Garrison (36) and Battle (112)
		HDArmourWorn.durability SQUADCONST_INSULATED;
		HDArmourWorn.armoursprite "ARMFA0";
		HDArmourWorn.armourback "ARMER0";
		HDArmourWorn.thickness 1;
		HDArmourWorn.hindrance 2.5;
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
	//hazards: the radiation suit's cuts, but soaking wears the armour instead of bursting it. Burn ticks come
	//flagged DMG_NO_ARMOR: still cut, the suit is for exactly that. Anything else = HD's Garrison-thickness armour.
	override int,name,int,double,int,int,int HandleDamage(
		int damage,name mod,int flags,actor inflictor,actor source,
		double towound,int toburn,int tostun,int tobreak
	){
		if(owner&&damage>0&&(mod=='hot'||mod=='cold'||mod=='electrical')){
			int was=damage;
			if(mod=='electrical'){
				int old=damage>>2;
				damage=old>>3;
				if(!damage&&random(0,old))damage=1;
			}else if(damage<random(0,21))damage=0;
			else{
				int old=damage>>1;
				damage=old>>2;
				if(!damage&&random(0,old))damage=1;
			}
			doDamageArmour(random(0,(was-damage)>>2));
			if(durability<1)destroy();
			return damage,mod,flags,towound,toburn,tostun,tobreak;
		}
		[damage,mod,flags,towound,toburn,tostun,tobreak]=super.HandleDamage(damage,mod,flags,inflictor,source,towound,toburn,tostun,tobreak);
		return damage,mod,flags,towound,toburn,tostun,tobreak;
	}
}

class SquadInsulatedHandler:EventHandler{
	array<actor> armours;
	array<HDArmourWorn> adapting;
	array<int> adaptat;
	//Adaptive Tactics: queue issued garrison armour for replacement after the spawn event has finished
	void Want(HDArmourWorn w){
		if(!w||!(w is "GarrisonArmourWorn"))return;
		double chance=SquadAdapt.Insulant();
		if(chance<=0||chance<1&&frandom(0,1)>=chance)return;
		Swapping(w);
	}
	void Swapping(HDArmourWorn w){adapting.push(w);adaptat.push(level.time+TICRATE);}
	//replace it, keeping the same share of its protection
	static void Replace(HDArmourWorn w){
		if(!w||!w.owner||!(w is "GarrisonArmourWorn"))return;
		actor who=w.owner;
		double share=clamp(w.durability/double(w.default.durability),0,1);
		w.destroy();
		let nw=HDArmourWorn(who.GiveInventoryType("SquadInsulatedArmourWorn"));
		if(!nw)return;
		nw.durability=clamp(int(ceil(share*nw.default.durability)),1,nw.default.durability);
	}
	override void WorldThingSpawned(WorldEvent e){
		if(e.thing&&level.maptime<35&&(e.thing.getclassname()=='GarrisonArmour'||e.thing.getclassname()=='BattleArmour'))armours.push(e.thing); //map armour only, not dropped or tossed later
	}
	override void WorldTick(){
		for(int i=0;i<armours.size();i++){
			let a=Inventory(armours[i]);
			if(!a||a.owner)continue; //loadout ones have an owner by now
			if(a.getclassname()=='BattleArmour'){if(SquadAI.Roll(sqai_insbattle))SpawnBeside(a);}
			else if(SquadAI.Roll(sqai_insulated))Swap(a);
		}
		armours.clear();
		for(int i=adapting.size()-1;i>=0;i--){
			if(level.time<adaptat[i])continue;
			Replace(adapting[i]);
			adapting.delete(i);
			adaptat.delete(i);
		}
	}
	//same spot, angle and specials (a map pickup can trigger a script)
	static void Swap(inventory a){
		let it=actor.Spawn("SquadInsulatedArmour",a.pos);
		it.angle=a.angle;
		it.special=a.special;
		for(int i=0;i<5;i++)it.args[i]=a.args[i];
		int t=a.tid;
		a.ChangeTid(0);
		it.ChangeTid(t);
		a.destroy();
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
