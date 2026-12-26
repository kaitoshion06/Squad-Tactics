// Smoke grenade: thrown like HD's frag (same pin, cook, throw and roll; slot 0 next to frags). When the fuze runs
// out (2 s after the spoon flies) the can pops and puffs smoke for sqai_smokesecs (60 s) in the colour picked with the
// firemode key (default the player's own colour, or white/red/green/yellow/violet); the map's wind stretches it into a wall up to
// sqai_smokesize long (25 m) both ways, farther downwind (see SquadSmokeCloud).
// Monsters can't see through it (hooks in HD's CheckTargetInSight -> SquadSmoke.Hides, noticing + target picking -> Screens): 1.5 m or more of the
// line from their eyes to the target inside smoke = not seen. They still hear you and shoot at your last known spot.
// Found like frags: a share of map-start frags (sqai_smokefind) become smoke grenades (dropped frags never do),
// and HD's random backpack contents pick the item up by itself (refid "smk").
// Thermal goggles see through it: on the wearer's own PC the puffs are a thin pure black haze (drawing only). Black dims a warm
// body but keeps the colour key its heat is read from (squadthermal.fp); any other colour would make it look cold.

class SquadSmokeGrenades:HDGrenadeThrower{
	default{
		weapon.selectionorder 1021;
		weapon.slotnumber 0;
		tag "Smoke grenade";
		hdgrenadethrower.ammotype "SquadSmokeGrenadeAmmo";
		hdgrenadethrower.throwtype "SquadSmokeGrenade";
		hdgrenadethrower.spoontype "HDFragSpoon";
		hdgrenadethrower.wiretype "Tripwire";
		inventory.icon "SQSGA0";
	}
	const SMOKES_COLOUR=5; //weaponstatus slot: smoke colour picked with the firemode key (0 = the player's own colour)
	const SMOKE_COLOURS=7; //last = Custom: the thrower's sqai_smokecustom picker colour
	const SNIPER_GREY=7; //sniper marines only, not in the firemode pick
	const ENGI_ORANGE=8; //engineer marines only
	static int MarineColour(Actor a){ //marines throw white smoke, snipers grey, engineers orange
		return a is "SniperMarine"?SNIPER_GREY:a is "EngineerMarine"||a is "EngineerHunterMarine"||a is "EngineerThunderMarine"?ENGI_ORANGE:1;
	}
	const FUZE_START=70; //HD's frag fuze runs to 140: starting it at 70 pops the can 2 s after the spoon flies
	clearscope static string ColourName(int i){
		if(i==SNIPER_GREY)return "Grey";
		if(i==ENGI_ORANGE)return "Orange";
		static const string names[]={"Your colour","White","Red","Green","Yellow","Violet","Custom"};
		return names[clamp(i,0,SMOKE_COLOURS-1)];
	}
	//fill colour for the puffs; alpha byte 0 = plain white smoke (drawn as is)
	clearscope static color ColourOf(int i,Actor who){
		if(i==SNIPER_GREY)return color(255,92,92,96);
		if(i==ENGI_ORANGE)return color(255,232,92,20);
		static const int rgb[]={0,0,0xC83228,0x3CA046,0xE6C83C,0x9646BE,0};
		i=clamp(i,0,SMOKE_COLOURS-1);
		if(i==1)return 0;
		int c=rgb[i];
		if(!i)c=who&&who.player?int(who.player.GetColor())&0xFFFFFF:0xFFFFFF;
		if(i==SMOKE_COLOURS-1){
			if(!who||!who.player)return 0; //no player: plain white
			c=CVar.GetCVar('sqai_smokecustom',who.player).GetInt()&0xFFFFFF;
		}
		int r=(c>>16)&255,g=(c>>8)&255,b=c&255; //a little white mixed in: smoke, not paint
		r=r+(255-r)*15/100;g=g+(255-g)*15/100;b=b+(255-b)*15/100;
		return color(255,r,g,b);
	}
	clearscope virtual bool HasColour(){return true;} //tear gas (teargas.zs): no colour pick
	override void DoEffect(){
		if(owner&&owner.player){
			if((weaponstatus[0]&FRAGF_SPOONOFF)&&weaponstatus[FRAGS_TIMER]<FUZE_START)weaponstatus[FRAGS_TIMER]=FUZE_START;
			if(HasColour()&&owner.player.readyweapon==self&&(owner.player.cmd.buttons&BT_FIREMODE)&&!(owner.player.oldbuttons&BT_FIREMODE)){
				weaponstatus[SMOKES_COLOUR]=(weaponstatus[SMOKES_COLOUR]+1)%SMOKE_COLOURS;
				owner.A_StartSound("weapons/fmswitch",CHAN_WEAPON,CHANF_OVERLAP,0.4);
			}
		}
		super.DoEffect();
	}
	override string gethelptext(){
		string s=super.gethelptext();
		if(!HasWire())s.Replace(LWPHELP_ZOOM..StringTable.Localize("$GRENWH_ZOOM"),""); //no tripwire with a smoke can
		if(weaponstatus[0]&FRAGF_SPOONOFF||!HasColour())return s;
		return s..LWPHELP_FIREMODE.."  Smoke colour\n";
	}
	virtual bool HasWire(){return false;}
	override string,double getpickupsprite(){return "SQSGA0",0.6;}
	override string GetStatusIcon(){
		return (weaponstatus[0]&FRAGF_SPOONOFF)?"SQSGB0D0":(weaponstatus[0]&FRAGF_PINOUT)?"SQSGF0":"SQSGA0";
	}
	//HD's frag HUD, counting this grenade's own ammo
	override void DrawHUDStuff(HDStatusBar sb,HDWeapon hdw,HDPlayerPawn hpl){
		let statusicon=GetStatusIcon();
		int have=hpl.countinv(grenadeammotype);
		if(sb.hudlevel==1){
			sb.drawimage(statusicon,(-52,-4),sb.DI_SCREEN_CENTER_BOTTOM,scale:(0.6,0.6));
			sb.drawnum(have,-45,-8,sb.DI_SCREEN_CENTER_BOTTOM);
		}
		sb.drawwepnum(have,(HDCONST_MAXPOCKETSPACE/ENC_FRAG));
		sb.drawwepnum(hdw.weaponstatus[FRAGS_FORCE],50,posy:-10,alwaysprecise:true);
		if(!(hdw.weaponstatus[0]&FRAGF_SPOONOFF)){
			sb.drawrect(-21,-19,5,4);
			if(!(hdw.weaponstatus[0]&FRAGF_PINOUT))sb.drawrect(-25,-18,3,2);
		}else{
			int timer=hdw.weaponstatus[FRAGS_TIMER];
			if(timer%3)sb.drawwepnum(140-timer,140-FUZE_START,posy:-15,alwaysprecise:true);
		}
		//smoke colour: swatch + name above the pin/spoon marks
		int ci=hdw.weaponstatus[SMOKES_COLOUR];
		color sw=ColourOf(ci,hpl);
		if(HasColour())sb.fill(sw?color(255,sw.r,sw.g,sw.b):color(255,235,235,235),-22,-28,6,4,sb.DI_SCREEN_CENTER_BOTTOM);
		if(HasColour())sb.drawstring(sb.pSmallFont,ColourName(ci),(-24,-30),sb.DI_SCREEN_CENTER_BOTTOM|sb.DI_TEXT_ALIGN_RIGHT,font.CR_GRAY);
		if(!(hdw.weaponstatus[0]&FRAGF_SPOONOFF)||level.time&1)sb.drawimage(statusicon,(0,30+(hdw.weaponstatus[FRAGS_HOLDINGFIRE]<<2))+hpl.wepbob,
			sb.DI_SCREEN_CENTER|sb.DI_ITEM_CENTER,
			alpha:(hdw.weaponstatus[0]&FRAGF_INHAND)||have?1.:0.3,
			scale:(1.2,1.2)
		);
		if(hdw.weaponstatus[FRAGS_FORCE]>0)for(int i=hdw.weaponstatus[FRAGS_FORCE];i>0;i--){
			if(i&(1|2|4))continue;
			sb.drawrect(25,-30-(i<<1),8,0.5);
			sb.drawrect(-25,-30-(i<<1),-8,0.5);
		}
	}
	states{
	zoom: //HD's zoom makes a frag tripwire: not with a smoke can
		TNT1 A 0;
		goto nope;
	}
}

