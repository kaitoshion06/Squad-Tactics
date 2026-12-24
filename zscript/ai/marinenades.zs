// Squad Tactics marine grenades: frag kamikaze, camping grenades, lobs, throwing the player's frags back (mixed in by SquadQuickReact)
extend class HDMobBase{virtual void SquadNadeHurt(){} virtual void SquadNadeKickTick(){}} //hurt (not bleeding), from SquadRushHandler.WorldThingDamaged; per-tic kick-state check
mixin class SquadNades{
	//grenade kamikaze: holding a frag, under 25% health, the player within 12 m and in sight = 15% roll every 4 s.
	//A win: 0.6 s still in the throw pose (pocket rustle), then pin + spoon + Thunder's kamikaze cry (SquadKamiFrag)
	//and a run at them (SquadDerpRunAt); no shooting till it goes off. true = winding up (hold still)
	SquadKamiFrag squadkami;
	int squadkamiroll; //next roll not before then
	bool SquadFragKami(){
		if(squadkami){
			if(!squadkami.pinned){
				if(squadkami.arm>0){
					frame=4;
					if(target)A_Face(target,20,0);
					return true;
				}
				if(SquadTakeRounds("HDFragGrenadeAmmo",1)<1){squadkami.Destroy();return false;}
				squadkami.pinned=true;
				A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
				A_StartSound("weapons/fragpinout",CHAN_WEAPON,CHANF_OVERLAP,attenuation:0.5);
				A_StartSound("squad/kamikaze",CHAN_VOICE); //same cry as the Thunder Buster kamikaze
			}
			if(!squadderpgo&&SquadFoe(target)&&target.health>0){squadderpgo=target;squadderpgotil=level.time+140;} //keep running at the player (a 2 m stop or another plan clears it)
			return false;
		}
		if(
			SquadZed()||health<1||health>=spawnhealth()*sqai_kamihealth/10||level.time<squadkamiroll
			||!SquadFoe(target)||target.health<1||distance3d(target)>sqai_kamirange*HDCONST_ONEMETRE
			||SquadHas("HDFragGrenadeAmmo")<1||!SquadSees(target)
		)return false;
		squadkamiroll=level.time+int(sqai_kamiroll*TICRATE);
		if(!SquadAI.Roll(SquadLatComp.Kamichance(target)*(bfriendly?1:SquadAdapt.BoomUse())))return false;
		squadkami=new("SquadKamiFrag");
		squadkami.mob=self;squadkami.arm=21;
		A_StartSound("weapons/pocket",CHAN_WEAPON);
		SquadDropPlans(DRP_ALL,"kamikaze");
		frame=4;
		return true;
	}
	//camping grenades: sqai_campfragchance in 10 marines (never Chainsaw/BFG) carry grenades. One roll picks what: a smoke
	//grenade (sqai_smokecarry, SMG sqai_smokecarrysmg; never VulcanetteMarine: no smoke for them), else a tear gas grenade
	//(sqai_gascarry, Shotgun sqai_gascarrysg, SMG sqai_gascarrysmg; Adaptive Tactics camping: up to x sqai_adcampgas,
	//taken from the frag share), else frags. Smoke + gas past 10 = gas gets what is left
	void SquadStockFrags(){
		if(!SquadAI.Roll(sqai_campfragchance))return;
		squadnadecarrier=true; //smoke group rule picks from these (smoke.zs SmokeGroups)
		bool smg=self is "SMGMarine";
		double sm=sqai_smoke&&!(self is "VulcanetteMarine")?(smg?sqai_smokecarrysmg:sqai_smokecarry):0;
		double gs=sqai_gas&&sqai_gasmarines?(self is "ShotgunMarine"?sqai_gascarrysg:smg?sqai_gascarrysmg:sqai_gascarry)*(bfriendly?1:SquadAdapt.X(SquadAdapt.SA_CAMP,sqai_adcampgas1,sqai_adcampgas2,sqai_adcampgas)):0;
		sm=clamp(sm,0,10);gs=clamp(gs,0,10-sm);
		double r=frandom(0,10);
		if(r<sm){SquadPocket("SquadSmokeGrenadeAmmo",1,true);squadsmokecarrier=true;return;}
		if(r<sm+gs){SquadPocket("SquadGasGrenadeAmmo",1,true);squadgascarrier=true;return;}
		SquadPocket("HDFragGrenadeAmmo",SquadAI.Rnd(sqai_campfrags0,sqai_campfrags1)+(bfriendly?0:SquadAdapt.BoomFrags()),true); //Adaptive Tactics: explosives = extra frags
	}
	vector3 squadcampspot; //where the player settled
	int squadcampsince; //level.time they settled there, 0 = not tracked yet
	int squadnadeat; //throw due (level.time), 0 = not winding up
	int squadnaderoll; //next roll (level.time)
	vector3 squadnadespot;
	double squadnadeang; //arc angle picked for it (SquadArcClear)
	vector3 squadnadebank; //its bank throw wall point, (0,0,0) = straight at the spot
	int squadnadeknew; //level.time it first knew the player was at the current camp spot, 0 = not yet
	double squadnadef; //where in the shortest-longest wait range this camp spot falls (0-1), rolled per camp spot
	//tics from squadnadeknew before rolling: sqai_campknow0-1 s, shaken/broken their own range (sqai_mrcampt*/mrcamptx*)
	int SquadCampWait(){
		int b=SquadMood();
		double lo=SquadMoraleHandler.MoodV(b,SquadLatComp.Campknow0(target),"sqai_mrcampt"),hi=SquadMoraleHandler.MoodV(b,SquadLatComp.Campknow1(target),"sqai_mrcamptx");
		return int((min(lo,hi)+abs(hi-lo)*squadnadef)*TICRATE);
	}
	//flushing out: the player stays within 6 m (moving inside it counts) and the marine has known they are there for 4-8 s (saw them, or heard them:
	//its last known spot within 6 m of them; no line of sight needed after) = every 3 s a 1 in 3 roll to lob a frag there
//(a spot they step out of keeps its timers while they stay within sqai_campouter m, then sqai_camplinger s: SquadCampTrack)
	//if 8-30 m away and the arc is clear; wind-up like HD's frag zombie (shout, pocket sound, 30 tics)
	//camping spot + when it learned of it (shared by camping frags and firing positions); once a tic is enough, both may call it
	int squadcamptic;
	vector3 squadcampold;int squadcampoldsince,squadcampoldknew,squadcampleft;double squadcampoldf; //the spot they last left (level.time left, 0 = none) and its timers
	void SquadCampTrack(){
		if(!target||squadcamptic==level.time)return;
		squadcamptic=level.time;
		double m=HDCONST_ONEMETRE;
		double r=sqai_camprad*m;
		if(squadcampleft&&level.Vec3Diff(squadcampold,target.pos).length()<=max(r,sqai_campouter*m))squadcampleft=level.time; //the countdown starts once they are past the outer circle round the spot they left
		if(!squadcampsince||level.Vec3Diff(squadcampspot,target.pos).length()>r){
			//left the spot: back inside the one they left within sqai_camplinger s of leaving its outer circle = that spot and its timers again, else the old one is kept as the left one
			bool back=squadcampleft&&level.time-squadcampleft<=sqai_camplinger*TICRATE&&level.Vec3Diff(squadcampold,target.pos).length()<=r;
			vector3 os=squadcampspot;int osince=squadcampsince,oknew=squadnadeknew;double of=squadnadef;
			if(back){squadcampspot=squadcampold;squadcampsince=squadcampoldsince;squadnadeknew=squadcampoldknew;squadnadef=squadcampoldf;}
			else{squadcampspot=target.pos;squadcampsince=level.time;squadnadeknew=0;}
			if(osince){squadcampold=os;squadcampoldsince=osince;squadcampoldknew=oknew;squadcampoldf=of;squadcampleft=level.time;}else squadcampleft=0;
		}
		if(!squadnadeknew&&(SquadSees(target)||level.Vec3Diff(lasttargetpos,target.pos).length()<=sqai_camprad*m)){squadnadeknew=level.time;squadnadef=frandom(0,1);}
	}
	bool SquadCampNade(){
		if(!squadnadeat&&SquadSkips(SKP_CAMPNADE))return false;
		bool fr=SquadHas("HDFragGrenadeAmmo")>0,gs=SquadGasOK();
		if(SquadZed()||!SquadFoe(target)||target.health<1||!(squadnadeat?(squadnadegas?gs:fr):fr||gs)){squadnadeat=0;SquadShowFrag(false);return false;}
		double m=HDCONST_ONEMETRE;
		SquadCampTrack();
		bool seen=SquadSees(target);
		if(squadnadeat){
			if(level.time>squadnadeat+10){squadnadeat=0;squadnadecut=level.time;SquadShowFrag(false);return false;} //chase stopped running (pain, death, a state change): frag back in the pocket (hurt = SquadNadeHurt drops it)
			if(level.time<squadnadeat){
				frame=4;
				vector3 fc=squadnadebank!=(0,0,0)?squadnadebank:squadnadespot;
				angle+=clamp(deltaangle(angle,VectorAngle(fc.x-pos.x,fc.y-pos.y)),-20,20);
				return true;
			}
			squadnadeat=0;
			SquadShowFrag(false);
			if(squadnadegas){ //things changed during the wind-up (a teammate walked in, someone else's gas landed): keeps the can, rolls again in 3 s
				string why=SquadGasSkip(squadnadespot);
				if(why=="")SquadThrowGas(squadnadespot,squadnadeang,squadnadebank);else SquadAILog.Mob(self,"keeps its tear gas: "..why);
			}else if(SquadGasOn(squadnadespot))SquadAILog.Mob(self,"keeps its frag: tear gas on your spot"); //gas landed during the wind-up: let it work
			else if(!SquadBlastTeam(squadnadespot,sqai_teamfrag*m))SquadThrowFrag(squadnadespot,false,squadnadeang,1,squadnadebank); //teammate walked near the spot: keep the frag, rolls again in 3 s
			return false;
		}
		if(fr&&SquadBlurNade())return true;
		if(!squadnadeknew||level.time-squadnadeknew<SquadCampWait()||level.time<squadnaderoll)return false;
		squadnaderoll=level.time+int(SquadLatComp.Camproll(target)*TICRATE);
		vector3 spot=seen?target.pos:level.Vec3Diff(lasttargetpos,target.pos).length()<=sqai_camprad*m?lasttargetpos:squadcampspot; //freshest spot it knows
		double d=level.Vec2Diff(pos.xy,spot.xy).length();
		double ch=SquadMoodV(SquadLatComp.Campchance(target),"sqai_mrcamp")*(bfriendly?1:SquadAdapt.X(SquadAdapt.SA_CAMP,sqai_adcampnade1,sqai_adcampnade2,sqai_adcampnade)); //Adaptive Tactics camping: throws more often
		if(!fr){ //tear gas carrier: its can on the same roll
			if(d<sqai_gasmin*m||d>sqai_gasmax*m||!SquadAI.Roll(ch))return false;
			string why=SquadGasSkip(spot);
			if(why==""&&!SquadArcClear(spot,true))why="no clear arc";
			if(why!=""){SquadAILog.Mob(self,"no tear gas at your camping spot: "..why);return false;}
			SquadAILog.Mob(self,String.Format("tear gas at your camping spot %d,%d,%d (%.1f m)%s",int(spot.x),int(spot.y),int(spot.z),d/m,squadbankfor==spot?", bank throw":""));
			return SquadNadeWind(spot,true);
		}
		if(SquadGasOn(spot))return false; //tear gas on your spot already: frags wait for it to work
		if(d<sqai_campmin*m||d>sqai_campmax*m||!SquadAI.Roll(ch*(bfriendly?1:SquadAdapt.BoomUse()))||SquadBlastTeam(spot,sqai_teamfrag*m)||!SquadArcClear(spot,true))return false; //frag kills within 6-8 m
		return SquadNadeWind(spot);
	}
	//tear gas (marines with a gas can, SquadStockFrags): thrown at you camping (same rolls as the camping frag, sqai_gasmin-gasmax m)
	//and in through a door it opens on you (door gas, marinebust.zs). Never with a teammate within 15 m of the spot or in the strip the
	//wind carries the gas along, gas already on your spot (or a can on its way), or itself in gas
	bool squadnadegas; //the wind-up under way throws its tear gas can, not a frag
	int squadgasthrew; //level.time a gas can left its hand (AI log)
	bool SquadGasOK(){return sqai_gas&&sqai_gasmarines&&SquadHas("SquadGasGrenadeAmmo")>0;}
	bool SquadGasOn(vector3 spot){
		if(!sqai_gas)return false;
		if(SquadGas.CloudAt((spot.xy,spot.z+HDCONST_ONEMETRE)))return true;
		let h=SquadGasHandler.Get();
		return h&&h.Pending(spot.xy,6*HDCONST_ONEMETRE);
	}
	//door: the door it gasses through shuts right after the throw, so nobody on its own side of that door counts
	string SquadGasSkip(vector3 spot,Line door=null){
		if(SquadGasOn(spot))return "tear gas already on your spot";
		if(SquadGas.CloudAt(SquadGas.Eye(self)))return "it is in gas itself";
		double m=HDCONST_ONEMETRE,len=max(4.,sqai_gassize)*m*1.3;
		let sh=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		vector2 wd=AngleToVector(sh?sh.windang:0),wp=(wd.y,-wd.x);
		double wup=sqai_smokeold?3*m:max(3*m,len*SquadSmokeCloud.UPWIND);if(!sqai_smokeold)len*=1.-SquadSmokeCloud.UPWIND; //the gas spreads both ways
		let it=BlockThingsIterator.CreateFromPos(spot.x,spot.y,spot.z,0,max(15*m,max(len,wup)+5*m),false);
		while(it.Next()){
			let a=it.thing;
			if(a==target||a.health<1||!(a==self||a.bismonster&&a.bshootable&&a.bfriendly==bfriendly||bfriendly&&a.player)||!SquadGas.Breathes(a))continue;
			if(door&&level.PointOnLineSide(a.pos.xy,door)!=level.PointOnLineSide(spot.xy,door))continue;
			vector2 o=level.Vec2Diff(spot.xy,a.pos.xy);
			if(a!=self&&o.length()<15*m)return "a teammate is within 15 m of the spot";
			double u=o dot wd,s=abs(o dot wp);
			if(u>-wup&&u<len&&s<4*m+abs(u)*0.15)return a==self?"the wind would carry it onto itself":"the wind would carry it onto a teammate";
		}
		return "";
	}
	Actor SquadThrowGas(vector3 spot,double th,vector3 bank){
		vector3 aimed=spot;
		if(bank!=(0,0,0))spot=bank;
		vector3 at=spot;
		spot.xy+=(frandom(-1,1),frandom(-1,1))*HDCONST_ONEMETRE*(bank!=(0,0,0)?0.25:0.5); //not a perfect throw
		vector3 lv=SquadLobAt(spot,th);
		if(lv==(0,0,0)){spot=at;lv=SquadLobAt(spot,th);}
		if(lv==(0,0,0))lv=SquadLob(spot);
		if(lv==(0,0,0)||SquadTakeRounds("SquadGasGrenadeAmmo",1)<1)return null;
		angle=VectorAngle(lv.x,lv.y);
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		A_StartSound("weapons/fragpinout",CHAN_WEAPON,CHANF_OVERLAP,attenuation:0.5);
		let gg=spawn("SquadGasGrenade",pos+(0,0,height-6),ALLOW_REPLACE);
		if(!gg)return null;
		gg.target=self;gg.angle=angle;gg.vel=lv; //pops 2 s after the throw (SquadSmokeGrenade)
		squadgasthrew=level.time;
		let h=SquadGasHandler.Get();if(h)h.Mark(aimed.xy);
		SquadAILog.Mob(self,String.Format("throws tear gas%s, lands %d,%d,%d",bank!=(0,0,0)?" (bank throw)":"",int(aimed.x),int(aimed.y),int(aimed.z)));
		return gg;
	}
	//door gas (marinebust.zs): the can through a door it just opened
	override bool SquadGasDoorHas(){return !SquadZed()&&SquadGasOK();}
	override string SquadGasDoorSkip(vector3 spot,Line door){return SquadGasSkip(spot,door);}
	override bool SquadGasDoorArc(vector3 spot){ //tight-gap arc through the doorway, else the usual arc (the door is open), or a bank throw; kept for the release
		if(!SquadDoorArc(spot)&&!SquadArcClear(spot,true))return false;
		squadbwspot=spot;squadbwpos=pos.xy;squadbwang=squadlobang;squadbwbank=squadbankfor==spot?squadbankaim:(0,0,0);
		return true;
	}
	override void SquadGasDoorShow(bool on){
		SquadShowFrag(on,on?TICRATE*6:0,true);
		if(on){A_Vocalize(seesound);A_StartSound("weapons/pocket",CHAN_WEAPON);}
	}
	override Actor SquadGasDoorThrow(vector3 spot){ //rechecked: it may have moved; still where it picked the arc = that arc
		SquadShowFrag(false);
		if(!SquadDoorArc(spot)&&!SquadArcClear(spot,true)){
			if(spot!=squadbwspot||level.Vec2Diff(pos.xy,squadbwpos).length()>8)return null;
			squadlobang=squadbwang;squadbankfor=squadbwbank!=(0,0,0)?spot:(0,0,0);squadbankaim=squadbwbank;
		}
		return SquadThrowGas(spot,squadlobang,squadbankfor==spot?squadbankaim:(0,0,0));
	}
	override void SquadGasDoorDrop(){SquadGasDropFeet();}
	//blurred target: it lobs a frag at its own guess of where they are (its last known spot, never their real one), only while
	//that guess is fresh (a glimpse of them, or a teammate's call, in the last sqai_blurfresh s; HD's own drift of the spot doesn't count). Every sqai_blurroll s a
	//sqai_blurnade in 10 roll (Adaptive Tactics blur score: up to sqai_adblurnade times); same reach, teammate and arc checks as camping
	int squadblurat; //level.time it last glimpsed its target or was told where it is (SquadTold)
	int squadblurroll; //next blur roll (level.time)
	bool SquadBlurNade(){
		if(targetinsight)squadblurat=level.time;
		if(!(target.bshadow||target.bspecialfiredamage)||level.time-squadblurat>sqai_blurfresh*TICRATE||level.time<squadblurroll)return false;
		squadblurroll=level.time+int(sqai_blurroll*TICRATE);
		double m=HDCONST_ONEMETRE;
		vector3 spot=lasttargetpos;
		double d=level.Vec2Diff(pos.xy,spot.xy).length();
		if(d<sqai_campmin*m||d>sqai_campmax*m||!SquadAI.Roll(min(10,sqai_blurnade*(bfriendly?1:SquadAdapt.X(SquadAdapt.SA_BLUR,sqai_adblurnade1,sqai_adblurnade2,sqai_adblurnade))))||SquadBlastTeam(spot,sqai_teamfrag*m)||!SquadArcClear(spot,true))return false;
		squadblurthrew=level.time;
		return SquadNadeWind(spot);
	}
	bool SquadDoorArc(vector3 spot){squadarcpad=6;bool ok=SquadArcClear(spot,true);squadarcpad=0;return ok;} //through a blown door hole: tight-gap arc check (SquadArcPath pad)
	override int SquadBustNadeOk(vector3 spot){ //door buster: frag through the hole (marinebust.zs); 0 = winds up, else why not
		if(SquadZed()||SquadHas("HDFragGrenadeAmmo")<1)return 1;
		if(level.Vec2Diff(pos.xy,spot.xy).length()<8*HDCONST_ONEMETRE)return 2; //itself in the blast
		if(SquadBlastTeam(spot,sqai_teamfrag*HDCONST_ONEMETRE))return 2;
		bool ok=SquadDoorArc(spot);
		if(!ok)return 3;
		squadbwspot=spot;squadbwpos=pos.xy;squadbwang=squadlobang;squadbwbank=squadbankfor==spot?squadbankaim:(0,0,0);
		SquadShowFrag(true,25);A_StartSound("weapons/pocket",CHAN_WEAPON);
		return 0;
	}
	override bool SquadBustArcAt(vector3 spot){
		if(SquadZed()||SquadHas("HDFragGrenadeAmmo")<1||level.Vec2Diff(pos.xy,spot.xy).length()<8*HDCONST_ONEMETRE)return false;
		bool ok=SquadDoorArc(spot);
		return ok;
	}
	vector3 squadbwspot,squadbwbank;vector2 squadbwpos;double squadbwang; //door buster wind-up: spot, where it stood, arc angle, bank wall point
	override void SquadBustHideFrag(){SquadShowFrag(false);}
	override bool SquadBustThrow(vector3 spot){ //the arc it checked (rechecked: it may have moved; still where it wound up = that arc), small scatter: the hole is narrow
		SquadShowFrag(false);
		bool ok=SquadDoorArc(spot);
		if(!ok){
			if(spot!=squadbwspot||level.Vec2Diff(pos.xy,squadbwpos).length()>8)return false;
			squadlobspot=spot;squadlobang=squadbwang;squadbankfor=squadbwbank!=(0,0,0)?spot:(0,0,0);squadbankaim=squadbwbank;
		}
		SquadThrowFrag(squadlobspot,false,squadlobang,0.25,squadbankfor==spot?squadbankaim:(0,0,0));return true;
	}
	int squadblurthrew; //level.time of its last blur frag wind-up (AI log)
	bool SquadNadeWind(vector3 spot,bool gas=false){ //camping/blur/tear gas wind-up at spot, on the arc SquadArcClear just found (30 tics; finished in SquadCampNade)
		squadnadespot=spot;squadnadeang=squadlobang;squadnadebank=squadbankfor==spot?squadbankaim:(0,0,0);
		squadnadeat=level.time+30;squadnadegas=gas;
		SquadShowFrag(true,40,gas);
		A_Vocalize(seesound);
		A_StartSound("weapons/pocket",CHAN_WEAPON);
		return true;
	}
	int squadfragthrew,squadnadecut; //level.time a frag left its hand / a wind-up was dropped (AI log)
	//picks an arc to spot whose path is clear of walls, floors, ceilings and solid props (8 straight pieces, other actors ignored;
	//stopping within 1.5 m of the spot with an open line on to it counts as clear): the usual arc first, then flatter ones
	//(2.5 degree steps down to 10), then steeper (up to 70), none harder than its arm allows
	vector3 squadlobspot; //spot the last clear arc was found for
	double squadarcpad; //>0: tight gap (a blown door hole): 24 pieces, flat throws allowed (down to 10 degrees under level), and the path must also clear this much over it and a third more to each side
	double squadlobang; //that arc's angle up
	bool SquadArcClear(vector3 spot,bool bank=false){ //bank: no clear arc = a bank throw off a wall near the spot (SquadBankFind)
		squadbankfor=(0,0,0);
		double th0=SquadLobTh(spot);
		for(int k=0;k<48;k++){
			double th=k?(k<=24?th0-2.5*k:th0+2.5*(k-24)):th0;
			if(k&&(th<(squadarcpad>0?-10:10)||th>70))continue; //a tight gap allows flat and slightly downward throws (it skims through, lands short and rolls on)
			vector3 lv=SquadLobAt(spot,th);
			if(lv==(0,0,0)||!SquadArcPath(spot,lv))continue;
			squadlobspot=spot;squadlobang=th;
			return true;
		}
		return bank&&sqai_fragbank&&SquadBankFind(spot);
	}
	//bank throw: a wall near the spot it bounces the frag off so that it stops within sqai_bankreach m of the spot with an open line on to it
	//(round a corner). HD's frag hitting a wall comes off mirrored at 0.225 of its speed and stops about that speed x (17 + 0.18 x hit
	//height over the floor) units further on (measured), so a bank only carries it a few metres. Wall spots every 24 units, hit 16/40/72 up,
	//the usual arc and 15-55 degrees; the ones stopping closest are checked first (roll path, open line on to the spot, teammates, the arc)
	vector3 squadbankfor,squadbankaim,squadbankrest; //spot the last bank throw was found for, the point it lobs at (just off the wall), where the frag should stop
	int squadbankthrew; //level.time of its last bank throw (AI log)
	bool SquadBankFind(vector3 spot){
		double m=HDCONST_ONEMETRE,reach=sqai_bankreach*m;
		let it=BlockLinesIterator.CreateFromPos(spot,64,reach+5*m);
		array<double> bkx;array<double> bky;array<double> bknx;array<double> bkny;array<double> bkz;array<double> bkth;array<double> bkd;array<int> bkhz;
		while(it.Next()){
			line ln=it.CurLine;
			vector2 v1=ln.v1.p,dl=ln.delta;double len=dl.length();
			if(len<16)continue;
			vector2 n=(dl.y,-dl.x)/len; //towards the front side
			double sm=n dot level.Vec2Diff(v1,pos.xy);
			if(abs(sm)<8)continue;
			sector far=sm>0?ln.backsector:ln.frontsector;
			if(sm<0){n=-n;if(!ln.backsector)continue;}
			if(n dot level.Vec2Diff(v1,spot.xy)<4)continue; //spot on the far side
			bool solid=!far||ln.flags&(Line.ML_BLOCKPROJECTILE|Line.ML_BLOCKEVERYTHING);
			for(double l=8;l<=len-8;l+=24){
				vector2 w=v1+dl*(l/len);
				if(level.Vec2Diff(w,spot.xy).length()>reach+5*m)continue;
				vector2 inr=w+n*8;sector ns=level.PointInSector(inr);
				double fz=ns.floorplane.ZAtPoint(inr),ceil=ns.ceilingplane.ZAtPoint(inr);
				for(int h=0;h<3;h++){
					int hz=h==0?16:h==1?40:72;double hh=fz+hz;
					if(hh>ceil-12)break;
					if(!solid&&far.floorplane.ZAtPoint(w)<hh+8&&far.ceilingplane.ZAtPoint(w)>hh-8)continue; //an opening there, no wall
					vector3 aim=(w+n*5,hh-4); //the frag's centre touches the wall at hh
					double th0=SquadLobTh(aim);
					for(int k=0;k<10;k++){ //usual, then flat ones (low ceilings: a corridor or a door hole leaves no room for a lob), then 15-55
						double th=k==0?th0:k<5?-5+5*(k-1):5+10*(k-4);
						if(k&&abs(th-th0)<2.5||th<0&&squadarcpad<=0)continue;
						vector3 lv=SquadLobAt(aim,th);
						if(lv==(0,0,0))continue;
						vector2 vo=(lv.xy-2*(lv.xy dot n)*n)*0.225;
						vector2 rest=w+vo*(17+0.18*hz);
						double d=level.Vec2Diff(rest,spot.xy).length();
						if(d>reach)continue;
						bkx.push(w.x);
						bky.push(w.y);
						bknx.push(n.x);
						bkny.push(n.y);
						bkz.push(hh);
						bkth.push(th);
						bkd.push(d);
						bkhz.push(hz);
					}
				}
			}
		}
		let tr=new("SquadArcTracer");
		for(int tries=0;tries<8&&bkd.size();tries++){
			int b=0;for(int i=1;i<bkd.size();i++)if(bkd[i]<bkd[b])b=i;
			vector2 w=(bkx[b],bky[b]),n=(bknx[b],bkny[b]);double hh=bkz[b],th=bkth[b];int hz=bkhz[b];
			bkx.delete(b);bky.delete(b);bknx.delete(b);bkny.delete(b);bkz.delete(b);bkth.delete(b);bkd.delete(b);bkhz.delete(b);
			vector3 aim=(w+n*5,hh-4);
			vector3 lv=SquadLobAt(aim,th);
			if(lv==(0,0,0))continue;
			vector2 vo=(lv.xy-2*(lv.xy dot n)*n)*0.225;
			vector2 rest=w+vo*(17+0.18*hz);
			vector2 a=w+n*6;double fz=level.PointInSector(a).floorplane.ZAtPoint(a);
			vector2 rd=level.Vec2Diff(a,rest);double rl=rd.length();
			if(rl>1&&tr.Trace((a,fz+6),level.PointInSector(a),(rd/rl,0),rl,0)&&tr.results.HitType!=TRACE_HitNone)rest=tr.results.HitPos.xy-rd/rl*6; //rolls into something: stops there
			if(level.Vec2Diff(rest,spot.xy).length()>reach)continue;
			double rz=level.PointInSector(rest).floorplane.ZAtPoint(rest);
			vector3 from=(rest,rz+8),to=spot+(0,0,24);vector3 ld=level.Vec3Diff(from,to);double ll=ld.length();
			if(ll>1&&tr.Trace(from,level.PointInSector(rest),ld/ll,ll,0)&&tr.results.HitType!=TRACE_HitNone)continue; //no open line from there on to the spot
			if(SquadBlastTeam((rest,rz),sqai_teamfrag*m)||level.Vec2Diff(pos.xy,rest).length()<8*m)continue; //never a stop within 8 m of itself
			if(!SquadArcPath(aim,lv))continue;
			squadbankfor=spot;squadbankaim=aim;squadbankrest=(rest,rz);squadlobspot=spot;squadlobang=th;
			return true;
		}
		return false;
	}
	bool SquadArcPath(vector3 spot,vector3 lv){
		vector3 from=pos+(0,0,height-6);
		double g=GetDefaultByType("HDFragGrenade").gravity*level.gravity*0.00125;
		double tt=level.Vec2Diff(from.xy,spot.xy).length()/max(lv.xy.length(),1.); //whole flight: it ends 4 units over the spot
		let tr=new("SquadArcTracer");
		vector3 a=from;
		int np=squadarcpad>0?24:8;
		double wide=squadarcpad>0?squadarcpad:5; //the frag's own size (radius 5, 5 high): a thin line slips past door frames and wall corners the frag clips
		vector2 sd=(lv.xy.length()>0?(-lv.y,lv.x)/lv.xy.length():(0,0))*(squadarcpad>0?wide*1.33:wide);
		for(int i=1;i<=np;i++){
			double t=tt*i/np;
			vector3 b=from+lv*t-(0,0,0.5*g*t*t);
			vector3 dd=level.Vec3Diff(a,b);
			double l=dd.length();
			if(l>0&&tr.Trace(a,level.PointInSector(a.xy),dd/l,l,0)&&tr.results.HitType!=TRACE_HitNone){
				vector3 hp=tr.results.HitPos-dd/l*4; //stops here: close enough if the spot is within 1.5 m and in the open from it
				vector3 to=spot+(0,0,8);
				vector3 hd=level.Vec3Diff(hp,to);
				double hl=hd.length();
				if(hd.xy.length()>HDCONST_ONEMETRE*1.5)return false;
				return hl<1||!tr.Trace(hp,level.PointInSector(hp.xy),hd/hl,hl,0)||tr.results.HitType==TRACE_HitNone;
			}
			if(l>0&&level.Vec2Diff(a.xy,spot.xy).length()>HDCONST_ONEMETRE*1.5){ //a grenade's width off the line, plus the arc's bulge over this straight piece
				for(int k=0;k<3;k++){
					vector3 o=k?(sd*(k==1?1:-1),0):(0,0,wide);
					vector3 ao=a+o;
					if(tr.Trace(ao,level.PointInSector(ao.xy),dd/l,l,0)&&tr.results.HitType!=TRACE_HitNone)return false;
				}
			}
			a=b;
		}
		return true;
	}
	//usual angle up: arc kept under the lower of the two ceilings, 10-50 degrees, steeper for a higher spot
	double SquadLobTh(vector3 spot){
		vector3 from=pos+(0,0,height-6);
		double d=max(level.Vec2Diff(from.xy,spot.xy).length(),1.),h=spot.z+4-from.z;
		double roof=min(ceilingz,level.PointInSector(spot.xy).ceilingplane.ZAtPoint(spot.xy))-from.z-8;
		double th=clamp(atan(4*max(roof,0.)/d),10.,50.);
		if(d*tan(th)-h<8)th=min(atan((h+8)/d)+5,70.);
		return th;
	}
	//hardest throw: HD's full-force player throw at its health (4 + 0.6 x (40 + health/10) map units per tic)
	double SquadThrowMax(){return 4+0.6*(40+max(health,1)*0.1);}
	//lob velocity to land at spot at th degrees up; (0,0,0) = can't reach (too flat for the height, or harder than it can throw)
	vector3 SquadLobAt(vector3 spot,double th){
		vector3 from=pos+(0,0,height-6);
		vector2 dv=level.Vec2Diff(from.xy,spot.xy);
		double d=max(dv.length(),1.),h=spot.z+4-from.z;
		if(d*tan(th)-h<8)return (0,0,0);
		double v=sqrt(GetDefaultByType("HDFragGrenade").gravity*level.gravity*0.00125*d*d/(2*cos(th)*cos(th)*(d*tan(th)-h)));
		if(v>SquadThrowMax())return (0,0,0);
		vector2 u=dv/d;
		return (u*v*cos(th),v*sin(th));
	}
	//the arc SquadArcClear picked for this spot (a throw that lands up to a metre off keeps its angle), else the usual one
	vector3 SquadLob(vector3 spot,vector3 aimed=(0,0,0)){
		if(aimed==(0,0,0))aimed=spot;
		vector3 lv=(0,0,0);
		if(aimed==squadlobspot)lv=SquadLobAt(spot,squadlobang);
		if(lv==(0,0,0))lv=SquadLobAt(spot,SquadLobTh(spot));
		return lv;
	}
	//th: arc angle picked at the wind-up (0 = the one SquadArcClear last picked for this spot, else the usual)
	void SquadThrowFrag(vector3 spot,bool burst=false,double th=0,double miss=1,vector3 bank=(0,0,0)){ //burst: goes off as it lands (a HERP doesn't move); miss: scatter (m); bank: wall point of a bank throw (SquadBankFind)
		if(bank!=(0,0,0)){
			SquadAILog.Mob(self,String.Format("banks a frag off a wall %.1f m from its target spot, should stop %.1f m from it",level.Vec2Diff(bank.xy,spot.xy).length()/HDCONST_ONEMETRE,level.Vec2Diff(squadbankrest.xy,spot.xy).length()/HDCONST_ONEMETRE));
			spot=bank;miss=min(miss,0.25);squadbankthrew=level.time;
		}
		vector3 aimed=spot;
		spot.xy+=(frandom(-1,1),frandom(-1,1))*HDCONST_ONEMETRE*(burst?0.3:miss); //not a perfect throw
		vector3 lv=th>0?SquadLobAt(spot,th):SquadLob(spot,aimed);
		if(lv==(0,0,0)){spot=aimed;lv=th>0?SquadLobAt(spot,th):SquadLob(spot);} //the miss put it out of reach: the spot itself
		if(lv==(0,0,0))lv=SquadLob(spot);
		if(lv==(0,0,0)||SquadTakeRounds("HDFragGrenadeAmmo",1)<1)return;
		angle=VectorAngle(lv.x,lv.y);
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		let gg=spawn("HDFragGrenade",pos+(0,0,height-6),ALLOW_REPLACE);
		if(!gg)return;
		gg.target=self;
		gg.angle=angle;
		gg.vel=lv;
		squadfragthrew=level.time;
		SquadHeavy.FragLeft(self); //an advance-denial frag left the hand: charge the shared group budget
		//cooked: goes off about 1.5 s after landing instead of rolling for up to 4 s (HD fuze 140 tics)
		let fg=HDFragGrenade(gg);
		if(fg)fg.fuze=clamp(140-(burst?3:bank!=(0,0,0)?55:52)-int(level.Vec2Diff(pos.xy,spot.xy).length()/max(lv.xy.length(),1.)),0,140);
	}
	//player frag near it (SquadRushHandler.NadeScan sends the closest free marine that sees it, 8-14 tics after one first does):
	//it misjudges the fuze (thinks 75-160% of the real time is left) and goes only if that looks enough to run there, pick it
	//up and throw it back; overrating it = it can still go off in the hand. Caught in flight too. Knocked out of the throw
	//(pain etc.) or killed = drops it with the fuze still running
	bool squadheld; //a live frag in hand
	int squadheldfuze; //its fuze, HD's 0-140 tic count
	actor squadheldby; //who threw it (credit if it goes off on him)
	bool squadkickwant; //rolled at the start of the run: kicks it instead of picking it up
	override int SquadNadeGo(actor g,int left){ //0 busy, 1 judged no time, 2 going
		if(SquadZed()||squadzerkend||(squadderpgo&&!SquadRushee(squadderpgo))||squadheld||squadkami||SquadWndMustHeal())return 0; //a player rush gives way to a throw-back; bleeding to death: not now
		for(int i=0;i<SQUADNOKICK.size();i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return 0;
		if(InStateSequence(curstate,ResolveState("squadgrab")))return 0;
		int need=SquadRunTics(max(distance2d(g)-SQUADGRABR,0.))+4+SQUADGRABT; //4 = getting going
		if(left*frandom(sqai_fuzeguess0,sqai_fuzeguess1)<need)return 1;
		if(squadfleefrag==g){ //got the roll for it: stops running from it and goes for it (a whiff or cut-short run flees again, SquadNadeTick/SquadNadeKick)
			SquadAILog.Mob(self,"frag flee: ends, goes to throw it back");
			if(squadfrgrt)SquadRwEnd(SRW_COVER);
			squadfleefrag=null;squadfrgclean=false;squadfrghas=false;squadfrgrt=false;squadfrgnext=0;
		}
		squadpingo=0; //goes for the frag instead of you
		squadderpgo=g;squadderpgotil=level.time+left; //SquadDerpRunAt does the run
		squadkickwant=SquadAI.Roll(SquadLatComp.Nadekick(g.target));
		if(squadholdtil>0)squadholdtil=-1;
		if((!target||target.health<1)&&!SquadMateOf(g.target)){target=g.target;lasttargetpos=g.target.pos;} //a teammate's frag: never its thrower
		setstatelabel("see");
		return 2;
	}
	override bool SquadNadeTick(actor g){ //every tic while it runs at it or holds it; false = done
		if(squadheld){
			squadheldfuze++;
			if(squadheldfuze>=140||health<1||!InStateSequence(curstate,ResolveState("squadgrab")))SquadNadeDrop(); //140: goes off in the hand
			return squadheld;
		}
		if(!g||g.bnointeraction||health<1||!squadderpgo){
			if(g&&!g.bnointeraction&&health>0){squadderpgo=null;SquadFragFlee(g);} //run cut short with the frag still live: runs from it
			squadderpgo=null;return false;
		}
		squadderpgo=g; //landed: the handler swapped in HD's roller
		threat=null; //HD's Frighten made the frag its threat: no fleeing from it
		if(distance3d(g)>SQUADGRABR)return true;
		for(int i=0;i<SQUADNOKICK.size();i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return true;
		let a=HDFragGrenade(g);let b=HDFragGrenadeRoller(g);
		squadheldby=g.target; //thrower: SquadBackSpot + the kick's aim need it
		vector3 bs=SquadBackSpot();
		if(a&&squadkickwant)return true; //going to kick it: waits for it to land (HD swaps in the roller on any impact)
		if(b&&squadkickwant&&AbsAngle(AngleTo(b),VectorAngle(bs.x-b.pos.x,bs.y-b.pos.y))<110){ //on the ground, him behind it or beside it (side-foot): kicks it back like a DERP instead of picking it up
			squadnadekickg=b;squadderpgo=null;
			setstatelabel("squadnadekick");
			return false;
		}
		squadheldfuze=a?a.fuze:b?b.fuze:140;
		squadheld=true;squadderpgo=null;
		g.Destroy();
		SquadShowFrag(true,SQUADGRABT+10);
		A_StartSound("weapons/fragpickup",CHAN_WEAPON,CHANF_OVERLAP);
		setstatelabel("squadgrab");
		return true;
	}
	void SquadNadeDrop(){ //fuze 140 = HD's roller blows on its next tic
		squadheld=false;
		vector3 at=squadshown?squadshown.pos:pos+(0,0,height*(health>0?0.6:0.2)); //leaves from the hand
		SquadShowFrag(false);
		let gr=HDFragGrenadeRoller(spawn("HDFragGrenadeRoller",at,ALLOW_REPLACE));
		if(!gr)return;
		gr.target=squadheldby;gr.fuze=min(squadheldfuze,140);gr.vel=vel;
	}
	actor squadshown; //the frag in its hand while winding up a throw or throwing one back (SquadHeldFrag)
	void SquadShowFrag(bool on,int tics=0,bool gas=false){
		if(squadshown)squadshown.Destroy();
		if(!on)return;
		let f=SquadHeldFrag(spawn(gas?"SquadHeldGas":"SquadHeldFrag",SquadHeldFrag.Hand(self)));
		if(f){f.master=self;f.follow=true;f.endtic=level.time+tics;}
		squadshown=f;
	}
	//hurt mid-throw (camping wind-up or a thrown-back frag in hand) = lets go: live frag at its feet, spoon off
	override void SquadNadeHurt(){
		SquadSmokeHurt(); //smoke can wind-up (marinesmoke.zs)
		if(squadheld){SquadNadeDrop();return;} //thrown-back frag: its fuze keeps counting
		if(SquadGasDoorHurt())return; //door gas wind-up (marinebust.zs)
		if(!squadnadeat)return;
		squadnadeat=0;
		if(squadnadegas){squadnadegas=false;SquadGasDropFeet();return;} //tear gas can: drops at its feet, spoon off, still pops
		if(SquadTakeRounds("HDFragGrenadeAmmo",1)<1){SquadShowFrag(false);return;}
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		squadheld=true;squadheldfuze=0;squadheldby=self; //full 4 s fuze from the drop
		SquadNadeDrop();
	}
	void SquadGasDropFeet(){
		vector3 at=squadshown?squadshown.pos:pos+(0,0,height*0.6);
		SquadShowFrag(false);
		if(SquadTakeRounds("SquadGasGrenadeAmmo",1)<1)return;
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		let r=SquadSmokeRoller(spawn("SquadGasRoller",at,ALLOW_REPLACE));
		if(r){r.target=self;r.fuze=SquadSmokeGrenades.FUZE_START;r.tinted=true;r.colmode=1;r.vel=vel;}
		squadgasthrew=level.time;
		SquadAILog.Mob(self,"hurt mid tear gas throw: drops the can at its feet");
	}
	vector3 SquadBackSpot(){ //the thrower if it sees them, else where it last knew its target was
		let p=squadheldby;
		if(p&&SquadSees(p)&&SquadArcClear(p.pos))return p.pos; //a prop in the arc: open line instead
		return SquadFarSpot(target?VectorAngle(lasttargetpos.x-pos.x,lasttargetpos.y-pos.y):angle);
	}
	//thrower out of sight: the most open line of 16 around it (up to 15 m), the one nearest 'pref' (last known spot or facing) on ties
	vector3 SquadFarSpot(double pref){
		double best=-1,ba=pref;let tr=new("SquadArcTracer");vector3 e=pos+(0,0,height*0.5);
		for(int i=0;i<16;i++){
			double a=pref+((i+1)/2)*22.5*(i&1?1:-1); //0, +22.5, -22.5, +45...
			double d=tr.Trace(e,cursector,(AngleToVector(a),0),HDCONST_ONEMETRE*15,0)?tr.results.Distance:HDCONST_ONEMETRE*15; //walls and solid props
			if(d>best+HDCONST_ONEMETRE*0.5){best=d;ba=a;} //half a metre more needed to beat a line nearer pref
		}
		vector2 xy=pos.xy+AngleToVector(ba,max(best-HDCONST_ONEMETRE,HDCONST_ONEMETRE)); //a metre short of the wall
		return (xy,level.PointInSector(xy).floorplane.ZAtPoint(xy));
	}
	void SquadNadeThrow(){ //the fuze keeps its count: a late throw goes off in the air
		if(!squadheld)return;
		squadheld=false;
		SquadShowFrag(false);
		vector3 lv=SquadLob(SquadBackSpot());
		if(lv==(0,0,0))lv=(AngleToVector(angle,10),5); //no arc fits: just away
		else angle=VectorAngle(lv.x,lv.y);
		let fg=HDFragGrenade(spawn("HDFragGrenade",pos+(0,0,height-6),ALLOW_REPLACE));
		if(!fg)return;
		fg.target=self;fg.angle=angle;fg.vel=lv;fg.fuze=squadheldfuze;
	}
	actor squadnadekickg; //frag on the ground it winds up to kick
	//the kick state was cut short (pain, another state label): the frag is live again for the scan and smoke is allowed
	override void SquadNadeKickTick(){if(squadnadekickg&&!InStateSequence(curstate,ResolveState("squadnadekick")))squadnadekickg=null;}
	//realistic kick at a 400 g frag on the floor (about a football's weight): clean = rests sqai_nadekickd0-1 m toward the thrower,
	//scuffed = as far as the shortest clean kick to 4 m more, 30-80 deg off line; whiff = foot misses it
	void SquadNadeKick(){
		let g=squadnadekickg;squadnadekickg=null;
		if(!g||g.bnointeraction||distance3d(g)>SQUADGRABR+HDCONST_ONEMETRE*0.5){A_StartSound("misc/fwoosh",CHAN_WEAPON,CHANF_OVERLAP,0.3);SquadFragFlee(g);if(g)setstatelabel("see");return;} //rolled off: runs from it
		if(SquadAI.Roll(sqai_nadekickwhiff)){A_StartSound("misc/fwoosh",CHAN_WEAPON,CHANF_OVERLAP,0.3);SquadFragFlee(g);if(g)setstatelabel("see");return;} //whiffed: runs from it
		A_StartSound("weapons/smack",CHAN_WEAPON,CHANF_OVERLAP,0.6);
		if(pos.z<=floorz+1||bonmobj)vel=(0,0,sqrt(2*max(GetGravity(),0.01)*HDCONST_ONEMETRE*0.5)); //hop half a metre in place, like the DERP kick (v = sqrt(2 g h))
		g.A_StartSound("misc/fragknock",CHAN_BODY);
		vector3 s=SquadBackSpot();
		double ang=VectorAngle(s.x-g.pos.x,s.y-g.pos.y),m;
		bool scuff=SquadAI.Roll(sqai_nadekickscuff);
		if(scuff){m=frandom(sqai_nadekickd0,sqai_nadekickd0+4);ang+=frandom(30,80)*randompick(-1,1);}
		else{ //bell-ish: mostly near the line, tighter the closer he is (full spread at 12 m+, a fifth at 2.4 m or less)
			m=frandom(sqai_nadekickd0,sqai_nadekickd1);
			ang+=(frandom(-1,1)+frandom(-1,1))*0.5*sqai_nadekickspread*clamp(level.Vec2Diff(g.pos.xy,s.xy).length()/(HDCONST_ONEMETRE*12),0.2,1);
		}
		double v=(sqrt(0.36+0.18*m)-0.6)/0.09; //launch m/s that rests m metres away at 20 deg up (measured in HD: rests = 0.6 v + 0.045 v^2, roll included)
		v*=HDCONST_ONEMETRE/TICRATE;
		double up=frandom(15,25);
		let p=squadheldby;
		if(!scuff&&p&&SquadSees(p)){ //aimed at its body, about chest height (12% of them head height)
			double d=level.Vec2Diff(g.pos.xy,p.pos.xy).length(),gr=max(g.GetGravity(),0.01);
			double h=p.pos.z+p.height*(0.55+(frandom(-1,1)+frandom(-1,1))*0.2)-g.pos.z;
			if(d<sqai_nadekickd0*HDCONST_ONEMETRE){ //closer than the shortest kick: only as hard as it takes to reach that point
				up=clamp(atan2(h,d)+frandom(10,20),5,60);
				double k=d*tan(up)-h;
				if(k>0)v=sqrt(gr*d*d/(2*cos(up)**2*k)); //speed whose arc at 'up' passes through (d,h)
			}else{ //full kick: the low arc at that speed that meets it; none fits = the usual 15-25 deg
				double disc=v**4-gr*(gr*d*d+2*h*v*v);
				if(disc>=0&&d>1){double a=atan((v*v-sqrt(disc))/(gr*d));if(a>-5&&a<45)up=a;}
			}
		}
		g.vel=(AngleToVector(ang,v*cos(up)),v*sin(up));
		g.target=self;
		double curve=SquadAI.Roll(scuff?min(sqai_nadecurve*2,10):sqai_nadecurve)?frandom(0.3,1)*sqai_nadecurvem*randompick(-1,1):0; //spin: off-centre contact, scuffs spin more
		SquadKickedNade.Start(g,self,curve,m);
	}
	const SQUADGRABR=HDCONST_ONEMETRE*1.6; //HD's walk circles a target at about 1.4 m
	const SQUADGRABT=18; //squadgrab: 10 picking up + 8 turning, thrown on the 19th tic
	states{
	squadgrab: //picked up a frag (SquadNadeTick): straighten, turn to the thrower, throw
		#### E 10;
		#### EEEEEEEE 1{let s=SquadBackSpot();angle+=clamp(deltaangle(angle,VectorAngle(s.x-pos.x,s.y-pos.y)),-20,20);}
		#### F 4 SquadNadeThrow();
		#### A 0 setstatelabel("see");
	squadnadekick: //HD's own kick frames, like squadkick
		#### B 3 A_Face(squadnadekickg,30,30);
		#### C 3 A_Face(squadnadekickg,30,30);
		#### A 6 SquadNadeKick();
		#### A 0 setstatelabel("see");
	}
}
//a kicked frag: sidespin turns its heading at a steady rate per second (Magnus: sideways push ~ spin x speed, so the path
//bends tighter as it slows, a late swerve) and it rests about 'metres' off the straight line after an 'restm' metre kick
//(HD's 4x gravity keeps it in the air for only ~5 m, so it keeps curling on the roll), and while it moves faster than sqai_nadehitspeed it can hit someone: bashing like
//HD's marine punch (mob.zs A_HumanoidMeleeAttack: about 6-15, head top fifth x2, legs bottom half x1.3), scaled by speed
//(8 m/s = punch); head = pain, stun, and a player drops the gun in hand like from a hard fall
class SquadKickedNade:Thinker{
	actor g,kicker;double curl;int age;
	static void Start(actor g,actor kicker,double metres,double restm){
		let c=new("SquadKickedNade");
		c.g=g;c.kicker=kicker;
		c.curl=metres*HDCONST_ONEMETRE/(278*restm+19*restm*restm+1)*(180/M_PI); //deg per tic: offset = rate x sum(tic x speed), that sum measured on HD's roller = 278 m + 19 m^2
	}
	override void Tick(){
		age++;
		if(!g||g.bnointeraction||age>140){Destroy();return;}
		double l=g.vel.xy.length();
		if(curl&&l>=0.1)g.vel=(Actor.RotateVector(g.vel.xy,curl),g.vel.z);
		double mps=g.vel.length()*TICRATE/HDCONST_ONEMETRE;
		if(mps<sqai_nadehitspeed){if(age>3&&g.pos.z<=g.floorz+0.5&&(!curl||l<0.4))Destroy();return;}
		let it=BlockThingsIterator.Create(g,g.vel.length()+64);
		while(it.Next()){
			let a=it.thing;
			if(a==g||a==kicker||a.health<1||!a.bshootable||!(a.player||a.bismonster))continue;
			for(int i=1;i<=4;i++){ //along this tic's move
				vector3 at=g.pos+g.vel*(i/4.);
				vector2 dd=level.Vec2Diff(a.pos.xy,at.xy);
				if(abs(dd.x)>a.radius+2||abs(dd.y)>a.radius+2||at.z<a.pos.z||at.z>a.pos.z+a.height)continue;
				Hit(a,(at.z-a.pos.z)/a.height,mps);
				return;
			}
		}
	}
	void Hit(actor a,double hz,double mps){
		bool head=hz>0.8;
		double dmg=9.5*(mps/8)*frandom(0.61803,1.61803)*(head?2:hz<0.5?1.3:1);
		a.A_StartSound("misc/fragknock",CHAN_AUTO,CHANF_OVERLAP);
		a.A_StartSound("weapons/smack",CHAN_AUTO,CHANF_OVERLAP,0.5);
		if(head&&!a.bnopain){
			HDMobBase.forcepain(a);
			let hm=HDMobBase(a);if(hm)hm.stunned+=int(dmg)>>2;
			HDPlayerPawn.Disarm(a);
		}
		a.DamageMobj(g,kicker,int(dmg),"bashing");
		if(g)g.vel=(-g.vel.xy*frandom(0.1,0.25),g.vel.z*0.3); //drops off them
		Destroy();
	}
}
//grenade kamikaze frag in hand (SquadFragKami): wind-up, then pin out and HD's full 4 s fuze runs (no early
//blast near the player); the marine killed first = drops it live (rolls on, blows when the fuze is up)
class SquadKamiFrag:Thinker{
	HDMobBase mob;
	int arm; //wind-up tics left
	bool pinned; //pin out, fuze running
	int age;
	vector3 at;
	actor shown; //the frag in hand (SquadHeldFrag), floats at chest height in front
	override void OnDestroy(){if(shown)shown.Destroy();super.OnDestroy();}
	bool Ins(statelabel l){state s=mob.FindState(l);return s&&mob.InStateSequence(mob.curstate,s);}
	override void Tick(){
		if(mob&&mob.health>0&&HDMobBase.inpainablesequence(mob)&&!Ins("see")&&!Ins("pain")&&!Ins("standup"))mob.setstatelabel("see"); //no shooting: HD's pain jumps straight to missile
		if(mob&&mob.health>0){
			vector3 hp=SquadHeldFrag.Hand(mob);
			if(!shown)shown=Actor.Spawn("SquadHeldFrag",hp);
			else shown.SetOrigin(hp,true);
		}
		if(!pinned){ //the marine's chase pulls the pin once arm is up
			if(!mob||mob.health<1){Destroy();return;} //died before the pin: the frag stays in its pocket (death drop)
			if(arm>0)arm--;
			return;
		}
		age++;
		if(mob)at=mob.pos+(0,0,mob.height*(mob.health>0?0.6:0.2));
		bool dropped=!mob||mob.health<1;
		if(!dropped&&age<140)return;
		if(shown)at=shown.pos; //leaves from the hand
		let gr=HDFragGrenadeRoller(Actor.Spawn("HDFragGrenadeRoller",at,ALLOW_REPLACE));
		if(gr){gr.target=mob;gr.fuze=dropped?min(age,140):140;if(mob)gr.vel=mob.vel;} //fuze 140 = blows on its next tic
		Destroy();
	}
}
class SquadHeldFrag:Actor{ //display only: moved by SquadKamiFrag, or follows its master's hand (follow) till endtic
	bool follow;int endtic;
	static vector3 Hand(actor mob){return mob.Vec3Angle(mob.radius+4,mob.angle-20,mob.height*0.55);}
	override void Tick(){
		if(follow){
			if(!master||master.health<1||level.time>endtic){Destroy();return;}
			SetOrigin(Hand(master),true);
		}
		super.Tick();
	}
	default{+nointeraction +forcexybillboard scale 0.3;}
	states{spawn:FRAG A -1;stop;}
}
class SquadHeldGas:SquadHeldFrag{states{spawn:SQTG A -1;stop;}} //the tear gas can in a marine's hand
class SquadArcTracer:LineTracer{
	override ETraceStatus TraceCallback(){
		if(results.HitType==TRACE_HitActor)return SquadAI.Prop(results.HitActor)?TRACE_Stop:TRACE_Skip;
		if(results.HitType==TRACE_HitWall&&results.Tier==TIER_Middle&&results.HitLine.sidedef[1])return TRACE_Skip; //see-through middle texture (grate)
		return TRACE_Stop;
	}
}
