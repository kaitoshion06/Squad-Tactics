//Route map: walkable patches for any map, built at runtime after the map loads (no per-map prep), spread over tics.
//Route search (A*, queued, per-tic budget) + SquadRouteWalker that walks a marine along the result. Every SRW_* plan walks by it.
//Grid of 128-unit cells; a square no wall-like line crosses = one patch, else split in four down to minsz.
//Links between touching patches follow the marine step/drop/headroom rules; doors and lifts get dynamic links
//(checked by sector height when a route is asked for). Transient: never in savegames, rebuilt after a load.
class SquadRouteHandler:EventHandler{
	const RT_CELL=128;
	const RT_RAD=10; //wall clearance for a link (marine radius 14, less because patch centres sit on a grid)
	const RT_H=56; //headroom a route needs (player height): a taller marine (HD scales them 0.9-1.1: up to 59.4) is cut to this while it walks one (SquadHeightCap)
	const RT_STEP=30; //HDOperator maxstepheight
	const RT_CLIMB=64; //marine wall climb while chasing (SquadClimbWall; Vulcanette/Rocket/BFG 48)
	const RT_DROP=64; //deepest one-way drop link (HDOperator maxdropoffheight)
	const RT_BUDGET=2.0; //ms of build work per tic
	//co-op: every machine must do the same work each tic, so the budget counts work instead of the clock: units of about one
	//microsecond on a mid PC (measured on a 63-marine map), RT_BUDGET ms worth per tic. Per budget check: search step, then build stages 1-6;
	//a Reach (door/lift timing walk) adds RT_WREACH per patch it visited
	static const double RT_WSTAGE[]={1.,0.06,0.08,3.,5.5,0.35,0.04};
	const RT_WREACH=5.1;
	//line flags
	const LF_HARD=1; //wall for clearance: one-sided, blocking, step too high or too low a gap
	const LF_BLOCK=2; //can't be crossed
	const LF_PASS=4; //same flat floor and room both sides: ignored
	const LF_MOVE=8; //a side can move (door, lift): heights checked when a route is asked for
	const LF_TRICK=32; //edge of a trick platform (invisible bridge): the same sector on both sides, so the line itself shows no step, yet the floor there is another one
	const LF_ONEWAY=16; //teleporter: can't be crossed from its front (it would send the marine away), the back is a plain crossing (a way off a pad)
	//link flags
	const LK_DROP=1;
	const LK_DYN=2;
	const LK_CLIMB=4; //one-way climb up a ledge
	const LK_TELE=8; //waypoint: a teleporter line (passed only by being sent to the next waypoint)
	const LK_TELEOUT=16; //waypoint: where that teleporter sends it
	const LK_TLINE=128; //steps over a teleporter line from its front as if it were plain floor: only for those whose teleporter setting is off
	const LK_JTAKE=32; //waypoint: take-off spot of a jump/ladder/climb in the route (walked to)
	const LK_JUMP=64; //waypoint: where it lands (passed only by the move itself, SquadRtMove)
	//jumps, ladders, climbs in a route (route plans step 9): from the patch at a ledge line to the patch across/above/below it
	const JK_GAP=1; //gap jump over a pit to a floor at about the same height
	const JK_DROP=2; //jump down a ledge deeper than a walking drop
	const JK_CLIMB=4; //wall climb up to 64 (Vulcanette/Rocket/BFG 48)
	const JK_SAWUP=8; //chainsaw jump up
	const JK_LADUP=16; //ladder up
	const JK_LADDN=32; //ladder down
	const RT_JR=20; //take-off/landing spots sit this far from the ledge line (biggest marine radius)
	//patch flags
	const PF_EDGE=1; //smallest size with lines through it
	const PF_3D=2; //sector with 3D floors (patches follow its main floor only)
	const PF_TELE=4; //a teleporter starts here (see tlfrom)
	const PF_TELEIN=16; //a teleporter comes out here
	const PF_JUMP=8; //a jump/ladder/climb starts here (jhead)
	//line activations: pressed / walked over
	const TRIG_USE=1874; //SPAC_Use|UseThrough|UseBack|MUse|Push|MPush
	const TRIG_CROSS=133; //SPAC_Cross|MCross|AnyCross
	const RT_WAITCOST=96; //door/lift moving now: wait for it
	const RT_RUNPT=4.64; //marine run speed, units per tic (speed 16 x 0.29)
	const RT_TRIPMAX=3000; //farthest walk from a switch back to its door/lift (81 m)

	transient int minsz,stage,it,sub;
	transient double ox,oy;transient int gw,gh;
	transient array<int> lflag;transient array<bool> smove; //per sector: can move (tagged, or behind a line with an action = manual door)
	transient array<int> ccount,cstart,clines; //per cell: lines touching it = clines[cstart[c] .. cstart[c]+ccount[c]-1]
	transient array<int> pfirst,pnum; //per cell: its patches
	transient array<double> px,py,pz,pc;transient array<int> psz,psec,pflag,pgrp;transient array<double> garea;
	transient array<int> lkfirst,lknum,lkto,lkflag;
	transient array<int> uf,gsize;transient array<bool> glive;
	transient double buildms,maxslice,t0;transient int buildtics,ngroups,nlivegrp,nlive,nlivelinks,ndrop,ndyn,nclimb,biggest;
	transient bool done;
	transient array<int> tfirst,tpline,tpnext; //switches/door lines per moving sector: tpline[q] for q=tfirst[sector], tpnext[q]...
	transient array<int> tlfrom,tlto,tlline;transient array<double> tlx,tly,tdx,tdy; //teleporters: from patch (front side), to patch, line, line middle, destination
	transient array<int> banl,banto; //lines a marine failed to use: skipped till banto
	const RT_CACHESZ=131072; //open-addressed cache capacity (power of 2; ZScript 4.5 has no Map)
	transient array<int> ckk;transient array<double> ckv; //walk length from a switch (line ti) to the patch p before its door, key ti*patches+p (-1 = not in time)
	transient array<int> ckp,ckl,passl; //ckp: where in ckl the doors start that only happened to be open on that walk (0 = none), -1 ends each list; passl: those of the walk being measured
	transient array<int> jfrom,jto,jkind,jhead,jnext,gj;transient array<double> jmx,jmy,jax,jay,jbx,jby,jaz,jbz,jw;transient int jline0;
	//jumps: from/to patch, kind, per patch first jump + next (jhead/jnext), the ledge line spot, take-off spot + floor, landing spot + floor, gap width;
	//gj: per walking group, its group once jumps join groups (different = no route even with jumps)
	//garea: per walking group, the sum of its patch areas (psz*psz, map units squared): the platform's usable area for crowding
	//platform crowding census scratch (CrowdCount / CrowdFull): total + what makes it up
	transient int cnPres,cnRoute,cnClimb,cnTotal,cnCap,cnSelf,cnGroup;transient double cnArea;
	//one ladder per platform pair: ladders seen this tic, for LadEdgeOpen during route searches
	transient int ladct;transient array<SquadLadder> ladcs;
	transient int why,whyline; //last Walk refusal (tests): 1 wall too close, 2 no room at the start, 3 blocking line, 4 step/drop/headroom at a line, 5 step/drop/headroom at the end

	static SquadRouteHandler Get(){return SquadRouteHandler(EventHandler.Find("SquadRouteHandler"));}
	override void WorldLoaded(WorldEvent e){Start(32);}

	void Start(int msz){
		minsz=msz;rstep=RT_STEP;stage=1;it=0;sub=0;done=false;tfree=false;buildms=0;maxslice=0;buildtics=0;
		if(cur){cur.state=0;cur=null;}sg.clear();spar.clear();sst.clear();sclo.clear();cstamp.clear();
		lflag.clear();ccount.clear();cstart.clear();clines.clear();pfirst.clear();pnum.clear();
		px.clear();py.clear();pz.clear();pc.clear();psz.clear();psec.clear();pflag.clear();pgrp.clear();garea.clear();
		ladct=-1;ladcs.clear();
		lkfirst.clear();lknum.clear();lkto.clear();lkflag.clear();uf.clear();gsize.clear();glive.clear();
		tfirst.clear();tpline.clear();tpnext.clear();tlfrom.clear();tlto.clear();tlline.clear();tlx.clear();tly.clear();tdx.clear();tdy.clear();
		hears.clear();hstep=null;for(int i=0;i<MAXPLAYERS;i++)hroom[i]=null; //walking distances over the old map
		ways.clear();wstage=0;clit=0;banl.clear();banto.clear();ckk.clear();ckv.clear();ckl.clear();svia.clear();xcst.clear();ikk.clear();ikf.clear();ikd.clear();ikx.clear();dynm.clear();dxl.clear();ikr.clear();ikw.clear();
		jln.clear();jfrom.clear();jto.clear();jkind.clear();jhead.clear();jnext.clear();gj.clear();jmx.clear();jmy.clear();jax.clear();jay.clear();jbx.clear();jby.clear();jaz.clear();jbz.clear();jw.clear();
		for(int i=0;i<level.sectors.size();i++)tfirst.push(-1);
		double x0=1e9,y0=1e9,x1=-1e9,y1=-1e9;
		for(int i=0;i<level.vertexes.size();i++){vector2 v=level.vertexes[i].p;x0=min(x0,v.x);y0=min(y0,v.y);x1=max(x1,v.x);y1=max(y1,v.y);}
		ox=floor(x0/RT_CELL)*RT_CELL;oy=floor(y0/RT_CELL)*RT_CELL; //on the map's own grid: walls drawn on it fall on patch borders
		gw=int((x1-ox)/RT_CELL)+1;gh=int((y1-oy)/RT_CELL)+1;
		for(int c=0;c<gw*gh;c++)ccount.push(0);
		smove.clear();
		for(int i=0;i<level.sectors.size();i++){let sc=level.sectors[i];smove.push(sc.CountTags()>0&&sc.GetTag(0)!=0);}
		for(int i=0;i<level.lines.size();i++){let ln=level.lines[i];if(ln.special&&ln.backsector)smove[ln.backsector.Index()]=true;}
		ShapeReset();
	}
	transient double work; //co-op work units used this slice
	bool Over(){
		if(!multiplayer)return MSTimeF()-t0>RT_BUDGET;
		work+=RT_WSTAGE[done?0:clamp(stage,0,6)];
		return work>RT_BUDGET*1000;
	}

	override void WorldTick(){
		if(stage<1&&!done)Start(32); //restored from a savegame: a local handler gets no WorldLoaded, its transient map is empty
		if(done){tfree=!sqai_rttele;QTick();Searches();HearTick();WaysTick();ShapeTick();return;}
		if(stage<1||stage>6)return;
		t0=MSTimeF();work=0;buildtics++;
		while(stage>=1&&stage<=6&&!Over()){
			if(stage==1)StepLines();
			else if(stage==2)StepRaster();
			else if(stage==3)StepPatches();
			else if(stage==4)StepLinks();
			else if(stage==5)StepJumps();
			else StepGroups();
		}
		double ms=MSTimeF()-t0;buildms+=ms;maxslice=max(maxslice,ms);
		if(stage==7)Finish();
	}

	bool Moves(Sector s){return smove[s.Index()];}
	bool IsLift(Sector s){for(int q=tfirst[s.Index()];q>=0;q=tpnext[q])if(TrigKind(level.lines[tpline[q]])>=2)return true;return false;} //its floor moves (doors: only the ceiling)
	//queues (SquadRouteQ): one marine at a time per door/lift switch, one per teleporter, one group at a time per lift ride
	const QK_TELE=1<<22; //key: moving sector (pressing what opens it), teleporter line + QK_TELE, lift sector ridden + QK_RIDE
	const QK_RIDE=2<<22;
	transient array<SquadRouteQ> qs;
	SquadRouteQ Q(int key,bool make=true){
		for(int i=0;i<qs.size();i++)if(qs[i].key==key)return qs[i];
		if(!make)return null;
		let q=new("SquadRouteQ");q.key=key;q.sec=key>=QK_RIDE?key-QK_RIDE:-1;
		if(q.sec>=0){q.z=level.sectors[q.sec].CenterFloor();q.pz=q.z;q.gz=-1e9;}
		qs.push(q);return q;
	}
	void QTick(){
		for(int i=qs.size()-1;i>=0;i--){
			let q=qs[i];q.Update();
			if(!q.w.size()&&(!q.lastmo||SquadRouteQ.Gone(q.lastmo)||(q.lastmo.pos.xy-q.arrive).length()>96))qs.Delete(i);
		}
	}
	//lift s has a queue with someone else in it (waiting, boarding, or a rider not off it yet)
	bool LiftTaken(int s,Actor me){let q=Q(s+QK_RIDE,false);if(!q)return false;for(int i=0;i<q.mo.size();i++)if(q.mo[i]!=me)return true;return false;}
	int LineFlagH(Line ln){ //heights only
		let f=ln.frontsector;let b=ln.backsector;vector2 m=(ln.v1.p+ln.v2.p)*0.5;
		double ff=f.floorplane.ZatPoint(m),bf=b.floorplane.ZatPoint(m);
		return abs(ff-bf)>RT_STEP||min(f.ceilingplane.ZatPoint(m),b.ceilingplane.ZatPoint(m))-max(ff,bf)<RT_H?LF_HARD:0;
	}
	static bool FrontOf(vector2 a,Line ln){vector2 w=a-ln.v1.p;return w.x*ln.delta.y-w.y*ln.delta.x>0;}
	int LineFlag(Line ln){
		let f=ln.frontsector;let b=ln.backsector;
		if(!b||(ln.flags&(Line.ML_BLOCKING|Line.ML_BLOCKEVERYTHING|Line.ML_3DMIDTEX)))return LF_HARD|LF_BLOCK; //monster-blocking lines don't count: a route walker passes them (heights still decide)
		int sp=ln.special;if(sp==74||sp==75)return LF_BLOCK; //exits
		if(TeleSpec(sp))return LF_ONEWAY|(LineFlagH(ln)&LF_HARD); //teleporters only work from the front; usable ones get a teleport link
		int mv=(sp||Moves(f)||Moves(b))?LF_MOVE:0;
		vector2 m=(ln.v1.p+ln.v2.p)*0.5;
		double ff=f.floorplane.ZatPoint(m),bf=b.floorplane.ZatPoint(m);
		double gap=min(f.ceilingplane.ZatPoint(m),b.ceilingplane.ZatPoint(m))-max(ff,bf);
		if(abs(ff-bf)>RT_STEP||gap<RT_H)return LF_HARD|mv;
		if(f==b&&!mv){
			vector2 n=(ln.delta.y,-ln.delta.x).unit()*2;
			if(abs(level.PointInSector(m+n).floorplane.ZatPoint(m+n)-level.PointInSector(m-n).floorplane.ZatPoint(m-n))>RT_STEP)return LF_TRICK;
		}
		if(!mv&&!(ln.flags&Line.ML_BLOCKMONSTERS)&&ff==bf&&!f.floorplane.isSlope()&&!b.floorplane.isSlope()&&!f.Get3DFloorCount()&&!b.Get3DFloorCount())return LF_PASS;
		return mv;
	}
	void StepLines(){
		int n=level.lines.size();
		while(it<n){let ln=level.lines[it];lflag.push(LineFlag(ln));if(TrigKind(ln))AddTrig(it);it++;if(Over())return;}
		it=0;stage=2;
	}
	static bool TeleSpec(int sp){return sp==39||sp==70||sp==71||sp==215;} //Teleport_ZombieChanger, Teleport, Teleport_NoFog, Teleport_Line
	//a line a marine may press/walk over to open a door or move a lift: 0 no, 1 door opens, 2 lift down (and back), 3 lift up (and back), 4 lift up and down for good
	//every repeatable door/lift line counts (Doom, Boom turbo/generalized, MBF: the engine turns them into these specials). Left out: locked, secret, exit and floor lines,
	//and one-shot lines whose door/lift ends up shut for good after the one use (the player could be stuck); one-shot "open and stay open" doors and lifts that keep moving count
	static int TrigKind(Line l){
		int s=l.special;
		if(!s||!(l.activation&(TRIG_USE|TRIG_CROSS))||l.locknumber||(l.flags&Line.ML_SECRET))return 0;
		bool rep=(l.flags&Line.ML_REPEAT_SPECIAL)!=0;
		if(s==11)return 1; //Door_Open: stays open
		if(s==202){int k=l.args[2]&3;return (!l.args[4]&&(k==1||k==0&&rep))?1:0;} //Generic_Door (Boom generalized): open-stay, open-wait-close
		if(s==60||s==61)return 4; //Plat_PerpetualRaise(Lip): keeps moving
		if(s==203&&l.args[3]==4)return 4; //Generic_Lift perpetual
		if(!rep)return 0; //the rest close/return after the one use
		if(s==12||s==105)return 1; //Door_Raise (incl. Boom turbo doors), Door_WaitRaise
		if(s==13||s==14)return l.args[3]?0:1; //Door_LockedRaise, Door_Animated unlocked
		if(s==62||s==206||s==63)return 2; //Plat_DownWaitUpStay(Lip) (incl. Boom blazing lifts), Plat_DownByValue
		if(s==203)return l.args[3]>=1&&l.args[3]<=3?2:3; //Generic_Lift (Boom generalized): 1-3 down-wait-up, 0 up-wait-down by height
		if(s==64||s==65||s==172)return 3; //Plat_UpWaitDownStay, Plat_UpByValue, Plat_UpNearestWaitDownStay
		return 0;
	}
	void AddTrig(int li){
		let ln=level.lines[li];
		if(!ln.args[0]){if(ln.backsector)AddTrigTo(li,ln.backsector.Index());return;} //tag 0 = the door/lift behind the line (the tag iterator gives nothing for it)
		let si=level.CreateSectorTagIterator(ln.args[0],ln);int s;
		while((s=si.Next())>=0)AddTrigTo(li,s);
	}
	void AddTrigTo(int li,int s){
		tpline.push(li);tpnext.push(tfirst[s]);tfirst[s]=tpline.size()-1;smove[s]=true;
	}

	//Liang-Barsky step; parallel edges count as inside only strictly (a line along a border doesn't cross the square)
	static bool Clip(double p,double q,out double t0,out double t1){
		if(p==0)return q>0;
		double r=q/p;
		if(p<0){if(r>t1)return false;if(r>t0)t0=r;}
		else{if(r<t0)return false;if(r<t1)t1=r;}
		return true;
	}
	//segment a-b passes through the open square (touching a border or corner doesn't count)
	static bool SegBox(vector2 a,vector2 b,double x0,double y0,double x1,double y1){
		double t0=0,t1=1,dx=b.x-a.x,dy=b.y-a.y;
		if(!Clip(-dx,a.x-x0,t0,t1)||!Clip(dx,x1-a.x,t0,t1)||!Clip(-dy,a.y-y0,t0,t1)||!Clip(dy,y1-a.y,t0,t1))return false;
		return t1-t0>1e-6;
	}
	void Raster(int i,bool fill){
		let ln=level.lines[i];vector2 a=ln.v1.p,b=ln.v2.p;
		int cx0=max(0,int((min(a.x,b.x)-1-ox)/RT_CELL)),cx1=min(gw-1,int((max(a.x,b.x)+1-ox)/RT_CELL));
		int cy0=max(0,int((min(a.y,b.y)-1-oy)/RT_CELL)),cy1=min(gh-1,int((max(a.y,b.y)+1-oy)/RT_CELL));
		for(int cy=cy0;cy<=cy1;cy++)for(int cx=cx0;cx<=cx1;cx++){
			double x0=ox+cx*RT_CELL,y0=oy+cy*RT_CELL;
			if(!SegBox(a,b,x0-1,y0-1,x0+RT_CELL+1,y0+RT_CELL+1))continue; //lines on a cell border go in both cells
			int c=cy*gw+cx;
			if(fill)clines[cstart[c]+ccount[c]]=i;
			ccount[c]++;
		}
	}
	void StepRaster(){
		int n=level.lines.size();
		while(it<n){if(!(lflag[it]&LF_PASS))Raster(it,sub==1);it++;if(Over())return;}
		it=0;
		if(sub==0){
			int s=0;
			for(int c=0;c<gw*gh;c++){cstart.push(s);s+=ccount[c];ccount[c]=0;}
			clines.resize(s);sub=1;return;
		}
		sub=0;stage=3;
	}

	void Split(int c,double x0,double y0,int s){
		bool any=false;
		for(int k=cstart[c],e=cstart[c]+ccount[c];k<e;k++){let ln=level.lines[clines[k]];if(SegBox(ln.v1.p,ln.v2.p,x0,y0,x0+s,y0+s)){any=true;break;}}
		if(any&&s>minsz){int h=s/2;Split(c,x0,y0,h);Split(c,x0+h,y0,h);Split(c,x0,y0+h,h);Split(c,x0+h,y0+h,h);return;}
		vector2 m=(x0+s*0.5,y0+s*0.5);
		let sec=level.PointInSector(m);
		px.push(m.x);py.push(m.y);psz.push(s);psec.push(sec.Index());
		pz.push(sec.floorplane.ZatPoint(m));pc.push(sec.ceilingplane.ZatPoint(m));
		pflag.push((any?PF_EDGE:0)|(sec.Get3DFloorCount()?PF_3D:0));
	}
	void StepPatches(){
		int nc=gw*gh;
		while(it<nc){
			pfirst.push(px.size());
			Split(it,ox+(it%gw)*RT_CELL,oy+(it/gw)*RT_CELL,RT_CELL);
			pnum.push(px.size()-pfirst[it]);
			it++;if(Over())return;
		}
		it=0;stage=4;
	}

	int CellOf(double x,double y){
		int cx=int(floor((x-ox)/RT_CELL)),cy=int(floor((y-oy)/RT_CELL));
		return (cx<0||cy<0||cx>=gw||cy>=gh)?-1:cy*gw+cx;
	}
	//patch under a map spot, -1 = off the grid
	int PatchAt(double x,double y){
		int c=CellOf(x,y);if(c<0||c>=pnum.size())return -1;
		int e=pfirst[c]+pnum[c];
		for(int k=pfirst[c];k<e;k++){double h=psz[k]*0.5;if(abs(x-px[k])<=h&&abs(y-py[k])<=h)return k;}
		return -1;
	}
	//where segment a-b crosses segment c-d, as a fraction of a-b; -1 = no crossing
	static double SegT(vector2 a,vector2 b,vector2 c,vector2 d){
		vector2 r=b-a,s=d-c;double den=r.x*s.y-r.y*s.x;
		if(abs(den)<1e-9)return -1;
		vector2 w=c-a;
		double t=(w.x*s.y-w.y*s.x)/den,u=(w.x*r.y-w.y*r.x)/den;
		return (t>=0&&t<=1&&u>=0&&u<=1)?t:-1;
	}
	static double PtSeg(vector2 p,vector2 a,vector2 b){return (p-Closest(p,a,b)).length();}
	static vector2 Closest(vector2 p,vector2 a,vector2 b){ //nearest point to p on segment a-b
		vector2 d=b-a;double l=d dot d;
		double t=l>0?clamp(((p-a) dot d)/l,0,1):0;
		return a+d*t;
	}
	static double SegDist(vector2 a,vector2 b,vector2 c,vector2 d){return min(min(PtSeg(a,c,d),PtSeg(b,c,d)),min(PtSeg(c,a,b),PtSeg(d,a,b)));}