class SquadSmokeGrenadeAmmo:HDAmmo{
	default{
		//$Category "Ammo/Hideous Destructor/"
		//$Title "Smoke Grenade"
		//$Sprite "SQSGA0"
		+forcexybillboard
		inventory.icon "SQSGA0";
		inventory.amount 1;
		scale 0.3;
		inventory.maxamount 50;
		inventory.pickupmessage "Picked up a smoke grenade.";
		inventory.pickupsound "weapons/pocket";
		tag "Smoke grenade";
		hdpickup.refid "smk";
		hdpickup.bulk ENC_FRAG;
	}
	override void GetItemsThatUseThis(){itemsthatusethis.push("SquadSmokeGrenades");}
	override bool IsUsed(){return true;}
	//players never lose HD's frag thrower; the smoke one comes with the first can
	override void AttachToOwner(actor other){
		super.AttachToOwner(other);
		if(other&&other.player&&!other.FindInventory("SquadSmokeGrenades"))other.A_GiveInventory("SquadSmokeGrenades");
	}
	states{
	spawn:
		SQSG A -1;stop;
	}
}

//thrown can in the air: HD's frag flight; a fuze running out here hands over to the roller, which pops
class SquadSmokeGrenade:HDFragGrenade{
	default{
		hdfraggrenade.rollertype "SquadSmokeRoller";
		obituary "%o was hit by %k's smoke can.";
	}
	override void postbeginplay(){ //HD adds the thrower's own speed here: a marine's smoke thrown on the run would miss its planned spot
		vector3 v=vel;super.postbeginplay();
		if(target&&!target.player&&!(self is "SquadGasGrenade"))vel=v;
	}
	color tint;bool tintset;int colmode;
	Actor sniper; //the sniper or engineer marine that threw it: aims through its own smoke
	override void tick(){
		if(!isfrozen()&&!tintset){
			tintset=true;
			if(fuze<SquadSmokeGrenades.FUZE_START)fuze=SquadSmokeGrenades.FUZE_START; //2 s from the spoon
			let th=target?SquadSmokeGrenades(target.FindInventory("SquadSmokeGrenades")):null;
			colmode=th?th.weaponstatus[SquadSmokeGrenades.SMOKES_COLOUR]:target&&target.player?0:self is "SquadGasGrenade"?1:SquadSmokeGrenades.MarineColour(target);
			if(colmode>=SquadSmokeGrenades.SNIPER_GREY)sniper=target;
			tint=SquadSmokeGrenades.ColourOf(colmode,target);
		}
		if(!isfrozen()&&bmissile&&fuze>=140&&inthesky){destroy();return;} //lost in the sky: no blast
		color t=tint;int cm=colmode;Actor sn=sniper;vector3 p=pos;bool drop=target&&!target.player&&!(self is "SquadGasGrenade");
		if(bmissile&&!isfrozen())SquadSmoke.Sink(self);
		super.tick();
		//HD's tick/death state spawns the roller right here: hand it the colour (only once it landed or its fuze ran out)
		//a marine's that pops in the air drops straight down: its screen is planned there (SquadSmokePopPoint)
		if(bmissile&&fuze<140)return;
		let it=ThinkerIterator.Create("SquadSmokeRoller");
		SquadSmokeRoller r;
		while(r=SquadSmokeRoller(it.Next())){
			if(!r.tinted&&level.Vec3Diff(p,r.pos).length()<64){r.tint=t;r.colmode=cm;r.sniper=sn;r.tinted=true;if(drop)r.vel.xy=(0,0);SquadSmoke.Unscare(r);} //HD's landing Frighten
		}
	}
	states{
	spawn:
		SQSG BCD 2;
		loop;
	death: //HD's landing, minus its frag scare: a smoke can is harmless, only tear gas scares monsters
		TNT1 A 10{
			bmissile=false;
			let gr=HDFragGrenadeRoller(spawn(rollertype,self.pos,ALLOW_REPLACE));
			if(!gr)return;
			gr.target=self.target;gr.master=self.master;
			gr.fuze=self.fuze;
			if(!(gr is "SquadGasRoller")){gr.vel=(0,0,0);gr.keeprolling=(0,0,0);} //a smoke can settles where it lands: its screen is planned, not rolled
			else{gr.vel=self.keeprolling;gr.keeprolling=self.keeprolling;}
			gr.A_StartSound("misc/fragknock",CHAN_BODY);
			if(gr is "SquadGasRoller"){HDMobAI.Frighten(gr,512);SquadGas.Unscare(gr);}
		}stop;
	}
}

//the can on the ground: rolls and can be kicked like HD's frag roller; pops at fuze 140 (2 s: the fuze starts at 70) instead of blowing up
class SquadSmokeRoller:HDFragGrenadeRoller{
	bool popped;
	SquadSmokeCloud cloud;
	int smokeleft; //kicked away while burning: tics of smoke left for a new cloud where it stops
	Actor sniper; //thrown by this sniper marine
	color tint;bool tinted;int colmode; //the thrown can's smoke colour (handed over by SquadSmokeGrenade.tick)
	bool sunk; //burning under water: muffled burble and bubbles instead of the hiss
	double watertop;
	bool Burning(){return smokeleft>1||cloud&&cloud.can==self&&cloud.age<cloud.emit;}
	void Hiss(){ //the burning can's loop: a hiss in air, a low muffled burble under water
		bool g=self is "SquadGasRoller";
		if(sunk)A_StartSound("misc/fwoosh",CHAN_7,CHANF_LOOPING,g?0.14:0.1,ATTN_NORM,g?0.35:0.25);
		else A_StartSound("misc/fwoosh",CHAN_7,CHANF_LOOPING,g?0.35:0.25,ATTN_NORM,g?0.9:0.45);
	}
	bool CheckSunk(){ //true when it changed
		bool uw;double top;[uw,top]=SquadSmoke.WaterTop(pos);
		bool was=sunk;sunk=uw&&top-pos.z>=SquadSmoke.COVERED;watertop=top;
		return sunk!=was;
	}
	default{
		obituary "%o was hit by %k's smoke can.";
	}
	override void tick(){
		if(isfrozen())return;
		bool lit=Burning();
		if(lit&&!(level.time&7)&&CheckSunk())Hiss(); //kicked into or out of water while burning
		if(lit&&sunk&&level.time%3==0)SquadSmokeBubble.Rise(self,watertop);
		if(!bnointeraction)SquadSmoke.Sink(self);
		if(bnointeraction){
			if(vel==(0,0,0)){NextTic();return;} //settled and spent: lies still
			bnointeraction=false;bshootable=true; //kicked (Use, jump kick, a push): rolls again and settles where it stops
		}
		if(smokeleft>1){ //still burning while it flies and rolls: a trail of smoke from the can (bubbles under water)
			smokeleft--;
			if(!(smokeleft&1)&&!sunk)SquadSmokeTrail.Puff(self);
		}
		if(!popped&&++fuze>=140){
			popped=true;
			CheckSunk();
			A_StartSound("misc/fwoosh",CHAN_6,CHANF_OVERLAP,sunk?0.2:0.6,ATTN_NORM,sunk?0.5:1.5);
			Hiss(); //tear gas: a higher, louder hiss
			if(sunk&&pos.z>floorz+1)smokeleft=int(max(1.,self is "SquadGasRoller"?sqai_gassecs:sqai_smokesecs)*TICRATE); //still sinking: bubbles now, the cloud once it settles
			else cloud=SquadSmokeCloud.Make(self);
		}
		//popped and stopped: lie still, no longer a grenade to marines (HD and our AI skip bnointeraction ones)
		if(popped&&pos.z<=floorz+1&&vel.xy.length()<0.4){
			vel=(0,0,0);SetZ(floorz);
			if(smokeleft>0){cloud=SquadSmokeCloud.Make(self,smokeleft);smokeleft=0;} //burns on where it stopped
			bnointeraction=true;bshootable=false;bmissile=false;
			NextTic();return;
		}
		HDActor.tick();
	}
	states{
	spawn:
		SQSG A 0 nodelay; //harmless: no frag scare (tear gas has its own spawn state)
		goto spawn2;
	}
}

