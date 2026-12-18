// Thermal mode on HD's light amp goggles (sqai_thermal): Zoom + use the goggles switches
// thermal <-> night vision. Glow look (sqai_thermglow, default): the world goes black, things drawn bright and the
// dynamic light round fire and lamps glow. Flat look: the world is drawn evenly lit (HD's fullbright trick, so sector and dynamic light
// don't matter), the sky goes black, and the "SquadThermal" scene shader squeezes it into a dim cold band. Warm things
// get a heat translation (SqHeat1-8, TRNSLATE from build.py: green 0, blue full, red = heat) that the shader reads as
// hot: living monsters, barrels, loaded batteries, and fire/projectiles/sparks (missiles or drawn bright). Corpses
// cool down step by step over sqai_thermcool seconds. Hidden monsters (cloaked, blurred, faded) get a solid copy.
// sqai_thermpal = colours (iron, gray white hot, blue). sqai_thermreal = sensor look (coarse, soft, grainy).
// Sensor behaviour: grain follows scene contrast (sqai_thermagc), smear (sqai_thermsmear), calibration click (sqai_thermnuc). Battery drain: sqai_thermdrain times the goggles' spend at
// full brightness. Hooks in liteamp.zs (build.py THERMAL).
// Co-op: like HD's night vision, only the wearer's own PC draws the look (sky, heat colours, bright flags, ghosts and trails);
// the heat lists and the ghost/trail actors themselves are kept the same on every PC so the games stay in step.
extend class PortableLiteAmp{
	bool squadthermal;  // this pair is set to thermal
	bool squadthermon;  // thermal look applied (sky swapped, warm things translated)
	bool squadskyon;  // this PC swapped the sky (only the wearer's own PC draws the look, like HD's night vision)
	int squadthermlast;  // last tic the thermal look was drawn
	int squadthermscan;
	TextureID squadsky1,squadsky2;
	array<actor> squadwarm;  // warm things seen while thermal is on
	array<TranslationID> squadwarmset;  // their own translation, put back when they cool or thermal stops
	array<TranslationID> squadheatid;  // the heat translation we gave it (changed by the actor itself = given again)
	array<int> squadheatlv;  // heat level given, 1-8
	array<int> squaddied;  // tic it died, -1 = alive / not a body
	array<actor> squadghost;  // its solid copy while hidden
	array<bool> squadbright;  // we set its bright flag (glow look: the dark world needs warm things drawn bright)
	double squadlastang,squadlastpit;  // view last tic, for the turn smear (sqai_thermsmear)
	bool squadhaveang;
	int squadnucnext,squadnucend,squadnucdone;  // calibration (sqai_thermnuc): next one, shutter open again, last one done

	const SQTH_DRAIN=NITEVIS_MAX/10;  // HD's spend per drain step at full brightness
	const SQTH_FULL=playerinfo.NUMCOLORMAPS+1;  // HD's fullbright colormap (DoFullbright)

	// Zoom + use the goggles (Use key not held: Use + Zoom is HD's dimmer): switch modes. True = handled (HD's other use keys skipped).
	bool SquadThermalUse(int cmd){
		if(!sqai_thermal||!(cmd&BT_ZOOM)||(cmd&BT_USE)||!owner)return false;
		squadthermal=!squadthermal;
		owner.A_StartSound("lightamp/adjust",CHAN_AUTO);
		owner.A_Log(squadthermal?"Goggles: thermal mode.":"Goggles: night vision mode.",true);
		return true;
	}

	// The wearer's own look setting (per-player cvar). Every PC runs this for every wearer, so it must be the wearer's
	// value, never this PC's: the trail copies and the click's random timer then match on all co-op PCs.
	int SquadOpt(name n){
		let c=owner&&owner.player?CVar.GetCVar(n,owner.player):null;
		return c?c.GetInt():0;
	}

	// Called from the worn branch of Tick in place of HD's night vision. True = thermal drew this tic.
	bool SquadThermalTick(double nv,out int spent){
		if(!sqai_thermal||!squadthermal||!owner||!owner.player)return false;
		let p=owner.player;
		SetShader("NiteVis",false);
		if(SquadOpt('sqai_thermglow')){
			// glow look: everything with normal lighting goes black (negative extra light, times gl_weaponlight in the
			// renderer), so only things drawn bright and the dynamic light around fire and lamps show
			if(p.fixedcolormap==SQTH_FULL)p.fixedcolormap=playerinfo.NOFIXEDCOLORMAP;
			p.fixedlightlevel=-1;
			let wl=CVar.FindCVar("gl_weaponlight");
			int mul=wl?max(1,wl.GetInt()):8;
			p.extralight=-(256+mul-1)/mul;
		}else{
			// flat look: evenly lit world (HD's fullbright trick)
			if(p.fixedcolormap!=NITEVIS_INVULNCOLORMAP)p.fixedcolormap=SQTH_FULL;
			p.fixedlightlevel=1;
			if(p.extralight<0)p.extralight=0;
		}
		if(!squadthermon){
			squadthermon=true;
			squadsky1=level.skytexture1;
			squadsky2=level.skytexture2;
			let blk=TexMan.CheckForTexture("SQTHSKY",TexMan.Type_Any);
			if(blk.IsValid()&&IsConsolePlayer()){level.ChangeSky(blk,blk);squadskyon=true;}
			squadthermscan=0;
			squadhaveang=false;
		}
		SquadWarmBodies();
		squadthermlast=level.maptime;
		SetShader("SquadThermal",true);
		SetShaderU1f("SquadThermal","u_gain",1.+abs(nv)/25.);
		SetShaderU1f("SquadThermal","u_time",level.maptime);
		SetShaderU1f("SquadThermal","u_real",SquadOpt('sqai_thermreal')?1.:0.);
		SetShaderU1f("SquadThermal","u_glow",SquadOpt('sqai_thermglow')?1.:0.);
		SetShaderU1f("SquadThermal","u_pal",SquadOpt('sqai_thermpal'));
		SetShaderU1f("SquadThermal","u_agc",SquadOpt('sqai_thermagc')?1.:0.);
		SquadThermalTurn();
		SquadThermalNuc();
		if(SquadOpt('sqai_thermsmear'))SquadTrails();
		spent+=int(SQTH_DRAIN*sqai_thermdrain);
		return true;
	}

	// Turn smear: the picture's shift per tic while the view turns (the screen is about fov x 1.18 wide and fov x 0.82
	// high in degrees). The shader blends in fading copies along it; snaps (teleports) are left out.
	void SquadThermalTurn(){
		let p=owner.player;
		double tx=0,ty=0;
		if(SquadOpt('sqai_thermsmear')&&squadhaveang){
			double fv=max(p.fov,5.);
			tx=-deltaangle(squadlastang,owner.angle)/(fv*1.18);
			ty=-(owner.pitch-squadlastpit)/(fv*0.82);
			if(abs(tx)>0.3||abs(ty)>0.3)tx=ty=0;
			tx=clamp(tx,-0.06,0.06);ty=clamp(ty,-0.06,0.06);
		}
		squadlastang=owner.angle;squadlastpit=owner.pitch;squadhaveang=true;
		SetShaderU1f("SquadThermal","u_tx",tx);
		SetShaderU1f("SquadThermal","u_ty",ty);
	}
	// Calibration: every 60-120 s of use (and on switching on after a long break) a click and 0.4 s of flat picture
	// (the shutter in front of the sensor). The sensor look's column stripes are gone after it, back in full over 60 s.
	void SquadThermalNuc(){
		int t=level.maptime;
		if(squadnucnext-t>130*TICRATE||squadnucdone>t){squadnucnext=t;squadnucdone=squadnucend=0;}  // new map: maptime starts again
		if(SquadOpt('sqai_thermnuc')&&t>=squadnucnext){
			squadnucnext=t+random(60*TICRATE,120*TICRATE);
			squadnucend=t+14;
			squadnucdone=t;
			owner.A_StartSound("weapons/fmswitch",CHAN_AUTO,CHANF_OVERLAP,0.5);
		}
		bool shut=SquadOpt('sqai_thermnuc')&&t<squadnucend;
		SetShaderU1f("SquadThermal","u_shut",shut?1.:0.);
		SetShaderU1f("SquadThermal","u_fpn",SquadOpt('sqai_thermnuc')?clamp((t-squadnucdone)/(60.*TICRATE),0.,1.):1.);
	}
	// Moving heat smear: every tic a moving living monster or hot thing within 50 m leaves a cooling copy at its last
	// spot (SquadThermalTrail), at most 96 a tic.
	void SquadTrails(){
		int n=0;
		for(int i=0;i<squadwarm.size()&&n<96;i++){
			let a=squadwarm[i];
			if(!a||squadheatlv[i]<3)continue;
			if(!(a.bismonster&&a.health>0)&&squaddied[i]!=-2)continue;
			vector3 mv=a.pos-a.prev;
			if(mv dot mv<9.||mv dot mv>250000.)continue;
			if(owner.Distance3D(a)>50*HDCONST_ONEMETRE)continue;
			let tr=SquadThermalTrail(Spawn("SquadThermalTrail",a.prev,ALLOW_REPLACE));
			if(!tr)continue;
			tr.amp=self;
			tr.Copy(a,owner,squadheatlv[i]-2);
			n++;
		}
	}

	// Warm: living monsters, unexploded barrels, and batteries plus anything with one loaded lying in the world
	// (HD's own items by their battery slot, -1 = none; add-on battery items always).
	static bool SquadIsWarm(actor a){
		if(a.bismonster||a is "HDBarrel")return a.health>0&&!a.bcorpse&&!(a is "BarrelGibs");
		let inv=Inventory(a);
		if(inv){
			if(inv.owner)return false;
			if(a is "HDBattery")return inv.amount>0;
			let amp=PortableLiteAmp(a);
			if(amp)return amp.mags.size()>0&&amp.mags[0]>=PortableLiteAmp.NITEVIS_CYCLEUNIT;
			let w=HDWeapon(a);
			if(!w)return false;
			if(w is "BFG9K")return w.weaponstatus[BFGS_BATTERY]>=0||w.weaponstatus[BFGS_CHARGE]>=0;
			if(w is "ThunderBuster")return w.weaponstatus[TBS_BATTERY]>=0;
			if(w is "Lumberjack")return w.weaponstatus[CSAWS_BATTERY]>=0;
			if(w is "Vulcanette")return w.weaponstatus[VULCS_BATTERY]>=0;
			if(w is "HDJetPack")return w.weaponstatus[JETPACKS_BATTERY]>=0;
			if(w is "HERPUsable")return w.weaponstatus[HERP_BATTERY]>=0;
			return w is "HDCellWeapon"||w.hdammotype1=="HDBattery"||w.hdammotype2=="HDBattery";
		}
		let hb=HERPBot(a);
		return hb&&hb.battery>=0;
	}
	// Hot: fire, projectiles, sparks, flashes, lit lamps (missiles or drawn bright, not items/monsters/our copies).
	// Bright = by its class (the glow look sets the flag at runtime on the wearer's PC only; co-op PCs must agree here).
	static bool SquadIsHot(actor a){
		if(a.bismonster||a is "Inventory"||a is "SquadThermalGhost"||a is "SquadThermalTrail"||a.player||a.bcorpse)return false;
		return a.bmissile||GetDefaultByType(a.GetClass()).bbright||(a.curstate&&a.curstate.bfullbright);
	}

	// Heat level now: 8 = alive/hot, a body drops a level per 1/8 of sqai_thermcool, 0 = cold.
	int SquadHeatLevel(int i){
		let a=squadwarm[i];
		if(!a)return 0;
		if(SquadIsWarm(a)){squaddied[i]=-1;return 8;}
		if(a.bismonster&&a.health<1){
			if(squaddied[i]<0)squaddied[i]=level.maptime;
			double cool=max(1,sqai_thermcool)*TICRATE;
			return int(ceil((1.-(level.maptime-squaddied[i])/cool)*7.));
		}
		return SquadIsHot(a)&&squaddied[i]==-2?8:0;
	}

	// Shown heat: air soaks up a little heat with range, one step per sqai_thermrange metres (0 = off), never below 1.
	int SquadHeatRange(actor a,int lv){
		if(lv<1||sqai_thermrange<=0||!owner)return lv;
		return max(1,lv-int(owner.Distance3D(a)/(sqai_thermrange*HDCONST_ONEMETRE)));
	}

	// Tracks one actor (not already tracked). died: -1 alive, -2 hot effect, tic it died for bodies.
	void SquadHeatAdd(actor a,int died){
		squadwarm.push(a);
		squadwarmset.push(a.translation);
		squadheatid.push(0);
		squadheatlv.push(0);
		squaddied.push(died);
		squadghost.push(null);
		squadbright.push(false);
		SquadHeatSet(squadwarm.size()-1,SquadHeatRange(a,died>=0?SquadHeatLevel(squadwarm.size()-1):8));
		SquadHeatBright(squadwarm.size()-1);
	}
	// Co-op: every PC keeps the same lists (heat levels, ghosts, trails); only the wearer's own PC paints the colours.
	void SquadHeatSet(int i,int lv){
		let a=squadwarm[i];
		if(IsConsolePlayer()){
			a.A_SetTranslation("SqHeat"..clamp(lv,1,8));
			squadheatid[i]=a.translation;
		}
		squadheatlv[i]=lv;
	}
	bool SquadHeatTracked(actor a){return squadwarm.find(a)<squadwarm.size();}
	// New actor while thermal is on (SquadThermalHandler.WorldThingSpawned).
	void SquadHeatSpawned(actor a){
		if(SquadIsWarm(a))SquadHeatAdd(a,-1);
		else if(SquadIsHot(a))SquadHeatAdd(a,-2);
	}

	// Warm and hot things get their heat translation; cooled, picked up, unloaded or gone ones lose it. Hidden monsters
	// get a solid copy (SquadThermalGhost). Full scan every second, own list every 4 tics.
	void SquadWarmBodies(){
		if(squadthermscan--<=0){
			squadthermscan=35;
			let h=SquadThermalHandler(EventHandler.Find("SquadThermalHandler"));
			let it=ThinkerIterator.Create("Actor",Thinker.STAT_DEFAULT);
			actor a;
			while(a=actor(it.Next())){
				int died=-1;
				if(!SquadIsWarm(a)){
					if(SquadIsHot(a))died=-2;
					else if(a.bismonster&&h){
						int k=h.dead.find(a);
						if(k>=h.dead.size())continue;
						died=h.deadtic[k];
					}else continue;
				}
				if(SquadHeatTracked(a))continue;
				if(died>=0&&level.maptime-died>=max(1,sqai_thermcool)*TICRATE)continue;
				SquadHeatAdd(a,died);
			}
		}else if(level.maptime&3)return;
		for(int i=squadwarm.size()-1;i>=0;i--){
			let a=squadwarm[i];
			int lv=SquadHeatLevel(i);
			if(lv>0){
				lv=SquadHeatRange(a,lv);
				if(lv!=squadheatlv[i])SquadHeatSet(i,lv);
				else if(IsConsolePlayer()&&a.translation!=squadheatid[i]){squadwarmset[i]=a.translation;SquadHeatSet(i,lv);}
				SquadHeatBright(i);
				if(!squadghost[i]&&a.bismonster&&a.health>0&&SquadThermalGhost.Hidden(a)){
					let g=SquadThermalGhost(Spawn("SquadThermalGhost",a.pos,ALLOW_REPLACE));
					if(g){g.master=a;g.amp=self;g.Copy();}
					squadghost[i]=g;
				}
				continue;
			}
			SquadHeatDrop(i);
		}
	}
	// Glow look: tracked things drawn bright (only the flag we set is undone); flat look: flag back.
	void SquadHeatBright(int i){
		let a=squadwarm[i];
		if(!a)return;
		if(IsConsolePlayer()&&SquadOpt('sqai_thermglow')){if(!a.bbright){a.bbright=true;squadbright[i]=true;}}
		else if(squadbright[i]){a.bbright=false;squadbright[i]=false;}
	}
	void SquadHeatDrop(int i){
		let a=squadwarm[i];
		if(a&&squadbright[i])a.bbright=false;
		if(a&&IsConsolePlayer()&&a.translation==squadheatid[i])a.translation=squadwarmset[i];
		if(squadghost[i])squadghost[i].Destroy();
		squadwarm.delete(i);squadwarmset.delete(i);squadheatid.delete(i);squadheatlv.delete(i);squaddied.delete(i);squadghost.delete(i);squadbright.delete(i);
	}

	// UndoFullbright hook. Light (shader + even lighting) off always; full = also sky and warm things back.
	void SquadThermalOff(bool full){
		if(!squadthermon)return;
		if(owner&&owner.player){
			let p=owner.player;
			SetShader("SquadThermal",false);
			if(p.extralight<0)p.extralight=0;
			if(p.fixedcolormap==SQTH_FULL)p.fixedcolormap=playerinfo.NOFIXEDCOLORMAP;
			p.fixedlightlevel=-1;
		}
		if(!full)return;
		squadthermon=false;
		if(squadskyon&&squadsky1.IsValid())level.ChangeSky(squadsky1,squadsky2);
		squadskyon=false;
		for(int i=squadwarm.size()-1;i>=0;i--)SquadHeatDrop(i);
	}

	// Top of Tick: the look stops for good once thermal skipped 2 tics (blur sphere, setting off, no power...).
	void SquadThermalWatch(){
		if(squadthermon&&(level.maptime-squadthermlast>2||!owner||owner.health<1))SquadThermalOff(true);
	}
}