	//sector under a spot of patch p (a patch with lines through it can hold several)
	Sector SecIn(int p,vector2 v){if(pflag[p]&PF_EDGE)return level.PointInSector(v);return level.sectors[psec[p]];}
	//can a marine walk from spot a in patch p to spot b in patch n: link flags, -1 = no
	//far: a long straight walk (cells all along it, start sector by point); rad = wall clearance
	transient array<int> wcell,cstamp;transient int cst,dynline; //dynline: first moving line the last Walk crossed (-1 none)
	transient array<int> dynm,dynk,dxl; //dynm: the moving lines it crossed after that one (dynk: kept aside); dxl: the kept lists of them one after another, each ended by -1
	int DynKeep(){if(!dynm.size())return 0;if(!dxl.size())dxl.push(-1);int k=dxl.size();for(int i=0;i<dynm.size();i++)dxl.push(dynm[i]);dxl.push(-1);return k;}
	void DynLoad(int k){dynm.clear();if(k)for(;dxl[k]>=0;k++)dynm.push(dxl[k]);}
	void CellsAlong(vector2 a,vector2 b,double pad){
		if(cstamp.size()!=gw*gh){cstamp.resize(gw*gh);for(int i=0;i<gw*gh;i++)cstamp[i]=0;}
		cst++;
		double l=(b-a).length();int n=max(1,int(l/32));
		for(int i=0;i<=n;i++){
			vector2 s=a+(b-a)*(double(i)/n);
			for(int k=0;k<4;k++){
				int c=CellOf(s.x+(k&1?pad:-pad),s.y+(k&2?pad:-pad));
				if(c>=0&&cstamp[c]!=cst){cstamp[c]=cst;wcell.push(c);}
			}
		}
	}
	//a short straight step a-b crosses a line no route may cross (teleporter, blocking line); skip = the teleporter it is meant to take
	//a move a-b crosses a blocking line, or a teleporter line from its front. rad > 0 (a body that wide): also a teleporter it only
	//clips at an end, the engine fires one when the body touches it and the centre crosses the line's extension (a pad corner)
	bool CrossesBlock(vector2 a,vector2 b,int skip=-1,double rad=0){
		int cx0=int((min(a.x,b.x)-rad-ox)/RT_CELL),cx1=int((max(a.x,b.x)+rad-ox)/RT_CELL),cy0=int((min(a.y,b.y)-rad-oy)/RT_CELL),cy1=int((max(a.y,b.y)+rad-oy)/RT_CELL);
		for(int cy=max(cy0,0);cy<=min(cy1,gh-1);cy++)for(int cx=max(cx0,0);cx<=min(cx1,gw-1);cx++){
			int c=cy*gw+cx;if(c>=ccount.size())continue;
			for(int k=cstart[c],e=cstart[c]+ccount[c];k<e;k++){
				int li=clines[k];if(li==skip)continue;
				let ln=level.lines[li];int lf=lflag[li];
				if(!(lf&LF_BLOCK||!tfree&&lf&LF_ONEWAY&&FrontOf(a,ln)))continue;
				if(SegT(a,b,ln.v1.p,ln.v2.p)>=0||rad>0&&lf&LF_ONEWAY&&!FrontOf(b,ln)&&SegDist(a,b,ln.v1.p,ln.v2.p)<rad*1.42){whyline=li;return true;}
			}
		}
		return false;
	}
	//tallest step the walker asking right now can take: RT_STEP, less for a monster with a lower one (Pain Lords and most others 24). Set round a
	//monster's own checks and searches only, always put back; what is kept per link holds the step itself, never a verdict
	transient double wdrop,xdrop; //the same for the deepest fixed step down
	transient double rstep,wrise,xrise; //wrise: tallest fixed step up of the last Walk, xrise: of the last Crossing
	static double StepOf(Actor a){return a?min(a.maxstepheight,RT_STEP):RT_STEP;}
	transient bool tfree; //teleporter setting off: teleporter lines are plain floor, neither used on purpose nor kept off. A marine's, set round everybody else's checks and put back, like rstep
	int WalkAs(Actor who,vector2 a,vector2 b){bool tf=tfree;tfree=!TeleMay(who);rstep=StepOf(who);int f=Walk(-1,-1,a,b,who.radius,true);rstep=RT_STEP;tfree=tf;return f;} //straight walk there for its body
	int ReachAs(Actor who,vector2 from,double maxd,array<int> outp,array<double> outd,int cap=3000){bool tf=tfree;tfree=!TeleMay(who);rstep=StepOf(who);int f=Reach(from,maxd,outp,outd,cap);rstep=RT_STEP;tfree=tf;return f;}
	transient bool rfall; //any height will do, up (still LK_CLIMB) or down: only while working out how far a player's noise carries (noise.zs)
	int Walk(int p,int n,vector2 a,vector2 b,double rad=RT_RAD,bool far=false){
		wrise=0;wdrop=0;double hs=far?rstep:RT_STEP;
		array<int> xl;array<double> xt;
		dynline=-1;dynm.clear();wcell.clear();
		if(far)CellsAlong(a,b,rad+16);
		else{int ca=CellOf(a.x,a.y),cb=CellOf(b.x,b.y);if(ca>=0)wcell.push(ca);if(cb>=0&&cb!=ca)wcell.push(cb);}
		for(int pass=0;pass<wcell.size();pass++){
			int c=wcell[pass];
			for(int k=cstart[c],e=cstart[c]+ccount[c];k<e;k++){
				int li=clines[k];let ln=level.lines[li];
				double t=SegT(a,b,ln.v1.p,ln.v2.p);
				if(lflag[li]&LF_TRICK){ //both ends on top of it: no edge at all; from below it is a wall, and nobody gets from one to the other here
					if(t<0&&SegDist(a,b,ln.v1.p,ln.v2.p)>=rad)continue;
					double top=ln.frontsector.floorplane.ZatPoint((ln.v1.p+ln.v2.p)*0.5);
					if(abs((p<0?level.PointInSector(a).floorplane.ZatPoint(a):pz[p])-top)<=RT_STEP&&abs((n<0?level.PointInSector(b).floorplane.ZatPoint(b):pz[n])-top)<=RT_STEP)continue;
					why=4;whyline=li;return -1;
				}
				if(t>=0){
					if(xl.find(li)<xl.size())continue;
					int j=0;while(j<xt.size()&&xt[j]<t)j++;
					xl.insert(j,li);xt.insert(j,t);
					continue;
				}
				int lf=lflag[li];bool wall=(lf&LF_MOVE)?far&&!FlatNow(li):(lf&LF_HARD)!=0; //door/lift edges: walls only as they are now, and only for a straightened leg (links stay)
				if(wall&&SegDist(a,b,ln.v1.p,ln.v2.p)<rad){why=1;whyline=li;return -1;}
			}
		}
		let sa=far?level.PointInSector(a):SecIn(p,a);
		int fl=0;double cz=sa.floorplane.ZatPoint(a),cc=sa.ceilingplane.ZatPoint(a);
		bool mvp=Moves(sa);
		if(cc-cz<RT_H&&!mvp){why=2;return -1;}
		if(mvp)cc=cz+RT_H*10;
		for(int j=0;j<xl.size();j++){
			int li=xl[j];if(lflag[li]&LF_BLOCK){why=3;whyline=li;return -1;}
			if(lflag[li]&LF_ONEWAY&&FrontOf(a,level.lines[li])){if(!tfree){why=3;whyline=li;return -1;}fl|=LK_TLINE;}
			let ln=level.lines[li];
			vector2 m=a+(b-a)*xt[j];
			vector2 w=a-ln.v1.p;
			Sector far=(w.x*ln.delta.y-w.y*ln.delta.x>0)?ln.backsector:ln.frontsector; //a on the front (right) side: crossing into the back
			double fz=far.floorplane.ZatPoint(m),fc=far.ceilingplane.ZatPoint(m);
			if(Moves(far)||(lflag[li]&LF_MOVE)){fl|=LK_DYN;if(dynline<0)dynline=li;else dynm.push(li);cz=fz;cc=Moves(far)?fz+RT_H*10:fc;continue;}
			if((fz-cz>RT_CLIMB||cz-fz>RT_DROP)&&!rfall||min(cc,fc)-max(cz,fz)<RT_H){why=4;whyline=li;return -1;} //neither side of it moves, whatever was crossed before
			else if(cz-fz>RT_STEP)fl|=LK_DROP;
			else if(fz-cz>hs)fl|=LK_CLIMB;
			if(!(fl&LK_DYN))wdrop=max(wdrop,cz-fz);
			if(!(fl&LK_DYN))wrise=max(wrise,fz-cz); //after a moving floor the height is only its height now: not kept
			cz=fz;cc=fc;
		}
		if(!xl.size()){ //same sector (or same flat floor): only a slope can differ
			let sb=far?level.PointInSector(b):SecIn(n,b);double bz=sb.floorplane.ZatPoint(b);
			if((bz-cz>RT_CLIMB||cz-bz>RT_DROP)&&!rfall||sb.ceilingplane.ZatPoint(b)-bz<RT_H&&!Moves(sb)){why=5;return -1;}
			wdrop=max(wdrop,cz-bz);if(cz-bz>RT_STEP)fl|=LK_DROP;
			if(bz-cz>RT_STEP)fl|=LK_CLIMB;
		}
		return fl;
	}
	//links to the patches along each side: a short straight crossing at every minsz step of the shared edge, first one that works
	void LinksOf(int p){
		double h=psz[p]*0.5;bool tl=false;
		for(int side=0;side<4;side++){
			vector2 nrm=side==0?(1,0):side==1?(-1,0):side==2?(0,1):(0,-1);
			vector2 along=(abs(nrm.y),abs(nrm.x));
			int done=-1;
			for(double o=-h+minsz*0.5;o<h;o+=minsz){
				vector2 e=(px[p],py[p])+nrm*h+along*o;
				int n=PatchAt(e.x+nrm.x*0.5,e.y+nrm.y*0.5);
				if(n<0||n==done)continue;
				int f=Walk(p,n,e-nrm*min(h,8),e+nrm*min(psz[n]*0.5,8));
				if(f>=0){lkto.push(n);lkflag.push(f);done=n;}
				else if(why==3&&lflag[whyline]&LF_ONEWAY)tl=true;
			}
		}
		if(!tl)return;
		tfree=true; //teleporter lines in the way: links over them where there is no other crossing
		for(int side=0;side<4;side++){
			vector2 nrm=side==0?(1,0):side==1?(-1,0):side==2?(0,1):(0,-1);
			vector2 along=(abs(nrm.y),abs(nrm.x));
			for(double o=-h+minsz*0.5;o<h;o+=minsz){
				vector2 e=(px[p],py[p])+nrm*h+along*o;
				int n=PatchAt(e.x+nrm.x*0.5,e.y+nrm.y*0.5);
				if(n<0)continue;
				bool has=false;for(int j=lkfirst[p];j<lkto.size();j++)if(lkto[j]==n){has=true;break;}
				if(has)continue;
				int f=Walk(p,n,e-nrm*min(h,8),e+nrm*min(psz[n]*0.5,8));
				if(f>=0&&f&LK_TLINE){lkto.push(n);lkflag.push(f);}
			}
		}
		tfree=false;
	}
	void StepLinks(){
		int np=px.size();
		while(it<np){
			lkfirst.push(lkto.size());LinksOf(it);lknum.push(lkto.size()-lkfirst[it]);
			it++;if(Over())return;
		}
		BuildTele();
		for(int i=0;i<np;i++)jhead.push(-1);
		it=0;stage=5;
	}
	//---- jumps, ladders, climbs (step 9): sampled along every ledge line (two-sided, floors more than a step apart, neither side moving) ----
	void StepJumps(){
		int nl=level.lines.size();
		while(it<nl){JumpsOf(it);it++;if(Over())return;}
		it=0;stage=6;
	}
	//a patch a marine can stand on at v with its floor at about z (room round it, headroom)
	int Stand(vector2 v,double z){
		int p=PatchAt(v.x,v.y);if(p<0||!lknum[p])return -1;
		for(int i=0;i<5;i++){
			vector2 q=v+(i==1?(12,0):i==2?(-12,0):i==3?(0,12):i==4?(0,-12):(0,0));
			if(!level.IsPointInLevel((q,z+1)))return -1;
			let sc=level.PointInSector(q);double f=sc.floorplane.ZatPoint(q);
			if(abs(f-z)>(i?8:4)||sc.ceilingplane.ZatPoint(q)-f<RT_H||FloorMoves(sc))return -1;
		}
		return p;
	}
	static double FloorAt(vector2 v){return level.PointInSector(v).floorplane.ZatPoint(v);}
	static double CeilAt(vector2 v){return level.PointInSector(v).ceilingplane.ZatPoint(v);}
	//the hop off a ledge (feet at pz, from "top" along d at hs a tic, vel.z 4 tics of gravity g) tic by tic for a jumper of radius r, height h:
	//its box stays in the level, its head under the ceiling (a low lintel over the drop bounces it back onto the ledge), no floor over a step above its feet; true once it lands below the ledge
	static bool DropArc(vector2 top,vector2 d,double pz,double hs,double r,double h,double g){
		double z=pz,vz=g*4;vector2 p=top;
		for(int t=0;t<300;t++){
			p+=d*hs;
			double fz=-1e9,cz=1e9;
			for(int i=0;i<5;i++){
				vector2 q=p+(i==1?(r,r):i==2?(r,-r):i==3?(-r,r):i==4?(-r,-r):(0,0));
				let s=level.PointInSector(q);double f=s.floorplane.ZatPoint(q);
				if(!level.IsPointInLevel((q,f+1)))return false; //a corner past a solid wall
				fz=max(fz,f);cz=min(cz,s.ceilingplane.ZatPoint(q));
			}
			if(fz>z+RT_STEP||cz-max(z,fz)<h)return false; //the engine moves it sideways first, at the height it had
			z+=vz;vz-=g;if(z+h>cz){z=cz-h;vz=0;} //then up/down (no gravity on the take-off tic: it stood on the floor); a bump under the ceiling stops the rise
			if(z<=fz)return fz<pz-RT_STEP; //landed: below the ledge, or back on it
		}
		return false;
	}
	void AddJ(int k,int from,int to,vector2 m,vector2 a,vector2 b,double az,double bz,double w=0){
		if(from<0||to<0||from==to)return;
		for(int i=jline0;i<jfrom.size();i++)if(jfrom[i]==from&&jto[i]==to&&jkind[i]==k)return; //once per patch pair along one line
		jln.push(jli);jfrom.push(from);jto.push(to);jkind.push(k);jmx.push(m.x);jmy.push(m.y);jax.push(a.x);jay.push(a.y);jbx.push(b.x);jby.push(b.y);jaz.push(az);jbz.push(bz);jw.push(w);
		jnext.push(jhead[from]);jhead[from]=jfrom.size()-1;pflag[from]|=PF_JUMP;
	}
	void JumpsOf(int li){
		let ln=level.lines[li];
		if(!ln.backsector||lflag[li]&(LF_BLOCK|LF_ONEWAY|LF_PASS|LF_MOVE)||Moves(ln.frontsector)||Moves(ln.backsector))return;
		double len=ln.delta.length();if(len<24)return;
		vector2 u=ln.delta/len,nf=(u.y,-u.x); //toward the front side
		double gmax=max(sqai_gap,max(sqai_gaplight,sqai_gapheavy))*HDCONST_ONEMETRE;
		double g=level.gravity*0.00125;
		jline0=jfrom.size();jli=li;
		int ns=clamp(int(len/64),1,4);
		for(int k=0;k<ns;k++){
			vector2 m=ln.v1.p+u*(len*(k+0.5)/ns);
			double zf=ln.frontsector.floorplane.ZatPoint(m),zb=ln.backsector.floorplane.ZatPoint(m);
			if(abs(zf-zb)<=RT_STEP)continue;
			vector2 nh=zf>zb?nf:-nf; //toward the high side
			double zh=max(zf,zb),zl=min(zf,zb),dz=zh-zl;
			vector2 hp=m+nh*RT_JR,lp=m-nh*RT_JR;
			int ph=Stand(hp,zh),pl=Stand(lp,zl);
			if(ph<0)continue;
			double ch=CeilAt(hp);
			if(pl>=0){
				double cl=CeilAt(lp);
				if(dz<=RT_CLIMB&&cl>=zh+RT_H)AddJ(JK_CLIMB,pl,ph,m,lp,hp,zl,zh); //straight up the wall, onto the ledge
				if(cl>=zh+RT_H+4&&ch>=zh+RT_H+4){AddJ(JK_LADUP,pl,ph,m,lp,hp,zl,zh);AddJ(JK_LADDN,ph,pl,m,hp,lp,zh,zl);} //room to climb and stand
				vector2 sf=m-nh*(RT_JR+16); //chainsaw take-off: half a metre out from the wall
				if(dz<=6*HDCONST_ONEMETRE&&min(CeilAt(sf),min(cl,ch))>=zh+RT_H+5&&Stand(sf,zl)>=0)AddJ(JK_SAWUP,Stand(sf,zl),ph,m,sf,hp,zl,zh);
			}
			if(dz>RT_DROP){ //jump down: lands where the hop carries it (as SquadJumpPlan)
				double v=-g*4,z=dz;int t=0;while(t<300&&z>0){v+=g;z-=v;t++;}
				vector2 a=m+nh*(RT_JR+4),b=a-nh*((RT_JR*2+24)/8.*t);
				double bz=FloorAt(b);
				if(abs(bz-zl)<=RT_STEP&&DropArc(a,-nh,zh,(RT_JR+28)/8.,14,RT_H,g))AddJ(JK_DROP,Stand(a,zh),Stand(b,bz),m,a,b,zh,bz);
			}
			if(gmax>0){ //gap: across the low side to a floor at about this height
				double far=-1;
				for(double s=8;s<=gmax+8;s+=8){
					vector2 q=m-nh*s;
					if(!level.IsPointInLevel((q,zh)))break;
					let sq=level.PointInSector(q);double fz=sq.floorplane.ZatPoint(q);
					if(fz>zh+8||sq.ceilingplane.ZatPoint(q)<zh+RT_H+24)break; //wall / no headroom for the arc
					if(fz>=zh-8){far=s;break;}
				}
				if(far<0)continue;
				bool ok=true;
				for(double s=far;ok&&s<=far+RT_JR*2+8;s+=8)ok=abs(FloorAt(m-nh*s)-zh)<=8; //whole landing spot at the same height
				vector2 b=m-nh*(far+RT_JR+4);
				if(ok)AddJ(JK_GAP,ph,Stand(b,FloorAt(b)),m,hp,b,zh,FloorAt(b),far);
			}
		}
	}
	//teleporters: one-way link from the patch in front of the line (the side it works from) to the patch at its destination
	void BuildTele(){
		for(int li=0;li<level.lines.size();li++){
			let ln=level.lines[li];
			if(!TeleSpec(ln.special))continue;
			vector2 m=(ln.v1.p+ln.v2.p)*0.5,nf=(ln.delta.y,-ln.delta.x).unit();
			int from=Near(m+nf*20);if(from<0)continue;
			vector2 d;bool ok;[ok,d]=TeleDest(ln);if(!ok)continue;
			int to=Near(d);if(to<0)continue;
			tlfrom.push(from);tlto.push(to);tlline.push(li);tlx.push(m.x);tly.push(m.y);tdx.push(d.x);tdy.push(d.y);pflag[from]|=PF_TELE;pflag[to]|=PF_TELEIN;
		}
	}
	static bool HasTag(Sector s,int tag){for(int i=0;i<s.CountTags();i++)if(s.GetTag(i)==tag)return true;return false;}
	//where a teleporter line sends a walker (first match when several; the walker re-plans from wherever it lands)
	bool,vector2 TeleDest(Line ln){
		int sp=ln.special,tid=ln.args[0],tag=sp==71?ln.args[2]:ln.args[1];
		if(sp==215){ //Teleport_Line: out of the line with the destination id, on its back side (front when flipped)
			if(!ln.args[1])return false,(0,0);
			for(int i=0;i<level.lines.size();i++){
				let l=level.lines[i];if(l==ln||l.special!=215||l.args[0]!=ln.args[1])continue;
				vector2 m=(l.v1.p+l.v2.p)*0.5,nf=(l.delta.y,-l.delta.x).unit();
				return true,m+(ln.args[2]?nf:-nf)*32;
			}
			return false,(0,0);
		}
		if(tid){
			let ai=level.CreateActorIterator(tid);Actor a;
			while(a=ai.Next())if(!tag||HasTag(a.cursector,tag))return true,a.pos.xy;
			return false,(0,0);
		}
		if(!tag)return false,(0,0);
		let ti=ThinkerIterator.Create("TeleportDest");Actor a; //they are kept out of sector thing lists
		while(a=Actor(ti.Next()))if(HasTag(a.cursector,tag))return true,a.pos.xy;
		return false,(0,0);
	}

	int Root(int i){while(uf[i]!=i){uf[i]=uf[uf[i]];i=uf[i];}return i;}
	//connected groups over all links, either way: different groups = no route, no search needed
	void StepGroups(){
		int np=px.size();
		if(sub==0){while(it<np){uf.push(it);it++;if(Over())return;}it=0;sub=1;return;}
		if(sub==1){
			while(it<np){
				for(int k=lkfirst[it],e=lkfirst[it]+lknum[it];k<e;k++){int r1=Root(it),r2=Root(lkto[k]);if(r1!=r2)uf[r1]=r2;}
				it++;if(Over())return;
			}
			for(int t=0;t<tlfrom.size();t++){int r1=Root(tlfrom[t]),r2=Root(tlto[t]);if(r1!=r2)uf[r1]=r2;}
			it=0;sub=2;ngroups=0;return;
		}
		if(sub==2){
			//uf[root] becomes -1-groupid once numbered (roots point at themselves until then)
			while(it<np){
				int r=Root(it);
				pgrp.push(r);
				it++;if(Over())return;
			}
			for(int i=0;i<np;i++){int r=pgrp[i];if(uf[r]==r){uf[r]=-1-ngroups;gsize.push(0);garea.push(0);ngroups++;}}
			for(int i=0;i<np;i++){int g=-1-uf[pgrp[i]];pgrp[i]=g;gsize[g]++;garea[g]+=psz[i]*psz[i];} //area: patch side squared (map units)
			it=0;sub=3;return;
		}
		//jump groups: walking groups joined by any jump/ladder/climb (either way)
		gj.clear();for(int g=0;g<ngroups;g++)gj.push(g);
		for(int j=0;j<jfrom.size();j++){int a=GRoot(pgrp[jfrom[j]]),b=GRoot(pgrp[jto[j]]);if(a!=b)gj[a]=b;}
		for(int g=0;g<ngroups;g++)gj[g]=GRoot(g);
		//groups with a player or monster in them at the start (the rest = void outside the map, closets)
		for(int g=0;g<ngroups;g++)glive.push(false);
		let ti=ThinkerIterator.Create("Actor");Actor a;
		while(a=Actor(ti.Next())){
			if(!a.player&&!a.bismonster)continue;
			int p=PatchAt(a.pos.x,a.pos.y);if(p>=0)glive[pgrp[p]]=true;
		}
		uf.clear();sub=0;stage=7;
	}
	int GRoot(int g){while(gj[g]!=g){gj[g]=gj[gj[g]];g=gj[g];}return g;}
	//a route can link patches a and b (jumps: with jumps, ladders and climbs)
	bool SameWay(int a,int b,bool jumps){return pgrp[a]==pgrp[b]||jumps&&gj.size()&&gj[pgrp[a]]==gj[pgrp[b]];}

	//---- platform crowding: a platform is the walking-only route-map group (pgrp), nothing else ----
	int CrowdGroup(vector2 v){int p=Near(v);return p<0?-1:pgrp[p];}
	double CrowdArea(int g){return g<0||g>=garea.size()?0:garea[g]/(HDCONST_ONEMETRE*HDCONST_ONEMETRE);}
	//capacity: the usable area with circulation room (0.75) divided by the space one marine needs, at least 1
	int CrowdCap(int g){double a=CrowdArea(g);if(a<=0)return 1;return max(1,int(floor(a*0.75/max(0.25,sqai_crowdspace))));}
	//live occupancy of group g, each actor once: (a) living non-selfish marines physically standing in g,
	//(b) marines with an active route whose destination is in g, (c) ladder claimants/climbers heading into g.
	//Nothing is stored or allocated: derived from positions, routes and claims every time it is asked.
	int CrowdCount(int g,actor who=null){
		cnPres=0;cnRoute=0;cnClimb=0;cnSelf=0;cnGroup=g;cnTotal=0;cnCap=CrowdCap(g);cnArea=CrowdArea(g);
		if(g<0||!done)return 0;
		array<actor> seen;
		let it=ThinkerIterator.Create("HDMobBase");HDMobBase m;
		while(m=HDMobBase(it.Next())){
			if(m.health<1||!SquadLadder.IsMarine(m)||m.squadselfish&&!m.SquadLoner()||m.pos.z>m.floorz+1)continue;
			if(CrowdGroup(m.pos.xy)!=g)continue; //on the floor of a patch in this walking group
			if(seen.find(m)<seen.size())continue;
			seen.push(m);cnPres++;
		}
		let wi=ThinkerIterator.Create("SquadRouteWalker");SquadRouteWalker w;
		while(w=SquadRouteWalker(wi.Next())){
			let rm=HDMobBase(w.mo);if(!rm||rm.health<1||!SquadLadder.IsMarine(rm)||rm.squadselfish&&!rm.SquadLoner())continue;
			if(w.status<0||w.status>=2)continue; //not given up, not arrived: waiting for its route or walking it
			if(!w.rt||(w.rt.state!=1&&w.rt.state!=2))continue; //its route was accepted (searching or found); a queued/refused ask is not a commitment
			vector2 dst=w.trip?w.maingoal:w.goal; //a door/lift switch trip is on the way to its real goal
			if(CrowdGroup(dst)!=g)continue;
			if(seen.find(rm)<seen.size())continue;
			seen.push(rm);cnRoute++;
		}
		let li=ThinkerIterator.Create("SquadLadder");SquadLadder l;
		while(l=SquadLadder(li.Next())){
			let ar=l.claimant; //the one marine walking to it, setting it up or climbing it
			let rm=HDMobBase(ar);
			if(rm&&rm.health>0&&(!rm.squadselfish||rm.SquadLoner())&&SquadLadder.IsMarine(rm)){
				int dg=l.down?l.grpFoot:l.grpTop;
				if(dg==g&&seen.find(rm)==seen.size()){seen.push(rm);cnClimb++;}
			}
		}
		cnSelf=who&&seen.find(who)<seen.size()?1:0;
		cnTotal=seen.size();
		return cnTotal;
	}
	//full for who as a new arrival? who already on its way here (a route goal or a ladder claim in g) counts once, not twice.
	bool CrowdFull(int g,actor who=null){
		int n=CrowdCount(g,who);
		int t=n+(who&&!cnSelf?1:0);
		return t>cnCap;
	}
	void CrowdLogFull(actor who){
		SquadAILog.Mob(who,String.Format("platform full: %d/%d, area %.1f m2, group %d (%d present, %d inbound, %d climbing)",
			cnTotal+(cnSelf?0:1),cnCap,cnArea,cnGroup,cnPres,cnRoute,cnClimb));
	}
	//one ladder per platform pair: route ladder legs may only use the spot of the ladder that exists for the pair
	void LadCensus(){
		if(ladct==level.time)return;
		ladct=level.time;ladcs.clear();
		let ti=ThinkerIterator.Create("SquadLadder");SquadLadder l;
		while(l=SquadLadder(ti.Next()))if(l.grouped)ladcs.push(l);
	}
	bool LadEdgeOpen(int j){
		if(j<0||j>=jfrom.size())return false;
		LadCensus();
		int ga=pgrp[jfrom[j]],gb=pgrp[jto[j]];
		bool any=false;
		for(int i=0;i<ladcs.size();i++){
			let l=ladcs[i];if(!l||!l.OnPair(ga,gb))continue;
			any=true;
			if(l.Serves(self,j))return true; //the ladder that exists: this is its edge
		}
		return !any; //no ladder for the pair yet: any ladder edge is a candidate to build one at
	}