//The cloud is a plume: a column at the can that the map's wind (SquadSmokeHandler.windang) stretches downwind into
//a wall sqai_smokesize long (reached in DRIFT). Thickest and narrowest at the can, wider and thinner downwind.
//A wall downwind cuts it short and the smoke piles up wider there. Under a roof (no sky) the air barely moves:
//shorter and fatter. Every puff sits on the plume's shape (Spot), so what you see is what blocks sight.
//Smoke spreads both ways from the can (both): UPWIND of the wall's length against the wind, the rest with it, half and half
//under a roof. Every puff has its own spot, evenly spread over the wall (no holes): it flies there and hangs there.
//When the can stops (sqai_smokesecs) no new smoke comes out: the wall drifts slowly downwind and shrinks from both ends,
//gone in CLEAR2 (tear gas CLEARG).
//sqai_smokeold: all of it goes downwind, and the tail follows at the same speed.
class SquadSmokeCloud:Thinker{
	const GROW=TICRATE*4; //the column at the can is full after 4 s
	const DRIFT=TICRATE*15; //smoke takes 15 s from the can to the far end
	const UPWIND=0.4; //share of the wall that spreads against the wind outdoors
	const CLEAR2=TICRATE*50; //a burnt-out can's wall is gone after this
	const CLEARG=TICRATE*30; //the same for tear gas
	Actor can;
	vector3 at; //can floor spot
	vector2 wdir; //downwind
	double len,r0,r1,hmax,speed; //wall length, radius at the can and at the far end, top half height, drift per tic (map units)
	bool both; //spreads both ways; the four below are for its upwind side
	double lu,ru,spu,clearu; //length, radius at the far end, spread per tic, middle line clear of walls up to here
	double dspd; //drift per tic once the can is burnt out
	int cores,coremax; //puffs that come and go round the can while it burns
	int puffs,sent; //puffs with a spot of their own: how many in all, sent off so far
	int age,emit,cap;
	double spawnacc;
	bool outside;
	bool therm; //this PC's player looks through thermal goggles (drawing only)
	color tint; //smoke colour fill for the puffs, alpha 0 = plain white
	int colmode; //the firemode colour pick (AI log only)
	Actor sniper; //its thrower when that is a sniper marine
	int live; //puffs alive
	array<Actor> walled; //AI log only: who already got the "a wall holds the gas back" line
	bool gas; //tear gas cloud (teargas.zs): thinner, dusty amber to cream, doses whoever breathes it
	double wet; //1 = dry can; a can under water: the share of its smoke that bubbles up (0 = none), the cloud sits on the surface
	double sunk; //water over the can (map units), 0 = dry
	double clear; //the middle line is clear of walls up to here (Reaches)
	//gates = two-sided lines across the middle line (doors, lifts): a spot on each, and the times each was shut
	array<Line> gline;array<double> gx,gy;array<int> gopen;
	array<int> sgate,sfrom,still; //shut periods: gate, from age, till age (-1 = still shut)

