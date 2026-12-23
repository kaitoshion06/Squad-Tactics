// Thunder Buster blast zaps: a detonator blast leaves a LingeringThunder that zaps anything in sight around it for
// several seconds. For its own sqai_zapavoid0-1 s after the blast a marine walks out of it, plans its routes round it
// and chases you round it by route; after that it ignores that blast.
class SquadZapHandler:EventHandler{
	array<Actor> zones;array<int> born;
	array<Actor> tz,tm;array<int> te;array<bool> tl; //per marine and zone: until when it keeps out, logged yet
	static SquadZapHandler Get(){return SquadZapHandler(EventHandler.Find("SquadZapHandler"));}
	override void WorldThingSpawned(WorldEvent e){
		if(e.Thing&&e.Thing is "LingeringThunder"){zones.push(e.Thing);born.push(level.time);}
	}
	override void WorldTick(){
		if(sqai_zapavoid){ //chase steps and rushes move by velocity: cut the part carrying a marine into a zone it keeps out of
			int young=int(max(sqai_zapavoid0,sqai_zapavoid1)*TICRATE);
			for(int i=0;i<zones.size();i++){
				let z=zones[i];
				if(!z||level.time-born[i]>young)continue;
				let it=BlockThingsIterator.CreateFromPos(z.pos.x,z.pos.y,z.pos.z,160,96+(z.stamina>>2)+96,false);
				while(it.Next()){
					let m=HDMobBase(it.thing);
					if(!m||m.vel.xy dot m.vel.xy<0.01||!SquadZap.On(m)||!SquadZap.Holds(z,m.pos+(m.vel.xy*3,0),m.radius+16)||Slot(i,m)<0)continue;
					vector2 d=level.Vec2Diff(m.pos.xy,z.pos.xy);double l=d.length();
					if(l<1)continue;
					d/=l;double into=m.vel.xy dot d;
					if(into>0)m.vel.xy-=d*into;
				}
			}
		}
		if(level.time%TICRATE)return;
		for(int i=zones.size()-1;i>=0;i--)if(!zones[i]||level.time-born[i]>TICRATE*30){zones.delete(i);born.delete(i);}
		for(int i=te.size()-1;i>=0;i--)if(!tz[i]||!tm[i]||level.time>te[i]){tz.delete(i);tm.delete(i);te.delete(i);tl.delete(i);}
	}
	//this marine's timer for zone i (rolled on first ask); -1 = it no longer cares
	int Slot(int i,Actor m){
		let z=zones[i];
		for(int k=0;k<tz.size();k++)if(tz[k]==z&&tm[k]==m)return level.time<=te[k]?k:-1;
		int end=born[i]+SquadAI.Secs(sqai_zapavoid0,sqai_zapavoid1);
		if(level.time>end)return -1;
		tz.push(z);tm.push(m);te.push(end);tl.push(false);
		return tz.size()-1;
	}
}