	void Finish(){
		done=true;nlive=0;nlivelinks=0;ndrop=0;ndyn=0;nclimb=0;nlivegrp=0;biggest=0;
		for(int g=0;g<ngroups;g++)if(glive[g]){nlivegrp++;biggest=max(biggest,gsize[g]);}
		for(int p=0;p<px.size();p++){
			if(!glive[pgrp[p]])continue;
			nlive++;nlivelinks+=lknum[p];
			for(int k=lkfirst[p],e=lkfirst[p]+lknum[p];k<e;k++){if(lkflag[k]&LK_DROP)ndrop++;if(lkflag[k]&LK_DYN)ndyn++;if(lkflag[k]&LK_CLIMB)nclimb++;}
		}
		if(!shsrc)ShLadders(); //a loaded save: the map is made anew
		if(!shsrc)SquadAILog.Log(String.Format("route map %s: %d patches (%d in play), %d links, %d teleporters, %d switch/door lines, %d jumps/ladders/climbs, %d groups (%d in play), built in %.0f ms over %d tics, %d KB",
			level.mapname,px.size(),nlive,lkto.size(),tlfrom.size(),tpline.size(),jfrom.size(),ngroups,nlivegrp,buildms,buildtics,MemKB()));
	}
	//---- route search ----
	const RT_MAXEXP=80000; //patches looked at before a search gives up
	const RT_PULLRAD=16; //wall clearance for a straightened leg (marine radius ~ 16-20: tight spots keep their waypoints)
	const RT_PULLMAX=1024; //longest straightened leg
	const RT_DOORCOST=192; //extra cost of a closed door the marine opens
	transient array<SquadRoute> queue;transient SquadRoute cur;
	transient array<double> sg;transient array<int> spar,sst,sclo,svia;transient int sid,sgoal; //svia: teleporter taken into the patch (-1 walked)
	transient array<int> hp;transient array<double> hf;
	transient bool remote; //switches away from the door/lift may be used (off in Reach and for a walk to a switch)