	static SquadSmokeCloud Make(Actor can,int left=0){
		let c=new("SquadSmokeCloud");
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		double m=HDCONST_ONEMETRE;
		c.can=can;c.at=(can.pos.xy,can.floorz);
		c.wet=1;
		bool gas=can is "SquadGasRoller";
		double reach=(gas?1.5:3.)*m,up=1; //under water: the smoke bubbles up and comes out on the surface; water soaks up the rest
		bool uw;double top;[uw,top]=SquadSmoke.WaterTop(can.pos);
		if(uw&&top-can.pos.z>=SquadSmoke.COVERED){ //tear gas powder gets trapped faster than smoke
			c.sunk=top-can.pos.z;up=clamp(1.-c.sunk/reach,0.,1.);
			c.wet=up*(1.-(gas?0.5:0.3)*min(1.,c.sunk/(0.5*m)));c.at.z=top; //a few cm of water barely matter, from half a metre it soaks up its share
		}
		if(SquadSmokeRoller(can)){c.tint=SquadSmokeRoller(can).tint;c.colmode=SquadSmokeRoller(can).colmode;c.sniper=SquadSmokeRoller(can).sniper;}
		c.gas=can is "SquadGasRoller";
		if(c.gas)c.tint=SquadSmoke.GasTint(0.5);
		double wang=h?h.windang:0;
		c.wdir=Actor.AngleToVector(wang);
		c.outside=can.ceilingpic==skyflatnum;
		c.both=!sqai_smokeold;
		double l=max(4.,c.gas?sqai_gassize:sqai_smokesize)*m,wide=1;
		if(!c.outside){l*=0.4;wide=1.6;}
		if(c.sunk){l*=0.3+0.7*up;wide*=0.6+0.4*up;} //what bubbles up makes a smaller cloud
		double lup=c.both?l*UpShare(c.outside):0,w1,w2;
		[c.len,w1,c.clear]=c.Arm(1,l-lup);
		w1*=wide;c.r0=2*m*w1;
		if(c.both){
			[c.lu,w2,c.clearu]=c.Arm(-1,lup);
			w2*=wide;c.r0=m*(w1+w2);
			c.ru=(2*m+c.lu*0.08)*w2;
			c.spu=c.lu/DRIFT;
		}
		c.r1=(2*m+c.len*0.08)*w1;
		l=c.len+c.lu;
		c.hmax=2.5*m*(c.sunk?0.5+0.5*up:1);
		c.speed=c.len/DRIFT;
		c.dspd=l*0.5/(c.gas?CLEARG:CLEAR2);
		c.emit=left>0?left:int(max(1.,c.gas?sqai_gassecs:sqai_smokesecs)*TICRATE);
		c.cap=clamp(int(20+l/m*2.5),20,100); //25 m = 82 puffs
		if(c.sunk)c.cap=c.wet>0?max(6,int(c.cap*(0.4+0.6*up))):0;
		if(c.both&&c.cap>0){c.puffs=int(c.cap*1.3);c.coremax=clamp(c.cap/10,2,8);}
		if(h)h.clouds.push(c);
		if(SquadAILog.LogOn()&&c.sunk)c.Say(String.Format("can pops under %.1f m of water: %s",c.sunk/m,c.wet>0?"it bubbles up, a thinner cloud comes out on the surface":"too deep, only bubbles reach the surface"));
		if(SquadAILog.LogOn())c.Say(c.gas?String.Format("tear gas can pops: %s, wind toward %s, up to %.1f m long (%.1f m of it against the wind), hisses %.0f s",c.outside?"outdoors":"indoors",Compass(wang),l/m,c.lu/m,c.emit/35.):String.Format("can pops: %s%s, %s, wind toward %s, wall up to %.1f m long (%.1f m of it against the wind), puffs %.0f s",
			SquadSmokeGrenades.ColourName(c.colmode),c.tint.a?String.Format(" (%02x%02x%02x)",c.tint.r,c.tint.g,c.tint.b):"",
			c.outside?"outdoors":"indoors",Compass(wang),l/m,c.lu/m,c.emit/35.));
		return c;
	}
	static double UpShare(bool outside){return outside?UPWIND:0.5;} //no wind to speak of under a roof
	//one side of the wall (sg 1 downwind, -1 upwind), l long in the open: its length, how much wider it piles up, how far it is clear.
	//A wall (or a step over 1 m) cuts it short and it piles up wider; doors and lifts across it are gates
	//(gas stops at them while shut, flows on when open); one shut at the pop also piles it up wider
	double,double,double Arm(double sg,double l){
		double m=HDCONST_ONEMETRE,wall=l,piled=l,wide=1;
		int first=gline.size();
		vector2 dir=wdir*sg,a=at.xy,b=a+dir*l;
		let it=BlockLinesIterator.CreateFromPos(((a+b)*0.5,at.z),1024,l*0.5+8);
		while(it.Next()){
			let ln=it.curline;
			double t=LineHit(a,b,ln);
			if(t<0)continue;
			vector2 x=a+(b-a)*t;
			if(!ln.backsector||IsGlass(ln)||max(ln.frontsector.floorplane.ZAtPoint(x),ln.backsector.floorplane.ZAtPoint(x))>at.z+m){wall=min(wall,t*l);continue;}
			gline.push(ln);gx.push(x.x);gy.push(x.y);
			bool open=Gap(ln,x)>0;
			gopen.push(open);
			if(!open){piled=min(piled,t*l);sgate.push(gline.size()-1);sfrom.push(0);still.push(-1);}
		}
		for(int i=gline.size()-1;i>=first;i--){ //gates past the wall don't matter
			if((((gx[i],gy[i])-a) dot dir)<wall)continue;
			for(int j=sgate.size()-1;j>=0;j--){
				if(sgate[j]==i){sgate.delete(j);sfrom.delete(j);still.delete(j);}
				else if(sgate[j]>i)sgate[j]--;
			}
			gline.delete(i);gx.delete(i);gy.delete(i);gopen.delete(i);
		}
		double hit=min(wall,piled),free=max(0.,wall-8);
		if(hit<l){
			double cut=max(3*m,hit-0.5*m);
			if(cut<l){wide=clamp(sqrt(l/cut),1.,2.);if(wall<l)l=max(cut,min(l,wall-0.5*m));}
		}
		return l,wide,free;
	}
	//AI log only: compass word for a map angle, and a spot on the plume's middle line as "x,y (N m toward D)"
	static string Compass(double a){
		static const string dirs[]={"east","northeast","north","northwest","west","southwest","south","southeast"};
		return dirs[((int(round(a/45.))%8)+8)%8];
	}
	void Say(string s){ //AI log line: the can's spot (where it popped) + yours, like the marine lines
		let p=players[consoleplayer].mo;
		SquadAILog.Log(String.Format("%s | %s | at %d,%d,%d%s",gas?"gas":"smoke",s,int(at.x),int(at.y),int(at.z),p?String.Format(" you %d,%d,%d",int(p.pos.x),int(p.pos.y),int(p.pos.z)):""));
	}
	string Where(double u){
		vector3 p=Spot(u,0,0);
		return String.Format("%d,%d (%.1f m %s of the can)",int(p.x),int(p.y),abs(u)/HDCONST_ONEMETRE,Compass(atan2(wdir.y,wdir.x)+(u<0?180:0)));
	}
	double Far(double u){return u<0?(both?min(1.,-u/lu):0.):min(1.,u/len);} //0 at the can, 1 at the end of that side
	double Rad(double u){
		double r=r0+((u<0&&both?ru:r1)-r0)*Far(u);
		return abs(u)<r0?r*min(1.,0.3+0.7*age/double(GROW)):r; //the column at the can swells for GROW
	}
	double Half(double u){return min(hmax,Rad(u)*0.8);}
	double Thick(double u){return (1.-0.5*Far(u))*wet;} //thinner away from the can (and when it bubbled up through water)
	double Gone(){return dspd*max(0,age-emit);} //both: how far the wind has carried the wall since the can burnt out
	double Front(){return both?min(len-Gone(),speed*min(age,emit)+Gone()):min(len,speed*age);}
	double Back(){
		if(both)return Gone()-max(r0*0.5,min(lu,spu*min(age,emit)));
		return age>emit?speed*(age-emit)*Slow():-r0*0.5;
	}
	double Slow(){return gas&&!outside&&age>emit?0.5:1;} //tear gas indoors: the tail hangs around twice as long
	//a spot on the plume: u along the wind, f across (-1..1 of its radius), g up (0..1 of its height)
	vector3 Spot(double u,double f,double g){
		return at+(wdir*u+(wdir.y,-wdir.x)*f*Rad(u),g*2*Half(u));
	}
	override void Tick(){
		if(level.isFrozen())return;
		age++;
		//can kicked or rolled 1 m away while burning: this cloud stays put and drifts off, the can starts a new one where it stops
		if(can&&age<=emit&&level.Vec2Diff(at.xy,can.pos.xy).length()>HDCONST_ONEMETRE){
			let r=SquadSmokeRoller(can);
			if(r){r.smokeleft=emit-age+1;r.cloud=null;}
			if(SquadAILog.LogOn())Say(String.Format("can moved off with %.0f s of smoke left, this cloud drifts off",(emit-age+1)/35.));
			emit=age-1;can=null;
		}
		if(age==emit&&can)can.A_StopSound(CHAN_7);
		if(age>emit&&Back()>=Front()&&live<1){
			if(SquadAILog.LogOn())Say(String.Format("gone after %.0f s, it last reached %s",age/35.,Where(Front())));
			Destroy();return;
		}
		if(SquadAILog.LogOn()){
			if(age==emit)Say(String.Format("can burnt out, the cloud drifts off toward %s",Compass(atan2(wdir.y,wdir.x))));
			else if(!(age%(TICRATE*15)))Say(String.Format("drifted: front %s, tail %s, %d puffs",Where(Front()),Where(both?Back():max(0.,Back())),live));
		}
		if(age==1||!(age&3)){ //drawing only: a black haze in this PC's thermal view (checked every 4 tics)
			let mo=players[consoleplayer].mo;
			let amp=mo?PortableLiteAmp(mo.FindInventory("PortableLiteAmp")):null;
			therm=amp&&amp.squadthermon;
		}
		if(!(age%5))GateTick();
		if(gas&&!(age%5))GasTick();
		if(age>emit)return;
		if(both){ //all sent off in GROW, those with the farthest way first
			for(int i=0;i<10&&sent<puffs&&sent<puffs*age/GROW;i++)AddPuff();
			if(cores<coremax&&!(age%10))AddPuff(true);
			return;
		}
		spawnacc+=cap/double(DRIFT)*(age<GROW?2.:1.); //a thick first burst
		while(spawnacc>=1){spawnacc--;AddPuff();}
	}
	//every 5 tics: a gate (door, lift) across the plume that shut or opened since the last look
	void GateTick(){
		for(int i=0;i<gline.size();i++){
			bool open=Gap(gline[i],(gx[i],gy[i]))>0;
			if(open==!!gopen[i])continue;
			gopen[i]=open;
			if(!open){sgate.push(i);sfrom.push(age);still.push(-1);}
			else for(int j=0;j<sgate.size();j++)if(sgate[j]==i&&still[j]<0)still[j]=age;
			if(SquadAILog.LogOn())Say(String.Format("door %s across the cloud at %d,%d (%.1f m from the can)",open?"opened":"shut",int(gx[i]),int(gy[i]),abs(GateU(i))/HDCONST_ONEMETRE));
		}
	}
	double GateU(int i){return ((gx[i],gy[i])-at.xy) dot wdir;}
	//the gas at u went past every gate nearer the can while that gate was open (gas already past a door when it shut stays)
	bool GatesLet(double u){
		if(both){ //out from the can to u0 while it burnt, waiting at each shut gate; then downwind to u
			double d=Gone(),u0=u-d,sg=u0<0?-1:1,sp=u0<0?spu:speed,at0=0,t=0,col=u0<0?r0*0.5:0; //col: the column at the can fills this much of the upwind side at once (Back)
			for(;;){
				int nx=-1;double nd=abs(u0); //the next gate on the way
				for(int i=0;i<gline.size();i++){double gd=GateU(i)*sg;if(gd>at0&&gd<nd){nd=gd;nx=i;}}
				if(sp>0&&nd>col)t+=nd/sp-(at0>col?at0/sp:0);
				at0=nd;
				if(nx<0)break;
				for(int j=0;j<sgate.size();j++){ //a gate's shut periods are in order of time
					if(sgate[j]!=nx||!ShutAt(j,t))continue;
					if(still[j]<0)return false;
					t=still[j];
				}
			}
			if(t>min(age,emit)+1)return false;
			if(d>0)for(int j=0;j<sgate.size();j++){
				double gu=GateU(sgate[j]);
				if(gu>u0&&gu<u&&ShutAt(j,age-(u-gu)/dspd))return false;
			}
			return true;
		}
		for(int j=0;j<sgate.size();j++){
			double gu=GateU(sgate[j]);
			if(gu>=u)continue;
			double tc=age-(u-gu)/speed; //when the gas now at u went past the gate
			if(ShutAt(j,tc))return false;
		}
		return true;
	}
	bool ShutAt(int j,double t){return t>=sfrom[j]&&(still[j]<0||t<still[j]);} //shut period j covers age t
	//a puff moving from u to nu: the first gate it would pass that is shut now (it waits there), else nu
	double GateStop(double u,double nu){
		for(int i=0;i<gline.size();i++){
			if(gopen[i])continue;
			double gu=GateU(i),near=HDCONST_ONEMETRE*0.25;
			if(nu<u){if(u>=gu+near&&nu<gu+near)nu=gu+near;continue;} //on its way upwind
			gu-=near;
			if(u<=gu&&nu>gu)nu=max(u,gu);
		}
		return nu;
	}
	//gas from the plume's middle line can get to p round the side (no wall or shut door between)
	bool Reaches(vector3 p){
		vector2 o=p.xy-at.xy;
		return Passes(at.xy+wdir*clamp(o dot wdir,-clearu,clear),p.xy);
	}
	static bool IsGlass(Line ln){ //HD's window glass: a wall to gas
		TextureID w=TexMan.CheckForTexture("HDWINDOW",TexMan.Type_Any);
		return ln.sidedef[0].GetTexture(Side.mid)==w||(ln.sidedef[1]&&ln.sidedef[1].GetTexture(Side.mid)==w);
	}
	//open space at x on a two-sided line (lowest ceiling minus highest floor), 0 for a wall: any gap lets gas through
	static double Gap(Line ln,vector2 x){
		if(!ln.backsector)return 0;
		return min(ln.frontsector.ceilingplane.ZAtPoint(x),ln.backsector.ceilingplane.ZAtPoint(x))
			-max(ln.frontsector.floorplane.ZAtPoint(x),ln.backsector.floorplane.ZAtPoint(x));
	}
	//where a->b crosses the line (0..1 along a->b), -1 = it doesn't
	static double LineHit(vector2 a,vector2 b,Line ln){
		vector2 d=b-a,e=ln.delta,w=ln.v1.p-a;
		double den=d.x*e.y-d.y*e.x;
		if(abs(den)<0.000001)return -1;
		double t=(w.x*e.y-w.y*e.x)/den,s=(w.x*d.y-w.y*d.x)/den;
		return t<0||t>1||s<0||s>1?-1.:t;
	}
	//gas/smoke gets from a to b on the map: no wall, shut door (no gap at all) or window glass in between
	static bool Passes(vector2 a,vector2 b){
		double l=(b-a).length();
		if(l<1)return true;
		let it=BlockLinesIterator.CreateFromPos(((a+b)*0.5,0),32768,l*0.5+8);
		while(it.Next()){
			let ln=it.curline;
			double t=LineHit(a,b,ln);
			if(t<0)continue;
			if(!ln.backsector||IsGlass(ln)||Gap(ln,a+(b-a)*t)<=0)return false;
		}
		return true;
	}
	//tear gas, every 5 tics: everyone whose eyes are in the plume breathes it (sqai_gasrate a second at the can, thinner downwind)
	void GasTick(){
		if(!sqai_gas||Back()>=Front())return;
		double b=both?Back():max(0.,Back()),f=Front(),u=(b+f)*0.5;
		vector3 mid=Spot(u,0,0.5);
		let it=BlockThingsIterator.CreateFromPos(mid.x,mid.y,at.z,2*hmax,(f-b)*0.5+max(r1,ru)+64,false);
		while(it.Next()){
			let a=it.thing;
			if(!SquadGas.Breathes(a))continue;
			vector3 e=SquadGas.Eye(a);
			bool uw;double wt;[uw,wt]=SquadSmoke.WaterTop(e);
			if(uw)continue; //head under water: holds its breath
			vector3 o=level.Vec3Diff(at,e);
			double ou=o.xy dot wdir;
			if(!Inside(ou,o.xy dot (wdir.y,-wdir.x),o.z))continue;
			if(!Reaches(e)){
				if(SquadAILog.LogOn()&&walled.find(a)==walled.size()){walled.push(a);Say(String.Format("a wall holds the gas back from %s at %d,%d,%d",a.player?"you":""..a.GetClassName(),int(e.x),int(e.y),int(e.z)));}
				continue;
			}
			let d=SquadGasDose(a.FindInventory("SquadGasDose"));
			if(!d){a.GiveInventory("SquadGasDose",1);d=SquadGasDose(a.FindInventory("SquadGasDose"));}
			if(!d)continue;
			d.dose=min(100,d.dose+sqai_gasrate*Thick(ou)*5/TICRATE);
			d.lastin=level.time;d.cloud=self;
		}
	}
	void AddPuff(bool core=false){
		let pf=SquadSmokePuff(Actor.Spawn("SquadSmokePuff",at));
		if(!pf)return;
		pf.cloud=self;live++;
		if(core){pf.core=random(TICRATE*8,TICRATE*14);cores++;}
		if(tint.a){pf.A_SetRenderStyle(0,STYLE_TranslucentStencil);pf.SetShade(tint);} //coloured smoke: the puff's shape filled with it
		pf.f=frandom(-0.75,0.75);pf.g=frandom(0.,0.75); //from the ground up, so legs are covered too
		pf.k=frandom(0.8,1.2);pf.sk=frandom(1.,1.4);
		if(!both)pf.u=frandom(-0.4,0.6)*r0;
		else if(core)pf.u=pf.seat=clamp(frandom(-1.,1.)*r0,-lu,len);
		else{ //its spot: evenly along the wall, four heights in turn, both sides of the middle line
			double part=1.-(sent+0.5)/puffs; //1 = an end of the wall, 0 = the can
			double share=lu/max(1.,len+lu);
			bool upw=int((sent+1)*share)>int(sent*share);
			pf.seat=part*(upw?-lu:len);
			int n=upw?int(sent*share):sent-int(sent*share); //counted on its own side
			static const double hts[]={0.05,0.55,0.3,0.75};
			pf.g=hts[n&3]+frandom(-0.05,0.05);
			double gr=n*0.618034;pf.f=(gr-floor(gr))*1.5-0.75;
			pf.u=clamp(pf.seat,-0.3*r0,0.3*r0)*frandom(0.,1.);
			pf.k=frandom(0.95,1.05);pf.sk=frandom(1.3,1.6);
			sent++;
		}
		pf.SetOrigin(Spot(pf.u,pf.f,pf.g),false);
		double s=Rad(pf.u)*pf.sk/128.;
		pf.scale=(s*randompick(-1,1),s);
	}
	bool Contains(vector3 p){ //p inside the plume (anywhere, thin parts too)
		vector3 o=level.Vec3Diff(at,p);
		return Inside(o.xy dot wdir,o.xy dot (wdir.y,-wdir.x),o.z);
	}
	bool Holds(vector3 p){return Contains(p)&&Reaches(p);} //p in the plume and no wall between it and the middle line
	bool Inside(double u,double sd,double z){
		if(wet<=0)return false; //too deep: nothing reached the surface
		if(u<Back()||u>Front())return false;
		double r=Rad(u),hh=Half(u);
		if(r<1||hh<1)return false;
		return sd*sd/(r*r)+(z-hh)*(z-hh)/(hh*hh)<=1&&GatesLet(u);
	}
	//map units of the line a..a+d inside the plume, weighted by how thick it is there; need>0 = stop counting once it reaches that
	double Through(vector3 a,vector3 d,double need=0){
		double total=d.length();
		if(total<1||Back()>=Front())return 0; //drifted past: only fading puffs left
		vector3 o=level.Vec3Diff(at,a);
		vector2 pp=(wdir.y,-wdir.x);
		double u0=o.xy dot wdir,s0=o.xy dot pp,z0=o.z;
		double du=d.xy dot wdir,ds=d.xy dot pp,dz=d.z;
		double rm=max(r0,max(r1,ru))+1;
		double t0=0,t1=1;
		[t0,t1]=Slab(u0,du,Back()-rm,Front()+rm,t0,t1);
		[t0,t1]=Slab(s0,ds,-rm,rm,t0,t1);
		[t0,t1]=Slab(z0,dz,-1,2*hmax+1,t0,t1);
		if(t1<=t0)return 0;
		double seg=(t1-t0)*total,step=HDCONST_ONEMETRE*0.5;
		int n=max(1,int(ceil(seg/step)));
		double sum=0;
		for(int i=0;i<n;i++){
			double t=t0+(t1-t0)*(i+0.5)/n,u=u0+du*t;
			if(Inside(u,s0+ds*t,z0+dz*t)){
				sum+=Thick(u)*(gas?0.5:1); //tear gas: 3 m of it hides what 1.5 m of smoke does
				if(need>0&&sum*seg/n>=need)break;
			}
		}
		return sum*seg/n;
	}
	static double,double Slab(double p,double dp,double lo,double hi,double t0,double t1){
		if(abs(dp)<0.0001){if(p<lo||p>hi)return 1.,0.;return t0,t1;}
		double a=(lo-p)/dp,b=(hi-p)/dp;
		if(a>b){double x=a;a=b;b=x;}
		return max(t0,a),min(t1,b);
	}
}