class SquadZap play{
	static const double TURNS[]={0,45,-45,90,-90,135,-135}; //walk-out tries: straight away, then the sides
	//spot p (feet) is where zone z can zap: in reach, not far above/below, clear line to it
	static bool Holds(Actor z,vector3 p,double pad){
		vector3 d=level.Vec3Diff(z.pos,p);
		double r=96+(z.stamina>>2)+pad;
		if(d.xy.length()>=r||abs(d.z)>96)return false;
		double l=d.length();
		if(l<1)return true;
		vector3 a=z.pos+(0,0,8);vector3 dd=level.Vec3Diff(a,p+(0,0,32));l=dd.length();
		if(l<1)return true;
		let t=new("SquadWireTracer");
		return !t.Trace(a,level.PointInSector(a.xy),dd/l,l,0,ignoreAllActors:true)||t.results.Distance>=l-2;
	}
	//the zone at p that m still keeps out of (its slot in the handler), else -1
	static int At(SquadZapHandler h,Actor m,vector3 p,out Actor zone){
		for(int i=0;i<h.zones.size();i++){
			let z=h.zones[i];
			if(!z||!Holds(z,p,m.radius+16))continue;
			int k=h.Slot(i,m);
			if(k>=0){zone=z;return k;}
		}
		return -1;
	}
	static bool On(Actor m){
		return sqai_zapavoid&&m&&m.health>0&&SquadLadder.IsMarine(m);
	}
	//route walker: its next step (where it's moving) would go into a zone it keeps out of that is newer than its route = plans again
	static bool Ahead(Actor m,int asked){
		if(!On(m))return false;
		let h=SquadZapHandler.Get();
		if(!h||!h.zones.size())return false;
		Actor z;
		if(At(h,m,m.pos,z)>=0)return false; //already inside: walks out (Chase)
		double l=m.vel.xy.length();
		if(l<0.3)return false;
		vector2 v=m.pos.xy+m.vel.xy/l*1.5*HDCONST_ONEMETRE;
		int k=At(h,m,(v,m.pos.z),z);
		if(k<0)return false;
		int b=h.born[h.zones.find(z)];
		if(b<asked)return false; //its route already goes round it
		SquadAILog.Mob(m,String.Format("thunder zaps: a new blast on its route, plans round it (%.1f s)",(h.te[k]-level.time)/double(TICRATE)));
		return true;
	}
	//from SquadGas.Chase (HD's chase hook + our marines' chase): 2 = walking out of a zone (nothing else this step), 0 = nothing
	static int Chase(HDMobBase m,double speedmult){
		if(!On(m))return 0;
		let h=SquadZapHandler.Get();
		if(!h||!h.zones.size())return 0;
		Actor z;int k=At(h,m,m.pos,z);
		if(k<0)return 0;
		if(!h.tl[k]){h.tl[k]=true;SquadAILog.Mob(m,String.Format("thunder zaps: walks out for %.1f s",(h.te[k]-level.time)/double(TICRATE)));}
		vector2 o=level.Vec2Diff(z.pos.xy,m.pos.xy);
		double a0=o.length()<1?m.angle+180:atan2(o.y,o.x);
		double sp=max(1,m.speed)*speedmult;
		for(int i=0;i<7;i++){
			double a=a0+SquadZap.TURNS[i];
			if(m.TryMove(m.pos.xy+Actor.AngleToVector(a,sp),false)){m.angle+=clamp(Actor.deltaangle(m.angle,a),-30,30);break;}
		}
		return 2;
	}
	//the straight walk a->b passes through a zone m keeps out of (one it stands in doesn't count: it walks out of that one)
	static bool OnLine(Actor m,vector2 a,vector2 b){
		if(!On(m))return false;
		let h=SquadZapHandler.Get();
		if(!h||!h.zones.size())return false;
		for(int i=0;i<h.zones.size();i++){
			let z=h.zones[i];
			if(!z||abs(z.pos.z-m.pos.z)>96)continue;
			double r=96+(z.stamina>>2)+m.radius+16;
			if(level.Vec2Diff(z.pos.xy,a).length()<r||SegDist(z.pos.xy,a,b)>=r||h.Slot(i,m)<0)continue;
			return true;
		}
		return false;
	}
	static double SegDist(vector2 c,vector2 a,vector2 b){
		vector2 ab=level.Vec2Diff(a,b),ac=level.Vec2Diff(a,c);double l2=ab dot ab;
		double t=l2<1?0:clamp((ac dot ab)/l2,0,1);
		return (ac-ab*t).length();
	}
}

//route searches for a marine: links through a blast zone it keeps out of are skipped (not one it stands in, nor one round its goal)
extend class SquadRouteHandler{
	transient array<double> zcx,zcy,zcr;
	void ZapLoad(SquadRoute r){
		zcx.clear();zcy.clear();zcr.clear();
		let m=r.who;
		if(r.keepr>0){
			double rr=min(r.keepr,min(level.Vec2Diff(r.keepat,r.from).length(),level.Vec2Diff(r.keepat,r.to).length())-8);
			if(rr>0){zcx.push(r.keepat.x);zcy.push(r.keepat.y);zcr.push(rr);}
		}
		FireLoad(r); //harmful lingering fire shares the route exclusion circles (firezone.zs)
		if(!SquadZap.On(m))return;
		let h=SquadZapHandler.Get();
		if(!h)return;
		for(int i=0;i<h.zones.size();i++){
			let z=h.zones[i];
			if(!z||abs(z.pos.z-m.pos.z)>96)continue;
			double rr=96+(z.stamina>>2)+m.radius+16;
			if(level.Vec2Diff(z.pos.xy,r.from).length()<rr||level.Vec2Diff(z.pos.xy,r.to).length()<rr||h.Slot(i,m)<0)continue;
			zcx.push(z.pos.x);zcy.push(z.pos.y);zcr.push(rr);
		}
	}
	bool ZapLink(int p,int n,SquadRoute r){
		vector2 b=n==sgoal?r.to:(px[n],py[n]);
		if(ZapSeg(spar[p]<0&&svia[p]==-1?r.from:(px[p],py[p]),b))return true;
		if(n==sgoal)return false;
		double h=psz[n]*0.5; //the walk crosses into patch n anywhere on its border: no part of it within reach
		for(int i=0;i<zcx.size();i++)if(level.Vec2Diff((zcx[i],zcy[i]),b).length()<zcr[i]+h)return true;
		return false;
	}
	bool ZapSeg(vector2 a,vector2 b){ //also keeps the finished route's straight cuts (Build) out of them
		for(int i=0;i<zcx.size();i++)if(SquadZap.SegDist((zcx[i],zcy[i]),a,b)<zcr[i])return true;
		return false;
	}
}