// The screen shader's on/off belongs to the renderer, not the game: a load or new game drops the goggles without
// switching it off. Every tic it goes off unless your goggles have thermal on (same idea as HD's NiteVis check).
class SquadThermalHandler:EventHandler{
	array<PortableLiteAmp> therms;  // every player's goggles with the thermal look on (all players, so co-op machines stay the same)
	array<actor> dead;  // monsters that died within sqai_thermcool, for bodies seen after thermal goes on
	array<int> deadtic;
	override void WorldTick(){
		therms.clear();
		bool mine=false;
		for(int i=0;i<MAXPLAYERS;i++){
			let mo=playeringame[i]?players[i].mo:null;
			let amp=mo?PortableLiteAmp(mo.FindInventory("PortableLiteAmp")):null;
			if(!amp||!amp.squadthermon)continue;
			therms.push(amp);
			if(i==consoleplayer)mine=true;
		}
		if(!mine)PPShader.SetEnabled("SquadThermal",false);  // screen only, this machine's own view
		if(!(level.maptime%35)){
			int cool=int(max(1,sqai_thermcool)*TICRATE);
			for(int i=dead.size()-1;i>=0;i--)if(!dead[i]||dead[i].health>0||level.maptime-deadtic[i]>=cool){dead.delete(i);deadtic.delete(i);}
		}
	}
	override void WorldThingDied(WorldEvent e){
		if(e.thing&&e.thing.bismonster&&sqai_thermal){dead.push(e.thing);deadtic.push(level.maptime);}
	}
	override void WorldThingSpawned(WorldEvent e){
		if(!e.thing)return;
		for(int i=0;i<therms.size();i++)if(therms[i]&&therms[i].squadthermon)therms[i].SquadHeatSpawned(e.thing);
	}
}