class SquadSmokePuff:Actor{
	SquadSmokeCloud cloud;
	double u,f,g,k,sk; //place on the plume (SquadSmokeCloud.Spot), own drift speed and size
	int age,fade;
	double seat; //its own spot along the wall (both): flies there and hangs there till the can is burnt out
	int core; //comes and goes round the can while it burns, this many tics; 0 = stays
	double roof; //lowest ceiling under the sprite, checked every 8 tics
	bool thblack; //drawn as the thermal view's black haze right now
	const THERMA=0.22;const THERMG=0.4; //how much of its thickness a puff keeps there (tear gas, thinner by itself: THERMG): the thickest wall still leaves a body bright enough to read
	void ThermLook(bool on,color tint){
		if(on==thblack)return;
		thblack=on;
		if(on||tint.a){A_SetRenderStyle(alpha,STYLE_TranslucentStencil);SetShade(on?color(255,0,0,0):tint);}
		else A_SetRenderStyle(alpha,STYLE_Translucent);
	}
	bool walled;double vis; //behind a wall from the plume's middle line (checked every 8 tics): fades out there
	double RoofAt(vector2 c,double hw){
		double r=level.PointInSector(c).ceilingplane.ZAtPoint(c);
		double low=cloud.at.z+HDCONST_ONEMETRE; //lower ceilings round it = shut doors/solid blocks: their walls hide the puff anyway
		for(int i=0;i<8;i++){
			vector2 q=c+Actor.AngleToVector(i*45,hw);
			double z=level.PointInSector(q).ceilingplane.ZAtPoint(q);
			if(z>low)r=min(r,z);
		}
		return r;
	}
	default{
		+nointeraction +noblockmap +forcexybillboard +notonautomap
		renderstyle "translucent";alpha 0;radius 1;height 1;
	}
	const STATNUM=Thinker.STAT_USER+7; //own thinker list (the laser's smoke glow walks it)
	override void BeginPlay(){
		ChangeStatNum(STATNUM);
		super.BeginPlay();
	}
	override void PostBeginPlay(){
		super.PostBeginPlay();
		frame=random(0,3)+(cloud&&!cloud.gas?4:0); //E-H = denser: nothing bright shows through smoke
	}
	override void Tick(){
		if(isfrozen())return;
		age++;
		if(cloud)ThermLook(cloud.therm,cloud.tint);
		if(!cloud){ //cloud gone: fade where it is
			alpha-=0.02;
			if(alpha<=0)Destroy();
			return;
		}
		bool burnt=cloud.age>cloud.emit;
		double nu=u+(!cloud.both?cloud.speed*k*cloud.Slow():burnt?cloud.dspd*k:clamp(seat-u,-cloud.spu*k,cloud.speed*k));
		u=cloud.GateStop(u,nu); //waits at a shut door
		if(cloud.both?fade>0||burnt&&(u>=cloud.Front()||u<cloud.Back()):u>=cloud.len)fade++; //both: the ends of the wall thin out
		if(core&&age>core&&!burnt&&!fade)fade++; //swapped for a fresh one
		if(fade>=70){Destroy();return;}
		double sw=cloud.both?1:0,ph=age*1.1+sk*3600; //hangs there, but never quite still
		vector3 p=cloud.Spot(u+sw*6*sin(ph),f+sw*0.1*cos(ph*0.7),max(0.,g+sw*0.05*sin(ph*0.8)));
		double s=cloud.Rad(u)*sk/128.;
		//keep the whole sprite under the lowest ceiling round it: above a sky ceiling the engine's invisible sky walls
		//slice the puff into upright strips that look like light shafts
		if(age==1||!(age&7)){roof=RoofAt(p.xy,s*64.);walled=!cloud.Reaches(p);if(cloud.gas&&!thblack)SetShade(SquadSmoke.GasTint(0.55*g+0.6*cloud.Far(u)+0.75*(k-1.)));}
		vis=walled?max(0.,vis-0.05):min(1.,vis+0.05);
		double room=roof-cloud.at.z;
		if(s*128.>room)s=max(0.1,room/128.);
		p.z=min(p.z,roof-s*64.);
		SetOrigin(p,true);
		scale=(scale.x<0?-s:s,s);
		double a=(cloud.gas?0.75:0.95)*min(1.,age/35.)*(1.-fade/70.)*(0.5+0.5*cloud.Thick(u))*vis;
		if(cloud.gas)a*=0.6; //tear gas: thinner
		if(thblack)a*=cloud.gas?THERMG:THERMA;
		alpha=a;
	}
	override void OnDestroy(){
		if(cloud){cloud.live--;if(core)cloud.cores--;}
		super.OnDestroy();
	}
	states{
	spawn:
		SQSM A -1;
		stop;
	}
}

