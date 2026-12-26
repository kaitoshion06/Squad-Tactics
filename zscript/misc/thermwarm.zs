// Thermal goggles, flat look (sqai_thermglow off): fires that keep burning warm the floor under them and walls close
// by. A soft round patch (thermart.py SQWP, warm surface key in shaders/squadthermal.fp) about 1 m across on the floor
// under the fire and on each wall within 1.5 m, hottest at the middle and fading to wall temperature at the edge.
// Heat builds like real life: a new fire warms its patches over 20 s, they stay warm 60 s after it goes out or moves
// away; fires already burning when the map starts are warm from the start. Projectiles, explosions and flashes warm
// nothing (they don't stay put 3 s). Runs whenever sqai_thermal is on, so the heat is there before you switch the
// goggles over. Co-op: sources and patches are the same on every PC; only drawing follows this PC's own goggles.
class SquadWarmHandler:EventHandler{
	array<actor> srcs;  // fires making patches (never removed during a map, so patch indexes stay put)
	array<double> srcx,srcy,srcz;  // where its current patches were built
	array<int> srcset;  // current patch set (a fire that moved gets a new set, the old one cools)
	array<actor> pend;  // other hot things: become a source once they stayed put 3 s
	array<double> pendx,pendy;
	array<int> pendtic;
	array<SquadWarmPatch> pats;
	bool wason;  // sqai_thermal was on last time (switched on during a map: the map's fires are looked for again)
	bool show;  // this PC's own goggles are on thermal with the flat look (drawing only)

	const HEATUP=20*TICRATE;
	const COOLDOWN=60*TICRATE;

	static bool Burning(actor a){
		if(!a)return false;
		if(a is "HDFireCan")return a.health>0;
		if(!PortableLiteAmp.SquadIsHot(a))return false;
		return !Inventory(a)||!Inventory(a).owner;
	}

	override void WorldThingSpawned(WorldEvent e){
		let a=e.thing;
		if(!a||!sqai_thermal)return;
		if(PortableLiteAmp.SquadIsFire(a)&&!(a is "HDFire")||a is "HDFireCan"){
			AddSource(a,level.maptime<2);
			return;
		}
		if(a.bmissile||a.bsolid||a.bismonster||a is "SquadWarmPatch"||!PortableLiteAmp.SquadIsHot(a))return;
		pend.push(a);pendx.push(a.pos.x);pendy.push(a.pos.y);pendtic.push(level.maptime);
	}

	// Map fires (in case some spawned before this handler): burning since before the map, warm from the start.
	override void WorldLoaded(WorldEvent e){
		if(e.IsSaveGame||e.IsReopen)return;
		wason=sqai_thermal;
		if(wason)MapFires();
	}
	void MapFires(){
		let it=ThinkerIterator.Create("Actor",Thinker.STAT_DEFAULT);
		actor a;
		while(a=actor(it.Next()))if(PortableLiteAmp.SquadIsFire(a)&&!(a is "HDFire")||a is "HDFireCan")AddSource(a,true);
	}

	void AddSource(actor a,bool already){
		if(srcs.find(a)<srcs.size())return;
		srcs.push(a);srcx.push(a.pos.x);srcy.push(a.pos.y);srcz.push(a.pos.z);srcset.push(0);
		Build(srcs.size()-1,already?1.:0.);
	}

	override void WorldTick(){
		if(!(level.maptime&3)){
			let mo=players[consoleplayer].mo;  // drawing only, never game state
			let amp=mo?PortableLiteAmp(mo.FindInventory("PortableLiteAmp")):null;
			show=amp&&amp.squadthermon&&!amp.SquadOpt('sqai_thermglow');
		}
		if(!(level.maptime%35)){
			if(sqai_thermal&&!wason)MapFires();
			wason=sqai_thermal;
			for(int i=pend.size()-1;i>=0;i--){
				let a=pend[i];
				bool moved=a&&(abs(a.pos.x-pendx[i])>8||abs(a.pos.y-pendy[i])>8);
				if(moved){pendx[i]=a.pos.x;pendy[i]=a.pos.y;pendtic[i]=level.maptime;}
				if(!a||!Burning(a)){pend.delete(i);pendx.delete(i);pendy.delete(i);pendtic.delete(i);continue;}
				if(level.maptime-pendtic[i]>=3*TICRATE){
					AddSource(a,false);
					pend.delete(i);pendx.delete(i);pendy.delete(i);pendtic.delete(i);
				}
			}
			for(int i=0;i<srcs.size();i++){
				let a=srcs[i];
				if(!Burning(a))continue;
				if((a.pos.xy-(srcx[i],srcy[i])).length()>16||abs(a.pos.z-srcz[i])>(a is "HDFloatingSkull"?64:16)){ //the floating skull rock bobs up and down
					double w=0; //the rock also drifts by itself: the floor beside it is warm already (not after a shove)
					if(a is "HDFloatingSkull"&&(a.pos.xy-(srcx[i],srcy[i])).length()<32)
						for(int k=0;k<pats.size();k++)if(pats[k]&&pats[k].src==i&&pats[k].set==srcset[i])w=max(w,pats[k].warm);
					srcx[i]=a.pos.x;srcy[i]=a.pos.y;srcz[i]=a.pos.z;srcset[i]++;
					Build(i,w);
				}
			}
		}
		if(level.maptime&3)return;
		for(int i=pats.size()-1;i>=0;i--){
			let p=pats[i];
			if(!p){pats.delete(i);continue;}
			int s=p.src;
			bool heat=Burning(srcs[s])&&srcset[s]==p.set;
			p.warm=clamp(p.warm+(heat?4./HEATUP:-4./COOLDOWN),0.,1.);
			if(p.warm<=0&&!heat){p.Destroy();pats.delete(i);continue;}
			int f=int(p.warm*p.str*8+0.5);
			p.frame=clamp(f-1,0,7);
			p.A_SetRenderStyle(1.,show&&f>0?STYLE_Normal:STYLE_None);
		}
	}

