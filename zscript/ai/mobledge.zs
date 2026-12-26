// Ledge aiming for HD's own monsters (every HDMobBase that is not one of the Squad Tactics marines, which have SquadSidestep).
// A monster that sees its target while its gun line hits the lip of the ledge it stands on (the gun is lower than the eyes)
// walks up to 3 m toward the target, on the same floor, to the first spot where the gun line clears, and shoots from there.
// No such spot = it holds fire while something solid blocks the gun line, and HD's chase moves it on.
// Called from A_HDChase right before its attack check (build.py MOB_LEDGE). Off (sqai_mobledge) = HD's own chase.
extend class HDMobBase{
	vector2 squadmlspot; //spot it is walking to
	int squadmltil,squadmlno,squadmlat; //walking there until / no clear spot: HD's own chase until / its last step there (level.time)
	double squadmlhit; //how far from the gun the last blocked line was stopped (map units)
	bool SquadMobLineClear(vector3 from){ //nothing solid but actors between a gun there and the target's chest
		let tr=SquadAllyTracer(new("SquadAllyTracer"));
		tr.me=self;tr.want=target;
		vector3 dd=level.Vec3Diff(from,target.pos+(0,0,target.height*0.6));
		double l=dd.length();
		if(l<1)return true;
		if(!tr.Trace(from,level.PointInSector(from.xy),dd/l,l,0)||tr.results.HitType==TRACE_HitActor&&!SquadAI.Prop(tr.results.HitActor,target))return true;
		squadmlhit=tr.results.Distance;
		return false;
	}
	vector3 SquadMobGun(){ //the Cyberdemon's cannon sits higher than HD's default gun height
		vector3 g=SquadGunPos();
		if(self is "SatanRobo")g.z=missileheight;
		return g;
	}
	bool SquadMobLedgeSpot(){
		vector2 to=level.Vec2Diff(pos.xy,target.pos.xy);
		if(to==(0,0))return false;
		to=to.unit();
		vector3 gun=SquadMobGun();
		double mdoh=maxdropoffheight,m=HDCONST_ONEMETRE;
		maxdropoffheight=maxstepheight;
		bool found=false;
		for(double d=0.5*m;d<=3*m+0.01;d+=0.5*m){
			vector2 c=pos.xy+to*d;
			double fz=getzat(c.x,c.y,0,GZF_ABSOLUTEPOS);
			if(abs(fz-pos.z)>maxstepheight||!checkmove(c,PCM_DROPOFF))break; //the edge, a wall or somebody in the way: no farther
			if(!SquadMobLineClear((c+gun.xy,fz+gun.z)))continue;
			squadmlspot=c;found=true;break;
		}
		maxdropoffheight=mdoh;
		return found;
	}
	//the Spider Mastermind also attacks from its roaming states, past A_HDChase: no attack while it sees its target over a blocked gun line
	bool SquadMobLedgeBar(){
		return sqai_mobledge&&target&&target.health>0&&checksight(target)&&!SquadMobLineClear(pos+SquadMobGun())&&squadmlhit<1024;
	}
	//2 = took a step to clear its gun line, this chase call is done; 1 = hold fire; 0 = HD's own chase
	int SquadMobLedge(statelabel missilestate,int flags,double speedmult){
		if(
			!sqai_mobledge||!missilestate||!targetinsight||!target||target==goal||target.health<1
			||flags&(CHF_DONTMOVE|CHF_FLEE|CHF_WANDER)||bfloat||bfrightened
			||pos.z>floorz||maxtargetrange&&lasttargetdist>=maxtargetrange
			||SquadLadder.IsMarine(self)||!findstate(missilestate)
		)return 0;
		if(SquadMobLineClear(pos+SquadMobGun())){squadmltil=0;return 0;}
		int hold=squadmlhit<1024; //the range of HD's own clear-shot check, which aims too high for tall guns; read before the spot search traces again
		if(level.time<squadmlno)return hold;
		if(level.time-squadmlat>TICRATE)squadmltil=0; //lost sight, got hurt or did something else on the way: that walk is over, looks for a spot from here
		vector2 to=level.Vec2Diff(pos.xy,squadmlspot);
		if(squadmltil&&level.time>=squadmltil||(!squadmltil||to.length()<4)&&!SquadMobLedgeSpot()){ //stuck on the way, or no spot clears it
			SquadAILog.Every(self,"ledge",20,squadmltil?"ledge: stuck on the way to a clear spot":hold?"ledge: no spot clears its gun line, holds fire":"ledge: no spot clears its gun line, goes on with its chase");
			squadmltil=0;squadmlno=level.time+TICRATE*3;
			return hold;
		}
		if(!squadmltil){
			squadmltil=level.time+TICRATE*4;
			SquadAILog.Every(self,"ledgego",10,String.Format("ledge: steps %.1f m to clear its gun line",level.Vec2Diff(pos.xy,squadmlspot).length()/HDCONST_ONEMETRE));
		}
		squadmlat=level.time;
		to=level.Vec2Diff(pos.xy,squadmlspot);
		double l=to.length();
		if(l>0)vel.xy=to/l*min(vel.xy.length()+speed*speedmult*0.16,l*0.09); //HD's own push per chase call, eased in so it stops at the spot
		angle+=clamp(deltaangle(angle,angleto(target)),-20,20);
		return 2;
	}
}