//a kicked burning can's trail (SquadSmokeRoller.smokeleft): swells, rises a little, drifts downwind and fades in 3 s
//(the clouds before and after the kick are the cover; a trail this thin hides nobody); a tear gas trail gives a light dose (SquadGas.TrailDose)
//a can burning under water: bubbles wobble up and spread out as they rise (from 5 m deep they surface over about 1 m), then
//break the surface as brief white froth (looks only; Boom water hides every sprite under its surface when seen from above)
class SquadSmokeBubble:Actor{
	double top,climb,depth;vector2 drift;int age;bool therm;
	default{
		+nointeraction +noblockmap +forcexybillboard +notonautomap
		renderstyle "translucent";alpha 0.5;radius 1;height 1;
	}
	static void Rise(Actor can,double top){
		let b=SquadSmokeBubble(Actor.Spawn("SquadSmokeBubble",can.pos+(frandom(-2,2),frandom(-2,2),3)));
		if(!b)return;
		b.top=top;b.climb=frandom(1.,1.6);
		b.depth=max(1.,top-b.pos.z);
		b.drift=Actor.AngleToVector(frandom(0,360),sqrt(frandom(0,1))*max(3.,b.depth*0.1)); //where it surfaces, off the can
		double s=frandom(0.02,0.05); //5-15 cm
		b.scale=(s*randompick(-1,1),s);
		b.frame=random(0,3);
	}
	override void Tick(){
		if(isfrozen())return;
		age++;
		climb=min(climb+0.05,4.);
		vector3 p=pos+(drift*climb/depth+(frandom(-0.6,0.6),frandom(-0.6,0.6)),climb);
		if(p.z>=top){SquadSmokeFroth.Burst(p.xy,top,therm);Destroy();return;}
		if(age>TICRATE*10){Destroy();return;}
		if(age==1||!(age&7)){ //drawing only: not drawn in this PC's thermal view, like the smoke
			let mo=players[consoleplayer].mo;
			let amp=mo?PortableLiteAmp(mo.FindInventory("PortableLiteAmp")):null;
			therm=amp&&amp.squadthermon;
		}
		SetOrigin(p,true);
		alpha=0.5*min(1.,age/4.)*(therm?0.:1.);
	}
	states{
	spawn:
		SQSM A -1;
		stop;
	}
}

//a bubble breaking the surface: two specks of white froth that spread a little and vanish in about a quarter second,
//kept fully above the surface; no smoke (the water trapped it: what gets through is the can's cloud on the surface)
class SquadSmokeFroth:SquadSmokeBubble{
	double s0;
	static void Burst(vector2 at,double top,bool therm){
		for(int i=0;i<2;i++){
			double s=frandom(0.015,0.03); //4-8 cm
			let f=SquadSmokeFroth(Actor.Spawn("SquadSmokeFroth",(at+(frandom(-2,2),frandom(-2,2)),top+s*64+0.5)));
			if(!f)continue;
			f.top=top;f.s0=s;f.scale=(s*randompick(-1,1),s);f.frame=random(0,3);f.therm=therm;
			f.A_SetRenderStyle(0,STYLE_TranslucentStencil);f.SetShade(color(255,255,255,255));
		}
	}
	override void Tick(){
		if(isfrozen())return;
		age++;
		if(age>=9){Destroy();return;}
		double t=age/9.,s=s0*(1+0.6*t);
		scale=(scale.x<0?-s:s,s);
		SetOrigin((pos.xy,top+s*64+0.5),true); //bottom stays on the surface as it spreads
		alpha=0.7*(1-t*t)*(therm?0.:1.);
	}
}

class SquadSmokeTrail:SquadSmokePuff{
	vector3 home,dv;double s0,s1,amax;bool gas;color owntint;
	const LIFE=TICRATE*3;
	static void Puff(SquadSmokeRoller can){
		let pf=SquadSmokeTrail(Actor.Spawn("SquadSmokeTrail",can.pos+(0,0,4)));
		if(!pf)return;
		bool gas=can is "SquadGasRoller";
		color t=gas?SquadSmoke.GasTint(frandom(0.,0.6)):can.tint;
		pf.owntint=t;
		if(t.a){pf.A_SetRenderStyle(0,STYLE_TranslucentStencil);pf.SetShade(t);}
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		bool outside=can.ceilingpic==skyflatnum;
		pf.home=pf.pos;
		pf.dv=(Actor.AngleToVector(h?h.windang:0,(outside?1.2:0.3)*(sqai_smokeold?1.:0.25))+(frandom(-0.3,0.3),frandom(-0.3,0.3)),frandom(0.3,0.6));
		pf.s0=frandom(0.12,0.18);pf.s1=pf.s0*frandom(3.,4.); //about 0.5 m wide, 2 m when it fades
		pf.amax=gas?0.35:0.6;pf.gas=gas;
		pf.scale=(pf.s0*randompick(-1,1),pf.s0);
	}
	override void Tick(){
		if(isfrozen())return;
		age++;
		if(age>=LIFE){Destroy();return;}
		double t=age/double(LIFE),s=s0+(s1-s0)*sqrt(t);
		vector3 p=pos+dv*(1.-t);
		if(age==1||!(age&7)){ //walls stop its drift (it stays on the can's side); a low ceiling keeps it under (sky strips, see SquadSmokePuff)
			if(!SquadSmokeCloud.Passes(home.xy,p.xy+dv.xy*8))dv.xy=(0,0);
			roof=level.PointInSector(p.xy).ceilingplane.ZAtPoint(p.xy);
			let mo=players[consoleplayer].mo; //drawing only: a black haze in this PC's thermal view
			let amp=mo?PortableLiteAmp(mo.FindInventory("PortableLiteAmp")):null;
			ThermLook(amp&&amp.squadthermon,owntint);
		}
		p.z=max(floorz,min(p.z,roof-s*64.));
		SetOrigin(p,true);
		scale=(scale.x<0?-s:s,s);
		if(gas&&!(age%5))SquadGas.TrailDose(self,s*64.,1.-t);
		alpha=amax*min(1.,age/6.)*(1.-t)*(thblack?gas?THERMG:THERMA:1.);
	}
}