	// Patches for source i at its spot: floor under it (if it sits within 1 m of the floor) and walls within 1.5 m.
	void Build(int i,double warm){
		let a=srcs[i];
		double m=HDCONST_ONEMETRE;
		double up=a.pos.z-a.floorz;
		if(up<m)Patch(i,(a.pos.xy,a.floorz+0.4),0,true,warm,1.-up/m*0.5);
		double hz=a.pos.z+max(4.,a.height*0.6);  // flame height
		array<double> doneX,doneY;
		let it=BlockLinesIterator.Create(a,1.5*m);
		while(it.Next()){
			let ln=it.curline;
			vector2 v1=ln.v1.p,dl=ln.delta;
			double ll=dl dot dl;
			if(ll<1)continue;
			double t=clamp(((a.pos.xy-v1) dot dl)/ll,0.,1.);
			vector2 p=v1+dl*t;
			double d=(a.pos.xy-p).length();
			if(d>1.5*m)continue;
			int side=level.PointOnLineSide(a.pos.xy,ln);
			if(side==0?!ln.frontsector:!ln.backsector)continue;
			// the wall face beside the fire: a one-sided wall, or on a two-sided line the step up (far floor higher)
			// or the overhang (far ceiling lower), if it reaches the fire's height (its foot to half a metre over the flame)
			let nr=side==0?ln.frontsector:ln.backsector;
			double fb=nr.floorplane.ZatPoint(p),ft=nr.ceilingplane.ZatPoint(p);
			if(ln.backsector&&ln.frontsector){
				let far=side==0?ln.backsector:ln.frontsector;
				double ff=far.floorplane.ZatPoint(p),fc=far.ceilingplane.ZatPoint(p);
				if(ff>fb+2&&ff>a.pos.z)ft=ff;
				else if(fc<ft-2&&fc<hz+0.5*m)fb=fc;
				else continue;
			}
			if(ft-fb<2)continue;
			double sy=min(1.,(ft-fb)/m);
			double pz=sy<1.?(fb+ft)/2:clamp(hz,fb+m/2,ft-m/2);
			bool near=false;
			for(int k=0;k<doneX.size();k++)if((p-(doneX[k],doneY[k])).length()<0.5*m){near=true;break;}
			if(near)continue;
			doneX.push(p.x);doneY.push(p.y);
			vector2 n=(dl.y,-dl.x)/sqrt(ll);  // right of the line = front side
			if(side==1)n=-n;
			Patch(i,(p+n*(0.5+0.1*doneX.size()),pz),atan2(n.y,n.x),false,warm,1.-d/(1.5*m)*0.6,sy);
		}
	}

	void Patch(int i,vector3 at,double ang,bool floor,double warm,double str,double sy=1.){
		let p=SquadWarmPatch(Actor.Spawn("SquadWarmPatch",at,ALLOW_REPLACE));
		if(!p)return;
		p.src=i;p.set=srcset[i];p.warm=warm;p.str=clamp(str,0.,1.);
		p.angle=ang;
		if(floor)p.bflatsprite=true;else p.bwallsprite=true;
		double sc=HDCONST_ONEMETRE/32.;
		p.scale=(sc,sc*sy);  // squashed to fit a low step or overhang
		p.A_SetRenderStyle(1.,STYLE_None);
		pats.push(p);
	}
}

// One warm patch; the handler sets its warmth and frame (A-H = 1/8 to 8/8 strength) every 4 tics.
class SquadWarmPatch:Actor{
	int src,set;
	double warm,str;
	default{
		+nointeraction +noblockmap +nogravity +bright +notonautomap +dontsplash
		radius 1;height 1;
	}
	override void Tick(){}
	states{
	spawn:
		SQWP ABCDEFGH -1;
		stop;
	}
}
