// Squad Tactics marines and smoke (mixed in next to SquadNades): throwing their smoke grenade (while fleeing, to cover a
// fleeing teammate, before a rush) and what every marine does when smoke hides you from it (walk through, explosives, bursts)
extend class HDMobBase{
	int squadsmokedfor; //needy side: the flight a teammate already threw smoke for (SquadSmokeFlight)
	virtual int SquadSmokeFlight(){return 0;} //fleeing now: its flight's start (level.time), else 0
	virtual bool SquadSmokeSeen(){return false;} //its foe has it in view (players: on screen), smoke counted
}
mixin class SquadSmokeUse{
	int squadsmokeat; //wind-up ends (level.time), 0 = none
	int squadsmokewhy; //1 fleeing, 2 covering a fleeing teammate, 3 before a rush
	vector3 squadsmokespot,squadsmokebank;double squadsmokeang; //where it lands, bank wall point ((0,0,0) = straight), arc angle
	actor squadsmokeshown; //the can in its hand
	int squadsmokepop,squadsmokerushlen; //rush: waits for the pop till then, then rushes this long (tics)
	int squadsmokeflt; //level.time its current flight started
	int squadsmokecvchk,squadsmokecvf;actor squadsmokecvm; //covering side: next scan; teammate + flight it last rolled for
	int squadsmokethrew; //level.time a smoke can left its hand (AI log)
	int squadsmokenext; //sniper: no smoke before this (level.time), sqai_snsmokecd after each throw
	int squadsnsmkchk,squadsnsmkt;vector3 squadsnsmkp,squadsnsmkprev; //sniper: next check; your position (and the one before) sampled once a second
	override int SquadSmokeFlight(){return health>0&&(squadwndstate==1||squadwndstate==6||squadfb)?max(1,squadsmokeflt):0;} //6: wounded, still running to build distance
	override bool SquadSmokeSeen(){
		if(!bfriendly)return SquadPlayerWatches();
		return SquadFoe(target)&&target.health>0&&target.CheckSight(self)&&!SquadSmoke.Blocks(target,self);
	}
	//may it throw now: carries one, hands free, feet on the ground, not on a ladder
	bool SquadSmokeOK(bool sniper=false){
		if(self is "VulcanetteMarine")return false; //no smoke for Vulcanette marines, even if one is put in their hands
		if((self is "SniperMarine")!=sniper||level.time<squadsmokenext)return false; //snipers only throw when you close in (SquadSmokeSniper)
		return sqai_smoke&&(sniper||sqai_smokeuse)&&health>0&&!SquadZed()&&!squadsmokeat&&!squadsmokepop&&!squadnadeat&&!squadheld&&!squadkami&&!squadnadekickg
			&&!squadgapfly&&!SquadLadBusy()&&pos.z<=floorz+2&&!InStateSequence(curstate,ResolveState("squadgrab"))&&!InStateSequence(curstate,ResolveState("squadnadekick"))
			&&SquadHas("SquadSmokeGrenadeAmmo")>0;
	}
	static const string SQSMWHY[]={"","while fleeing","to cover a fleeing teammate","before a rush","as you close in on it"};
	//winds up a throw at xy (floor height there) on a clear arc (bank throws allowed); false = no arc
	bool SquadSmokeAim(vector2 xy,int why,int tics){
		vector3 spot=(xy,level.PointInSector(xy).floorplane.ZAtPoint(xy));
		if(!SquadArcClear(spot,true)){SquadAILog.Mob(self,String.Format("wanted smoke %s, no arc to %d,%d,%d",SQSMWHY[why],int(spot.x),int(spot.y),int(spot.z)));return false;}
		squadsmokespot=spot;squadsmokeang=squadlobang;squadsmokebank=squadbankfor==spot?squadbankaim:(0,0,0);
		squadsmokeat=level.time+tics;squadsmokewhy=why;
		SquadShowSmoke(true,tics+5);
		A_StartSound("weapons/pocket",CHAN_WEAPON);
		return true;
	}
	void SquadShowSmoke(bool on,int tics=0){
		if(squadsmokeshown)squadsmokeshown.Destroy();
		if(!on)return;
		let f=SquadHeldFrag(spawn("SquadHeldSmoke",SquadHeldFrag.Hand(self)));
		if(f){f.master=self;f.follow=true;f.endtic=level.time+tics;}
		squadsmokeshown=f;
	}
	//every chase tic (before wounds/fall back): the wind-up, the rush's wait for the pop, the covering scan. true = it acted this tic
	bool SquadSmokeStep(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(squadsmokeat)return SquadSmokeWind();
		if(squadsmokepop){
			bool seen=target&&target.health>0&&checksight(target)&&!SquadSmoke.Blocks(self,target);
			if(!target||target.health<1||seen||level.time>=squadsmokepop){
				bool go=!seen&&target&&target.health>0&&level.time>=squadsmokepop;
				squadsmokepop=0;
				if(go)SquadSmokeRushGo("smoke is up: rushes");else squadsmokerushlen=0;
				return false;
			}
			state before=curstate;
			super.A_HDChase(meleestate,missilestate,flags|CHF_DONTMOVE,speedmult);
			SquadHoldPose(before);
			return true;
		}
		if(self is "SniperMarine"){if(level.time>=squadsnsmkchk){squadsnsmkchk=level.time+5;return SquadSmokeSniper();}return false;}
		if(missilestate&&level.time>=squadsmokecvchk){
			if(SquadSmokeShotFirst(missilestate))return true; //don't cover a teammate while its own first shot is ready
			squadsmokecvchk=level.time+10;if(SquadSmokeCover())return true;
		}
		return false;
	}
	void SquadSmokeRushGo(string why){
		if(squadsmokerushlen<=0)return;
		squadrushtil=level.time+squadsmokerushlen;squadsmokerushlen=0;
		if(squadholdtil>0)squadholdtil=-1;
		SquadAILog.Mob(self,why);
	}
	bool SquadSmokeWind(){
		if(health<1||level.time>squadsmokeat+35){ //the chase stopped running (reload, a long pain): the can goes back in the pocket
			squadsmokeat=0;SquadShowSmoke(false);
			if(squadsmokewhy==3)SquadSmokeRushGo("smoke wind-up dropped: rushes without it");
			return false;
		}
		if(level.time<squadsmokeat){
			frame=4;
			vector3 fc=squadsmokebank!=(0,0,0)?squadsmokebank:squadsmokespot;
			angle+=clamp(deltaangle(angle,VectorAngle(fc.x-pos.x,fc.y-pos.y)),-20,20);
			return true;
		}
		squadsmokeat=0;SquadShowSmoke(false);
		bool ok=SquadSmokeThrow();
		if(squadsmokewhy!=3)return false;
		if(ok){squadsmokepop=level.time+72;return true;} //pops 2 s after the throw: waits, then rushes
		SquadSmokeRushGo("smoke throw failed: rushes without it");
		return false;
	}
	bool SquadSmokeThrow(){
		vector3 spot=squadsmokespot,bank=squadsmokebank;
		if(bank!=(0,0,0))spot=bank;
		vector3 aimed=spot;
		spot.xy+=(frandom(-1,1),frandom(-1,1))*HDCONST_ONEMETRE*(bank!=(0,0,0)?0.25:0.5); //not a perfect throw
		vector3 lv=SquadLobAt(spot,squadsmokeang);
		if(lv==(0,0,0)){spot=aimed;lv=SquadLobAt(spot,squadsmokeang);}
		if(lv==(0,0,0))lv=SquadLob(spot);
		if(lv==(0,0,0)||SquadTakeRounds("SquadSmokeGrenadeAmmo",1)<1)return false;
		angle=VectorAngle(lv.x,lv.y);
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		A_StartSound("weapons/fragpinout",CHAN_WEAPON,CHANF_OVERLAP,attenuation:0.5);
		let gg=spawn("SquadSmokeGrenade",pos+(0,0,height-6),ALLOW_REPLACE);
		if(!gg)return false;
		gg.target=self;gg.angle=angle;gg.vel=lv; //no cooking: the can pops 2 s after the throw (SquadSmokeGrenade)
		squadsmokethrew=level.time;
		if(self is "SniperMarine")squadsmokenext=level.time+int(sqai_snsmokecd*TICRATE);
		SquadAILog.Mob(self,String.Format("throws smoke %s%s, lands %d,%d,%d",SQSMWHY[squadsmokewhy],bank!=(0,0,0)?" (bank throw)":"",int(squadsmokespot.x),int(squadsmokespot.y),int(squadsmokespot.z)));
		return true;
	}
	//hurt mid wind-up: the can drops at its feet, spoon off, still pops (SquadNadeHurt)
	void SquadSmokeHurt(){
		if(!squadsmokeat)return;
		squadsmokeat=0;squadsmokerushlen=0;
		vector3 at=squadsmokeshown?squadsmokeshown.pos:pos+(0,0,height*0.6);
		SquadShowSmoke(false);
		if(SquadTakeRounds("SquadSmokeGrenadeAmmo",1)<1)return;
		A_SpawnItemEx("HDFragSpoon",-4,-3,height-6,0,0,3,frandom(30,45),SXF_NOCHECKPOSITION);
		let r=SquadSmokeRoller(spawn("SquadSmokeRoller",at,ALLOW_REPLACE));
		if(r){r.target=self;r.fuze=SquadSmokeGrenades.FUZE_START;r.tinted=true;r.colmode=1;r.vel=vel;}
		squadsmokethrew=level.time;
		if(self is "SniperMarine")squadsmokenext=level.time+int(sqai_snsmokecd*TICRATE);
		SquadAILog.Mob(self,"hurt mid smoke throw: drops the can at its feet");
	}
	//0. sniper marines: only this one. It sees you within sqai_snsmokerange m, coming toward it (you moved 0.5 m+ closer to where
	//it stands now over the last 1-2 s: its own steps don't count):
	//a quick toss between you (4 m out, or a third of the way if shorter, at least 2.5 m); sqai_snsmokecd before the second can
	bool SquadSmokeSniper(){
		if(!sqai_snsmoke||!SquadFoe(target)||target.health<1)return false;
		double m=HDCONST_ONEMETRE,d=Distance2D(target);
		if(level.time>=squadsnsmkt+TICRATE){squadsnsmkprev=squadsnsmkt?squadsnsmkp:target.pos;squadsnsmkp=target.pos;squadsnsmkt=level.time;}
		double was=level.Vec2Diff(pos.xy,squadsnsmkprev.xy).length();
		if(d>=sqai_snsmokerange*m||d>was-0.5*m||!checksight(target)||SquadSmoke.Blocks(self,target)||!SquadSmokeOK(true))return false;
		vector2 dv=level.Vec2Diff(pos.xy,target.pos.xy);dv=dv.length()>0.01?dv.unit():AngleToVector(angle); //you on its spot: toss the way it faces
		if(!SquadSmokeAim(pos.xy+dv*max(2.5*m,min(4*m,d/3)),4,10))return false;
		SquadAILog.Mob(self,String.Format("sniper: you closed in to %.1f m (%.1f m a moment before): smoke, %d left after it",d/m,was/m,SquadHas("SquadSmokeGrenadeAmmo")-1));
		return true;
	}
	//1. a flight starts (wounded flee, panic, morale fall back): th sees it now and is sqai_smokemin m+ away = sqai_smokeflee in 10
	//a quick toss toward th (4 m, or a third of the way if shorter, at least 2.5 m), then the run goes on
	void SquadSmokeFlee(actor th){
		squadsmokeflt=level.time;
		if(!SquadSmokeOK()||!SquadFoe(th)||th.health<1)return;
		double m=HDCONST_ONEMETRE,d=Distance2D(th);
		string skip=d<sqai_smokemin*m?String.Format("%.1f m from it (under %.0f m)",d/m,sqai_smokemin):!th.CheckSight(self)?"it can't see the marine":SquadSmoke.Blocks(th,self)?"smoke already hides it":"";
		if(skip==""&&!SquadAI.Roll(sqai_smokeflee))skip=String.Format("rolled no (%.1f in 10)",sqai_smokeflee);
		if(skip!=""){SquadAILog.Mob(self,"no smoke while fleeing: "..skip);return;}
		vector2 dv=level.Vec2Diff(pos.xy,th.pos.xy);dv=dv.length()>0.01?dv.unit():AngleToVector(angle);
		SquadSmokeAim(pos.xy+dv*max(2.5*m,min(4*m,d/3)),1,10);
	}
	//2. a teammate in reach of its covering fire flees in your view: sqai_smokecover in 10 once per teammate per flight,
	//3 m in front of it toward you (never within 2 m of you), 4-30 m from the thrower; one smoke per flight
	bool SquadSmokeCover(){
		if(sqai_cfrange<=0||squadwndstate||squadfb||squadrushtil||squadfl||!SquadFoe(target)||target.health<1||!SquadSmokeOK())return false;
		double m=HDCONST_ONEMETRE,r=sqai_cfrange*m;
		if(Distance2D(target)<sqai_smokemin*m)return false;
		let it=BlockThingsIterator.Create(self,r);
		while(it.Next()){
			let mm=HDMobBase(it.thing);
			if(!mm||mm==self||mm.health<1||mm.bfriendly!=bfriendly||!mm.SquadTeammate()||distance3d(mm)>r)continue;
			int f=mm.SquadSmokeFlight();
			if(!f||mm.squadsmokedfor==f||squadsmokecvm==mm&&squadsmokecvf==f)continue;
			if(mm.target!=target||!mm.SquadSmokeSeen()||!checksight(mm))continue;
			squadsmokecvm=mm;squadsmokecvf=f; //one roll per teammate per flight
			string who=SquadAILog.Name(mm);
			if(!SquadAI.Roll(sqai_smokecover)){SquadAILog.Mob(self,String.Format("no smoke for fleeing teammate %s: rolled no (%.1f in 10)",who,sqai_smokecover));continue;}
			vector2 dv=level.Vec2Diff(target.pos.xy,mm.pos.xy);double d=dv.length();
			if(d<3*m){SquadAILog.Mob(self,"no smoke for fleeing teammate "..who..": it is within 3 m of you");continue;}
			vector2 xy=mm.pos.xy-dv.unit()*min(3*m,d-2*m);
			double dt=level.Vec2Diff(pos.xy,xy).length();
			if(dt<4*m||dt>30*m){SquadAILog.Mob(self,String.Format("no smoke for fleeing teammate %s: spot %.1f m away (needs 4-30 m)",who,dt/m));continue;}
			if(!SquadSmokeAim(xy,2,20))continue;
			mm.squadsmokedfor=f;
			SquadAILog.Mob(self,"smoke for fleeing teammate "..SquadAILog.Name(mm));
			return true;
		}
		return false;
	}
	//3. a rush starts (after a hit, Second Flesh heard): your last spot 10 m+ away = sqai_smokerush in 10: smoke 5 m in front of
	//that spot, waits for the pop, then the rush runs its full time. One smoke per rushed spot for 10 s (teammates rushing it too)
	void SquadSmokeRush(){
		if(!squadrushtil||squadbustrushtil==squadrushtil||!SquadFoe(target)||target.health<1||!SquadSmokeOK())return;
		double m=HDCONST_ONEMETRE;
		double d=level.Vec2Diff(pos.xy,lasttargetpos.xy).length();
		if(d<max(10.,sqai_smokemin)*m){SquadAILog.Mob(self,String.Format("no smoke before its rush: your last spot %.1f m away (under %.0f m)",d/m,max(10.,sqai_smokemin)));return;}
		let h=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(h&&h.RushSmoked(lasttargetpos)){SquadAILog.Mob(self,"no smoke before its rush: a teammate already smoked that spot");return;}
		if(!SquadAI.Roll(sqai_smokerush)){SquadAILog.Mob(self,String.Format("no smoke before its rush: rolled no (%.1f in 10)",sqai_smokerush));return;}
		int len=squadrushtil-level.time;
		if(!SquadSmokeAim(lasttargetpos.xy+level.Vec2Diff(lasttargetpos.xy,pos.xy).unit()*5*m,3,20))return;
		squadsmokerushlen=len;squadrushtil=0;
		if(h)h.RushMark(lasttargetpos);
	}

	//Smoke hides you from it (its line to you is open but 1.5 m+ of smoke on it) and it saw you within 5 s:
	//high/normal morale roll to walk through to your last spot (sqai_smokewalk0/1, again every 5 s); shaken/broken never step into
	//smoke (SquadSmokeShy) and use explosives at your last spot instead (sqai_smokeboom every 3 s); everyone sqai_smokeshot in 10 a second
	//bursts at it. You wounded (open wound or under half health) = every marine that knows it walks through after you (sqai_smokehunt)
	int squadsmksaw,squadsmkwsaw; //last saw you / last saw you while wounded (level.time)
	int squadsmkroll,squadsmkboom,squadsmkshot; //next walk / explosive / burst roll
	int squadsmkwalk; //0 none, 1 morale roll, 2 you are wounded
	int squadsmkwalktil,squadsmkwalkend; //walk gives up then; why the last one ended (1 sees you, 2 at your last spot, 3 time up, 4 interrupted)
	bool squadsmkshy; //shaken/broken: holding at the edge of a cloud
	bool squadsmkblk; //smoke hid you from it last check (AI log: "loses you in the smoke" once per contact)
	void SquadSmkWalkStop(int why){if(squadsmkwalk){squadsmkwalk=0;squadsmkwalkend=why;}}
	bool SquadSmokeFace(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(target&&targetinsight){squadsmksaw=level.time;if(SquadSmoke.Wounded(target))squadsmkwsaw=level.time;}
		if(!squadsmkwalk&&!SquadSmoke.Any())return false;
		if(SquadZed()||!SquadFoe(target)||target.health<1||squadwndstate||squadfb){SquadSmkWalkStop(4);return false;}
		double m=HDCONST_ONEMETRE;
		if(squadsmkwalk){
			if(targetinsight){SquadSmkWalkStop(1);return false;}
			if(level.Vec2Diff(pos.xy,lasttargetpos.xy).length()<2*m){SquadSmkWalkStop(2);return false;}
			if(level.time>=squadsmkwalktil){SquadSmkWalkStop(3);return false;}
			return SquadSmkWalkTic(meleestate,missilestate,flags,speedmult);
		}
		bool blk=!targetinsight&&checksight(target)&&SquadSmoke.Blocks(self,target);
		if(blk!=squadsmkblk){
			squadsmkblk=blk;
			if(blk&&level.time-squadsmksaw<=TICRATE*10)SquadAILog.Mob(self,String.Format("loses you in the smoke (saw you %.1f s ago, morale band %d)",(level.time-squadsmksaw)/35.,SquadMood()));
		}
		if(!blk)return false;
		bool hunt=sqai_smokehunt&&target.player&&SquadSmoke.Wounded(target)&&(level.time-squadsmkwsaw<=TICRATE*10||SquadSmokeWoundHit());
		if(!hunt&&level.time-squadsmksaw>TICRATE*5)return false;
		bool walker=!(self is "SniperMarine"||self is "BFGMarine"); //these hold their ground
		if(hunt&&walker)return SquadSmkWalkGo(2,meleestate,missilestate,flags,speedmult);
		int mood=SquadMood();
		if(mood<=1&&walker&&level.time>=squadsmkroll){
			squadsmkroll=level.time+TICRATE*5;
			if(SquadAI.Roll(mood?sqai_smokewalk1:sqai_smokewalk0))return SquadSmkWalkGo(1,meleestate,missilestate,flags,speedmult);
			SquadAILog.Mob(self,String.Format("won't walk into the smoke: rolled no (%.1f in 10, again in 5 s)",mood?sqai_smokewalk1:sqai_smokewalk0));
		}
		if(mood>=2&&level.time>=squadsmkboom){
			squadsmkboom=level.time+TICRATE*3;
			if(!SquadAI.Roll(sqai_smokeboom))SquadAILog.Mob(self,String.Format("no explosive into the smoke: rolled no (%.1f in 10, again in 3 s)",sqai_smokeboom));
			else if(SquadSmokeBoom())return true;
		}
		if(level.time>=squadsmkshot&&!(self is "BFGMarine")){
			squadsmkshot=level.time+TICRATE;
			if(SquadAI.Roll(sqai_smokeshot)&&SquadCfLine()){ //covering fire's shot: at your last spot, sprayed round it
				A_FaceLastTargetPos(180,gunheight,lasttargetheight*0.7);
				A_ThrowOffAim(3);
				SquadAILog.Mob(self,"bursts into the smoke at your last spot");
				if(FindState("shoot"))setstatelabel("shoot");else setstatelabel(missilestate);
				return true;
			}
		}
		return false;
	}
	bool SquadSmokeWoundHit(){let h=SquadMoraleHandler.Get();return h&&h.pwoundmar&&level.time-h.pwoundmar<=TICRATE*20;} //a marine's hit wounded you lately
	bool SquadSmkWalkGo(int why,statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		squadsmkwalk=why;squadsmkwalkend=0;squadsmkwalktil=level.time+TICRATE*20;
		SquadAILog.Mob(self,String.Format("walks into the smoke to your last spot %d,%d,%d (%.1f m)",int(lasttargetpos.x),int(lasttargetpos.y),int(lasttargetpos.z),level.Vec2Diff(pos.xy,lasttargetpos.xy).length()/HDCONST_ONEMETRE));
		squadholdtil=-1;squadtc=0;SquadFlStop();
		movepos.xy=lasttargetpos.xy;
		return SquadSmkWalkTic(meleestate,missilestate,flags,speedmult);
	}
	bool SquadSmkWalkTic(statelabel meleestate,statelabel missilestate,int flags,double speedmult){ //HD's chase at walking speed toward your last spot (as a rush steers, no sprint)
		if(!(level.time%20))movepos.xy=lasttargetpos.xy;
		super.A_HDChase(meleestate,missilestate,flags,speedmult);
		squadwndknown=lasttargetpos;
		return true;
	}
	//shaken/broken explosives at your last spot through the smoke: GL/rocket (the explosive follow-up shot), else a frag; 8 m+ away, teammates clear
	bool SquadSmokeBoom(){
		double m=HDCONST_ONEMETRE;vector3 spot=lasttargetpos;
		double d=level.Vec2Diff(pos.xy,spot.xy).length();
		if(d<8*m){SquadAILog.Mob(self,String.Format("no explosive into the smoke: your last spot %.1f m away (under 8 m)",d/m));return false;}
		let op=HDOperator(self);
		if(op&&!squadboomat&&!(self is "ThunderMarine")&&(op.wep==HDOperator.HDMW_ROCKET?op.gunloaded>0:op.glloaded)&&!SquadBlastTeam(spot,sqai_teamgl*m)){
			squadboomat=level.time+10;
			SquadAILog.Mob(self,"explosive shot into the smoke at your last spot");
			return true;
		}
		string skip=squadnadeat?"already winding up a frag":SquadHas("HDFragGrenadeAmmo")<1?"no frags or loaded launcher":d>sqai_campmax*m?String.Format("your last spot %.1f m away (frag reach %.0f m)",d/m,sqai_campmax)
			:SquadBlastTeam(spot,sqai_teamfrag*m)?"a teammate is near your last spot":!SquadArcClear(spot,true)?"no frag arc to your last spot":"";
		if(skip!=""){SquadAILog.Mob(self,"no explosive into the smoke: "..skip);return false;}
		SquadAILog.Mob(self,"frag into the smoke at your last spot");
		return SquadNadeWind(spot);
	}
	//shaken/broken (not fleeing, not hunting you wounded): its next step would be into a cloud = holds where it is
	bool SquadSmokeShy(){
		squadsmkshy=false;
		if(squadsmkwalk||squadwndstate||squadfb||!SquadSmoke.Any()||SquadMood()<2)return false;
		double m=HDCONST_ONEMETRE;
		if(SquadSmoke.InCloud(pos+(0,0,m)))return false; //already inside: let it walk out
		for(int i=0;i<2;i++){
			vector2 dv=i?level.Vec2Diff(pos.xy,targetinsight&&target?target.pos.xy:lasttargetpos.xy):vel.xy;
			double l=dv.length();
			if(l<(i?m:0.3))continue;
			vector2 xy=pos.xy+dv/l*1.5*m;
			if(SquadSmoke.InCloud((xy,pos.z+m))){squadsmkshy=true;return true;}
		}
		return false;
	}
}
class SquadHeldSmoke:SquadHeldFrag{states{spawn:SQSG A -1;stop;}} //the smoke can in a marine's hand