class SquadSmoke play{
	//tear gas colour: 0 = dusty amber (low, near the can), 1 = pale cream (high up, far downwind)
	static color GasTint(double t){
		t=clamp(t,0.,1.);
		return color(255,int(212+28*t),int(166+62*t),int(66+116*t));
	}
	//marines don't fear a smoke can: drop HD's Frighten threat on it (the thrower stays their target)
	static void Unscare(Actor can){
		if(!can)return;
		let it=BlockThingsIterator.Create(can,520);
		while(it.Next()){let m=HDMobBase(it.thing);if(m&&m.threat==can&&m.SquadTeammate())m.threat=null;}
	}
	static bool IsCan(Actor a){return a is "SquadSmokeGrenade"||a is "SquadSmokeRoller";}
	//a can in water: sinks at most about 1 m/s (falls slower, sinks if it floats) and rolls slower
	static void Sink(Actor a){
		if(a.pos.z<=a.floorz+1)return;
		if(a.waterlevel>=2){a.SetZ(max(a.floorz,a.pos.z-0.8));a.vel.xy*=0.94;return;} //swimmable water: the engine lets light things sink only slowly
		bool uw;double top;[uw,top]=WaterTop(a.pos);
		if(!uw)return;
		a.vel.z=clamp(a.vel.z-0.1,-1.,a.vel.z<-1.?-1.:a.vel.z);
		a.vel.xy*=0.94;
	}
	const COVERED=4; //water this deep over a can's spot (map units, about 10 cm) covers it: it burns under water
	static bool IsWaterFlat(TextureID t){ //Doom marks no flat as liquid: go by the name
		string n=TexMan.GetName(t).MakeUpper();
		return n.Left(6)=="FWATER"||n.Left(6)=="NUKAGE"||n.Left(5)=="SLIME"||n.Left(5)=="BLOOD";
	}
	//deep water over p: Boom deep water (looks like water, the engine lets you breathe), ZDoom swimmable heights, swimmable 3D floors
	static bool,double WaterTop(vector3 p){
		sector s=level.PointInSector(p.xy);
		bool uw=false;double top=p.z;
		let hs=s.heightsec;
		if(hs&&!(hs.MoreFlags&Sector.SECMF_IGNOREHEIGHTSEC)){
			double z=hs.floorplane.ZAtPoint(p.xy);
			let td=hs.GetFloorTerrain(Sector.floor),ts=s.GetFloorTerrain(Sector.floor);
			//the surface seen from above is the sector's own floor flat, the bottom seen under water the control sector's: either one
			if(z>p.z&&((hs.MoreFlags&Sector.SECMF_UNDERWATERMASK)||IsWaterFlat(s.GetTexture(Sector.floor))||IsWaterFlat(hs.GetTexture(Sector.floor))||td&&td.IsLiquid||ts&&ts.IsLiquid)){uw=true;top=z;}
		}
		for(int i=0;i<s.Get3DFloorCount();i++){
			let f=s.Get3DFloor(i);
			if(!(f.flags&F3DFloor.FF_EXISTS)||!(f.flags&F3DFloor.FF_SWIMMABLE))continue;
			double t=f.top.ZAtPoint(p.xy),b=f.bottom.ZAtPoint(p.xy);
			if(p.z>=b-1&&p.z<t&&t>top){uw=true;top=t;}
		}
		return uw,top;
	}
	//true = target hidden from looker by smoke: 1.5 m or more of the line from its eyes inside clouds (thinner smoke counts less)
	//scoped: a sniper aiming, its own smoke doesn't count (sniper.zs)
	static bool Hides(Actor looker,Actor target,bool log=true,bool scoped=false){
		if(!looker||!target)return false;
		if(SquadGas.SightCut(looker,target,log))return true; //gassed eyes see less far (teargas.zs)
		if(SquadDarkHandler.Hides(looker,target,log))return true; //you stand in the dark (darkness.zs)
		if(!sqai_smoke&&!sqai_gas)return false;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(!h||!h.clouds.size())return false;
		vector3 a=looker.player?(looker.pos.xy,looker.player.viewz):looker.pos+(0,0,looker.height*0.8);
		bool full=log&&SquadAILog.LogOn(); //the log line prints the full amount
		if(!scoped){let hm=HDMobBase(looker);scoped=hm&&hm.squadthru;} //an engineer aiming through his own
		double inside=Through(h,a,target.pos+(0,0,target.height*0.5),full?0:1.5*HDCONST_ONEMETRE,scoped?looker:null);
		bool hid=inside>=1.5*HDCONST_ONEMETRE;
		if(log&&hid&&SquadAILog.LogOn())h.LogHidden(looker,target,inside);
		return hid;
	}
	//HD's noticing/target picking (build.py SMOKE_LOOK): smoke clouds + gassed eyes, no darkness (its own hook), no log line
	static bool Screens(Actor looker,Actor target){
		if(!looker||!target)return false;
		if(SquadGas.SightCut(looker,target,false))return true;
		if(!sqai_smoke&&!sqai_gas)return false;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(!h||!h.clouds.size())return false;
		vector3 a=looker.player?(looker.pos.xy,looker.player.viewz):looker.pos+(0,0,looker.height*0.8);
		return Through(h,a,target.pos+(0,0,target.height*0.5),1.5*HDCONST_ONEMETRE)>=1.5*HDCONST_ONEMETRE;
	}
	//our own "does it see me" checks (quickreact.zs/marinecover.zs/marinesmoke.zs): same rule, no log line
	static bool Blocks(Actor looker,Actor target,bool scoped=false){return Hides(looker,target,false,scoped);}
	static bool BlocksPt(vector3 a,vector3 b){
		if(!sqai_smoke&&!sqai_gas)return false;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(!h||!h.clouds.size())return false;
		return Through(h,a,b,1.5*HDCONST_ONEMETRE)>=1.5*HDCONST_ONEMETRE;
	}
	//p is within r of a smoke can whose cloud lies between a and b
	static bool CanNear(vector3 p,double r,vector3 a,vector3 b){
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));if(!h)return false;
		vector3 d=level.Vec3Diff(a,b);
		for(int i=0;i<h.clouds.size();i++){let c=h.clouds[i];if(c&&!c.gas&&level.Vec2Diff(p.xy,c.at.xy).length()<=r&&c.Through(a,d,16)>0)return true;}
		return false;
	}
	static bool GasOnLine(vector3 a,vector3 b){ //any tear gas between the two
		if(!sqai_gas)return false;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));if(!h)return false;
		vector3 d=level.Vec3Diff(a,b);
		for(int i=0;i<h.clouds.size();i++){let c=h.clouds[i];if(c&&c.gas&&c.Through(a,d,16)>=16)return true;}
		return false;
	}
	static double Through(SquadSmokeHandler h,vector3 a,vector3 b,double need=0,Actor own=null){ //need>0 = stop once that much is found; own = leaves out this sniper's clouds
		vector3 d=level.Vec3Diff(a,b);
		double inside=0;
		for(int i=0;i<h.clouds.size();i++){
			let c=h.clouds[i];
			if(c&&(c.gas?!sqai_gas:!sqai_smoke))continue;
			if(own&&c&&c.sniper==own)continue;
			if(c)inside+=c.Through(a,d,need>0?need-inside:0);
			if(need>0&&inside>=need)break;
		}
		return inside;
	}
	static bool Any(){ //any smoke cloud on the map (tear gas isn't cover): every smoke check skips at once without one
		if(!sqai_smoke)return false;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(h)for(int i=0;i<h.clouds.size();i++)if(h.clouds[i]&&!h.clouds[i].gas)return true;
		return false;
	}
	static bool InCloud(vector3 p){
		if(!sqai_smoke)return false;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(!h)return false;
		for(int i=0;i<h.clouds.size();i++)if(h.clouds[i]&&!h.clouds[i].gas&&h.clouds[i].Holds(p))return true;
		return false;
	}
	//A side-effect-free look at the same plume a smoke can at at will make, age seconds after it pops. Used to place a
	//screen before throwing it; the real cloud (doors, water, the actual landing) is still checked when it exists.
	static bool ForecastBlocks(vector3 a,vector3 b,vector3 at,double age){
		if(!sqai_smoke||age<=0)return false;
		double m=HDCONST_ONEMETRE;
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));if(!h)return false;
		sector sec=level.PointInSector(at.xy);
		bool outside=TexMan.GetName(sec.GetTexture(Sector.ceiling)).MakeUpper()=="F_SKY1";
		double len=max(4.,sqai_smokesize)*m,wide=1;
		if(!outside){len*=0.4;wide=1.6;}
		bool both=!sqai_smokeold;
		double lu=both?len*SquadSmokeCloud.UpShare(outside):0,dspd=len*.5/SquadSmokeCloud.CLEAR2;len-=lu; //both ways, see SquadSmokeCloud
		double r0=2*m*wide,r1=(2*m+len*.08)*wide,ru=(2*m+lu*.08)*wide,hmax=2.5*m,speed=len/double(SquadSmokeCloud.DRIFT);
		int ag=int(age*TICRATE),emit=int(max(1.,sqai_smokesecs)*TICRATE);
		double front=min(len,speed*ag),back=ag>emit?speed*(ag-emit):-r0*.5;
		if(both){
			double gone=dspd*max(0,ag-emit);
			front=min(len-gone,speed*min(ag,emit)+gone);
			back=gone-max(r0*.5,min(lu,lu*min(ag,emit)/SquadSmokeCloud.DRIFT));
		}
		if(front<=back)return false;
		vector2 wdir=Actor.AngleToVector(h.windang),side=(wdir.y,-wdir.x);
		double grow=min(1.,.3+.7*ag/double(SquadSmokeCloud.GROW));
		vector3 d=level.Vec3Diff(a,b);double total=d.length();if(total<1)return false;
		double step=.5*m;int n=max(1,int(ceil(total/step))),inside=0;
		for(int i=0;i<n;i++){
			vector3 p=a+d*((i+.5)/n);
			if(!SquadSmokeCloud.Passes(at.xy,p.xy))continue;
			vector3 o=level.Vec3Diff(at,p);
			double u=o.xy dot wdir,sd=o.xy dot side,z=o.z;
			if(u<back||u>front)continue;
			double fr=u<0?(both?min(1.,-u/lu):0.):min(1.,u/len);
			double r=r0+((u<0&&both?ru:r1)-r0)*fr;if(abs(u)<r0)r*=grow;
			double hh=min(hmax,r*.8);if(r<1||hh<1)continue;
			if(sd*sd/(r*r)+(z-hh)*(z-hh)/(hh*hh)<=1){
				inside+=step*(1.-.5*fr);
				if(inside>=1.5*m)return true;
			}
		}
		return inside>=1.5*m;
	}
	//you wounded (marines walk through smoke after you, sqai_smokehunt): an open bleeding wound or under half health
	static bool Wounded(Actor p){return p&&p.health>0&&(HDBleedingWound.findbiggest(p)||p.health<p.SpawnHealth()/2);}
}