	//notrig: no switches away from the door/lift (a walk to a switch itself)
	SquadRoute Ask(vector2 from,vector2 to,bool climb=false,bool notrig=false){
		let r=new("SquadRoute");r.from=from;r.to=to;r.climb=climb;r.notrig=notrig;r.asked=level.time;
		queue.push(r);return r;
	}
	//patch for a spot: the one under it if it has links, else the nearest linked one within 48 on about the same floor
	//a patch's floor right now: pz is where it was when the map was made, wrong for a lift that stays elsewhere
	double FloorOf(int p){int s=psec[p];return smove[s]?level.sectors[s].floorplane.ZatPoint((px[p],py[p])):pz[p];}
	bool Shifts(int p){return smove[psec[p]]&&FloorMoves(level.sectors[psec[p]]);} //moving, or waiting to move on: no place to pick a spot
	int Near(vector2 v){
		int p=PatchAt(v.x,v.y);
		if(p>=0&&lknum[p]>0)return p;
		double fz=level.PointInSector(v).floorplane.ZatPoint(v),best=48;int got=-1;
		int c=CellOf(v.x,v.y);if(c<0)return -1;
		for(int dy=-1;dy<=1;dy++)for(int dx=-1;dx<=1;dx++){
			int cx=c%gw+dx,cy=c/gw+dy;if(cx<0||cy<0||cx>=gw||cy>=gh)continue;
			int cc=cy*gw+cx;
			for(int k=pfirst[cc],e=pfirst[cc]+pnum[cc];k<e;k++){
				if(!lknum[k]||abs(FloorOf(k)-fz)>RT_STEP)continue;
				double d=(px[k]-v.x,py[k]-v.y).length();
				if(d<best){best=d;got=k;}
			}
		}
		return got;
	}
	//a jump/ladder waits on this answer (SquadWalkWay): searched right away, up to half a millisecond, if no other search is under way
	void Now(SquadRoute r){
		if(cur||!queue.size()||queue[0]!=r)return;
		Searches(RT_BUDGET-0.5);
	}
	void Searches(double used=0){
		t0=MSTimeF()-used;work=used*1000;
		while(!Over()){
			if(!cur){
				while(queue.size()&&(queue[0].cancel||queue[0].state>1))queue.Delete(0);
				if(!queue.size())return;
				cur=queue[0];queue.Delete(0);
				if(!Begin(cur)){cur=null;continue;}
			}
			double s0=MSTimeF();let r=cur;
			bool tf=tfree;tfree=!(r.mob?sqai_mobtele:sqai_rttele);rstep=r.step>0?r.step:RT_STEP;Expand(r);rstep=RT_STEP;tfree=tf;
			r.ms+=MSTimeF()-s0;r.tics++;
		}
	}
	bool Begin(SquadRoute r){
		r.state=1;r.nexp=0;r.ms=0;r.tics=0;
		int s=Near(r.from),g=Near(r.to);
		if(s<0||g<0){r.state=3;r.why=1;return false;}
		if(!SameWay(s,g,r.jm!=0)){r.state=3;r.why=2;return false;}
		if(r.gate&&r.who&&pgrp[s]!=pgrp[g]){ //an elective arrival from another platform: is there room on its destination?
			int gg=pgrp[g];
			if(r.who.SquadCrowdForbidden(gg)){r.state=3;r.why=7;return false;} //forgotten for now after full/busy (no waiting, no poll)
			if(CrowdFull(gg,r.who)){CrowdLogFull(r.who);r.who.SquadCrowdForget(gg);r.state=3;r.why=6;return false;}
		}
		int np=px.size();
		if(sg.size()!=np){sg.resize(np);spar.resize(np);sst.resize(np);sclo.resize(np);svia.resize(np);for(int i=0;i<np;i++){sst[i]=0;sclo[i]=0;}sid=0;}
		sid++;sgoal=g;hp.clear();hf.clear();
		WireLoad(r);ZapLoad(r);
		sst[s]=sid;sg[s]=0;spar[s]=-1;svia[s]=-1;HeapPush(hp,hf,s,0);
		return true;
	}
	//---- spots a body can't get through: narrower than its box (measured when a route is found), or where a walker got stuck (props, bodies) ----
	const RT_SNAGCOST=1500;
	transient array<double> tgx,tgy,tgr,tgs;transient array<int> tgt;transient array<bool> tghard,tgm; //spot, body radius, how high the one it was measured for steps up, until when, measured; per cell: one is near
	transient double tgdx,tgdy; //walking direction at the last one
	transient bool bxdyn,bxopen;transient int bxline,bxlift; //bxlift: a raised lift or floor. BoxHit touched a door or lift; one that monsters open or that comes by itself; the last one that doesn't
	void TightAdd(vector2 v,double rad,bool hard,int tm=TICRATE*60){
		for(int i=tgx.size()-1;i>=0;i--){
			if(tgt[i]>level.time&&!(tghard[i]==hard&&tgs[i]==rstep&&(tgx[i]-v.x,tgy[i]-v.y).length()<6))continue;
			if(tgt[i]>level.time)rad=min(rad,tgr[i]);
			TightDel(i);
		}
		if(tgx.size()>=256)TightDel(0);
		tgx.push(v.x);tgy.push(v.y);tgr.push(rad);tgs.push(rstep);tgt.push(level.time+tm);tghard.push(hard);
		if(tgm.size()!=gw*gh){tgm.resize(gw*gh);for(int i=0;i<tgm.size();i++)tgm[i]=false;}
		int cx=int((v.x-ox)/RT_CELL),cy=int((v.y-oy)/RT_CELL);
		for(int y=max(0,cy-2);y<=min(gh-1,cy+2);y++)for(int x=max(0,cx-2);x<=min(gw-1,cx+2);x++)tgm[y*gw+x]=true;
	}
	void TightDel(int i){tgx.Delete(i);tgy.Delete(i);tgr.Delete(i);tgs.Delete(i);tgt.Delete(i);tghard.Delete(i);}
	static double RadOf(SquadRoute r){return r.who?r.who.radius:0;}
	//link p-n passes through such a spot: 2 = the asker's body doesn't fit, 1 = someone got stuck there, 0 = clear
	int TightLink(int p,int n,SquadRoute r){
		int pc0=CellOf(px[p],py[p]);if(pc0<0||pc0>=tgm.size()||!tgm[pc0])return 0;
		double rad=RadOf(r);int got=0;
		for(int i=0;i<tgx.size();i++){
			if(tgt[i]<=level.time||rad<tgr[i]-0.25||tghard[i]&&tgr[i]>0&&rstep>tgs[i])continue;
			vector2 v=(tgx[i],tgy[i]);double m=psz[p]+psz[n]+16;
			if(abs(v.x-px[p])>m||abs(v.y-py[p])>m||!Crossing(p,n))continue;
			if(PtSeg(v,(px[p],py[p]),xs)>=12&&PtSeg(v,xs,xe)>=12&&PtSeg(v,xe,(px[n],py[n]))>=12)continue;
			if(tghard[i])return 2;
			got=1;
		}
		return got;
	}
	//a body (square, half width rad, feet at z) at c would touch something it can't step over or pass under, as the map stands now
	transient bool bxmon; //lines that stop only monsters count too (set round the monsters' own checks)
	//Stairs: a wide body covers several short steps at once and stands on the highest. Edges no taller than one step never stop it, its head has to fit up there
	bool BoxHit(vector2 c,double rad,double z,array<int> open){
		double top=z,low=1e9;bool stairs=false;
		int cx0=int((c.x-rad-ox)/RT_CELL),cx1=int((c.x+rad-ox)/RT_CELL),cy0=int((c.y-rad-oy)/RT_CELL),cy1=int((c.y+rad-oy)/RT_CELL);
		for(int cy=max(cy0,0);cy<=min(cy1,gh-1);cy++)for(int cx=max(cx0,0);cx<=min(cx1,gw-1);cx++){
			int cc=cy*gw+cx;if(cc>=ccount.size())continue;
			for(int k=cstart[cc],e=cstart[cc]+ccount[cc];k<e;k++){
				int li=clines[k];let ln=level.lines[li];bool mb=bxmon&&ln.flags&WAY_BMF;if(rstep>=RT_STEP&&!mb&&!(lflag[li]&(LF_HARD|LF_MOVE)))continue;
				vector2 a=ln.v1.p-c,b=ln.v2.p-c;
				if(min(a.x,b.x)>=rad||max(a.x,b.x)<=-rad||min(a.y,b.y)>=rad||max(a.y,b.y)<=-rad)continue;
				vector2 d=b-a;double off=a.x*d.y-a.y*d.x; //the line's distance from the centre against the box's reach that way
				if(abs(off)>=rad*(abs(d.x)+abs(d.y)))continue;
				if(!ln.backsector||mb||lflag[li]&LF_BLOCK)return true;
				if(open.find(ln.frontsector.Index())<open.size()||open.find(ln.backsector.Index())<open.size())continue; //a door/lift it opens on the way
				vector2 m=c+(a+b)*0.5;double hi=max(ln.frontsector.floorplane.ZatPoint(m),ln.backsector.floorplane.ZatPoint(m));
				double cl=min(ln.frontsector.ceilingplane.ZatPoint(m),ln.backsector.ceilingplane.ZatPoint(m));top=max(top,hi);low=min(low,cl);
				if(hi-z>rstep&&!(lflag[li]&LF_MOVE)&&abs(ln.frontsector.floorplane.ZatPoint(m)-ln.backsector.floorplane.ZatPoint(m))<=rstep){stairs=true;continue;}
				if(hi-z>rstep||cl-max(hi,z)<RT_H){if(lflag[li]&LF_MOVE){bxdyn=true;if(ShutTight(ln))bxline=li;else if(hi-z>rstep&&(IsLift(ln.frontsector)||IsLift(ln.backsector)))bxlift=li;else bxopen=true;}return true;}
			}
		}
		return stairs&&low-top<RT_H;
	}
	//a body beside c at q: fits, and no wall or pillar lies between the two
	bool BesideOk(vector2 c,vector2 q,double rad,double z,array<int> open){
		if(BoxHit(q,rad,z,open))return false;
		if(q==c)return true;
		int f=Walk(-1,-1,c,q,0,true);return f>=0&&!(f&(LK_CLIMB|LK_DROP));
	}
	//the same, or reached from g, where the body fitted last: the planned line can shave a corner, c then lies in the wall
	bool BesideFrom(vector2 g,vector2 c,vector2 q,double rad,double z,array<int> open){
		if(BesideOk(c,q,rad,z,open))return true;
		if(q==c||BoxHit(q,rad,z,open))return false;
		int f=Walk(-1,-1,g,q,0,true);return f>=0&&!(f&LK_CLIMB);
	}
	//feet height of a body o along the leg from a: coming off a ledge it can walk down, it stays on the upper floor till its whole box is past the edge
	double EdgeZ(vector2 c,vector2 a,vector2 d,double o,double rad){
		double z=level.PointInSector(c).floorplane.ZatPoint(c),top=z,back=min(o,rad*(abs(d.x)+abs(d.y))+6);
		for(double k=3;k<=back;k+=3){vector2 q=c-d*k;let s=level.PointInSector(q);double f=s.floorplane.ZatPoint(q);if(!Moves(s)&&f-z<=RT_DROP)top=max(top,f);}
		return top;
	}
	//measures the legs of a found route that pass close to walls: the first place where the asker's body doesn't fit even shifted sideways is noted (TightAdd)
	bool Squeeze(SquadRoute r){
		double rad=RadOf(r);if(rad<=RT_RAD)return false;
		array<int> open;
		for(int i=0;i<r.wcross.size();i++)if(r.wcross[i]>=0){
			let l=level.lines[r.wcross[i]];
			if(Moves(l.frontsector))open.push(l.frontsector.Index());
			if(l.backsector&&Moves(l.backsector))open.push(l.backsector.Index());
		}
		vector2 a=r.from;array<int> ii;array<double> ix,iy; //spots to add: beside a corner its body would catch on
		for(int i=0;i<r.wx.size();i++){
			vector2 b=(r.wx[i],r.wy[i]),d=b-a;double len=d.length();
			if(r.wcross[i]>=0&&len>1&&!(r.wflag[i]&(LK_TELE|LK_TELEOUT|LK_JTAKE|LK_JUMP|LK_CLIMB))){ //through a door: a ledge right behind it, too deep to drop down
				double was=0;bool have=false;vector2 u=d/len;
				for(double o=0;o<=len+16;o+=4){
					vector2 q=a+u*o;let qs=level.PointInSector(q);
					if(IsLift(qs)||qs.Get3DFloorCount()){have=false;continue;}
					double f=qs.floorplane.ZatPoint(q);
					if(have&&was-f>RT_DROP){TightAdd(q,0,true,TICRATE*3600);tgdx=0;tgdy=0;return true;}
					was=f;have=true;
				}
			}
			if(!(r.wflag[i]&(LK_TELE|LK_TELEOUT|LK_JTAKE|LK_JUMP|LK_CLIMB))&&len>1&&Walk(-1,-1,a,b,rad*1.42,true)<0){
				d/=len;vector2 sd=(-d.y,d.x),g=a;double was=-99;int ws=0; //g: the last place its body fitted
				for(double o=0;o<=len;o+=6){
					vector2 c=a+d*o;
					if((c-r.from).length()<8||(c-r.to).length()<HDCONST_ONEMETRE*1.2)continue; //where it stands now / close enough to the end
					let cs=level.PointInSector(c);if(Moves(cs)&&(IsLift(cs)||cs.ceilingplane.ZatPoint(c)-cs.floorplane.ZatPoint(c)<RT_H))continue; //on a lift or in a shut door
					double z=EdgeZ(c,a,d,o,rad);int k=0;bxdyn=false;
					for(;k<21&&!BesideFrom(g,c,c+sd*(((k+1)/2)*2*(k%2?1:-1)),rad,z,open);k++);
					if(k>20){TightAdd(c,rad,true,bxdyn?TICRATE*60:TICRATE*3600);tgdx=d.x;tgdy=d.y;return true;}
					int sh=((k+1)/2)*2*(k%2?1:-1);g=c+sd*sh;
					if(sh&&!r.wflag[i]&&r.wcross[i]<0&&(o-was>24||abs(sh-ws)>3)&&ii.size()<64){vector2 q=c+sd*sh;ii.push(i);ix.push(q.x);iy.push(q.y);was=o;ws=sh;}
				}
			}
			a=b;
		}
		for(int k=ii.size()-1;k>=0;k--){int i=ii[k];r.wx.Insert(i,ix[k]);r.wy.Insert(i,iy[k]);r.wflag.Insert(i,0);r.wcross.Insert(i,-1);r.wuse.Insert(i,-1);r.wjump.Insert(i,-1);}
		return false;
	}
	double Hx(int p,SquadRoute r){double h=(px[p]-r.to.x,py[p]-r.to.y).length()*1.1;return r.darkdisc>0?h*(1.-r.darkdisc/100.):h;} //a little greedy: faster, routes a bit less than shortest (dark flank routes: scaled with their discount so A* stays admissible)
	void Expand(SquadRoute r){
		if(r.cancel){cur=null;return;}
		remote=!r.notrig;
		int k=0;
		while(hp.size()){
			if(k++&&Over())return; //checked every step: one step can cost milliseconds on big maps (door/switch checks)
			int p=HeapPop(hp,hf);
			if(sclo[p]==sid)continue;
			sclo[p]=sid;r.nexp++;
			if(p==sgoal){
				Build(r,p);
				if(r.state==2&&Squeeze(r)){ //a gap on it its body doesn't fit through: closed for bodies that wide, searched again
					if(++r.ntight>24){r.state=3;r.why=3;cur=null;return;}
					r.wx.clear();r.wy.clear();r.wflag.clear();r.wcross.clear();r.wuse.clear();r.wjump.clear();r.ntele=0;r.njump=0;r.nswitch=0;
					if(Begin(r))return;
				}
				cur=null;return;
			}
			if(r.nexp>RT_MAXEXP){r.state=3;r.why=4;cur=null;return;}
			vector2 ein;bool edge;[edge,ein]=EntryOf(p,spar[p],svia[p],r.from);int jin=edge&&svia[p]==-1&&spar[p]>=0?LinkIdx(spar[p],p):-1;
			for(int j=lkfirst[p],e=lkfirst[p]+lknum[p];j<e;j++){
				int n=lkto[j],f=lkflag[j];
				if(edge&&sclo[n]!=sid&&!InsideOk(p,n,ein,r.climb,jin))continue;
				if(sclo[n]==sid||(f&LK_CLIMB&&!r.climb)||f&LK_TLINE&&!tfree)continue;
				if(rstep<RT_STEP&&!r.climb&&Crossing(p,n)&&xrise>rstep)continue; //a step too tall for this monster
				int wl=wcx0.size()?WireLink(p,n,r):0;
				if(wl==2)continue; //a set tripwire it knows across it (marinewire.zs)
				if(zcx.size()&&ZapLink(p,n,r))continue; //a fresh Thunder Buster blast it keeps out of (misc/thunderzone.zs)
				int tg=tgx.size()?TightLink(p,n,r):0;if(tg==2)continue; //a gap too narrow for its body
				double c=(px[n]-px[p],py[n]-py[p]).length();
				if(r.darkdisc>0)c*=SquadDarkHandler.PrefBand(SquadDarkHandler.PatchBand(self,n),r.darkdisc); //dark flank route: dark sectors cost less (darkness.zs)
				if(wl==1)c+=WIRE_HOPCOST; //hops it
				if(tg==1)c+=RT_SNAGCOST; //someone got stuck there lately
				if(f&LK_DYN){int d=DynCost(p,n);if(d<0)continue;c+=d;}
				if(f&LK_DROP)c+=32;
				double ng=sg[p]+c;
				if(sst[n]!=sid||ng<sg[n]){sst[n]=sid;sg[n]=ng;spar[n]=p;svia[n]=-1;HeapPush(hp,hf,n,ng+Hx(n,r));}
			}
			if(pflag[p]&PF_TELE&&(r.mob?sqai_mobtele:sqai_rttele))for(int t=0;t<tlfrom.size();t++){ //teleporters from here: walk to the line, come out at the destination
				if(tlfrom[t]!=p||!TeleLive(tlline[t]))continue;
				int n=tlto[t];if(sclo[n]==sid)continue;
				double ng=sg[p]+(tlx[t]-px[p],tly[t]-py[p]).length()+64;
				if(sst[n]!=sid||ng<sg[n]){sst[n]=sid;sg[n]=ng;spar[n]=p;svia[n]=t;HeapPush(hp,hf,n,ng+Hx(n,r));}
			}
			if(r.jm&&pflag[p]&PF_JUMP)for(int j=jhead[p];j>=0;j=jnext[j]){ //jumps, ladders, climbs from here: walk to the take-off spot, the move, on from where it lands
				int n=jto[j];if(sclo[n]==sid)continue;
				double c=JCost(j,r);if(c<0)continue;
				vector2 a=(jax[j],jay[j]);
				if(edge&&Walk(p,p,ein,a)<0)continue;
				double ng=sg[p]+(a.x-px[p],a.y-py[p]).length()+c;
				if(sst[n]!=sid||ng<sg[n]){sst[n]=sid;sg[n]=ng;spar[n]=p;svia[n]=-2-j;HeapPush(hp,hf,n,ng+Hx(n,r));}
			}
		}
		r.state=3;r.why=3;cur=null;
	}
	//cost of jump j for the asker (its own limits, SquadRtAbility): its distance + its time at run speed + the walk-first margin; -1 = can't
	double JCost(int j,SquadRoute r){
		int k=jkind[j];if(!(r.jm&k)||Banned(-1-j))return -1;
		if(shpend.size()&&(abs(FloorAt((jax[j],jay[j]))-jaz[j])>8||abs(FloorAt((jbx[j],jby[j]))-jbz[j])>8))return -1; //its ledge moved, not updated yet (mapchange.zs)
		if(k==JK_LADUP||k==JK_LADDN){
			if(r.gate&&r.who&&r.who.squadcrowdtil>level.time&&r.who.squadcrowdgrp==pgrp[jto[j]])return -1; //it forgot this destination for now
			if(!LadEdgeOpen(j))return -1; //one ladder per platform pair: only its own edge (elsewhere along the ledge) may be used
		}
		double h=abs(jbz[j]-jaz[j]),d=(jbx[j]-jax[j],jby[j]-jay[j]).length(),c;
		if(k==JK_GAP){if(jw[j]>r.gapmax)return -1;c=d+32;}
		else if(k==JK_DROP){if(h>r.dnmax)return -1;c=d+64;}
		else if(k==JK_CLIMB){if(h>r.climbmax)return -1;c=d+h*1.2+32;}
		else if(k==JK_SAWUP){if(h>r.sawmax)return -1;c=d+64;}
		else{if(h>r.ladmax)return -1;c=d+(35+h/3)*RT_RUNPT;} //1 s to stand it up, about 2.8 m a second on it
		return c+r.jpen;
	}
	//may it plan ways through teleporters: marines and everybody else have a setting each
	static bool IsMob(Actor a){return a&&!SquadLadder.IsMarine(a)&&!(a is "HDOperator");}
	static bool TeleMay(Actor a){return IsMob(a)?sqai_mobtele:sqai_rttele;}
	bool TeleLive(int li){return TeleSpec(level.lines[li].special)&&!Banned(li)&&TeleOpen(level.lines[li]);} //a one-shot teleporter is spent once used
	//the opening behind its line can be stepped into as it is now; a wall or shut door there = nobody gets through yet
	static bool TeleOpen(Line ln){
		if(!ln.backsector)return false;
		vector2 m=(ln.v1.p+ln.v2.p)*0.5;
		return LineGap(ln)>=RT_H&&ln.backsector.floorplane.ZatPoint(m)-ln.frontsector.floorplane.ZatPoint(m)<=RT_STEP;
	}
	bool Banned(int li){for(int i=0;i<banl.size();i++)if(banl[i]==li&&banto[i]>level.time)return true;return false;}
	void Ban(int li){
		for(int i=banl.size()-1;i>=0;i--)if(banto[i]<=level.time||banl[i]==li){banl.Delete(i);banto.Delete(i);}
		banl.push(li);banto.push(level.time+TICRATE*60);
	}
	//a door or lift a marine waited at in vain (DoorSpent): no way through for any marine till then, unless it stands open
	const RT_SKIPSEC=-1000000;transient bool noskip; //noskip: walk lengths kept for good don't count it
	bool Skipped(Sector s){return !noskip&&banl.size()&&Banned(RT_SKIPSEC-s.Index());}
	//---- walking reach (fall back): every patch within maxd of walking, nearest first, synchronous; own arrays (an A* search may be mid-way) ----
	transient array<double> rg;transient array<int> rst,rpar;transient int rid;transient array<int> rhp;transient array<double> rhf;
	static void HeapPush(array<int> hp,array<double> hf,int p,double f){
		hp.push(p);hf.push(f);int i=hp.size()-1;
		while(i>0){int u=(i-1)/2;if(hf[u]<=hf[i])break;int tp=hp[u];hp[u]=hp[i];hp[i]=tp;double tf=hf[u];hf[u]=hf[i];hf[i]=tf;i=u;}
	}
	static int HeapPop(array<int> hp,array<double> hf){
		int top=hp[0],last=hp.size()-1;
		hp[0]=hp[last];hf[0]=hf[last];hp.Delete(last);hf.Delete(last);
		int i=0,n=hp.size();
		while(true){
			int l=i*2+1,r=l+1,m=i;
			if(l<n&&hf[l]<hf[m])m=l;
			if(r<n&&hf[r]<hf[m])m=r;
			if(m==i)break;
			int tp=hp[m];hp[m]=hp[i];hp[i]=tp;double tf=hf[m];hf[m]=hf[i];hf[i]=tf;i=m;
		}
		return top;
	}
	//outp/outd = patches + walk lengths in walking order (no climbs, doors as they are now, shut ones it can open cost RT_DOORCOST); -1 = off the map
	//darkpct: dark sectors cost this much less for a flank (0 = plain walking length); rw holds the plain lengths then (rraw)
	transient array<double> rraw,rrw;
	vector2 rkeep;double rkeepr; //Reach stays out of this circle, same rule as ZapLink (imps.zs)
	int Reach(vector2 from,double maxd,array<int> outp,array<double> outd,int cap=3000,double darkpct=0){
		outp.clear();outd.clear();rraw.clear();
		int s=Near(from);if(s<0)return -1;
		bool rm=remote;remote=false;
		int np=px.size();
		if(rst.size()!=np){rg.resize(np);rrw.resize(np);rpar.resize(np);rst.resize(np);for(int i=0;i<np;i++)rst[i]=0;rid=0;}
		rid+=2; //rst: rid = reached, rid+1 = done
		rhp.clear();rhf.clear();
		rst[s]=rid;rg[s]=(px[s]-from.x,py[s]-from.y).length();rrw[s]=rg[s];rpar[s]=-1;HeapPush(rhp,rhf,s,rg[s]);
		while(rhp.size()&&outp.size()<cap){
			int p=HeapPop(rhp,rhf);
			if(rst[p]==rid+1)continue;
			rst[p]=rid+1;outp.push(p);outd.push(rg[p]);rraw.push(rrw[p]);
			vector2 ein;bool edge;[edge,ein]=EntryOf(p,rpar[p],-1,from);int jin=edge&&rpar[p]>=0?LinkIdx(rpar[p],p):-1;
			for(int j=lkfirst[p],e=lkfirst[p]+lknum[p];j<e;j++){
				int n=lkto[j],f=lkflag[j];
				if(rst[n]==rid+1||f&LK_CLIMB||f&LK_TLINE&&!tfree||rkeepr>0&&(SquadZap.SegDist(rkeep,(px[p],py[p]),(px[n],py[n]))<rkeepr||level.Vec2Diff(rkeep,(px[n],py[n])).length()<rkeepr+psz[n]*0.5))continue;
				if(edge&&!InsideOk(p,n,ein,false,jin))continue;
				if(rwon&&RwStop(p,n,f,edge,ein))continue; //searchgas.zs
				if(rstep<RT_STEP&&Crossing(p,n)&&xrise>rstep)continue;
				double c=(px[n]-px[p],py[n]-py[p]).length(),rawc=c;
				if(darkpct>0)c*=SquadDarkHandler.PrefBand(SquadDarkHandler.PatchBand(self,n),darkpct); //dark flank spots: dark way there counts shorter
				if(f&LK_DYN){int d=DynCost(p,n);if(d<0)continue;c+=d;rawc+=d;}
				if(f&LK_DROP){c+=32;rawc+=32;}
				double ng=rg[p]+c;if(ng>maxd)continue;
				if(rst[n]!=rid||ng<rg[n]){rst[n]=rid;rg[n]=ng;rrw[n]=rrw[p]+rawc;rpar[n]=p;HeapPush(rhp,rhf,n,ng);}
			}
		}
		remote=rm;
		return s;
	}
	//walking length from spot a to patch p within maxd, -1 = farther or no way
	double WalkLen(vector2 a,int p,double maxd){
		array<int> op;array<double> od;
		if(p<0)return -1;
		double st=rstep;rstep=RT_STEP;int rr=Reach(a,maxd,op,od,8000);rstep=st; //kept for everyone: by a marine's step
		work+=op.size()*RT_WREACH;
		if(rr<0)return -1;
		int i=op.Find(p);
		if(i<op.size())return od[i];
		if(!(pflag[p]&PF_EDGE))return -1;
		double best=-1; //a smallest patch holding the shut door/lift itself (thinner than a patch): reached once a patch next to it is
		for(int j=lkfirst[p],e=lkfirst[p]+lknum[p];j<e;j++){int k=op.Find(lkto[j]);if(k>=op.size())continue;double d=od[k]+(px[p]-px[lkto[j]],py[p]-py[lkto[j]]).length();if(d<=maxd&&(best<0||d<best))best=d;}
		return best;
	}
	//the last Reach's way to patch p passes within r of spot at
	bool ReachNear(int p,vector2 at,double r){for(;p>=0;p=rpar[p])if((px[p]-at.x,py[p]-at.y).length()<r)return true;return false;}
	//a smallest patch can hold both sides of a wall/ledge/lift edge: a route through it must walk from where it came in to where it leaves
	//entry spot into patch p (came from prev, or by teleporter via, or starts at from); false = not such a patch
	bool,vector2 EntryOf(int p,int prev,int via,vector2 from){
		if(!(pflag[p]&PF_EDGE))return false,(0,0);
		if(prev<0)return true,from;
		if(via>=0)return true,(tdx[via],tdy[via]);
		if(via<=-2)return true,(jbx[-2-via],jby[-2-via]); //landed there from a jump/ladder/climb
		if(Crossing(prev,p))return true,xe;
		return false,(0,0);
	}
	static int CacheSlot(array<int> keys,int key,out int slot){
		if(!keys.size()){keys.resize(RT_CACHESZ);for(int i=0;i<RT_CACHESZ;i++)keys[i]=-1;}
		int h=((key^(key>>16))*0x45d9f3b)&(RT_CACHESZ-1);
		slot=-1;
		for(int j=0;j<8;j++){
			int s=(h+j)&(RT_CACHESZ-1);
			if(keys[s]==key)return s;
			if(keys[s]<0){slot=s;return -1;}
		}
		slot=(h+(key&7))&(RT_CACHESZ-1);
		return -1;
	}
	//jin: the link the marine came in by (its entry spot is that crossing), -1 = entered another way; walks across a patch are fixed geometry, so they are kept per in/out link pair
	transient array<int> ikk,ikf,ikd,ikx;transient array<double> ikr,ikw;
	//v moved a unit towards o: a crossing that ends right on a wall's line and the walk that starts there would both miss the wall
	static vector2 InStep(vector2 v,vector2 o){vector2 d=o-v;double l=d.length();return l>1?v+d/l:v;}
	bool InsideOk(int p,int n,vector2 ein,bool climb,int jin=-1){
		if(!Crossing(p,n))return false;
		vector2 xo=xs;int f=0,key=-1,slot=-1,hit=-1;
		if(jin>=0){int o=LinkIdx(p,n)-lkfirst[p];if(o>=0&&o<64)key=jin*64+o;}
		if(key>=0){
			hit=CacheSlot(ikk,key,slot);
			if(hit>=0){f=ikf[hit];dynline=ikd[hit];DynLoad(ikx[hit]);wrise=ikr[hit];wdrop=ikw[hit];}
		}
		if(hit<0){
			vector2 a=ein,b=InStep(xo,xe);
			if(jin>=0&&jin<wsrc.size()&&WayCross(jin)){a=InStep(ein,xs);Crossing(p,n);}
			bool tf=tfree;tfree=true;f=Walk(p,p,a,b);tfree=tf; //kept for everybody: the flag tells
			if(key>=0){
				if(ikf.size()!=RT_CACHESZ){ikf.resize(RT_CACHESZ);ikd.resize(RT_CACHESZ);ikx.resize(RT_CACHESZ);ikr.resize(RT_CACHESZ);ikw.resize(RT_CACHESZ);}
				ikk[slot]=key;ikf[slot]=f;ikd[slot]=dynline;ikx[slot]=DynKeep();ikr[slot]=wrise;ikw[slot]=wdrop;
			}
		}
		if(f<0||f&LK_TLINE&&!tfree||f&LK_CLIMB&&!climb||rstep<RT_STEP&&wrise>rstep&&!climb)return false;
		return !(f&LK_DYN)||InsideTrig(p,ein,xo)>=0; //door/lift inside: only if something the marine can use opens it
	}
	//door/lift crossed inside patch p (walk a-b, dynline set by Walk): 0 open or moving, -1 nothing usable, else 1 (xtrig = the line to use)
	int InsideTrig(int p,vector2 a,vector2 b){
		xtrig=-1;if(dynline<0)return 0;
		int c=DynAll(a,b,p);return c<0?-1:xtrig>=0;
	}
	//every moving line the last walk from v to e crossed, not only the first (a flat edge can come right before a tall ledge): the dearest one's cost, -1 if one is
	//shut for good. dynline and xtrig end up as the first one that isn't open and the line that opens it
	int DynAll(vector2 v,vector2 e,int p){
		if(!dynm.size()){int d=dynline,k=DynOne(d,v,e,p);dynline=d;return k;}
		int fl=dynline,ft=-1,c=0;array<int> l;l.push(fl);l.Append(dynm); //the switch checks walk about themselves
		for(int i=0;i<l.size();i++){
			int k=DynOne(l[i],v,e,p);if(k<0){dynline=l[i];xtrig=-1;return -1;}
			if(k&&!c){fl=l[i];ft=xtrig;}
			c=max(c,k);
		}
		dynline=fl;xtrig=ft;return c;
	}
	int DynOne(int li,vector2 v,vector2 e,int p){
		xtrig=-1;let ln=level.lines[li];
		if(noskip){PassNote(ln.frontsector,li,v,e,p);PassNote(ln.backsector,li,v,e,p);}
		if(LineOpen(li,v))return 0;
		Sector s0=Moves(ln.frontsector)?ln.frontsector:null,s1=ln.backsector&&Moves(ln.backsector)?ln.backsector:null;
		if(s0&&Jam(s0))s0=null;if(s1&&Jam(s1))s1=null;if(!s0&&!s1)return -1; //blown open and still no room: it never moves again
		if(s0&&Skipped(s0)||s1&&Skipped(s1))return -1;
		if(s0&&Busy(s0)||s1&&Busy(s1))return RT_WAITCOST;
		int t=TrigBest(s0,s1,li,v,e,p);xtrig=t;return t<0?-1:tbcost;
	}
	//a door/lift moving or waiting now that nothing here opens for a marine (a key door someone else opened): a kept walk length through it only counts until it rests
	void PassNote(Sector s,int li,vector2 v,vector2 e,int p){
		if(!s||!Moves(s)||!Busy(s)||passl.Find(s.Index())<passl.size())return;
		if(TrigBest(s,null,li,v,e,p)<0)passl.push(s.Index());
	}
	int PassKeep(){if(!passl.size())return 0;if(!ckl.size())ckl.push(-1);int k=ckl.size();for(int i=0;i<passl.size();i++)ckl.push(passl[i]);ckl.push(-1);return k;}
	bool PassHolds(int k){if(k)for(;ckl[k]>=0;k++)if(!Busy(level.sectors[ckl[k]]))return false;return true;}
	//the stored crossing from patch p into n (same pick as LinksOf): xe = spot 8 inside n, xfl = link flags; sets dynline
	transient vector2 xe,xs;transient int xfl; //xs: the same crossing's spot 8 inside p
	int LinkIdx(int p,int n){for(int j=lkfirst[p],e=lkfirst[p]+lknum[p];j<e;j++)if(lkto[j]==n)return j;return -1;}
	//crossings are fixed geometry (door/lift lines only flag LK_DYN here): worked out once per link
	transient array<int> xcst,xcfl,xcdl,xcdx;transient array<double> xcxe,xcye,xcxs,xcys,xcri,xcdr; //xcst: 0 not yet, 1 found, 2 none
	bool Crossing(int p,int n){
		int j=LinkIdx(p,n);if(j<0)return CrossingNow(p,n);
		int nl=lkto.size();
		if(xcst.size()!=nl){xcst.resize(nl);xcfl.resize(nl);xcdl.resize(nl);xcdx.resize(nl);xcxe.resize(nl);xcye.resize(nl);xcxs.resize(nl);xcys.resize(nl);xcri.resize(nl);xcdr.resize(nl);for(int i=0;i<nl;i++)xcst[i]=0;}
		if(xcst[j]==2)return false;
		if(xcst[j]==1){xe=(xcxe[j],xcye[j]);xs=(xcxs[j],xcys[j]);xfl=xcfl[j];dynline=xcdl[j];DynLoad(xcdx[j]);xrise=xcri[j];xdrop=xcdr[j];return true;}
		bool ok=CrossingNow(p,n);xcst[j]=ok?1:2;
		if(ok){xcxe[j]=xe.x;xcye[j]=xe.y;xcxs[j]=xs.x;xcys[j]=xs.y;xcfl[j]=xfl;xcdl[j]=dynline;xcdx[j]=DynKeep();xcri[j]=xrise;xcdr[j]=xdrop;}
		return ok;
	}
	bool CrossingNow(int p,int n){ //one clear of teleporter lines if there is any, as in LinksOf
		bool tf=tfree;tfree=false;tlseen=false;
		bool ok=CrossingTry(p,n);
		if(!ok&&tlseen){tfree=true;ok=CrossingTry(p,n);}
		tfree=tf;return ok;
	}
	transient bool tlseen;
	bool CrossingTry(int p,int n){
		double h=psz[p]*0.5;
		for(int side=0;side<4;side++){
			vector2 nrm=side==0?(1,0):side==1?(-1,0):side==2?(0,1):(0,-1);
			vector2 along=(abs(nrm.y),abs(nrm.x));
			for(double o=-h+minsz*0.5;o<h;o+=minsz){
				vector2 m=(px[p],py[p])+nrm*h+along*o;
				if(PatchAt(m.x+nrm.x*0.5,m.y+nrm.y*0.5)!=n)continue;
				vector2 b=m+nrm*min(psz[n]*0.5,8);
				xfl=Walk(p,n,m-nrm*min(h,8),b);
				if(xfl>=0){xrise=wrise;xdrop=wdrop;xe=b;xs=m-nrm*min(h,8);return true;}
				if(why==3&&lflag[whyline]&LF_ONEWAY)tlseen=true;
			}
		}
		return false;
	}
	//a door/lift link now: -1 shut for good, 0 open, RT_WAITCOST moving now, RT_DOORCOST (+ the walk to a switch and back) a door line/switch opens it; xtrig = that line
	transient int xtrig,tbcost;
	int DynCost(int p,int n){
		xtrig=-1;
		if(!Crossing(p,n))return -1;
		vector2 e=xe,v=xs; //v: the crossing's start spot (a patch centre can lie on the far side of the door/lift line)
		if(dynline>=0)return DynAll(v,e,p);
		let sn=level.PointInSector(e);if(noskip)PassNote(sn,-1,v,e,p);if(sn.ceilingplane.ZatPoint(e)-sn.floorplane.ZatPoint(e)>=RT_H)return 0;
		if(Jam(sn)||Skipped(sn))return -1;
		if(Busy(sn))return RT_WAITCOST;
		int t=TrigBest(sn,null,-1,v,e,p);
		xtrig=t;return t<0?-1:tbcost;
	}
	//HD jams a door or floor a blast broke with a mover of speed 0: it is there for good and never moves
	static bool JamF(Sector s){MovingFloor m=MovingFloor(s.floordata);let f=(Floor)(m);return f&&f.m_Speed<=0;}
	static bool JamC(Sector s){let c=Ceiling(s.ceilingdata);return c&&SquadCrushHandler.Locked(c);}
	static bool Jam(Sector s){return JamF(s)||JamC(s);}
	static bool FloorMoves(Sector s){return s.floordata&&!JamF(s);}
	bool Jammed(int li){ //broken by a blast, and nothing else on this line can still move
		let ln=level.lines[li];Sector a=Moves(ln.frontsector)?ln.frontsector:null,b=ln.backsector&&Moves(ln.backsector)?ln.backsector:null;
		return (a&&Jam(a)||b&&Jam(b))&&(!a||Jam(a))&&(!b||Jam(b));
	}
	static bool Busy(Sector s){return FloorMoves(s)||s.ceilingdata&&!JamC(s);} //moving, or pausing mid-cycle (a lift waiting at an end, a door waiting open): it moves on by itself
	bool LineBusy(int li){let ln=level.lines[li];return Busy(ln.frontsector)||ln.backsector&&Busy(ln.backsector);}
	//room to walk over line li coming from spot v: headroom + step now
	bool LineOpen(int li,vector2 v){return PlanesOk(li,v,null,0,0);}
	//a door/lift edge a marine could step over either way now (else it is a wall to keep clear of)
	bool FlatNow(int li){
		let ln=level.lines[li];if(!ln.backsector)return false;
		vector2 m=(ln.v1.p+ln.v2.p)*0.5;double ff=ln.frontsector.floorplane.ZatPoint(m),bf=ln.backsector.floorplane.ZatPoint(m);
		return abs(ff-bf)<=rstep&&min(ln.frontsector.ceilingplane.ZatPoint(m),ln.backsector.ceilingplane.ZatPoint(m))-max(ff,bf)>=RT_H;
	}
	//same, with sector s at floor sf / ceiling sc (li < 0: inside s, headroom only)
	bool PlanesOk(int li,vector2 v,Sector s,double sf,double sc){
		if(li<0)return sc-sf>=RT_H;
		let ln=level.lines[li];if(!ln.backsector)return false;
		vector2 m=(ln.v1.p+ln.v2.p)*0.5;
		bool front=level.PointOnLineSide(v,ln)==0;
		Sector ns=front?ln.frontsector:ln.backsector,fs=front?ln.backsector:ln.frontsector;
		double nz=ns==s?sf:ns.floorplane.ZatPoint(m),nc=ns==s?sc:ns.ceilingplane.ZatPoint(m);
		double fz=fs==s?sf:fs.floorplane.ZatPoint(m),fc=fs==s?sc:fs.ceilingplane.ZatPoint(m);
		if(min(nc,fc)-max(nz,fz)<RT_H)return false;
		return fz-nz<=rstep&&nz-fz<=RT_DROP;
	}
	//height trigger t moves sector s to (floor f, ceiling c now): door = its open ceiling, lifts = the floor it goes to (perpetual: its low end)
	static double TrigTarget(Line t,int kind,Sector s,double f,double c){
		int sp=t.special;double z;Vertex vv;
		if(kind==1){[z,vv]=s.FindLowestCeilingSurrounding();return max(c,z-4);}
		if(kind==2){
			if(sp==63)return f-t.args[3]*8;
			if(sp==203&&t.args[3]==2){[z,vv]=s.FindNextLowestFloor();return min(z,f);}
			if(sp==203&&t.args[3]==3){[z,vv]=s.FindLowestCeilingSurrounding();return min(z,f);}
			[z,vv]=s.FindLowestFloorSurrounding();return min(f,z+(sp==206?t.args[3]:sp==62?8:0));
		}
		if(kind==3){
			if(sp==65)return f+t.args[3]*8;
			if(sp==203)return f+t.args[4]*8;
			if(sp==172){[z,vv]=s.FindNextHighestFloor();return max(z,f);}
			[z,vv]=s.FindHighestFloorSurrounding();return max(z,f);
		}
		[z,vv]=s.FindLowestFloorSurrounding();return z+(sp==61?t.args[3]:8);
	}
	//trigger t would let a marine over line li (from v) at some point
	bool TrigLets(Line t,int kind,Sector s,int li,vector2 v){
		vector2 m=li>=0?(level.lines[li].v1.p+level.lines[li].v2.p)*0.5:v;
		double f=s.floorplane.ZatPoint(m),c=s.ceilingplane.ZatPoint(m),a=TrigTarget(t,kind,s,f,c);
		if(kind==1)return PlanesOk(li,v,s,f,a);
		if(kind==4){double z;Vertex vv;[z,vv]=s.FindHighestFloorSurrounding();if(PlanesOk(li,v,s,z,c))return true;}
		return PlanesOk(li,v,s,a,c);
	}
	//tics the way stays open after trigger t is used: door rise + wait, lift travel + wait; -1 = stays open / keeps cycling
	static int OpenTics(Line t,int kind,Sector s,vector2 at){
		int sp=t.special;
		if(kind==4||sp==11||sp==202&&(t.args[2]&7)==1)return -1;
		double f=s.floorplane.ZatPoint(at),c=s.ceilingplane.ZatPoint(at),spd=max(t.args[1],1)/8.;
		double travel=kind==1?abs(TrigTarget(t,kind,s,f,c)-c):abs(TrigTarget(t,kind,s,f,c)-f);
		int dl=t.args[2];
		if(sp==202||sp==203)dl=t.args[sp==202?3:2]*35/8; //octics
		if(sp==105)dl+=t.args[3]; //Door_WaitRaise waits first
		return int(travel/spd)+dl;
	}
	//can a marine walk from switch spot sp to patch p (without going through the shut door itself), and before trigger t's door/lift shuts again (exact walk length, cached per switch and patch)
	bool InTime(int ti,Line t,int kind,Sector s,vector2 sp,int p,vector2 at){
		int win=OpenTics(t,kind,s,at);
		double need=-2;
		int key=ti*px.size()+p,slot=-1,hit=key>=0?CacheSlot(ckk,key,slot):-1;
		if(hit>=0&&!PassHolds(ckp[hit])){slot=hit;hit=-1;} //a door on that way has shut or settled since: measured again
		if(hit>=0)need=ckv[hit];
		else{
			bool ns=noskip;noskip=true;passl.clear();need=WalkLen(sp,p,win<0?RT_TRIPMAX:min(RT_TRIPMAX,win*RT_RUNPT));noskip=ns;
			if(key>=0){
				if(ckv.size()!=RT_CACHESZ)ckv.resize(RT_CACHESZ);
				if(ckp.size()!=RT_CACHESZ)ckp.resize(RT_CACHESZ);
				ckk[slot]=key;ckv[slot]=need;ckp[slot]=need>=0?PassKeep():0;
			}
		}
		return need>=0&&(win<0||need/RT_RUNPT+TICRATE<=win);
	}
	//cheapest line that opens moving sector s0 or s1 for crossing li (from v in patch p, crossing at e); -1 none, tbcost = its cost
	//local = within 3 m of the crossing (a door's own line, a lift's side); a switch farther off only when remote, reachable in time; walk-over lines only on the door/lift itself (others are ambush triggers)
	int TrigBest(Sector s0,Sector s1,int li,vector2 v,vector2 e,int p){
		int bt=-1,bc=0;
		for(int k=0;k<2;k++){
			Sector s=k?s1:s0;if(!s)continue;
			for(int q=tfirst[s.Index()];q>=0;q=tpnext[q]){
				int ti=tpline[q];if(!noskip&&Banned(ti))continue; //kept walk lengths don't count a one minute ban
				let t=level.lines[ti];int kind=TrigKind(t);if(!kind)continue; //a one-shot line is spent once used
				if(!(t.activation&TRIG_USE)&&t.frontsector!=s&&t.backsector!=s)continue;
				if(!TrigLets(t,kind,s,li,v))continue;
				if(kind>=2&&RideSec(ti,li,v)==s){if(!RideTrig(t,s))continue;}else{ //getting off a lift: it must carry the marine, so only a line used from on it (a remote switch sends it away empty)
				int c=RT_DOORCOST;
				bool far=PtSeg(e,t.v1.p,t.v2.p)>96;
				if(!far&&!(t.activation&TRIG_USE)){double vz=level.PointInSector(v).floorplane.ZatPoint(v);vector2 tm=(t.v1.p+t.v2.p)*0.5;
					far=abs(t.frontsector.floorplane.ZatPoint(tm)-vz)>RT_STEP&&(!t.backsector||abs(t.backsector.floorplane.ZatPoint(tm)-vz)>RT_STEP);} //a walk-over line on another level (the far edge of a raised lift) is not 'close by'
				if(!far&&t.activation&TRIG_USE&&t.backsector){vector2 sp=TrigSpot(ti,s,v);far=FrontOf(v,t)!=FrontOf(sp,t);} //a door's switch on its far face: only if it can walk round to it
				if(far&&level.PointInSector(v)!=s){ //inside the door/lift already: its switch was checked on the way in
					if(!remote)continue;
					vector2 sp=TrigSpot(ti,s,v);
					if(!InTime(ti,t,kind,s,sp,p,e))continue;
					c+=int((sp-v).length()*2);
				}
				if(bt<0||c<bc){bt=ti;bc=c;}
				continue;}
				if(bt<0||RT_DOORCOST<bc){bt=ti;bc=RT_DOORCOST;}
			}
		}
		tbcost=bc;return bt;
	}
	//trigger for a shut door/lift line li the walker stands at (v)
	int FindTrig(int li,vector2 v){
		let ln=level.lines[li];
		Sector s0=Moves(ln.frontsector)?ln.frontsector:null,s1=ln.backsector&&Moves(ln.backsector)?ln.backsector:null;
		bool rm=remote;remote=true;
		int t=TrigBest(s0,s1,li,v,(ln.v1.p+ln.v2.p)*0.5,Near(v));
		remote=rm;return t;
	}
	//crossing lift line li from v starts on the sector trigger u moves = the marine has to ride it: that sector, else null
	Sector RideSec(int u,int li,vector2 v){
		if(li<0)return null;let ln=level.lines[li];Sector ns=level.PointOnLineSide(v,ln)==0?ln.frontsector:ln.backsector;
		if(ns&&ns.CenterCeiling()-ns.CenterFloor()<RT_H)return null; //a shut door it stands in front of, not a lift
		return ns==TrigSector(u,li)&&(ns==ln.frontsector||ns==ln.backsector)&&HasTrig(ns,u)?ns:null;
	}
	bool HasTrig(Sector s,int u){for(int q=tfirst[s.Index()];q>=0;q=tpnext[q])if(tpline[q]==u)return true;return false;}
	//a line a rider can use from on lift s: on its edge or a switch within 1 m of it (Press works from either side)
	static bool RideTrig(Line t,Sector s){
		if(t.frontsector==s||t.backsector==s)return true;
		if(!(t.activation&TRIG_USE))return false;
		for(int i=0;i<s.lines.size();i++)if(SegDist(t.v1.p,t.v2.p,s.lines[i].v1.p,s.lines[i].v2.p)<=32)return true;
		return false;
	}
	//the side of door/lift line li that trigger u moves
	Sector TrigSector(int u,int li){
		let ln=level.lines[li];
		for(int k=0;k<2;k++){Sector s=k?ln.backsector:ln.frontsector;if(!s)continue;for(int q=tfirst[s.Index()];q>=0;q=tpnext[q])if(tpline[q]==u)return s;}
		return ln.frontsector;
	}
	//where to stand to use trigger ti (moves s): a switch from its front, a door/lift side from outside it, a walk-over line on the lift itself
	vector2 TrigSpot(int ti,Sector s,vector2 from){
		let l=level.lines[ti];vector2 m=(l.v1.p+l.v2.p)*0.5,nf=(l.delta.y,-l.delta.x).unit();
		if(!l.backsector)return m+nf*24;
		bool fS=l.frontsector==s;
		if(fS||l.backsector==s)return m+(fS?-nf:nf)*24; //from outside the door/lift: its side wall, or the side a walk-over edge is stepped over from (Press uses it within reach)
		vector2 a=m+nf*24,b=m-nf*24;
		double ff=l.frontsector.floorplane.ZatPoint(m),bf=l.backsector.floorplane.ZatPoint(m),fc=l.frontsector.ceilingplane.ZatPoint(m),bc=l.backsector.ceilingplane.ZatPoint(m);
		if(fc-ff<RT_H)return b;if(bc-bf<RT_H)return a; //no room to stand on that side
		if(abs(ff-bf)>RT_STEP)return ff<bf?a:b; //a switch on a step's face is pressed from the low side, never from on top
		return (a-from).length()<(b-from).length()?a:b;
	}
	//uses a line as the marine (monster-use restrictions lifted for this one use; locks still apply)
	static bool Press(Actor mo,int li){
		static const int PRESSACT[]={2,64,1024,256,16,512,1,4,128}; //use kinds first, then walk-over
		let ln=level.lines[li];int act=0;
		for(int i=0;i<9;i++)if(ln.activation&PRESSACT[i]){act=PRESSACT[i];break;}
		if(!act)return false;
		uint f=ln.flags;ln.flags|=Line.ML_MONSTERSCANACTIVATE;
		if(act==SPAC_Cross)act=SPAC_MCross; //HD delays walk-over lift lines by 25 tics (time to step on); its delayed use then fails for a monster. The engine takes a monster crossing on a plain walk-over line at once
		bool ok=ln.Activate(mo,level.PointOnLineSide(mo.pos.xy,ln),act);
		ln.flags=f;
		return ok;
	}
	//a monster-usable unlocked door special
	static bool DoorSpecial(Line l){
		if(!(l.activation&SPAC_Use)||!(l.flags&Line.ML_MONSTERSCANACTIVATE)||l.locknumber)return false;
		int s=l.special;
		return s==11||s==12||s==14||s==105||s==202&&!l.args[4]; //Door_Open, Door_Raise, Door_Animated, Door_WaitRaise, Generic_Door unlocked
	}
	static bool Opens(Line l,Sector s){
		if(!l.args[0])return l.backsector==s;
		for(int i=0;i<s.CountTags();i++)if(s.GetTag(i)==l.args[0])return true;
		return false;
	}
	//patch chain -> waypoints, straightened: from each kept point, go as far down the chain as a straight walk is clear
	void Build(SquadRoute r,int g){
		array<int> ch,cv;for(int p=g;p>=0;p=spar[p]){ch.insert(0,p);cv.insert(0,svia[p]);}
		array<double> qx,qy;array<int> qf,qc,qu,qj; //points, link flags of the hop into each, crossed moving line / teleporter, the line that opens it, jump
		qx.push(r.from.x);qy.push(r.from.y);qf.push(0);qc.push(-1);qu.push(-1);qj.push(-1);
		for(int i=1;i<ch.size();i++){
			int t=cv[i];
			if(t>=0){ //teleporter: its line, then where it sends the marine
				qx.push(tlx[t]);qy.push(tly[t]);qf.push(LK_TELE);qc.push(tlline[t]);qu.push(-1);qj.push(-1);
				qx.push(tdx[t]);qy.push(tdy[t]);qf.push(LK_TELEOUT);qc.push(-1);qu.push(-1);qj.push(-1);
				r.ntele++;continue;
			}
			if(t<=-2){ //jump/ladder/climb: its take-off spot, then where it lands
				int j=-2-t;
				qx.push(jax[j]);qy.push(jay[j]);qf.push(LK_JTAKE);qc.push(-1);qu.push(-1);qj.push(j);
				qx.push(jbx[j]);qy.push(jby[j]);qf.push(LK_JUMP);qc.push(-1);qu.push(-1);qj.push(j);
				r.njump++;continue;
			}
			if(!Crossing(ch[i-1],ch[i])){r.state=3;r.why=5;return;}
			vector2 e=xe,xsv=xs;int f=xfl,dl=dynline,u=-1;
			if(pflag[ch[i-1]]&PF_EDGE){ //across a patch with a wall/ledge/door/lift edge in it: by its exit spot, with what that walk crosses (drop, door, lift)
				vector2 a=(qx[qx.size()-1],qy[qy.size()-1]);int fi=Walk(ch[i-1],ch[i-1],a,xsv);int di=-1,utr=-1;
				if(fi<0)fi=Walk(ch[i-1],ch[i-1],a,xsv,0); //tight against a wall corner: heights still count (a drop here must stay marked)
				if(fi<0)fi=0;
				if(fi&LK_DYN){if(InsideTrig(ch[i-1],a,xsv)>0)utr=xtrig;di=dynline;}
				if(utr>=0&&PtSeg(xsv,level.lines[utr].v1.p,level.lines[utr].v2.p)>96)r.nswitch++;
				qx.push(xsv.x);qy.push(xsv.y);qf.push(fi);qc.push(di);qu.push(utr);qj.push(-1);
				if(!Crossing(ch[i-1],ch[i])){r.state=3;r.why=5;return;}
				e=xe;f=xfl;dl=dynline;
			}
			if(f&LK_DYN&&DynCost(ch[i-1],ch[i])>=0){u=xtrig;dl=dynline;}
			if(u>=0&&PtSeg(e,level.lines[u].v1.p,level.lines[u].v2.p)>96)r.nswitch++;
			qx.push(e.x);qy.push(e.y);qf.push(f);qc.push(dl);qu.push(u);qj.push(-1);
		}
		qx.push(r.to.x);qy.push(r.to.y);qf.push(0);qc.push(-1);qu.push(-1);qj.push(-1);
		r.npatch=ch.size();
		int a=0,n=qx.size();
		while(a<n-1){
			int best=a+1,fl=qf[a+1];
			if(!(qf[a+1]&(LK_DYN|LK_TELE|LK_TELEOUT|LK_JTAKE|LK_JUMP))){
				for(int j=a+2;j<n;j++){
					if(qf[j]&(LK_DYN|LK_TELE|LK_TELEOUT|LK_JTAKE|LK_JUMP))break;
					vector2 pa=(qx[a],qy[a]),pj=(qx[j],qy[j]);
					if((pj-pa).length()>RT_PULLMAX)break;
					int pf=Walk(PatchAt(pa.x,pa.y),PatchAt(pj.x,pj.y),pa,pj,RT_PULLRAD,true);
					if(pf<0||(pf&(LK_DYN|LK_CLIMB)))break;
					if(zcx.size()&&ZapSeg(pa,pj))break; //a straight cut through a fresh Thunder Buster blast it keeps out of (misc/thunderzone.zs)
					best=j;fl|=pf;
				}
			}
			r.wx.push(qx[best]);r.wy.push(qy[best]);r.wflag.push(fl);r.wcross.push(qc[best]);r.wuse.push(qu[best]);r.wjump.push(qj[best]);
			a=best;
		}
		FireDone(r);
		r.state=2;
	}