// Solid copy of a hidden monster while thermal is on (wears its heat translation). Spawned after the monster, so it
// ticks after it and copies this tic's look; drawn only while the monster is hidden.
class SquadThermalGhost:Actor{
	PortableLiteAmp amp;
	default{
		+nointeraction +noblockmap +nogravity +bright +notonautomap +dontsplash
		radius 1;height 1;
	}
	static bool Hidden(actor a){
		return a.binvisible||a.GetRenderStyle()!=STYLE_Normal||a.alpha<0.99;
	}
	void Copy(){
		let m=master;
		prev=m.prev;
		SetOrigin(m.pos,true);
		angle=m.angle;
		sprite=m.sprite;frame=m.frame;
		scale=m.scale;floorclip=m.floorclip;
		translation=m.translation;
		bxflip=m.bxflip;
		A_SetRenderStyle(1.,Hidden(m)&&amp&&amp.IsConsolePlayer()?STYLE_Normal:STYLE_None);  // drawn on the wearer's PC only
	}
	override void Tick(){
		if(!master||master.health<1||!amp||!amp.squadthermon||!amp.owner){Destroy();return;}
		Copy();
	}
	states{
	spawn:
		TNT1 A -1;
		stop;
	}
}

// Cooling copy a moving warm or hot thing leaves at its last spot (sqai_thermsmear): set back a little from the
// viewer so the real one draws over it, two heat steps cooler each tic, gone after 3 tics.
class SquadThermalTrail:Actor{
	PortableLiteAmp amp;
	int lv,age;
	default{
		+nointeraction +noblockmap +nogravity +bright +notonautomap +dontsplash
		radius 1;height 1;
	}
	void Copy(actor m,actor viewer,int heat){
		vector2 away=(pos.xy-viewer.pos.xy);
		double l=away.length();
		if(l>1.)SetOrigin(pos+((away/l)*4.,0),false);
		angle=m.angle;
		sprite=m.sprite;frame=m.frame;
		scale=m.scale;floorclip=m.floorclip;
		bxflip=m.bxflip;
		bwallsprite=m.bwallsprite;bflatsprite=m.bflatsprite;bforcexybillboard=m.bforcexybillboard;
		lv=heat;
		A_SetTranslation("SqHeat"..clamp(lv,1,8));
		if(!amp||!amp.IsConsolePlayer())A_SetRenderStyle(1.,STYLE_None);  // drawn on the wearer's PC only
	}
	override void Tick(){
		age++;lv-=2;
		if(age>3||lv<1||!amp||!amp.squadthermon){Destroy();return;}
		A_SetTranslation("SqHeat"..lv);
	}
	states{
	spawn:
		TNT1 A -1;
		stop;
	}
}

// Scopes draw a camera picture on the HUD, which the screen shader never touches. While thermal is on, each scope
// uses its thermal twin instead (same size, heat palette as a texture shader; build.py writes ANIMDEFS + GLDEFS):
// SQTC_* clean, SQTR_* sensor look. Hooks: build.py THERMAL_SCOPES.
class SquadThermCam{
	clearscope static string Tex(string n){
		let mo=players[consoleplayer].mo;
		let amp=mo?PortableLiteAmp(mo.FindInventory("PortableLiteAmp")):null;
		if(!amp||!amp.squadthermon)return n;
		static const string PAL[]={"I","G","B"};
		let rl=CVar.GetCVar('sqai_thermreal',players[consoleplayer]),pl=CVar.GetCVar('sqai_thermpal',players[consoleplayer]);  // the viewer's own look
		return ((rl&&rl.GetBool())?"SQTR":"SQTC")..PAL[clamp(pl?pl.GetInt():0,0,2)]..n.Mid(6);
	}
}