class SquadSmokeHandler:EventHandler{
	override void WorldThingDamaged(WorldEvent e){ //engineers: hurt by a player, or a HERP of theirs destroyed by one (engineer.zs)
		let t=e.Thing,src=e.DamageSource;
		if(!t||!src||!src.player||e.Damage<1)return;
		let b=HERPBot(t);
		if(b){
			let g=b.squadengiof;
			if(b.health>0||!g)return;
			b.squadengiof=null;
			if(g.eng&&g.eng.health>0)g.eng.SquadEngiLost(src,b.pos);
			return;
		}
		let m=HDMobBase(t);
		if(!m||m.health<1||e.DamageType=="bleedout"||e.DamageType=="invisiblebleedout"||e.DamageType=="hot")return; //bleeding and burning are no new shots
		let inf=e.Inflictor;
		m.SquadEngiHit(src,inf&&inf!=src&&inf.bmissile?level.time-inf.getage():level.time);
	}
	array<SquadSmokeCloud> clouds;
	double windang; //this map's wind blows toward this angle (every cloud on the map drifts the same way)
	override void WorldLoaded(WorldEvent e){
		if(!e.IsSaveGame)windang=frandom(0,360);
	}
	array<double> rushx,rushy;array<int> rusht; //smoke thrown before a rush: spot rushed + when (one smoke per rushed spot for 10 s, marinesmoke.zs)
	bool RushSmoked(vector3 p){
		for(int i=rusht.size()-1;i>=0;i--){
			if(level.time-rusht[i]>TICRATE*10){rushx.delete(i);rushy.delete(i);rusht.delete(i);continue;}
			if(level.Vec2Diff((rushx[i],rushy[i]),p.xy).length()<8*HDCONST_ONEMETRE)return true;
		}
		return false;
	}
	void RushMark(vector3 p){rushx.push(p.x);rushy.push(p.y);rusht.push(level.time);}
	array<Actor> hidlook; //AI log: who smoke last hid its target from, and when (one line per looker per 3 s)
	array<int> hidat;
	void LogHidden(Actor l,Actor t,double inside){
		int i=hidlook.find(l);
		if(i<hidlook.size()){
			if(level.maptime-hidat[i]<TICRATE*3)return;
			hidat[i]=level.maptime;
		}else{hidlook.push(l);hidat.push(level.maptime);}
		SquadAILog.Mob(l,String.Format("smoke hides %s from it (%.1f m of smoke on its line)",t.player?"you":SquadAILog.Name(t),inside/HDCONST_ONEMETRE));
	}
	array<Actor> frags; //frags spawned this tic, looked at next tic (drop velocity and flags set by then)
	array<int> fragtic;
	override void WorldThingSpawned(WorldEvent e){
		let t=e.thing;
		if(!t||!sqai_smoke&&!sqai_gas)return;
		name cls=t.GetClassName();
		if(cls!='HDFragGrenadeAmmo'&&cls!='FragP'&&cls!='HDFragGrenadePickup')return; //the last = HD's box of six: itself one frag, spawns five FragP
		frags.push(t);fragtic.push(level.maptime);
	}
	override void WorldTick(){
		for(int i=0;i<frags.size();i++)Swap(frags[i],fragtic[i]);
		frags.clear();fragtic.clear();
		if(level.maptime==6&&sqai_smoke&&sqai_smokegroup>0)SmokeGroups(); //after top-up (tic 2) and the sniper guarantee (tic 5)
		if(!(level.maptime%35)){
			for(int i=clouds.size()-1;i>=0;i--)if(!clouds[i])clouds.delete(i);
			for(int i=hidlook.size()-1;i>=0;i--)if(!hidlook[i]||level.maptime-hidat[i]>TICRATE*10){hidlook.delete(i);hidat.delete(i);}
		}
	}
	//map start: marines in a group (each within sqai_smokegroupr of another one, same side) of sqai_smokegroup or more
	//always have a smoke grenade among them: none rolled one = a grenade carrier swaps its frags for one, SMG marines first
	void SmokeGroups(){
		array<HDHumanoid> ms;array<int> grp;
		let it=ThinkerIterator.Create("HDHumanoid");HDHumanoid m;
		while(m=HDHumanoid(it.Next()))if(m.SquadTeammate()){ms.push(m);grp.push(-1);}
		double r=sqai_smokegroupr*HDCONST_ONEMETRE;
		for(int i=0;i<ms.size();i++){
			if(grp[i]>=0)continue;
			array<int> q;q.push(i);grp[i]=i;
			for(int k=0;k<q.size();k++){let a=ms[q[k]];for(int j=0;j<ms.size();j++)if(grp[j]<0&&ms[j].bfriendly==a.bfriendly&&a.Distance3D(ms[j])<=r){grp[j]=i;q.push(j);}}
			if(q.size()<sqai_smokegroup)continue;
			array<HDHumanoid> smg,any;bool has=false;
			for(int k=0;k<q.size();k++){
				let a=ms[q[k]];
				if(a.SquadHas("SquadSmokeGrenadeAmmo")>0){has=true;break;}
				if(!a.squadnadecarrier||a is "VulcanetteMarine")continue; //Vulcanette marines carry no smoke
				any.push(a);if(a is "SMGMarine")smg.push(a);
			}
			if(has||!any.size())continue;
			let c=smg.size()?smg[random(0,smg.size()-1)]:any[random(0,any.size()-1)];
			c.SquadCarrySmoke();
			SquadAILog.Mob(c,String.Format("carries its group's smoke grenade (%d marines)",q.size()));
		}
	}
	//map-start frags only: anything dropped later (monsters, players) stays what it was
	void Swap(Actor t,int born){
		if(!t||born>1)return;
		let inv=Inventory(t);
		if(inv&&inv.owner)return;
		//one roll for both, so each setting is its real share of the map's frags (over 10 together: smoke first)
		double sm=sqai_smoke?sqai_smokefind:0,gs=sqai_gas?sqai_gasfind:0,r=frandom(0,10);
		name to=r<sm?'SquadSmokeGrenadeAmmo':r<sm+gs?'SquadGasGrenadeAmmo':'';
		if(to=='')return;
		let s=Actor.Spawn(to,t.pos,ALLOW_REPLACE);
		if(!s)return;
		s.angle=t.angle;s.vel=t.vel;s.bdropped=t.bdropped;
		t.Destroy();
	}
}

extend class HDHumanoid{
	bool squadnadecarrier; //passed the grenade carry roll (SquadStockFrags)
	bool squadsmokecarrier; //started with a smoke grenade: sniper smoke drop rows (build.py SquadDropPicked)
	bool squadgascarrier; //started with a tear gas grenade: carry flag (build.py SquadDropPicked drops by what is left)
	void SquadCarrySmoke(){ //frags (or its tear gas) out, one smoke grenade in
		class<HDAmmo> fr="HDFragGrenadeAmmo",gs="SquadGasGrenadeAmmo";
		for(int i=squadpc.size()-1;i>=0;i--)if(squadpc[i]==fr||squadpc[i]==gs)SquadUnpocket(i);
		squadgascarrier=false;
		SquadPocket("SquadSmokeGrenadeAmmo",1,true);squadsmokecarrier=true;
	}
}