	//rough bytes held: doubles 8, ints/bools 4
	int MemKB(){
		int b=4*(lflag.size()+smove.size()+ccount.size()+cstart.size()+clines.size()+pfirst.size()+pnum.size());
		b+=px.size()*(4*8+4*4+2*4)+lkto.size()*8+gsize.size()*4+glive.size()*4;
		b+=jfrom.size()*(5*4+9*8)+jhead.size()*4+gj.size()*4;
		return b/1024;
	}
}

//A queue at a door/lift switch, a teleporter or a lift: marines join in the order they get there (first come, first served).
//Dropping out = no word from its walker for a second (killed, downed, fighting, another plan, gave up, moved on): the next one takes over.
//Lift rides: as many as fit (whole body on the lift floor, apart from each other) board as one group, the rest wait beside it.
//The group leaves when the lift does; the next group boards only once every rider of the last one is off the lift floor.
class SquadRouteQ play{
	int key,sec; //sec: the lift (rides), else -1
	array<SquadRouteWalker> w;array<Actor> mo;array<int> st,seen,ga;array<double> bz,ax,ay,sx,sy; //ga: when it was picked for a trip
	//st: 0 waiting, 1 in the boarding group (its spot sx/sy), 2 rode it (listed till its body is off the lift, walker or not)
	double z,pz,gz;bool idlip;int gat,aboardat,stillat,idleat; //stillat: the lift stood at its riders' end since then //lift floor now / last tic; the group boards at height gz, formed at gat; its first rider stood on its spot at aboardat
	Actor lastmo;vector2 arrive; //teleporter: the last marine it sent and where it came out
	int Find(SquadRouteWalker k){for(int i=0;i<w.size();i++)if(w[i]==k)return i;return -1;}
	int Join(SquadRouteWalker k,double z0=0,vector2 aim=(0,0)){
		int i=Find(k);
		if(i<0)for(int j=w.size()-1;j>=0;j--){ //a fresh walk of a marine already in line (it changed plans) takes over its place: never a second entry
			if(mo[j]!=k.mo||st[j]==2)continue; //a rider still on it: Update
			if(i<0&&(!st[j]||abs(bz[j]-z0)<=SquadRouteHandler.RT_STEP)){w[j]=k;i=j;}
			else{Del(j);if(i>j)i--;}
		}
		if(i<0){i=w.size();w.push(k);mo.push(k.mo);st.push(0);ga.push(0);bz.push(z0);ax.push(aim.x);ay.push(aim.y);sx.push(0);sy.push(0);seen.push(level.time);}
		seen[i]=level.time;if(!st[i]){bz[i]=z0;ax[i]=aim.x;ay[i]=aim.y;}
		return i;
	}
	void Leave(SquadRouteWalker k){int i=Find(k);if(i>=0)Del(i);}
	void Del(int i){w.Delete(i);mo.Delete(i);st.Delete(i);ga.Delete(i);seen.Delete(i);bz.Delete(i);ax.Delete(i);ay.Delete(i);sx.Delete(i);sy.Delete(i);}
	bool Head(SquadRouteWalker k){for(int i=0;i<w.size();i++)if(!st[i])return w[i]==k;return false;} //first still waiting: the one that uses it
	static bool Gone(Actor m){return !m||m.health<1||m.InStateSequence(m.curstate,m.FindState("falldown"));}
	static bool BodyOn(Sector s,vector2 p,double r){
		if(level.PointInSector(p)==s)return true;
		for(int k=0;k<8;k++)if(level.PointInSector(p+Actor.AngleToVector(k*45,r))==s)return true;
		return false;
	}
	bool On(Actor m,double pad=0){return m&&BodyOn(level.sectors[sec],m.pos.xy,m.radius+pad);}
	bool Group(){for(int i=0;i<st.size();i++)if(st[i]==1)return true;return false;}
	bool Clear(){for(int i=0;i<st.size();i++)if(st[i]==2&&On(mo[i]))return false;return true;} //no rider of the last trip still on it
	int Owner(){for(int i=0;i<st.size();i++)if(st[i]==1&&level.time-seen[i]<=2)return i;return -1;} //group member that sends the lift (first in line still walking its route)
	bool AllAboard(){for(int i=0;i<st.size();i++)if(st[i]==1&&mo[i]&&(mo[i].pos.xy-(sx[i],sy[i])).length()>10)return false;return true;}
	//nobody in line stands half on it: a body over its edge gets lifted under the ceiling beside it and the lift bounces back
	bool NoLip(){if(idlip)return false;for(int i=0;i<mo.size();i++)if(st[i]!=2&&Lip(mo[i]))return false;return true;}
	bool Lip(Actor m){ //part of its body over the lift's edge
		if(!On(m))return false;
		Sector s=level.sectors[sec];vector2 p=m.pos.xy;double r=m.radius;
		for(int k=0;k<8;k++)if(level.PointInSector(p+Actor.AngleToVector(k*45,k%2?r*1.42:r))!=s)return true;
		return false;
	}
	bool ArrivedClear(Actor me){return !lastmo||Gone(lastmo)||(lastmo.pos.xy-arrive).length()>lastmo.radius+me.radius+8;}
	bool Nearest(SquadRouteWalker k,Line l){ //teleporters: the one waiting closest to the line goes (they queue up in front of it: anyone else would have to push past)
		int b=-1;double bd=1e9;
		for(int i=0;i<w.size();i++){
			if(st[i]||!w[i]||!mo[i])continue;
			double dl=SquadRouteHandler.PtSeg(mo[i].pos.xy,l.v1.p,l.v2.p);
			if(dl<bd){bd=dl;b=i;}
		}
		return b>=0&&w[b]==k;
	}
	//the next group: the first ones waiting at the lift's height, in order, as long as each one's body fits on the lift floor apart from those before it
	//spots packed from its entrance or from one of its corners, whichever fits the most of them (nearest-to-the-entrance alone left half a lift unused)
	//one lift can be several platforms far apart (same sector number, they move together): the box round each, x0 y0 x1 y1. A marine only uses the one it stands at
	transient array<double> pb;
	static void Boxes(Sector s,array<double> o){
		o.clear();array<int> c,todo;array<double> b;int n=s.lines.size();
		for(int i=0;i<n;i++)c.push(0);
		for(int i=0;i<n;i++){
			if(c[i])continue;
			double x0=1e9,y0=1e9,x1=-1e9,y1=-1e9;todo.push(i);c[i]=1;
			while(todo.size()){ //all lines joined to this one end to end
				let l=s.lines[todo[todo.size()-1]];todo.pop();
				x0=min(x0,min(l.v1.p.x,l.v2.p.x));y0=min(y0,min(l.v1.p.y,l.v2.p.y));x1=max(x1,max(l.v1.p.x,l.v2.p.x));y1=max(y1,max(l.v1.p.y,l.v2.p.y));
				for(int j=0;j<n;j++){if(c[j])continue;let m=s.lines[j];if(m.v1==l.v1||m.v1==l.v2||m.v2==l.v1||m.v2==l.v2){c[j]=1;todo.push(j);}}
			}
			b.push(x0);b.push(y0);b.push(x1);b.push(y1);
		}
		for(int i=0;i<b.size();i+=4){ //a box inside another one is a hole in it
			bool sub=false;
			for(int j=0;j<b.size()&&!sub;j+=4)sub=j!=i&&b[i]>=b[j]&&b[i+1]>=b[j+1]&&b[i+2]<=b[j+2]&&b[i+3]<=b[j+3]&&(j<i||b[i]>b[j]||b[i+1]>b[j+1]||b[i+2]<b[j+2]||b[i+3]<b[j+3]);
			if(!sub)for(int k=0;k<4;k++)o.push(b[i+k]);
		}
	}
	static int BoxAt(array<double> b,vector2 p){ //the platform at p, else the nearest
		int best=0;double bd=1e18;
		for(int i=0;i<b.size();i+=4){double d=(max(max(b[i]-p.x,p.x-b[i+2]),0),max(max(b[i+1]-p.y,p.y-b[i+3]),0)).length();if(d<bd){bd=d;best=i;}}
		return best;
	}
	static double Grid(double w,double h){return max(4,max(w,h)/64);} //4 units, coarser on a big lift
	int Box(vector2 p){if(!pb.size())Boxes(level.sectors[sec],pb);return BoxAt(pb,p);}
	vector2 Mid(vector2 p){int b=Box(p);return ((pb[b]+pb[b+2])*0.5,(pb[b+1]+pb[b+3])*0.5);}
	int cap; //most marines per trip: one per 2 x 2 m of its floor (fewer than fit: bodies jostle, one over the edge makes it bounce)
	array<int> fidx;array<double> vx,vy; //vx/vy: spots kept free for latecomers while comparing packings
	void Form(){
		for(int i=mo.size()-1;i>=0;i--)if(!mo[i])Del(i); //removed from the game since the last tic
		Sector s=level.sectors[sec];gz=z;gat=level.time;aboardat=0;
		if(!cap){ //floor area from a 4-unit grid
			double ar=0;Box((0,0));
			for(int b=0;b<pb.size();b+=4){
				double g=Grid(pb[b+2]-pb[b],pb[b+3]-pb[b+1]);
				for(double x=pb[b]+g/2;x<pb[b+2];x+=g)for(double y=pb[b+1]+g/2;y<pb[b+3];y+=g)if(level.PointInSector((x,y))==s)ar+=g*g;
			}
			cap=max(1,int(ar/4096.));
		}
		fidx.clear();for(int i=0;i<w.size();i++)if(!st[i]&&w[i]&&abs(bz[i]-z)<=SquadRouteHandler.RT_STEP)fidx.push(i);
		if(!fidx.size())return;
		int b0=Box((ax[fidx[0]],ay[fidx[0]]));
		int best=0,bn=-1;
		for(int c=0;c<5;c++){ //most of them on it, then the most room left for a few latecomers (the rest walking up while it waits; filling a very big lift froze the game)
			int n=Place(s,c)*16;
			if(n)for(int k=n/16;k<min(cap,fidx.size()+4);k++){bool ok;vector2 v;[ok,v]=Spot(s,(pb[b0],pb[b0+1]),mo[fidx[0]].radius);if(!ok)break;vx.push(v.x);vy.push(v.y);n++;}
			vx.clear();vy.clear();
			for(int k=0;k<fidx.size();k++)st[fidx[k]]=0;
			if(n>bn){bn=n;best=c;}
		}
		Place(s,best);
		Spread();
	}
	//the group's spots evenly over the whole lift floor (one: its middle) instead of packed along the edge they use it from; keeps the packing if they wouldn't fit so
	void Spread(){Box((0,0));for(int b=0;b<pb.size();b+=4)SpreadOn(b);} //each platform its own marines
	void SpreadOn(int b){
		Sector s=level.sectors[sec];double rad=0;array<int> g;array<double> cx,cy,gx,gy;
		for(int i=0;i<st.size();i++)if(st[i]==1&&Box((sx[i],sy[i]))==b){g.push(i);gx.push(sx[i]);gy.push(sy[i]);rad=max(rad,mo[i].radius);}
		if(!g.size())return;
		double x0=pb[b],y0=pb[b+1],x1=pb[b+2],y1=pb[b+3],r=rad+6;
		double sp=max(4,max(x1-x0,y1-y0)/32);
		for(double x=x0+r;x<=x1-r;x+=sp)for(double y=y0+r;y<=y1-r;y+=sp)if(Fits(s,(x,y),r)&&!Taken(s,(x,y),rad)){cx.push(x);cy.push(y);}
		if(!cx.size())return;
		for(int t=0;t<8;t++){ //each spot to the middle of the floor nearest to it
			array<double> ax2,ay2;array<int> n;
			for(int k=0;k<g.size();k++){ax2.push(0);ay2.push(0);n.push(0);}
			for(int c=0;c<cx.size();c++){
				int bk=0;double bd=1e18;
				for(int k=0;k<g.size();k++){double d=(cx[c]-gx[k],cy[c]-gy[k]).length();if(d<bd){bd=d;bk=k;}}
				ax2[bk]+=cx[c];ay2[bk]+=cy[c];n[bk]++;
			}
			for(int k=0;k<g.size();k++)if(n[k]){gx[k]=ax2[k]/n[k];gy[k]=ay2[k]/n[k];}
		}
		for(int k=0;k<g.size();k++){
			int bc=-1;double bd=1e18;
			for(int c=0;c<cx.size();c++){
				double d=(cx[c]-gx[k],cy[c]-gy[k]).length();if(d>=bd)continue;
				bool ok=true;for(int j=0;j<k&&ok;j++)ok=(cx[c]-gx[j],cy[c]-gy[j]).length()>=mo[g[k]].radius+mo[g[j]].radius+8;
				if(ok){bd=d;bc=c;}
			}
			if(bc<0)return;
			gx[k]=cx[bc];gy[k]=cy[bc];
		}
		for(int k=0;k<g.size();k++){sx[g[k]]=gx[k];sy[g[k]]=gy[k];}
	}
	static bool Fits(Sector s,vector2 c,double r){ //a body of radius r wholly on s
		if(level.PointInSector(c)!=s)return false;
		for(int q=0;q<8;q++)if(level.PointInSector(c+Actor.AngleToVector(q*45,q%2?r*1.42:r))!=s)return false;
		return true;
	}
	bool Taken(Sector s,vector2 c,double rad){ //a marine standing on it that isn't in line (fights, idles) has that spot
		for(Actor a=s.thinglist;a;a=a.snext)if(a.bsolid&&a.health>0&&a.bismonster&&mo.find(a)>=mo.size()&&(c-a.pos.xy).length()<rad+a.radius+4)return true;
		return false;
	}
	void ToLine(int i,vector2 at){ //its spot is too far from the line that sends the lift: the nearest free one to that line
		st[i]=0;bool ok;vector2 v;[ok,v]=Spot(level.sectors[sec],at,mo[i].radius);st[i]=1;
		if(ok){sx[i]=v.x;sy[i]=v.y;}
	}
	int Place(Sector s,int c){ //c 0: each one's own aim (the entrance or the line it uses), 1-4: a corner
		int n=0;
		for(int k=0;k<fidx.size();k++){
			int i=fidx[k];if(n>=cap)break;
			vector2 aim=(ax[i],ay[i]);if(c){int b=Box(aim);aim=(pb[c&1?b:b+2],pb[c&2?b+1:b+3]);}
			bool ok;vector2 sp;[ok,sp]=Spot(s,aim,mo[i].radius);
			if(!ok){if(n)break;sp=(ax[i],ay[i]);} //a lift too small for one body: the first one still goes
			st[i]=1;ga[i]=level.time;sx[i]=sp.x;sy[i]=sp.y;n++;
		}
		return n;
	}
	bool,vector2 Spot(Sector s,vector2 aim,double rad){ //nearest spot to aim with the whole body (6 units spare) on s, 8 units apart from the group's spots (they settle within 4 of them)
		int b=Box(aim);double x0=pb[b],y0=pb[b+1],x1=pb[b+2],y1=pb[b+3],r=rad+6,g=Grid(x1-x0,y1-y0);
		bool ok=false;vector2 best=(0,0);double bd=1e18;
		for(double x=x0+r;x<=x1-r;x+=g)for(double y=y0+r;y<=y1-r;y+=g){
			vector2 c=(x,y);double d=(c-aim).length();if(d>=bd)continue;
			bool fit=true;
			for(int j=0;j<st.size()&&fit;j++)if(st[j]==1&&(c-(sx[j],sy[j])).length()<rad+mo[j].radius+8)fit=false;
			for(int j=0;j<vx.size()&&fit;j++)if((c-(vx[j],vy[j])).length()<rad*2+8)fit=false;
			if(fit&&Fits(s,c,r)&&!Taken(s,c,rad)){ok=true;best=c;bd=d;}
		}
		return ok,best;
	}
	void Update(){
		for(int i=w.size()-1;i>=0;i--){
			let m=mo[i];
			if(Gone(m)){Del(i);continue;}
			if(st[i]==2){if(!On(m))Del(i);continue;}
			if(level.time-seen[i]>TICRATE&&(st[i]!=1||!On(m)||!w[i]||level.time-seen[i]>TICRATE*3))Del(i); //on its spot but its walk ended, or left alone for 3 s: its place is free
		}
		if(sec<0)return;
		pz=z;z=level.sectors[sec].CenterFloor();
		if(z==pz)for(int i=w.size()-1;i>=0;i--){ //a rider of the last trip that wants to ride on from this height: back in line, not in its own way
			if(st[i]!=2)continue;
			for(int j=0;j<w.size();j++)if(j!=i&&mo[j]==mo[i]&&!st[j]&&abs(bz[j]-z)<=SquadRouteHandler.RT_STEP){Del(i);break;}
		}
		if(Group()){
			if(abs(z-gz)>2)for(int i=0;i<st.size();i++){ //the lift left: whoever is on it rides (even on its edge: it gets lifted anyway), the rest of the group waits for the next trip
				if(st[i]==2)continue;
				if(On(mo[i])){if(!st[i]){sx[i]=mo[i].pos.x;sy[i]=mo[i].pos.y;}st[i]=2;}else st[i]=0;
			}
		}else if(z==pz&&abs(z-gz)<=2){ //back where its riders got on with some still on it (fought instead of stepping off): they are the next group
			for(int i=0;i<st.size();i++)if(st[i]==2){st[i]=1;ga[i]=level.time;sx[i]=mo[i].pos.x;sy[i]=mo[i].pos.y;gat=level.time;aboardat=0;}
			for(int i=0;i<st.size();i++)if(st[i]==1&&Lip(mo[i])){st[i]=0;bool ok;vector2 v;[ok,v]=Spot(level.sectors[sec],mo[i].pos.xy,mo[i].radius);st[i]=1;if(ok){sx[i]=v.x;sy[i]=v.y;}} //one over its edge (it bounced off the ceiling beside it): fully onto it
		}
		bool late=false;int ng=0;for(int i=0;i<st.size();i++)if(st[i]==1)ng++;
		if(Group()&&z==pz&&abs(z-gz)<=2)for(int i=0;i<st.size()&&ng<cap;i++){ //one arriving while the group's lift still waits (one that comes back up by itself: the one that pressed it far away) gets on too if there is room
			if(st[i]||!w[i]||level.time-seen[i]>2||abs(bz[i]-z)>SquadRouteHandler.RT_STEP)continue;
			bool ok;vector2 v;[ok,v]=Spot(level.sectors[sec],On(mo[i])?mo[i].pos.xy:(ax[i],ay[i]),mo[i].radius);
			if(ok){st[i]=1;ga[i]=level.time;sx[i]=v.x;sy[i]=v.y;ng++;late=true;}
		}
		if(late)Spread();
		if(z==pz)for(int i=0;i<st.size();i++){ //anyone in line half over its edge where it stands (2 s after getting its spot, if it has one) is moved off, walking or not (its own walk may sit idle while it fights)
			if(st[i]==2||abs(z-bz[i])>SquadRouteHandler.RT_STEP||st[i]==1&&level.time-ga[i]<=TICRATE*2||!Lip(mo[i]))continue;
			st[i]=0;StepOff(i);
		}
		bool wait=false;for(int i=0;i<st.size()&&!wait;i++)wait=!st[i];
		if(wait&&!Group()&&z==pz&&abs(z-gz)>SquadRouteHandler.RT_STEP){ //riders still on it at the top a second after it stopped (fighting from it, or their walk ended there) while someone waits below: eased off it
			if(!stillat)stillat=level.time;
			else if(level.time-stillat>TICRATE)for(int i=0;i<st.size();i++)if(st[i]==2&&On(mo[i]))StepOff(i);
		}else stillat=0;
		//marines standing about on it without being in line (their walk ended there) while others need it: eased off it after a second
		array<Actor> idl;idlip=false;
		if((wait||Group())&&z==pz){
			Sector ls=level.sectors[sec];double rr=0;
			for(int i=0;i<ls.lines.size();i++)rr=max(rr,(ls.lines[i].v1.p-ls.centerspot).length());
			let it=BlockThingsIterator.CreateFromPos(ls.centerspot.x,ls.centerspot.y,z-8,64,rr+32,false);
			while(it.Next()){ //by body, not centre: one half over the edge is what makes it bounce
				let b=HDMobBase(it.thing);
				if(!b||b.squadrwping<1||Gone(b)||b.vel.length()>=1||abs(b.pos.z-z)>SquadRouteHandler.RT_STEP||mo.find(b)<mo.size()||idl.find(b)<idl.size()||!On(b))continue;
				idl.push(b);if(Lip(b))idlip=true;
			}
		}
		if(!idl.size())idleat=0;
		else if(!idleat)idleat=level.time;
		else if(level.time-idleat>TICRATE)for(int i=0;i<idl.size();i++)Ease(idl[i]);
	}
	void StepOff(int i){Ease(mo[i]);}
	void Ease(Actor m){
		vector2 d=(0,0);Sector s=level.sectors[sec];double bd=1e9;
		for(int j=0;j<s.lines.size();j++){ //to the nearest edge with floor at the lift's height beyond it (its exit, not the drop)
			let l=s.lines[j];Sector o=l.frontsector==s?l.backsector:l.frontsector;if(!o)continue;
			vector2 c=SquadRouteHandler.Closest(m.pos.xy,l.v1.p,l.v2.p);
			if(abs(o.floorplane.ZAtPoint(c)-z)>SquadRouteHandler.RT_STEP)continue;
			vector2 n=(l.delta.y,-l.delta.x).unit();if(l.frontsector==s)n=-n; //across the line, into the other side
			double dl=(c-m.pos.xy).length();if(dl<bd){bd=dl;d=c+n*(m.radius+8)-m.pos.xy;} //a body width past it
		}
		if(d.length()<1)d=level.Vec2Diff(Mid(m.pos.xy),m.pos.xy); //else away from the lift's middle
		if(d.length()<1)d=Actor.AngleToVector(m.angle,1);
		d=d.unit();
		for(int k2=0;k2<7;k2++)if(m.TryMove(m.pos.xy+Actor.RotateVector(d,((k2+1)/2)*(k2%2?45.:-45.))*3,false))return; //never off a ledge (no dropoff)
	}
}

//one route request; the handler fills it over the next tics
class SquadRoute{
	int ntight; //gaps too narrow for the asker found on the way
	vector2 from,to;bool climb,cancel,notrig;int ntele,nswitch; //teleporters taken, switches away from their door/lift used
	int state,why; //state 0 queued, 1 searching, 2 found, 3 none; why (3): 1 off the route map, 2 cut off (other group), 3 no way, 4 search too long, 5 map changed
	array<double> wx,wy;array<int> wflag,wcross,wuse,wjump; //waypoints; link flags on the leg into each; moving line crossed on that leg + the line that opens it (-1 none); jump (LK_JTAKE/LK_JUMP)
	array<Actor> firewho;array<double> firexx,fireyy,firerr; //harmful-fire sources this route considered, and their positions/reach when it was planned (firezone.zs)
	int asked,tics,nexp,npatch;double ms;
	vector2 keepat;double keepr; //a circle it stays out of (Ninja Pirate round the player, imps.zs)
	double step; //tallest step the asker can take, 0 = a marine's
	bool mob; //asked by an enemy that is no marine
	double darkdisc; //dark sectors cost this % less on the way: flank walks only (SquadDarkRoute, darkness.zs); 0 = off
	int wside; //set tripwires it walks round: 1 enemy marines', 2 friendly marines', 0 any (marinewire.zs)
	HDMobBase who;bool hop;double hoph; //asker: only the wires it knows count; it may hop them (its height for the headroom check)
	bool gate; //elective arrival: the platform budget and its per-marine forget cooldown apply (SquadRwElective; never cover/flee/door work)
	int jm,njump;double gapmax,climbmax,sawmax,ladmax,dnmax,jpen; //jumps/ladders/climbs the asker may use (SquadRtAbility, 0 = walking only), its limits, the walk-first margin per jump; jumps taken
	double Len(){ //walking length (teleporter hops count 0)
		double l=0;vector2 p=from;
		for(int i=0;i<wx.size();i++){vector2 q=(wx[i],wy[i]);if(!(wflag[i]&SquadRouteHandler.LK_TELEOUT))l+=(q-p).length();p=q;}
		return l;
	}
}
//Walks a marine along a route, one push per tic (the caller's AI should not move it meanwhile: CHF_DONTMOVE).
//Opens doors on the way, steers round props/teammates, re-plans when stuck (2 s under 0.3 m, or 3 s without getting 1 m closer to the next waypoint), gives up after 3 re-plans.
//Within 1.2 m of a point (1.5 m of the end) and 1 s without getting 0.3 m closer = on to the next one / there.
//Teleporters: walks onto the line (used for it if monsters can't), 3 tries a second apart, else that teleporter is skipped for 60 s.
//Shut door/lift: uses the line that opens it when within reach, else walks to that switch first (a trip, no switches of its own), uses it, walks back on.
//Waits while the door/lift moves (up to 20 s: a lift ride), 6 s when nothing moves, then re-plans.
//Takes turns (SquadRouteQ): one marine uses a door/lift switch or trip while the others wait, one at a time through a teleporter
//(the next once the last one has walked clear of where it came out), lifts carry one group at a time (see Ride).
//status: 0 waiting for the search, 1 walking, 2 there, -1 gave up (why: the route's why, 10 stuck, 11 door never opened, 12 teleporter failed, 13 switch out of reach, 14 waited 90 s for its turn, 15 jumps/ladders/climbs on it kept failing)
class SquadRouteWalker:Thinker{
	//the next shut door on the route within 15 m (along the route): the walker's marine rolls for it now (SquadBustAt claim)
	void ClaimAhead(SquadRouteHandler h){
		if(!mo||mo.squadbustph||level.time<mo.squadbustno||!sqai_bust)return;
		double m=HDCONST_ONEMETRE,d=0;vector2 at=mo.pos.xy;int n=rt.wx.size();
		for(int k=wi;k<n&&d<=15*m;k++){
			int li=rt.wcross[k];
			if(li>=0&&!(rt.wflag[k]&SquadRouteHandler.LK_TELE)){
				let ln=level.lines[li];
				vector2 mid=(ln.v1.p+ln.v2.p)*0.5;
				if(d+(mid-at).length()>15*m)return;
				vector2 lp=k>0?(rt.wx[k-1],rt.wy[k-1]):rt.from;
				Sector ds=h.Moves(ln.frontsector)||!ln.backsector?ln.frontsector:ln.backsector;
				if(!h.IsLift(ds)&&!h.LineOpen(li,lp)&&!h.LineBusy(li)){mo.SquadBustAt(self,li,ds.Index(),true);return;} //only the first shut door counts
			}
			vector2 q=(rt.wx[k],rt.wy[k]);d+=(q-at).length();at=q;
		}
	}
	HDMobBase mo;vector2 goal;double mult;bool face,climb;
	transient SquadRoute rt; //not saved: asks again after a load
	int status,why,wi,replans,stuckn,chkat,doorat,doorwait,began,doneat,opened;vector2 chkfrom;
	int progwi,progat;double progd;
	bool ladmoved; //re-planned because the ladder for the pair stands at another edge: no way after that = forget the destination
	vector2 stuckspot;bool stuckonce; //where its last re-plan for being stuck happened: stuck again within 1.5 m = the same snag, gives up at once
	int detside; //the side it last went round something by (1 left, -1 right): kept till it is past, turned round when that got it nowhere
	int detfree;
	int lasti,frz,badmask,propside,propstick;vector2 lastpos; //a push that doesn't move it (the engine refuses a step the check allowed): that way is skipped till it moves //progress check: 1 m closer to the current waypoint every 3 s, else re-plan (catches running in place)
	int ping,idle; //idle > 0: only moves it while the caller set ping within that many tics (its own AI took over meanwhile)
	bool nbm; //the marine's own +noblockmonst, put back when the walk ends or its own AI moves it
	int teleat,teletries,teleported,tripli,trips,pressed;bool trip;vector2 maingoal; //trip: on the way to switch tripli, then back to maingoal
	int tripkey,telewait; //the queue it walks that trip for; tics its turn at a teleporter waited for the last one to walk clear
	bool nopress;int qwait; //waiting its turn in a queue this tic (no pressing, no door timeouts); tics in a row spent so
	int offlift; //lift sector+1 it rode: never steps back onto it while others are queued for it or on it
	int ridebeg; //got a place in a lift group at (a lift that never gets there, say bounced back by someone half under a low ceiling: gives up after 45 s)
	transient SquadRoute rdrt;transient array<int> rda,rdb,rds;transient array<double> rdz0,rdz1,rdax,rday,rdex,rdey;transient array<bool> rdone,rdset,rdst; //lift rides on route rdrt
	static SquadRouteWalker Go(HDMobBase mo,vector2 to,double mult=1,bool face=true,bool climb=false){
		let w=new("SquadRouteWalker");
		w.mo=mo;w.goal=to;w.mult=mult;w.face=face;w.climb=climb;
		w.began=level.time;w.chkat=level.time+TICRATE;w.chkfrom=mo.pos.xy;w.nbm=mo.bnoblockmonst;
		return w;
	}
	override void OnDestroy(){if(rt)rt.cancel=true;JumpStop();if(mo)mo.SquadLadClaimDrop("walk ended");Pass(false);super.OnDestroy();}
	bool SameSnag(){ //stuck where it got stuck before the last re-plan: the same route would snag the same way
		detside=-detside;
		let h=SquadRouteHandler.Get();if(h&&rt&&wi<rt.wx.size()){vector2 d=level.Vec2Diff(mo.pos.xy,(rt.wx[wi],rt.wy[wi]));double l=d.length();h.TightAdd(mo.pos.xy+(l>1?d/l*min(l,mo.radius):(0,0)),mo.radius,false);} //the next route goes another way if there is one
		bool same=stuckonce&&level.Vec2Diff(stuckspot,mo.pos.xy).length()<1.5*HDCONST_ONEMETRE;
		stuckonce=true;stuckspot=mo.pos.xy;
		return same;
	}
	void Replan(){if(rt)rt.cancel=true;rt=null;wi=0;JumpStop();if(mo)mo.SquadLadClaimDrop("replanning");}
	void Fail(int w){status=-1;why=w;if(rt)rt.cancel=true;JumpStop();if(mo)mo.SquadLadClaimDrop("route gave up");Pass(false);}
	//---- jumps, ladders, climbs in the route (step 9): at the take-off spot the marine's own move takes over (SquadRtMove), the walk goes on from where it lands
	int jgo,jat; //a move under way (since): runs to its end even while the walk's owner is busy (a marine halfway up a ladder)
	void JumpStop(){if(jgo&&mo)mo.SquadRtMove(0,null,-1);jgo=0;}
	void JumpLeg(SquadRouteHandler h){
		int j=rt.wjump[wi];
		if(j<0||j>=h.jfrom.size()){Replan();return;}
		if(!jgo){
			if(mo.pos.z>mo.floorz+1){Hold();return;} //still in the air (a drop on the way): waits
			if(level.Vec2Diff(mo.pos.xy,(rt.wx[wi],rt.wy[wi])).length()<20&&AtLevel(wi)){wi++;return;} //already there (pushed up/over meanwhile)
			int r=mo.SquadRtMove(1,h,j);
			if(r<0){JumpFail(h,j,r);return;}
			jgo=1;jat=level.time;Hold();return;
		}
		int r=mo.SquadRtMove(2,h,j);
		if(r==3){jat=level.time;Hold();return;} //waits at the foot for covering fire / out of sight (combat), not for a place
		if(r==1&&level.time-jat<TICRATE*25){Hold();return;}
		if(r==1){mo.SquadRtMove(0,h,j);r=-1;} //25 s: gave up on it
		jgo=0;
		if(r==2&&AtLevel(wi)){wi++;progat=0;Hold();return;}
		JumpFail(h,j,r==2?-1:r);
	}
	//-1: the move failed (a wrong landing, no room on top): that jump is skipped 60 s by everyone; -2: not now for this marine (blocked on the way, no ladder left): a fresh route
	void JumpFail(SquadRouteHandler h,int j,int r){if(r!=-2)h.Ban(-1-j);Replan();if(++replans>3)Fail(15);}
	void Pass(bool on){
		if(mo)mo.bnoblockmonst=on||nbm;if(!on)Undrop();
		if(on&&mo){if(!hc&&mo.liveheight>SquadRouteHandler.RT_H)hc=SquadHeightCap.Cap(mo);if(hc)hc.held=level.time;}
	}
	SquadHeightCap hc;
	bool dropset; //it set +dropoff for a step down a ledge on its route (marines walk off nothing deeper than a step, HD's chase sets +nodropoff on the ground): taken back after
	void Undrop(){if(dropset&&mo)mo.bdropoff=false;dropset=false;} //monster-blocking map lines don't hold it while it walks a route
	transient Actor blk;int blkn; //a standing teammate in the way straight ahead, tics in a row: it steps aside (an arrived marine parked on a teleporter exit or in a doorway)
	void MakeWay(vector2 to){
		let b=HDMobBase(blk);blk=null;
		if(!b||b==mo||b.player||b.health<1||b.bFRIENDLY!=mo.bFRIENDLY||b.vel.xy.length()>1||SquadRouteQ.Gone(b)){blkn=0;return;}
		if(++blkn<12)return; //a third of a second: someone just passing gets the chance to walk on
		vector2 aw=level.Vec2Diff(mo.pos.xy,b.pos.xy);vector2 sd=(-to.y,to.x);if(sd dot aw<0)sd=-sd; //the side of our path it already stands on
		if(!b.TryMove(b.pos.xy+sd*4,false)&&!b.TryMove(b.pos.xy-sd*4,false))b.TryMove(b.pos.xy+to*4,false); //else on ahead of us
		if(blkn>TICRATE*2)blkn=0; //2 s: lets the stuck check re-plan round it instead
	}
	transient name dbgthing;transient int dbgline;transient int dbgmask; //tests: per direction, 1 = checkmove, 2 = blocking/teleporter line, 3 = drop
	bool StepOk(SquadRouteHandler h,vector2 d,double v,bool drop,int tele=-1,int i=0){
		if(!mo.checkmove(mo.pos.xy+d*max(v,4))){dbgmask|=1<<(i*2);if(!i){blk=mo.BlockingMobj;dbgthing=mo.BlockingMobj?mo.BlockingMobj.GetClassName():'';dbgline=mo.BlockingLine?mo.BlockingLine.Index():-1;}return false;}
		if(h.CrossesBlock(mo.pos.xy,mo.pos.xy+d*(mo.radius+8),tele,tele>=0?0:mo.radius)){dbgmask|=2<<(i*2);return false;} //never steps over a teleporter (but the one it is taking)
		if(offlift){Sector ls=level.sectors[offlift-1];if(!SquadRouteQ.BodyOn(ls,mo.pos.xy,mo.radius)&&SquadRouteQ.BodyOn(ls,mo.pos.xy+d*max(v,4),mo.radius)&&h.LiftTaken(offlift-1,mo)){dbgmask|=2<<(i*2);return false;}}
		vector2 a=mo.pos.xy+d*(mo.radius+8),m=mo.pos.xy+d*(mo.radius*0.5+4);
		double low=mo.pos.z-(drop&&!i?SquadRouteHandler.RT_DROP*1.5:drop||!i?SquadRouteHandler.RT_DROP:mo.maxstepheight); //a drop leg down two ledges close together: its body hangs over both
		// //straight along its leg: the route already checked that line (drops up to RT_DROP); detours only step down
		if(min(mo.GetZAt(a.x,a.y,0,GZF_ABSOLUTEPOS),mo.GetZAt(m.x,m.y,0,GZF_ABSOLUTEPOS))<low){dbgmask|=3<<(i*2);return false;}
		return true;
	}
	bool InReach(int li,double r){let l=level.lines[li];return SquadRouteHandler.PtSeg(mo.pos.xy,l.v1.p,l.v2.p)<mo.radius+r;}
	//time spent waiting at a door or lift (sec), kept on the marine so a new plan or walk doesn't start it again: 20 s with nothing moving or
	//40 s while it moves (n = 2 or 1 a tic), then every marine plans round it for 60 s
	bool DoorSpent(SquadRouteHandler h,int sec,int n){
		if(mo.squaddwsec!=sec+1||level.time-mo.squaddwt>TICRATE*60){mo.squaddwsec=sec+1;mo.squaddwn=0;}
		mo.squaddwn+=n;mo.squaddwt=level.time;
		if(mo.squaddwn<TICRATE*40)return false;
		mo.squaddwn=0;h.Ban(SquadRouteHandler.RT_SKIPSEC-sec);
		SquadAILog.Mob(mo,"route: door or lift never let it through, another way for 60 s");
		return true;
	}
	//in on one side of the door, lift or crusher it waited at and out on another: it let him through, the time spent there starts over
	int thsec[2],thin[2];bool thon[2];vector2 thp;
	void Through(){
		vector2 p=mo.pos.xy;
		for(int k=0;k<2;k++){
			int s=k?mo.squadcrwsec:mo.squaddwsec;bool on=s>0&&mo.cursector.Index()+1==s;
			if(s!=thsec[k]){thsec[k]=s;thin[k]=-1;thon[k]=on;continue;}
			if(on==thon[k])continue;
			thon[k]=on;int l=EdgeOver(level.sectors[s-1],thp,p);
			if(on){thin[k]=l;continue;}
			if(l>=0&&thin[k]>=0&&!SameEdge(l,thin[k])){if(k)mo.squadcrwn=0;else mo.squaddwn=0;}
			thin[k]=-1;
		}
		thp=p;
	}
	static int EdgeOver(Sector s,vector2 a,vector2 b){ //the line of s crossed from a to b
		vector2 d=b-a;
		for(int i=0;i<s.lines.size();i++){
			let l=s.lines[i];if(!l.backsector||l.frontsector==l.backsector||level.PointOnLineSide(a,l)==level.PointOnLineSide(b,l))continue;
			vector2 u=l.v1.p-a,v=l.v2.p-a;
			if((d.x*u.y-d.y*u.x)*(d.x*v.y-d.y*v.x)<=0)return l.Index();
		}
		return -1;
	}
	static bool SameEdge(int a,int b){ //one straight edge, cut into several lines
		if(a==b)return true;
		let l=level.lines[a];let m=level.lines[b];vector2 n=m.delta.unit(),u=l.v1.p-m.v1.p,v=l.v2.p-m.v1.p;
		return abs(n.x*u.y-n.y*u.x)<1&&abs(n.x*v.y-n.y*v.x)<1;
	}
	void StartTrip(SquadRouteHandler h,int u,int li,int key){
		if(key>=0&&DoorSpent(h,key,TICRATE*13)){doorwait=0;Replan();replans=0;return;} //the fourth walk to a switch for the same door
		trip=true;tripli=u;tripkey=key;maingoal=goal;trips++;doorwait=0;
		goal=h.TrigSpot(u,h.TrigSector(u,li),mo.pos.xy);
		Replan();
	}
	void EndTrip(SquadRouteHandler h){
		trip=false;goal=maingoal;
		if(InReach(tripli,64)&&SquadRouteHandler.Press(mo,tripli)){pressed++;opened++;doorat=level.time+TICRATE*2;}
		else{h.Ban(tripli);if(++replans>3){Fail(13);return;}}
		Replan();
	}
	//on the lift it waits for: walks to a spot with its whole body on it (half under a low ceiling next to it = the lift can't rise and goes back down)
	int liftsec;vector2 liftspot;bool liftok;
	void Aboard(SquadRouteHandler h,int li){
		if(!rt||wi>=rt.wuse.size())return; //re-planned this tic
		int u=rt.wuse[wi];if(u<0)u=h.FindTrig(li,mo.pos.xy);
		Sector s=null;let ln=level.lines[li];
		if(u>=0){int k=SquadRouteHandler.TrigKind(level.lines[u]);if(k==1)return;if(k>=2)s=h.TrigSector(u,li);} //doors: stays outside the door's own sector; lifts: the side the switch moves, wherever its centre stands now
		if(!s&&liftsec>0){Sector q=level.sectors[liftsec-1];if(q==ln.frontsector||q==ln.backsector)s=q;} //the lift's far edge (nothing to press there): the lift it is already boarding
		if(!s){double bd=1e9;for(int k=0;k<2;k++){Sector q=k?ln.backsector:ln.frontsector;if(!q||!h.Moves(q))continue;double dz=abs(q.floorplane.ZAtPoint(mo.pos.xy)-mo.pos.z);if(dz<bd){bd=dz;s=q;}}} //else the moving side at its level
		if(!s||!h.Moves(s))return;
		if(liftsec!=s.Index()+1){
			liftsec=s.Index()+1;vector2 aim=mo.pos.xy;
			if(u>=0&&h.RideSec(u,li,mo.pos.xy)==s){let t=level.lines[u];aim=(t.v1.p+t.v2.p)*0.5;} //riding it: stands by the line it uses
			[liftok,liftspot]=FitSpot(s,aim);
		}
		if(!liftok||abs(s.floorplane.ZAtPoint(liftspot)-mo.pos.z)>mo.MaxStepHeight)return; //lift not at its level (still coming): waits where it is
		vector2 d=level.Vec2Diff(mo.pos.xy,liftspot);double l=d.length(),v=max(mo.speed,1)*0.29*mult;
		mo.vel.xy=l>4?d/l*min(v,l*0.15):(0,0); //eased in (momentum carries it ~7x a push): stands still on the spot instead of wobbling round it
	}
	bool,vector2 FitSpot(Sector s,vector2 aim){ //nearest spot where its body fits inside s, 4 units spare
		array<double> pb;SquadRouteQ.Boxes(s,pb);int b=SquadRouteQ.BoxAt(pb,aim);
		double x0=pb[b],y0=pb[b+1],x1=pb[b+2],y1=pb[b+3],r=mo.radius+4,g=SquadRouteQ.Grid(x1-x0,y1-y0);
		bool ok=false;vector2 best=(0,0);double bd=1e18;
		for(double x=x0+r;x<=x1-r;x+=g)for(double y=y0+r;y<=y1-r;y+=g){
			vector2 c=(x,y);double d=(c-aim).length();if(d>=bd)continue;
			bool fit=level.PointInSector(c)==s;
			for(int q=0;q<8&&fit;q++)fit=level.PointInSector(c+Actor.AngleToVector(q*45,q%2?r*1.42:r))==s;
			if(fit){ok=true;best=c;bd=d;}
		}
		return ok,best;
	}
	//a leg that only cuts across a lift's corner, from its low end to its high end, has no point on the lift: it gets one (a spot its whole body fits on), so it is ridden like any other lift
	void AcrossLift(SquadRouteHandler h){
		for(int i=wi;i<rt.wx.size();i++){
			int li=rt.wcross[i];if(li<0||rt.wflag[i]&(SquadRouteHandler.LK_TELE|SquadRouteHandler.LK_TELEOUT|SquadRouteHandler.LK_JTAKE|SquadRouteHandler.LK_JUMP))continue;
			vector2 p0=i?(rt.wx[i-1],rt.wy[i-1]):rt.from,p1=(rt.wx[i],rt.wy[i]);
			Sector s0=level.PointInSector(p0),s1=level.PointInSector(p1);
			if(abs(s0.floorplane.ZAtPoint(p0)-s1.floorplane.ZAtPoint(p1))<=SquadRouteHandler.RT_STEP)continue;
			let ln=level.lines[li];Sector s=null;
			for(int k=0;k<2&&!s;k++){Sector q=k?ln.backsector:ln.frontsector;if(q&&q!=s0&&q!=s1&&h.Moves(q)&&h.IsLift(q))s=q;}
			if(!s)continue;
			bool ok;vector2 sp;[ok,sp]=FitSpot(s,SquadRouteHandler.Closest((p0+p1)*0.5,ln.v1.p,ln.v2.p));if(!ok)continue;
			int en=-1,ex=-1;double et=2,xt=-1; //the edges it steps on and off by
			for(int j=0;j<s.lines.size();j++){
				let l=s.lines[j];if(!l.backsector)continue;
				double t=h.SegT(p0,sp,l.v1.p,l.v2.p);if(t>=0&&t<et&&(l.frontsector==s0||l.backsector==s0)){et=t;en=l.Index();}
				t=h.SegT(sp,p1,l.v1.p,l.v2.p);if(t>xt&&(l.frontsector==s1||l.backsector==s1)){xt=t;ex=l.Index();}
			}
			if(ex<0)continue;
			if(en<0)en=li;
			rt.wx.Insert(i,sp.x);rt.wy.Insert(i,sp.y);rt.wflag.Insert(i,rt.wflag[i]);rt.wcross.Insert(i,en);rt.wuse.Insert(i,rt.wuse[i]);rt.wjump.Insert(i,-1);
			rt.wcross[i+1]=ex;rt.wuse[i+1]=-1;i++;
		}
	}
	//lift rides on the route: runs of waypoints on a lift whose ends differ in height by more than a step
	void Rides(SquadRouteHandler h){
		rdrt=rt;ridebeg=0;rda.clear();rdb.clear();rds.clear();rdex.clear();rdey.clear();rdz0.clear();rdz1.clear();rdax.clear();rday.clear();rdone.clear();rdset.clear();rdst.clear();
		AcrossLift(h);
		int n=rt.wx.size();
		Sector on=level.PointInSector(mo.pos.xy);bool st0=false; //planned while standing on a lift: the ride starts right here, its own spot goes in as the first waypoint
		if(n&&h.Moves(on)&&h.IsLift(on)&&!wi&&!(rt.wflag[0]&(SquadRouteHandler.LK_JUMP|SquadRouteHandler.LK_TELE))){
			if(level.PointInSector((rt.wx[0],rt.wy[0]))==on)st0=true;
			else if(rt.wcross[0]>=0&&(level.lines[rt.wcross[0]].frontsector==on||level.lines[rt.wcross[0]].backsector==on)&&!h.LineOpen(rt.wcross[0],mo.pos.xy)
				&&abs(EdgeZ(on,rt.wcross[0],(rt.wx[0],rt.wy[0]))-on.CenterFloor())>SquadRouteHandler.RT_STEP){
				rt.wx.Insert(0,mo.pos.x);rt.wy.Insert(0,mo.pos.y);rt.wflag.Insert(0,0);rt.wcross.Insert(0,-1);rt.wuse.Insert(0,-1);rt.wjump.Insert(0,-1);
				n++;st0=true;
			}
		}
		for(int i=0;i<n;i++){
			Sector s=level.PointInSector((rt.wx[i],rt.wy[i]));
			if(!h.Moves(s)||!h.IsLift(s))continue;
			int b=i;while(b+1<n&&level.PointInSector((rt.wx[b+1],rt.wy[b+1]))==s)b++;
			if(b+1>=n)break; //ends on it: no ride
			double z0=EdgeZ(s,rt.wcross[i],i?(rt.wx[i-1],rt.wy[i-1]):rt.from),z1=EdgeZ(s,rt.wcross[b+1],(rt.wx[b+1],rt.wy[b+1]));
			if(abs(z1-z0)>SquadRouteHandler.RT_STEP){
				int u=rt.wuse[b+1];if(u<0&&rt.wcross[b+1]>=0)u=h.FindTrig(rt.wcross[b+1],(rt.wx[b],rt.wy[b]));
				vector2 aim=(rt.wx[i],rt.wy[i]);if(u>=0&&SquadRouteHandler.RideTrig(level.lines[u],s))aim=(level.lines[u].v1.p+level.lines[u].v2.p)*0.5; //the one that sends it stands by its line
				rda.push(i);rdb.push(b);rds.push(s.Index());rdz0.push(z0);rdz1.push(z1);rdax.push(aim.x);rday.push(aim.y);rdex.push(rt.wx[i]);rdey.push(rt.wy[i]);rdone.push(false);rdset.push(false);rdst.push(!i&&st0);
			}
			i=b;
		}
	}
	//a lift ahead on its route, at the wrong height and only called by a switch elsewhere: if that switch is nearer than the lift and nobody went for it yet,
	//it goes there first instead of walking to the lift and back (the others walk on to the lift and wait)
	int ecnext;
	bool EarlyCall(SquadRouteHandler h){
		if(trip||level.time<ecnext)return false;
		ecnext=level.time+TICRATE/2;
		if(rdrt!=rt)Rides(h);
		for(int r=0;r<rda.size();r++){
			if(rdone[r]||wi>rda[r])continue;
			Sector ls=level.sectors[rds[r]];
			if(SquadRouteHandler.Busy(ls)||abs(ls.CenterFloor()-rdz0[r])<=SquadRouteHandler.RT_STEP)return false; //coming, or already there
			int a=rda[r],li=rt.wcross[a];if(li<0)return false;
			int u=rt.wuse[a];
			if(u>=0&&(h.Banned(u)||!SquadRouteHandler.TrigKind(level.lines[u])))u=-1;
			if(u<0)u=h.FindTrig(li,a?(rt.wx[a-1],rt.wy[a-1]):rt.from);
			if(u<0||SquadRouteHandler.RideTrig(level.lines[u],ls))return false; //none, or used from on the lift: the usual way
			let ul=level.lines[u];vector2 um=(ul.v1.p+ul.v2.p)*0.5;
			if(level.Vec2Diff(mo.pos.xy,um).length()>=level.Vec2Diff(mo.pos.xy,(rt.wx[a],rt.wy[a])).length())return false; //the lift is nearer
			let dq=h.Q(ls.Index(),false);if(dq&&dq.w.size()&&!dq.Head(self))return false; //a teammate is on it
			h.Q(ls.Index()).Join(self);
			StartTrip(h,u,li,ls.Index());
			return true;
		}
		return false;
	}
	static double EdgeZ(Sector s,int li,vector2 p){ //floor beside lift s where the route steps on/off it: the far side of the line crossed there, else the waypoint's floor
		if(li>=0){let l=level.lines[li];Sector o=l.frontsector==s?l.backsector:l.backsector==s?l.frontsector:null;if(o)return o.floorplane.ZatPoint((l.v1.p+l.v2.p)*0.5);}
		return level.PointInSector(p).floorplane.ZatPoint(p);
	}
	void Settle(vector2 sp){ //onto its spot, eased in (momentum carries it ~7x a push): stands still on it instead of wobbling round it
		vector2 d=level.Vec2Diff(mo.pos.xy,sp);double l=d.length(),v=max(mo.speed,1)*0.29*mult;
		mo.vel.xy=l>4?d/l*min(v,l*0.15):(0,0);
	}
	//a lift ride: queues at the lift; first in line (lift elsewhere) calls it; once it is at their height and clear, the first ones waiting board together on their own spots;
	//the group member first in line sends it (all on their spots, or 3 s after it got on its own with nobody half on it, 10 s at most); riders hold their spots till it stands still at its other height,
	//then step off (or fight from it first: their own AI). 0 = carry on walking, 1 = handled this tic
	int Ride(SquadRouteHandler h){
		if(rdrt!=rt)Rides(h);
		int r=-1;for(int k=0;k<rda.size();k++)if(!rdone[k]&&wi>=rda[k]&&wi<=rdb[k]+1){r=k;break;}
		if(r<0)return 0;
		Sector ls=level.sectors[rds[r]];
		if(rdst[r]){ //already on it when it planned this: boards at whatever height the lift stands
			let q1=h.Q(rds[r]+SquadRouteHandler.QK_RIDE,false);int i1=q1?q1.Find(self):-1;
			if(i1<0||q1.st[i1]!=2){
				if(!SquadRouteQ.BodyOn(ls,mo.pos.xy,mo.radius)){if(q1)q1.Leave(self);Replan();if(++replans>3)Fail(11);return 1;} //got off it (eased or pushed): a new way from there
				rdz0[r]=ls.CenterFloor();
				if(abs(rdz0[r]-rdz1[r])<=SquadRouteHandler.RT_STEP){if(q1)q1.Leave(self);rdone[r]=true;ridebeg=0;offlift=rds[r]+1;wi=rdb[r]+1;return 0;} //it stands where the route goes on
			}
		}
		if(wi<=rda[r]&&(mo.pos.xy-(rt.wx[rda[r]],rt.wy[rda[r]])).length()>192&&!SquadRouteQ.BodyOn(ls,mo.pos.xy,mo.radius+16)){ //joins the line once it gets there (5 m)
			let q0=h.Q(rds[r]+SquadRouteHandler.QK_RIDE,false);if(!q0||q0.Find(self)<0)return 0;
		}
		let q=h.Q(rds[r]+SquadRouteHandler.QK_RIDE);
		int e=rdb[r]+1,i=q.Join(self,rdz0[r],(rdax[r],rday[r]));
		bool atz=abs(q.z-rdz0[r])<=SquadRouteHandler.RT_STEP;
		if(!q.st[i]&&q.Head(self)&&q.Clear()&&!q.Group()&&atz&&q.z==q.pz){q.Form();i=q.Find(self);}
		if(!q.st[i]){
			if(q.Head(self)&&q.Clear()&&!q.Group()&&!atz)return 0; //first in line, lift elsewhere: calls it (the door/lift code below)
			nopress=true;
			if(q.On(mo)&&level.PointInSector(mo.pos.xy)!=ls&&abs(q.z-rdz0[r])<=SquadRouteHandler.RT_STEP){ //on its edge while it isn't its turn: back off it before it moves
				vector2 aw=level.Vec2Diff((rt.wx[rda[r]],rt.wy[rda[r]]),mo.pos.xy);double al=aw.length();
				if(al>0.01)mo.vel.xy=aw/al*max(mo.speed,1)*0.29*mult;
				Hold();return 1;
			}
			if(q.Lip(mo)&&abs(q.z-rdz0[r])<=SquadRouteHandler.RT_STEP){q.StepOff(i);Hold();return 1;} //half over its edge, centre on it: off (the lift would catch it under the ceiling beside it and bounce back)
			if(q.On(mo,40)&&!q.On(mo)){ //not its turn: stands back 1.5 m from it, so whoever's turn it is gets past
				vector2 aw=level.Vec2Diff(q.Mid(mo.pos.xy),mo.pos.xy);double al=aw.length();
				if(al>0.01){
					aw/=al;
					for(int k=0;k<5;k++){vector2 dv=Actor.RotateVector(aw,((k+1)/2)*(k%2?45.:-45.));if(mo.CheckMove(mo.pos.xy+dv*8)){mo.vel.xy=dv*max(mo.speed,1)*0.29*mult;break;}} //straight away, else up to 90 degrees off (a teammate or wall in the way)
				}
				Hold();return 1;
			}
			if(wi<e&&!q.On(mo)&&!q.On(mo,48)){if((mo.pos.xy-(rt.wx[rda[r]],rt.wy[rda[r]])).length()<160)Hold();return 0;} //walks up to it (others in the way are no reason to re-plan)
			mo.vel.xy*=0.5;Hold();return 1; //waits beside it
		}
		vector2 sp=(q.sx[i],q.sy[i]);
		if(!ridebeg)ridebeg=level.time;
		else if(level.time-ridebeg>TICRATE*45){DoorSpent(h,rds[r],TICRATE*20);q.Leave(self);Replan();if(++replans>3)Fail(11);return 1;}
		if(q.st[i]==1){
			if(offlift==rds[r]+1)offlift=0;
			for(int k=rda[r];k<e;k++){rt.wx[k]=sp.x;rt.wy[k]=sp.y;} //its spot can change (a new one after the lift bounced back)
			if(level.time-q.ga[i]>TICRATE*2&&q.Lip(mo)){q.st[i]=0;return 1;} //2 s after it got its spot and still half over its edge (no way to it past the others): off it, next trip (a lift that leaves by itself would catch it under the ceiling beside it and bounce back)
			double d=level.Vec2Diff(mo.pos.xy,sp).length();
			bool onl=q.On(mo),strt=onl||h.Walk(-1,-1,mo.pos.xy,sp,mo.radius,true)>=0;
			if(wi<rda[r]&&strt)wi=rda[r]; //straight there if it can (the lift waits only a few seconds)
			else if(!strt){ //a wall corner between: onto the lift by its entrance first, never back along the route
				vector2 en=(rdex[r],rdey[r]),de=level.Vec2Diff(mo.pos.xy,en);double dl=de.length();
				if(!(dl>1&&dl<192&&h.Walk(-1,-1,mo.pos.xy,en,mo.radius,true)>=0)){ //the corner clips that too (waited beside the entrance): to a body width in front of it first
					int cl=rt.wcross[rda[r]];dl=0;
					if(cl>=0){
						let l=level.lines[cl];vector2 c=SquadRouteHandler.Closest(en,l.v1.p,l.v2.p),nn=(l.delta.y,-l.delta.x).unit();
						if(level.PointInSector(c+nn*4)==ls)nn=-nn;
						vector2 fr=c+nn*(mo.radius+12);de=level.Vec2Diff(mo.pos.xy,fr);dl=de.length();
						if(dl>192||h.Walk(-1,-1,mo.pos.xy,fr,mo.radius,true)<0)dl=0;
					}
				}
				if(dl>1){mo.vel.xy=de/dl*min(max(mo.speed,1)*0.29*mult,dl);if(face)mo.angle+=clamp(Actor.deltaangle(mo.angle,atan2(de.y,de.x)),-20,20);Hold();return 1;}
			}
			if(wi<e&&!(q.On(mo)&&d<20))return 0; //walks onto its spot
			wi=e;Settle(sp);
			if(q.Owner()==i){
				if(d<10&&!q.aboardat)q.aboardat=level.time;
				if(!SquadRouteHandler.Busy(ls)&&level.time>=doorat&&(q.AllAboard()&&q.NoLip()||q.aboardat&&level.time-q.aboardat>TICRATE*3&&q.NoLip()||level.time-q.gat>TICRATE*10)){
					doorat=level.time+TICRATE*2;
					int li=rt.wcross[e],u=rt.wuse[e];
					if(u>=0&&(h.Banned(u)||!SquadRouteHandler.TrigKind(level.lines[u])))u=-1;
					if(u<0&&li>=0)u=h.FindTrig(li,mo.pos.xy);
					if(u>=0){
						if(InReach(u,96-mo.radius)){SquadRouteHandler.Press(mo,u);opened++;}
						else{let l=level.lines[u];q.ToLine(i,SquadRouteHandler.Closest(mo.pos.xy,l.v1.p,l.v2.p));} //a big lift: over to its line first
					}
				}
			}
			if(++doorwait>TICRATE*20){doorwait=0;DoorSpent(h,rds[r],TICRATE*20);q.Leave(self);Replan();if(++replans>3)Fail(11);return 1;}
			Hold();return 1;
		}
		doorwait=0;mo.squaddwn=0; //riding
		if(abs(q.z-rdz1[r])<=mo.maxstepheight&&q.z==q.pz){rdone[r]=true;ridebeg=0;offlift=rds[r]+1;wi=e;return 0;} //standing still at its other height: steps off
		Settle(sp);Hold();return 1;
	}
	//near a point on another level (below a ledge, a lift's far end) is not there; just past a ledge edge it may still stand on top (body over the edge): there once its centre is in the point's sector
	bool AtLevel(int i){vector2 p=(rt.wx[i],rt.wy[i]);let s=level.PointInSector(p);double dz=s.floorplane.ZAtPoint(p)-mo.pos.z;return abs(dz)<=mo.maxstepheight||dz<0&&dz>=-SquadRouteHandler.RT_DROP&&level.PointInSector(mo.pos.xy)==s;}
	void Hold(){chkat=level.time+TICRATE;chkfrom=mo.pos.xy;progat=level.time;}
	bool ClearTo(SquadRouteHandler h,int i){ //room for its body straight from here to point i, or none from the point it is near either (else it walks onto that point first: no cutting a corner into a wall's end)
		if(rt.wflag[i]&(SquadRouteHandler.LK_TELE|SquadRouteHandler.LK_JUMP))return true;
		vector2 b=(rt.wx[i],rt.wy[i]);double r=mo.radius+2;
		if(h.Walk(-1,-1,mo.pos.xy,b,r,true)>=0)return true;
		if(h.whyline>=0&&SquadRouteHandler.PtSeg(mo.pos.xy,level.lines[h.whyline].v1.p,level.lines[h.whyline].v2.p)<r)return true; //already against that wall: holding can't help
		return h.Walk(-1,-1,(rt.wx[i-1],rt.wy[i-1]),b,r,true)<0; //that leg is just as tight: holding can't help
	}
	override void Tick(){
		let h=SquadRouteHandler.Get();if(h){h.rstep=h.StepOf(mo);h.tfree=!h.TeleMay(mo);}
		if(mo&&mo.health>0)Through();
		TickWalk();
		if(h){h.rstep=SquadRouteHandler.RT_STEP;h.tfree=!sqai_rttele;}
	}
	//a ceiling on its way down or up over the floor ahead (not a door): goes in only with time to get across before it is too low
	int cruli,crut;double cruz;
	bool UnderCrusher(SquadRouteHandler h,int li,vector2 lp){
		let ln=level.lines[li];if(!ln.backsector)return false;
		let s=level.PointOnLineSide(lp,ln)==0?ln.backsector:ln.frontsector;
		let cg=Ceiling(s.ceilingdata);if(!cg||!cg.getDirection()||SquadCrushHandler.Locked(cg)||SquadCrushHandler.Runs(mo.cursector)||mo.floorsector==s)return false; //stopped: a plain ceiling; under one already: on it goes
		double z=s.CenterCeiling(),was=cruz;bool known=cruli==li+1&&crut==level.time-1;
		if(mo.squadcrwsec!=s.Index()+1||level.time-mo.squadcrwt>TICRATE*20){mo.squadcrwsec=s.Index()+1;mo.squadcrwn=0;} //kept on the marine: a new plan does not start the wait again
		if(mo.squadcrwt!=level.time||!mo.squadcrwn)mo.squadcrwn++;mo.squadcrwt=level.time;
		cruli=li+1;crut=level.time;cruz=z;
		if(mo.squadcrwn>TICRATE*15)return false; //never enough time under this one: takes its chance
		if(!known)return true;
		double v=abs(z-was);if(v<0.01)return true; //turning round
		double d=0;vector2 at=mo.pos.xy;array<Sector> more; //a crusher made of several sectors: all of them in one go
		for(int k=wi;k<rt.wx.size();k++){vector2 b=(rt.wx[k],rt.wy[k]);d+=(b-at).length();at=b;let bs=level.PointInSector(b);if(k>wi&&bs!=s){if(!SquadCrushHandler.Runs(bs))break;more.push(bs);}}
		double need=(d+mo.radius*2)/max(1,max(mo.speed,1)*0.29*mult)*1.3+8;
		for(int k=0;k<more.size();k++)if(SquadCrushHandler.Early(more[k],mo.height,need))return true;
		return (z-s.CenterFloor()-mo.height-4)/v<need;
	}
	vector2 tpat;int tpt; //where it was last tic
	void TickWalk(){
		if(!mo||mo.health<1){Destroy();return;}
		if(status==2||status<0)return;
		let h=SquadRouteHandler.Get();
		if(!h){Fail(1);return;}
		if(!rt){
			wi=0;if(jgo)JumpStop();if(mo.squadladclaimj>=0)mo.SquadLadClaimDrop("replanning"); //a loaded save keeps the old place, jump and ladder of a route that is planned anew
			rt=h.Ask(mo.pos.xy,goal,climb,trip);rt.step=h.StepOf(mo);rt.mob=h.IsMob(mo);mo.SquadWireRoute(rt);mo.SquadDarkRoute(rt);if(mo.squadpainp)mo.squadpainp.RouteKeep(rt);
			if(!trip){mo.SquadRtAbility(rt);rt.gate=mo.SquadRwElective(mo.squadrwby);} //elective arrivals obey the platform budget
		}
		if(rt.state<2){status=0;chkat=level.time+TICRATE;chkfrom=mo.pos.xy;return;}
		if(rt.state==3){
			if(trip)EndTrip(h);
			else{
				if(ladmoved){ladmoved=false;mo.SquadCrowdForget(h.CrowdGroup(goal));} //no way to the existing ladder's end: forget that destination for now
				Fail(rt.why);
			}
			return;
		}
		status=1;
		bool sent=tpt==level.time-1&&level.Vec2Diff(tpat,mo.pos.xy).length()>160;tpat=mo.pos.xy;tpt=level.time;
		if(sent&&h.tfree&&!jgo){Replan();if(++replans>3)Fail(12);return;} //walked over a teleporter it doesn't care about: goes on from where it came out
		if(!jgo){ //commit to the next ladder leg NOW: free = claim; busy/full = not now (cooldown, fall through), never wait or poll
			int lj=-1;
			for(int k=wi;k<rt.wjump.size();k++){
				int jj=rt.wjump[k];
				if(jj>=0&&(h.jkind[jj]==SquadRouteHandler.JK_LADUP||h.jkind[jj]==SquadRouteHandler.JK_LADDN)){lj=jj;break;}
			}
			if(lj>=0){
				if(mo.squadladclaimj!=lj||!mo.squadladclaim){
					if(mo.squadladclaim)mo.SquadLadClaimDrop("next ladder leg");
					int sr=mo.SquadLadRouteReserve(h,lj,rt.gate);
					if(sr==2){ //an existing ladder for the pair is at another edge: ask the route again to that end, never build a second
						Replan();ladmoved=true;
						if(++replans>3){Fail(15);return;}
						return;
					}
					if(sr<=0){Fail(sr==0?16:15);return;} //not now, or this marine cannot: nothing held, no waiting
					ladmoved=false;
				}
			}else if(mo.squadladclaim||mo.squadladclaimj>=0)mo.SquadLadClaimDrop("no ladder leg left");
		}
		if(level.time<mo.squadwhopt&&!jgo){Hold();return;} //hopping a tripwire (marinewire.zs)
		if(sqai_fireavoid&&!jgo&&FireOwnStep())return; //already in harmful heat: walk out; at its edge: wait (misc/firezone.zs)
		if((SquadZap.Ahead(mo,rt.asked)||sqai_fireavoid&&(FireStale()||FireAhead()))&&!jgo){Replan();return;} //Thunder Buster blast or harmful fire on its route: a route round it
		if(SquadGas.Ahead(mo)&&!jgo){mo.vel.xy=(0,0);Pass(false);chkat=level.time+TICRATE;chkfrom=mo.pos.xy;progat=level.time;return;} //next step into tear gas: waits till it drifts off (misc/teargas.zs)
		if(mo.SquadLofHeld()&&!jgo){mo.vel.xy=(0,0);Pass(false);chkat=level.time+TICRATE;chkfrom=mo.pos.xy;progat=level.time;return;} //waits out of your view while you fire (marinecover.zs SquadSupTick)
		if(idle>0&&level.time-ping>idle&&!jgo){if(status==1&&h.CrossesBlock(mo.pos.xy,mo.pos.xy+mo.vel.xy*11,-1,mo.radius))mo.vel.xy=(0,0);Pass(false);chkat=level.time+TICRATE;chkfrom=mo.pos.xy;progat=level.time;return;}
		Pass(true);
		if(nopress){if(++qwait>TICRATE*90){Fail(14);return;}}else qwait=0;
		nopress=false;
		if(trip&&tripkey>=0){let q=h.Q(tripkey);q.Join(self);if(!q.Head(self)){trip=false;goal=maingoal;Replan();return;}} //someone else took over that switch: back to waiting at the door
		if(rdrt!=rt)Rides(h);
		int n=rt.wx.size();
		vector2 to;double l;
		while(true){
			if(wi>=n){
				if(trip){EndTrip(h);return;}
				status=2;doneat=level.time;mo.vel.xy*=0.3;Pass(false);return;
			}
			to=level.Vec2Diff(mo.pos.xy,(rt.wx[wi],rt.wy[wi]));l=to.length();
			if(rt.wflag[wi]&SquadRouteHandler.LK_JUMP)break; //a jump/ladder/climb's landing: passed only by the move (JumpLeg)
			if(rt.wflag[wi]&SquadRouteHandler.LK_TELE){ //a teleporter line: passed only by coming out at its destination
				double dd=wi+1<n?level.Vec2Diff(mo.pos.xy,(rt.wx[wi+1],rt.wy[wi+1])).length():1e9;
				if(dd<128&&dd<l){
					let q=h.Q(rt.wcross[wi]+SquadRouteHandler.QK_TELE,false);if(q){q.lastmo=mo;q.arrive=(rt.wx[wi+1],rt.wy[wi+1]);q.Leave(self);} //the next one goes once it has walked clear of here
					wi+=2;teletries=0;teleported++;progat=0;mo.vel.xy=(0,0);continue;
				}
				break;
			}
			if(l<(wi==n-1?10:20)&&AtLevel(wi)&&(wi+1>=n||ClearTo(h,wi+1)))wi++;else break;
		}
		if(rt.wflag[wi]&SquadRouteHandler.LK_JUMP){JumpLeg(h);return;}
		if(EarlyCall(h))return;
		if(Ride(h))return;
		if(!rt||status<0)return;
		if(!(level.time%8))ClaimAhead(h); //door buster/gas: claims the next shut door within 15 m (marinebust.zs)
		int li=rt.wcross[wi];bool tele=(rt.wflag[wi]&SquadRouteHandler.LK_TELE)!=0,teleok=tele;
		if(tele){
			if(!h.TeleLive(li)||!h.TeleMay(mo)){Replan();if(++replans>3)Fail(12);return;} //a one-shot teleporter someone used up, or switched off meanwhile
			let tq=InReach(li,160)?h.Q(li+SquadRouteHandler.QK_TELE):null; //joins the line within 4 m
			if(tq)tq.Join(self);
			bool turn=tq&&tq.Nearest(self,level.lines[li]);
			if(turn&&!tq.ArrivedClear(mo)){if(++telewait<TICRATE*6)turn=false;}else telewait=0; //the last one still where it came out: waits up to 6 s (it may have stopped there)
			if(tq&&!turn){ //not its turn: waits short of the line
				nopress=true;teleok=false;
				if(InReach(li,40)){mo.vel.xy*=0.5;Hold();return;}
				if(InReach(li,160))Hold();
			}
			let ln=level.lines[li];
			if(InReach(li,6)&&level.PointOnLineSide(mo.pos.xy,ln)==0){ //on it: monsters that can't use it get sent anyway
				mo.vel.xy*=0.5;
				if(level.time>=teleat){
					teleat=level.time+TICRATE;
					if(++teletries>3){h.Ban(li);teletries=0;Replan();if(++replans>3)Fail(12);return;}
					SquadRouteHandler.Press(mo,li);
				}
				Hold();return;
			}
		}else if(li>=0){ //a door/lift on this leg: shut and close by = open it (or wait while it moves)
			let ln=level.lines[li];
			vector2 lp=wi>0?(rt.wx[wi-1],rt.wy[wi-1]):rt.from; //judged from the leg's start side: its centre can be past a ledge edge while its body still stands on top
				if(InReach(li,48)&&UnderCrusher(h,li,lp)){SquadAILog.Every(mo,"crushroute",10,"crusher on its way: waits for time to get across");doorwait=0;progat=level.time;mo.vel.xy*=0.5;Hold();return;}
				if(InReach(li,48)&&!h.LineOpen(li,lp)){
				mo.vel.xy*=0.5;
				if(h.Jammed(li)){Replan();if(++replans>3)Fail(11);return;} //broken by a blast, too low to get through: another way
				bool mv=h.LineBusy(li);
				int dk=(h.Moves(ln.frontsector)||!ln.backsector?ln.frontsector:ln.backsector).Index(); //one marine opens it, first come
				if(!nopress){let bb=h.BustOn(dk);if(bb&&bb!=mo)nopress=true;} //a teammate's door buster on it: never opened under it (marinebust.zs)
				bool myclaim=mo.squadbustph==10&&dk==mo.squadbustsec; //it claimed this door on the way (marinebust.zs): no queue
				if(!nopress&&!myclaim){let dq=h.Q(dk);dq.Join(self);if(!dq.Head(self))nopress=true;}
				if(mo.squadbustph>=2&&mo.squadbustph!=10&&dk==mo.squadbustsec){mo.squadbustblock=level.time;Hold();return;} //its own walk back after planting: never through that door
				if(mo.squadbustph==1||!mv&&!nopress&&mo.SquadBustAt(self,li,dk)){h.Q(dk).Leave(self);Hold();return;} //busts it instead (marinebust.zs): never opened till its own think ends this walk
				if(!mv&&level.time>=doorat&&!nopress){
					doorat=level.time+TICRATE*2;
					if(trip&&dk==tripkey){trip=false;goal=maingoal;h.Ban(tripli);doorwait=0;Replan();if(++replans>3)Fail(11);return;} //the switch lies behind the very door or lift it opens
					int u=rt.wuse[wi];
					if(u>=0&&(h.Banned(u)||!SquadRouteHandler.TrigKind(level.lines[u])))u=-1;
					if(u<0){u=h.FindTrig(li,mo.pos.xy);rt.wuse[wi]=u;}
					Sector rs=u>=0?h.RideSec(u,li,mo.pos.xy):null;
						if(rs&&!(level.PointInSector(mo.pos.xy)==rs&&liftok&&liftsec==rs.Index()+1&&level.Vec2Diff(mo.pos.xy,liftspot).length()<8))doorat=0; //a lift it rides: aboard first, then use it
						else if(u>=0){
						if(InReach(u,96-mo.radius)){SquadRouteHandler.Press(mo,u);opened++;} //the same 3 m the route counts as 'at the door'
						else if(!trip&&!rs){StartTrip(h,u,li,dk);return;} //never walks off a lift it has to ride
					}
				}
				if(!nopress&&DoorSpent(h,dk,mv?1:2)||nopress&&h.Skipped(level.sectors[dk])){doorwait=0;Replan();replans=0;return;} //another way round, with all its tries
				if(!nopress&&++doorwait>(mv?TICRATE*20:TICRATE*6)){doorwait=0;Replan();if(++replans>3)Fail(11);}
				Aboard(h,li);Hold();return;
			}
		}
		doorwait=0;
		bool fin=!tele&&l<(wi==n-1?1.5:1.2)*HDCONST_ONEMETRE&&AtLevel(wi); //blocked just short of a point (a wall corner, someone on it, a gap a bit narrower than the links allow) = close enough
		if(wi!=progwi||l<progd-(fin?0.3:1)*HDCONST_ONEMETRE||!progat){progwi=wi;progd=l;progat=level.time;}
		else if(level.time-progat>(fin?TICRATE:TICRATE*3)){
			if(fin){progat=0;if(++wi>=n){if(trip){EndTrip(h);return;}status=2;doneat=level.time;mo.vel.xy*=0.3;Pass(false);}return;} //on to the next point / there
			progat=0;stuckn=0;if(SameSnag()){Fail(10);return;}Replan();if(++replans>3)Fail(10);return;
		}
		if(l<0.01){if(wi+1<n)wi++;return;}
		to/=l;
		double v=max(mo.speed,1)*0.29*mult; //marine run speed (SquadRunTics)
		bool drop=(rt.wflag[wi]&SquadRouteHandler.LK_DROP)!=0;
		if(lasti>=0&&(mo.pos.xy-lastpos).length()<0.5){if(++frz>=4){badmask|=1<<lasti;frz=0;if(badmask==127)badmask=0;}}else{frz=0;badmask=0;}
		if(!drop&&mo.SquadBarge(to,v)){mo.vel.xy=to*min(v,l);lasti=-1;lastpos=mo.pos.xy;if(face)mo.angle+=clamp(Actor.deltaangle(mo.angle,atan2(to.y,to.x)),-20,20);return;} //a charge goes straight through the small ones (painlord.zs)
		vector2 dir=to;bool ok=false;lasti=-1;dbgmask=0;blk=null;
		vector2 base=to,alt=to,awp=to;bool round=false;actor prop=null; //a solid prop (torch, pillar, barrel) straight ahead: the route map doesn't know it, so it steers round its edge
		if(rt.hop&&mo.SquadWireAhead(to)){Hold();return;} //a tripwire it knows just ahead: hops it (marinewire.zs)
		if(!mo.checkmove(mo.pos.xy+to*max(v,4))){let b=mo.BlockingMobj;if(b is "SquadWireBlock"&&rt.hop&&mo.SquadWireBump(b,to)==2){Hold();return;} /*a tripwire it knows: hops it*/if(b is "SquadWireBlock"&&rt.asked<=SquadWireBlock(b).made){Replan();if(++replans>3)Fail(10);return;} /*a tripwire set after this route was found*/if(b&&!b.bISMONSTER&&!b.player&&b.bSOLID&&!(b is "SquadWireBlock")){
			vector2 aw=level.Vec2Diff(b.pos.xy,mo.pos.xy);double al=aw.length();
			if(al>0.01){aw/=al;vector2 t1=Actor.RotateVector(aw,90),t2=Actor.RotateVector(aw,-90);double d1=t1 dot to,d2=t2 dot to;
				if((abs(d1-d2)<0.2||level.time<propstick)&&propside)base=propside>0?t1:t2;else{base=d1>=d2?t1:t2;propside=d1>=d2?1:-1;}alt=propside>0?t2:t1;round=true;prop=b;awp=aw;}
		}}
		for(int n7=0;n7<7&&!ok;n7++){ //straight, then 30/60/90 degrees either way round whatever is in the way; once it goes round one side it stays with that side
			int i=n7;if(!round&&detside&&n7)i=(n7<4)==(detside>0)?(n7<4?n7*2-1:n7*2-7):(n7<4?n7*2:n7*2-6);
			if(badmask&(1<<i))continue;
			vector2 d=!i?to:round?Actor.RotateVector(base,(i/2)*(i%2?-30.:30.)):Actor.RotateVector(to,((i+1)/2)*(i%2?30.:-30.));
			if(StepOk(h,d,v,drop,teleok?li:-1,i)){dir=d;ok=true;lasti=i;}
		}
		if(!ok&&round)for(int i=0;i<7&&!ok;i++){ //that side of the prop is shut (a wall too close beside it): round its other side, kept for a second
			vector2 d=Actor.RotateVector(alt,(i/2)*(i%2?-30.:30.));
			if(StepOk(h,d,v,drop,teleok?li:-1,i)){dir=d;ok=true;lasti=-1;propside=-propside;propstick=level.time+TICRATE;}
		}
		if(!ok&&prop)mo.SquadWayShove(prop,awp); //shut on both sides: pushes it away (monsterways.zs)
		if(!round){if(ok&&lasti>0){detside=lasti%2?1:-1;detfree=0;}else if(ok&&!lasti&&++detfree>12)detside=0;}
		lastpos=mo.pos.xy;
		if(lasti!=0)MakeWay(to);else{blk=null;blkn=0;}
		if(ok){
			vector2 ah=mo.pos.xy+dir*(mo.radius+8);
			if(mo.GetZAt(ah.x,ah.y,0,GZF_ABSOLUTEPOS)<mo.pos.z-mo.maxstepheight){mo.bnodropoff=false;if(!mo.bdropoff){mo.bdropoff=true;dropset=true;}} //a drop the route takes (StepOk checked its depth)
			else Undrop();
			mo.vel.xy=dir*min(v,l);
			if(face)mo.angle+=clamp(Actor.deltaangle(mo.angle,atan2(dir.y,dir.x)),-20,20);
		}else mo.vel.xy*=0.5;
		if(level.time>=chkat){
			if(level.Vec2Diff(chkfrom,mo.pos.xy).length()<0.3*HDCONST_ONEMETRE){if(++stuckn>=2){stuckn=0;if(SameSnag()){Fail(10);return;}Replan();if(++replans>3)Fail(10);}}
			else stuckn=0;
			chkat=level.time+TICRATE;chkfrom=mo.pos.xy;
		}
	}
}
//A marine walking a route is at most RT_H tall (the headroom the route checked): back to its own height once the walk stops pushing it and there's room.
//HD keeps a mob's height at liveheight every tic, so that is capped too.
class SquadHeightCap:Thinker{
	HDMobBase mo;double full,cut;int held; //its own height; the height it is cut to; kept at least until (level.time)
	//one per mob: asked again for less, it is cut further, its own height stays known
	static SquadHeightCap Cap(HDMobBase mo,double h=SquadRouteHandler.RT_H){
		let c=mo.squadhcap;
		if(c){if(h>=c.cut)return c;}
		else{c=new("SquadHeightCap");c.mo=mo;c.full=mo.liveheight;c.held=level.time;mo.squadhcap=c;}
		c.cut=h;mo.liveheight=h;
		if(mo.height>h)mo.A_SetSize(-1,h);
		return c;
	}
	override void Tick(){
		if(!mo){Destroy();return;}
		if(!cut)cut=SquadRouteHandler.RT_H; //from an older save
		bool up=mo.health>0&&abs(mo.height-cut)<0.01; //standing at the cap (not dead, downed or getting up)
		if(up&&level.time-held<=1)return;
		if(abs(mo.liveheight-cut)>0.01){Destroy();return;} //resized by something else meanwhile
		if(up&&!mo.A_SetSize(-1,full,true))return; //no room (low ceiling, another body against it): stays short, tries again next tic
		mo.liveheight=full;Destroy(); //downed or dead: HD grows it back to this at its own pace
	}
}
extend class HDMobBase{SquadHeightCap squadhcap;}

//Shared route walk: one walk per marine at a time, owned by the behaviour that started it (SRW_*). Starting one ends any other.
//The owner calls SquadRwStep each tic it wants the walk to go on (the walker moves the marine only while it does) and runs HD's chase
//with CHF_DONTMOVE meanwhile (walk frames, shots). SquadRwPlan: is a route worth it, and to where (chase, help downed, flanking).
extend class HDMobBase{
	enum SquadRwOwner{SRW_CHASE=1,SRW_COVER,SRW_FALLBACK,SRW_REGROUP,SRW_HELP,SRW_FLANK,SRW_EXEC,SRW_LEDGE,SRW_BUST,SRW_FIREPOS,SRW_TBAG,SRW_SEARCH,SRW_RETURN,SRW_HUNT,SRW_HEAVY,SRW_ENGI,SRW_PAIN}
	int squaddwsec,squaddwn,squaddwt; //the door or lift it waits at (sector + 1), time spent there, last tic (DoorSpent)
	SquadRouteWalker squadrw;int squadrwby,squadrwping,squadrwcheck;vector2 squadrwspot; //the walk, its owner, last tic the owner kept it going, next "spot moved" check, the spot asked for (the walk's goal can sit up to 8.5 m off it)
	SquadRouteWalker SquadRwOf(int by){return squadrw&&squadrwby==by?squadrw:null;}
	bool SquadRwClaimed(int by){return squadrw&&squadrwby!=by&&squadrw.status>=0&&squadrw.status<2;} //another behaviour's walk still under way (paused or not: its owner ends it)
	void SquadRwKeep(){if(squadrw&&squadrw.status>=0){squadrw.ping=level.time;squadrwping=level.time;}} //its walk is on a jump/ladder/climb leg (SquadRtMove drives it): still its own, not dropped (SquadRwStep 3)
	bool SquadRwActive(int by=0){return squadrw&&(!by||squadrwby==by)&&squadrw.status>=0&&level.time-squadrwping<=8;}
	//does the platform crowding budget apply to a walk this behaviour owns? Not to urgent cover (also blast evacuation),
	//fleeing/falling back or door work: those still run first (SquadChaseBody order). Everything else is an elective arrival.
	bool SquadRwElective(int by){return by>0&&by!=SRW_COVER&&by!=SRW_FALLBACK&&by!=SRW_BUST&&by!=SRW_PAIN;}
	SquadRouteWalker SquadRwGo(int by,vector2 to,double mult=1,bool face=true,int idle=8){
		SquadRwEnd();
		let w=SquadRouteWalker.Go(self,to,mult,face);w.idle=idle;w.ping=level.time;
		squadrw=w;squadrwby=by;squadrwping=level.time;squadrwcheck=level.time+TICRATE*2;squadrwspot=to;
		return w;
	}
	SquadRouteWalker SquadRwAgain(){ //a fresh route from here, same goal (on a switch trip: the real one) and pace (spot asked for kept)
		let w=squadrw;if(!w)return null;
		int by=squadrwby,id=w.idle;vector2 g=w.trip?w.maingoal:w.goal,sp=squadrwspot;double m=w.mult;bool f=w.face;
		w=SquadRwGo(by,g,m,f,id);squadrwspot=sp;
		return w;
	}
	void SquadRwEnd(int by=0){
		if(by&&squadrwby!=by)return;
		if(squadrw){let h=SquadRouteHandler.Get();if(h&&h.done){h.tfree=!h.TeleMay(self);if(h.CrossesBlock(pos.xy,pos.xy+vel.xy*11,-1,radius))vel.xy=(0,0);h.tfree=!sqai_rttele;}squadrw.Destroy();} //its last push slides it about 11 tics on: never over a teleporter line or through a wall
		squadrw=null;squadrwby=0;
	}
	//one tic of the owner's walk: 0 none of its own (never started, ended, another behaviour took over), -1 gave up (no way there,
	//squadrw.why), 1 walking, 2 there, 3 left alone over a second (another behaviour had the marine), 4 spot moved 3 m+ off the one asked
	//for (checked every 2 s, never mid switch trip or door wait). 3 and 4: the walk stays as it was, the owner ends or restarts it.
	int SquadRwStep(int by,vector2 spot,double mult=0){
		let w=SquadRwOf(by);
		if(!w)return 0;
		if(w.status==2)return 2;
		if(w.status<0)return -1;
		if(level.time-squadrwping>TICRATE)return 3;
		if(level.time>=squadrwcheck){
			squadrwcheck=level.time+TICRATE*2;
			if(!w.trip&&!w.doorwait&&level.Vec2Diff(squadrwspot,spot).length()>3*HDCONST_ONEMETRE)return 4;
		}
		if(mult>0)w.mult=mult;
		w.ping=level.time;squadrwping=level.time;
		return 1;
	}
	//a route walk to goal is worth it: route map ready, 3 m+ away and no straight walk there (or only over a lift or door, which its own
	//legs can't use). to: the goal, or when it sits in a wall, outside the map or up a ledge it can't reach (HD's drift of an unseen spot),
	//the nearest reachable spot within 8.5 m. Result in squadrwto, straight distance to the goal in squadrwd (out vector2 params break the JIT).
	vector2 squadrwto;double squadrwd;
	bool SquadRwPlan(vector2 goal){
		squadrwto=goal;double d=level.Vec2Diff(pos.xy,goal).length();squadrwd=d;
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return false;
		int sw=h.Walk(-1,-1,pos.xy,goal,radius,true);
		if(d<3*HDCONST_ONEMETRE||sw>=0&&!(sw&SquadRouteHandler.LK_DYN)&&!SquadRouteHandler.WireOnLine(pos.xy,goal,bfriendly,self)&&!SquadAvoid.OnLine(self,pos.xy,goal))return false; //a set tripwire, Thunder Buster blast or harmful fire on the straight way: by route
		int gm=h.Near(pos.xy),gg=h.Near(goal);if(gm<0)return false;
		bool jp=sqai_rtjump&&SquadRtJumps(); //jumps, ladders, climbs in its routes (step 9): ledges and gaps don't cut it off
		if(gg>=0&&h.SameWay(gg,gm,jp))return true;
		for(int r=32;r<=320;r+=32)for(int a=0;a<360;a+=30){vector2 v=goal+AngleToVector(a,r);int q=h.Near(v);if(q>=0&&h.SameWay(q,gm,jp)){squadrwto=v;return true;}}
		return false;
	}
	//jumps, ladders, climbs inside its routes (step 9, sqai_rtjump; marines only, SquadGap): what it may use, filled in on each route ask
	virtual void SquadRtAbility(SquadRoute r){}
	virtual bool SquadRtJumps(){return false;}
	//the move at a route's take-off spot: ph 1 start, 2 each tic after, 0 stop (the walk ended or gave up); 1 under way, 2 done, -1 failed, -2 not now
	virtual int SquadRtMove(int ph,SquadRouteHandler h,int j){return -1;}
	virtual bool SquadSawUpGo(vector2 foot,vector2 land,double top){return false;} //chainsaw marine: the jump up from its take-off spot
	//ladders, chainsaw jumps, gap jumps, wall climbs and jumps down only with no walking route to where they'd take it (sqai_rtledge).
	//slot 0: its target's spot, 1: a teammate/pickup/landing spot (two asks at once never cancel each other). One answer per slot, kept 5 s.
	//1 = a walking route there (doors, lifts, teleporters, drops it can walk off), 0 = still looking (no jump yet), -1 = none: ladder/jump as before
	//(a walk over sqai_rtledgemax m longer than the straight line there, which the ladder/jump about takes, counts as none)
	//lad (ladder trips, sqai_rtjump on): the route may hold ladders, jumps and climbs (SquadRtAbility, each costs the walk-first margin), slots 2/3;
	//1 = a route there (SRW_LEDGE walks it, its ladders included), -2 = the route map knows no way: no ladder at all,
	//-1 only before the route map is ready or with the marine itself off it: the spot-of-the-moment ladder (SquadLadderPlan)
	transient array<SquadRoute> squadwkr;transient array<double> squadwkx,squadwky;transient array<int> squadwkat;
	int squadwkoff; //a walk-instead gave up: ladders and jumps as before till then
	int squadledgetil; //a jump/ladder after its target was held off for a route: the chase walks it, even with its target in view, till then
	double squadwkgz;int squadwkfor; //SRW_LEDGE walk: its goal's floor height; 1 to a teammate, 2 to a pickup, 3 down after its target
	int SquadWalkWay(vector2 to,int slot,bool lad=false){
		bool jm=lad&&sqai_rtjump&&SquadRtJumps();
		if(!jm&&(!sqai_rtledge||level.time<squadwkoff))return -1;
		let h=SquadRouteHandler.Get();
		if(!h||!h.done)return -1;
		int gm=h.Near(pos.xy),gg=h.Near(to);
		if(gm<0)return -1; //standing off the map of walkable ground
		int no=jm?-2:-1;
		if(gg<0||!h.SameWay(gm,gg,jm))return no; //goal off the map, or nothing links the two at all: no search needed
		if(jm){if(level.time<squadwkoff)return -2;slot+=2;} //its last route walk there gave up: nothing for 20 s
		if(squadwkr.size()<4){squadwkr.resize(4);squadwkx.resize(4);squadwky.resize(4);squadwkat.resize(4);}
		let r=squadwkr[slot];
		if(r&&!r.cancel&&level.Vec2Diff((squadwkx[slot],squadwky[slot]),to).length()<2*HDCONST_ONEMETRE&&level.time-squadwkat[slot]<5*TICRATE){
			if(r.state==2)return !jm&&SquadWalkLong(r)?-1:1;
			if(r.state==3)return no;
			return jm||level.time-squadwkat[slot]<3*TICRATE?0:-1; //search still queued after 3 s (huge map, many asks): as before / ladder trips keep waiting
		}
		if(r)r.cancel=true;
		r=h.Ask(pos.xy,to);SquadWireRoute(r);if(jm)SquadRtAbility(r);
		squadwkr[slot]=r;squadwkx[slot]=to.x;squadwky[slot]=to.y;squadwkat[slot]=level.time;
		h.Now(r);
		return r.state==2?(!jm&&SquadWalkLong(r)?-1:1):r.state==3?no:0;
	}
	bool SquadWalkLong(SquadRoute r){return sqai_rtledgemax<100&&r.Len()-level.Vec2Diff(r.from,r.to).length()>sqai_rtledgemax*HDCONST_ONEMETRE;}
	//after its target: 1 = walk instead (the chase by route takes it there, SquadRouteChase), 0 = wait for the answer; true = hold the jump/ladder
	bool SquadWalkFirst(){
		let t=target;if(!t)return false;
		if(sqai_rtjump&&SquadRwActive())return true; //a route walk under way has its own jumps and ladders (step 9): no spot-of-the-moment one meanwhile
		int w=SquadWalkWay(t.pos.xy,0);
		if(w>0){
			if(level.time>=squadledgetil)SquadAILog.Mob(self,"walks round instead of a jump/ladder");
			squadledgetil=level.time+10*TICRATE;if(!SquadRwOf(SRW_CHASE))squadchnext=min(squadchnext,level.time);
		}
		return w>=0;
	}
	//to a teammate / a pickup on another floor by a walking route instead of a ladder or a jump down
	void SquadLedgeGo(vector2 to,double gz,int why){
		if(abs(level.PointInSector(to).floorplane.ZatPoint(to)-gz)>maxstepheight){ //on a ledge lip (an item resting over the edge line): the map point reads the other floor, the walk would end below it
			vector2 best=to;double bd=1e9;
			for(int r=8;r<=24;r+=8)for(int a=0;a<360;a+=45){vector2 v=to+AngleToVector(a,r);if(abs(level.PointInSector(v).floorplane.ZatPoint(v)-gz)<=maxstepheight&&r<bd){bd=r;best=v;}}
			to=best;
		}
		SquadRwGo(SRW_LEDGE,to);squadwkgz=gz;squadwkfor=why;
		SquadAILog.Every(self,"ledgeroute"..why,10,String.Format("takes a route to %s",why==1?"a teammate":why==2?"a pickup":"its target"));
	}
	//one tic of it: true = walking (the caller does nothing else); there (within 3 m on its floor), gave up or taken over = false
	bool SquadLedgeStep(){
		let w=SquadRwOf(SRW_LEDGE);if(!w)return false;
		if(abs(floorz-squadwkgz)<=maxstepheight&&level.Vec2Diff(pos.xy,squadrwspot).length()<3*HDCONST_ONEMETRE){SquadRwEnd(SRW_LEDGE);return false;}
		int r=SquadRwStep(SRW_LEDGE,squadrwspot);
		if(r==1)return true;
		if(r==-1){
			int wy=w.why; //6 full, 7 forgotten for now, 16 busy/full at the ladder: the route way still works later, do not fall back for 20 s
			if(wy!=6&&wy!=7&&wy!=16)squadwkoff=level.time+20*TICRATE; //no way after all (stuck, a door that never opened): ladders and jumps as before for 20 s
		}else if(r==2&&abs(floorz-squadwkgz)>maxstepheight)squadwkoff=level.time+20*TICRATE;
		SquadRwEnd(SRW_LEDGE);
		return false;
	}
}
