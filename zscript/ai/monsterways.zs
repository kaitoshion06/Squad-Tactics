//Smart pathfinding for ordinary monsters: one shared map of ways instead of a route each.
//From a place where a player was last seen or heard the search runs outward ONCE over the walkable map (marineroute.zs), against the
//walking direction, and notes on every piece of floor the crossing that comes next on the way there. A monster only looks up the floor
//it stands on. The search is paused and goes on just as far as the farthest monster asking for it, up to WAY_MAX of walking.
//Labels sit on crossings (links): a small patch with lines through it can hold both sides of a ledge, each side has its own next crossing.
//No switches, no lifts to ride, no locked doors: only floor as it is now, doors that open when a monster walks into them and teleporters that
//take monsters (sqai_mobtele). A teleporter is a crossing like the links, numbered after them: lkto.size() + its number. After those come the
//climbs (mobclimb.zs).
class SquadWay{
	vector3 at;int pl,ver,goalp; //the place, player number, version (1 steps up 30, 2 a wide body, 8 a very wide one, 4 the second way in, from 16 on the headroom it needs, none = RT_H, from 4096 on how high it climbs, from 65536 on how deep it drops), its patch
	int used,need,made,state; //last lookup, last ask for floor not reached yet, when it was made; 0 searching (or paused), 1 all of it done
	double reach; //walking distance settled so far
	array<int> bp;array<double> dp; //per patch: next crossing (link index, -1 not reached, -2 the place itself is in it) + walking distance
	array<double> dl;array<int> ls; //per link: distance by it; 0 unknown, 1 found, 2 settled
	array<int> hp;array<double> hf;
	array<int> wl;array<double> wx,wy;array<int> wv;int wn; //lift/door lines it looked at, from where, and what it found: another answer now = made again
	array<bool> mk; //second way in: per patch, on or beside the shortest way = counts as longer
	bool stale;SquadWay nxt; //its replacement being made
	double ms;int pops;
	transient array<int> ap;transient array<double> ax,ay; //per patch: the spot to walk to from there (worked out once for everybody)
}
extend class SquadRouteHandler{
	const WAY_MAX=3700; //farthest walk it covers (100 m)
	const WAY_NEAR=111; //a place this close to the remembered one is used for it (3 m)
	const WAY_PLACES=4; //places kept per player, each in up to two versions
	const WAY_MS=1.; //most ms per tic for it, out of what marine routes left of RT_BUDGET
	const WAY_WORK=9; //co-op work units per crossing settled
	const WAY_ALT=1.8; //second way in: the shortest way counts as this much longer, so another one is taken if it is less than that
	const WAY_LOW=60; //headroom for bodies taller than RT_H: a door framed 64 high opens to 60. Those a little taller are cut to it right at such an opening (SquadDuck)
	const WAY_CUT=68; //the tallest that are (big Pain Lords and Mages reach 67.2): anything taller needs its own height
	const WAY_LOWTOP=200; //openings from here up count as high enough for anything
	transient array<int> wlfirst,wlline,wlnext; //low openings: per cell its first entry (-1 none); per entry its line and the next one
	transient array<double> wclow; //per cell: the lowest opening a body fits under at all (9999 = none)
	transient double whead; //headroom of the map being worked on, set next to rstep
	transient array<int> wzero,wnone;transient array<bool> wfalse; //empty lists to copy: filling a new one entry by entry took several ms in one tic
	transient array<SquadWay> ways;transient array<int> wrfirst,wrnum,wrlk,wsrc;transient array<bool> wcbm; //per patch: links leading into it (link indexes); per link: where it starts; per cell: a line that stops monsters or moves
	transient bool waytelon; //the maps were made with teleporters
	transient int wstage,wit,wayfree[MAXPLAYERS];transient bool wbmany;transient double wayms,wayworst;transient int waymade;

	//ready lists of the links the other way round, a little each tic
	bool WayPrep(double end){
		if(wstage==4)return true;
		if(!wstage&&!ClimbPrep(end))return false;
		int np=px.size(),nl=lkto.size(),nt=nl+tlfrom.size(),na=nt+clfrom.size();
		if(wstage==0){pbit=-1;pbq.clear();pba.clear();pbm.clear();pbx.clear();pby.clear();pbu.clear();pbv.clear();wrfirst.clear();wrnum.clear();wrlk.clear();wsrc.clear();wcbm.clear();wrnum.resize(np);wrfirst.resize(np);wrlk.resize(nl);wsrc.resize(na);for(int t=0;t<nt-nl;t++)wsrc[nl+t]=tlfrom[t];for(int c=0;c<na-nt;c++)wsrc[nt+c]=clfrom[c];wcbm.resize(gw*gh);wclow.resize(gw*gh);wlfirst.resize(gw*gh);wlline.clear();wlnext.clear();wbmany=false;
			for(int i=0;i<gw*gh;i++)wcbm[i]=false;wzero.clear();wzero.resize(na);tkk.clear();tkf.clear();wturny.clear();wnone.clear();wnone.resize(np);wfalse.clear();wfalse.resize(np);wit=0;wstage=5;return false;}
		if(wstage==6){
			for(int n=level.lines.size();wit<n;wit++){WayLowAdd(wit);if(!(wit&63)&&WayOver(end,0.5)){wit++;return false;}}
			wstage=4;return false;
		}
		if(wstage==5){
			for(int n=max(np,na);wit<n;wit++){if(wit<na)wzero[wit]=0;if(wit<np){wrnum[wit]=0;wnone[wit]=-1;wfalse[wit]=false;}if(!(wit&127)&&WayOver(end,0.5)){wit++;return false;}}
			wit=0;wstage=1;return false;
		}
		if(wstage==1){
			for(;wit<np;wit++){for(int j=lkfirst[wit],e=lkfirst[wit]+lknum[wit];j<e;j++){wsrc[j]=wit;wrnum[lkto[j]]++;}if(!(wit&63)&&WayOver(end,0.5)){wit++;return false;}}
			int s=0;for(int i=0;i<np;i++){wrfirst[i]=s;s+=wrnum[i];wrnum[i]=0;}wit=0;wstage=2;return false;
		}
		if(wstage==2){
			for(;wit<nl;wit++){int n=lkto[wit];wrlk[wrfirst[n]+wrnum[n]++]=wit;if(!(wit&127)&&WayOver(end,0.5)){wit++;return false;}}
			wit=0;wstage=3;return false;
		}
		for(;wit<gw*gh;wit++){wclow[wit]=9999;wlfirst[wit]=-1;for(int k=cstart[wit],e=cstart[wit]+ccount[wit];k<e;k++)if(level.lines[clines[k]].flags&WAY_BMF||lflag[clines[k]]&LF_MOVE){wcbm[wit]=true;wbmany=true;break;}if(!(wit&63)&&WayOver(end,0.5)){wit++;return false;}}
		wit=0;wstage=6;return false;
	}
	//line i has an opening bodies fit under but not all: on the list of every cell it touches. The marines' cell lists leave out lines with the same floor on both sides
	void WayLowAdd(int i){
		let ln=level.lines[i];if(!ln.backsector||lflag[i]&(LF_MOVE|LF_HARD))return;
		double g=LineGap(ln);if(g>=WAY_LOWTOP)return;
		vector2 a=ln.v1.p,b=ln.v2.p;
		int cx0=max(0,int((min(a.x,b.x)-1-ox)/RT_CELL)),cx1=min(gw-1,int((max(a.x,b.x)+1-ox)/RT_CELL));
		int cy0=max(0,int((min(a.y,b.y)-1-oy)/RT_CELL)),cy1=min(gh-1,int((max(a.y,b.y)+1-oy)/RT_CELL));
		for(int cy=cy0;cy<=cy1;cy++)for(int cx=cx0;cx<=cx1;cx++){
			double x0=ox+cx*RT_CELL,y0=oy+cy*RT_CELL;
			if(!SegBox(a,b,x0-1,y0-1,x0+RT_CELL+1,y0+RT_CELL+1))continue;
			int c=cy*gw+cx;wclow[c]=min(wclow[c],g);
			wlline.push(i);wlnext.push(wlfirst[c]);wlfirst[c]=wlline.size()-1;
		}
	}
	//---- fixed props (pillars, torches, trees, poles) that shut a passage from wall to wall. Each is looked at once per map; only those few
	//that leave no room on either side are kept, as a line across the passage. Barrels and anything that can be shoved, moves or breaks never count ----
	transient int pbit,wbod;transient array<actor> pbq,pba; //next one to look at (-1 not listed yet), body sort of the map being worked on (1, 2 wide, 4 very wide); to look at, kept
	transient array<int> pbm;transient array<double> pbx,pby,pbu,pbv; //sorts it stops; the line's two ends
	void PropBars(double end){
		if(pbit<0){
			pbit=0;let it=ThinkerIterator.Create("Actor");actor a;
			while(a=actor(it.Next()))if(a.bsolid&&!a.bismonster&&!a.player&&!a.bspecial&&!a.bmissile&&(!a.bshootable||a.bnodamage)&&!(a is "HDMobBase")&&!HDMobBase.SquadMovable(a)&&!(a is "SquadWireBlock")&&a.pos.z<a.floorz+RT_H&&a.pos.z+a.height>a.floorz+RT_STEP)pbq.push(a);
		}
		while(pbit<pbq.size()){
			let a=pbq[pbit++];if(a)PropBar(a);
			if(WayOver(end,40))return;
		}
	}
	void PropBar(actor pr){
		vector2 c=pr.pos.xy;array<int> none;
		for(int k=0;k<8;k++){
			vector2 n=(cos(k*22.5),sin(k*22.5));int m=0;double l0=0,l1=0;
			for(int b=1;b<=4;b*=2){
				double rad=b==4?28:b==2?17.8:13;bool shut;double e0,e1;
				[shut,e0]=PropSide(pr,c,n,rad);if(!shut)continue;
				[shut,e1]=PropSide(pr,c,-n,rad);if(!shut)continue;
				m|=b;l0=e0;l1=e1;
			}
			if(!m)continue;
			vector2 p=c+n*l0,q=c-n*l1;
			pba.push(pr);pbm.push(m);pbx.push(p.x);pby.push(p.y);pbu.push(q.x);pbv.push(q.y);
			for(int i=0;i<ways.size();i++){ways[i].stale=true;ways[i].nxt=null;}
		}
	}
	//from the prop along n to the wall: true + how far that is if a body finds no room anywhere on the way
	bool,double PropSide(actor pr,vector2 c,vector2 n,double rad){
		array<int> none;double need=(pr.radius+rad)/max(abs(n.x),abs(n.y));
		for(double o=4;o<=200;o+=4){
			vector2 q=c+n*o;int f=Walk(-1,-1,c,q,0,true);
			if(f<0||f&(LK_CLIMB|LK_DROP))return true,o;
			if(f&LK_DYN)return false,o; //a door or lift: can be open
			if(o<need)continue;
			bxdyn=false;if(!BoxHit(q,rad,level.PointInSector(q).floorplane.ZatPoint(q),none)||bxdyn)return false,o;
		}
		return false,200;
	}
	const WAY_BMF=Line.ML_BLOCKMONSTERS;
	bool WayOver(double end,double w=WAY_WORK){if(!multiplayer)return MSTimeF()>end;work+=w;return work>end;}
	//between two spots in the same or neighbouring patches: a line that stops monsters, or a lift or other moving floor that is up now closer
	//than rad (the links leave moving edges out: a gap between a raised bridge and a wall looked wide enough)
	transient int barline; //the moving part that barred the last one, -1 none
	bool WayBarred(vector2 a,vector2 b,double rad=14.2){ //half a body, not the usual clearance: bars 24 apart let nobody through
		barline=-1;
		if(whead>RT_H){int c=CellOf(a.x,a.y),d=CellOf(b.x,b.y);if(WayLowIn(c,a,b,whead)||d!=c&&WayLowIn(d,a,b,whead))return true;}
		for(int i=0;i<pba.size();i++)if(pbm[i]&wbod&&pba[i]&&pba[i].bsolid&&SegT(a,b,(pbx[i],pby[i]),(pbu[i],pbv[i]))>=0)return true;
		if(!wbmany)return false;
		int c0=CellOf(a.x,a.y),c1=CellOf(b.x,b.y);
		for(int i=0;i<2;i++){
			int c=i?c1:c0;if(c<0||i&&c1==c0||!wcbm[c])continue;
			for(int k=cstart[c],e=cstart[c]+ccount[c];k<e;k++){
				let ln=level.lines[clines[k]];bool mv=rad>0&&lflag[clines[k]]&LF_MOVE&&ln.backsector;
				if(!mv&&!(ln.flags&WAY_BMF))continue;
				if(SegT(a,b,ln.v1.p,ln.v2.p)>=0){if(ln.flags&WAY_BMF)return true;continue;}
				if(!mv||SegDist(a,b,ln.v1.p,ln.v2.p)>=rad)continue;
				vector2 m=(ln.v1.p+ln.v2.p)*0.5;double up=ln.backsector.floorplane.ZatPoint(m)-ln.frontsector.floorplane.ZatPoint(m);
				if((FrontOf(a,ln)?up:-up)>rstep||ShutTight(ln)){barline=clines[k];return true;} //a raised floor, or bars let down from the ceiling
			}
		}
		return false;
	}
	//the crossing of link j: xs, xe, xfl, xrise, dynline (Crossing without looking the link up)
	bool WayCross(int j){
		if(j>=ClBase())return ClimbCross(j-ClBase());
		if(j>=lkto.size()){ //teleporter: from just in front of its line to where it comes out
			int t=j-lkto.size();let ln=level.lines[tlline[t]];
			xs=(tlx[t],tly[t])+(ln.delta.y,-ln.delta.x).unit()*20;xe=(tdx[t],tdy[t]);xfl=0;dynline=-1;dynm.clear();xrise=0;xdrop=0;return true;
		}
		if(xcst.size()!=lkto.size()||!xcst[j])return Crossing(wsrc[j],lkto[j]);
		if(xcst[j]==2)return false;
		xe=(xcxe[j],xcye[j]);xs=(xcxs[j],xcys[j]);xfl=xcfl[j];dynline=xcdl[j];DynLoad(xcdx[j]);xrise=xcri[j];xdrop=xcdr[j];return true;
	}
	int WayDest(int j){return j<lkto.size()?lkto[j]:j<ClBase()?tlto[j-lkto.size()]:clto[j-ClBase()];} //patch crossing j leads into
	//teleporter t takes a monster of w's sort right now
	bool WayTele(SquadWay w,int t){
		int li=tlline[t];let ln=level.lines[li];
		if(!sqai_mobtele||!TeleLive(li)||!ln.backsector||ln.locknumber||ln.flags&(WAY_BMF|Line.ML_BLOCKING|Line.ML_BLOCKEVERYTHING))return false;
		if(!(ln.activation&SPAC_MCross)&&!(ln.flags&Line.ML_MONSTERSCANACTIVATE&&ln.activation&TRIG_CROSS))return false; //for players only
		vector2 m=(tlx[t],tly[t]),d=(tdx[t],tdy[t]);double f=ln.backsector.floorplane.ZatPoint(m);
		if(f-ln.frontsector.floorplane.ZatPoint(m)>rstep||ln.backsector.ceilingplane.ZatPoint(m)-f<RT_H)return false;
		let s=level.PointInSector(d);return s.ceilingplane.ZatPoint(d)-s.floorplane.ZatPoint(d)>=WayHead(w.ver);
	}
	//a door a monster opens by walking into it: the engine lets monsters use plain doors of Doom format maps, and whatever the mapper marked for them
	bool WayDoor(int li,vector2 v){
		let ln=level.lines[li];
		if(ln.locknumber||ln.flags&Line.ML_SECRET||!ln.backsector||!FrontOf(v,ln))return false;
		if(level.maptype==1&&ln.special==12&&!ln.args[0]&&ln.args[1]<64&&ln.activation&TRIG_USE)return true; //Doom format; the other formats' doors only open for monsters if marked
		return ln.flags&Line.ML_MONSTERSCANACTIVATE&&ln.activation&TRIG_USE&&TrigKind(ln)==1&&(!ln.args[0]||HasTag(ln.backsector,ln.args[0]));
	}
	//a lift/door line crossed from v as it is now: extra cost, -1 shut. e: a spot past it (li -1: only headroom there counts)
	int WayDynNow(int li,vector2 v,vector2 e){
		let sv=level.PointInSector(v);if(Moves(sv)&&sv.ceilingplane.ZatPoint(v)-sv.floorplane.ZatPoint(v)<max(whead,RT_H)&&!IsLift(sv))return 0; //from inside a shut door: whoever gets there has it open, the way in was checked
		if(li<0){let s=level.PointInSector(e);return s.ceilingplane.ZatPoint(e)-s.floorplane.ZatPoint(e)>=max(whead,RT_H)?0:-1;}
		if(LineOpen(li,v)&&(whead<=RT_H||LineGap(level.lines[li])>=whead)){
			if(dlim>=RT_DROP)return 0;
			let ln=level.lines[li];vector2 m=(ln.v1.p+ln.v2.p)*0.5;double d=ln.frontsector.floorplane.ZatPoint(m)-ln.backsector.floorplane.ZatPoint(m);
			return (FrontOf(v,ln)?d:-d)>dlim?-1:0; //a lift too far down for them just now
		}
		if(!WayDoor(li,v))return -1;
		let ln=level.lines[li];vector2 m=(ln.v1.p+ln.v2.p)*0.5; //shut door: its floor must be in reach
		double d=ln.backsector.floorplane.ZatPoint(m)-ln.frontsector.floorplane.ZatPoint(m);
		if(TrigTarget(ln,1,ln.backsector,0,ln.backsector.ceilingplane.ZatPoint(m))-max(ln.backsector.floorplane.ZatPoint(m),ln.frontsector.floorplane.ZatPoint(m))<max(whead,RT_H))return -1; //doesn't open that high
		return d<=rstep&&d>=-dlim?RT_DOORCOST:-1;
	}
	//a spot right on the edge of a shut door, going in: not inside it yet, so the door line it stands on counts, seen from just before it
	int,vector2 WayDoorEdge(int li,vector2 v,vector2 e){
		vector2 d=e-v;double l=d.length();if(l<2)return li,v;
		d/=l;let s=level.PointInSector(v+d);
		if(!Moves(s)||s.ceilingplane.ZatPoint(v)-s.floorplane.ZatPoint(v)>=max(whead,RT_H)||IsLift(s)||level.PointInSector(v-d)==s)return li,v;
		for(int i=0;i<s.lines.size();i++){
			let ln=s.lines[i];if(!ln.backsector||ln.frontsector==ln.backsector)continue;
			double n=ln.delta.length();if(n<1)continue;vector2 q=v-ln.v1.p;
			if(abs(q.x*ln.delta.y-q.y*ln.delta.x)>n)continue; //more than 1 unit off it
			double t=(q dot ln.delta)/(n*n);if(t<0||t>1||FrontOf(v-d,ln)==FrontOf(v+d,ln))continue;
			return ln.Index(),v-d;
		}
		return li,v;
	}
	//the same for a moving line crossed after the first one (dynm). Coming out of a shut door: the way in was checked, so only the floors and the room outside count
	bool,int WayDynMore(int li,vector2 v){
		let ln=level.lines[li];if(!ln.backsector)return false,-1;
		vector2 m=(ln.v1.p+ln.v2.p)*0.5;bool fr=FrontOf(v,ln);Sector n=fr?ln.frontsector:ln.backsector,o=fr?ln.backsector:ln.frontsector;
		double nz=n.floorplane.ZatPoint(m),oz=o.floorplane.ZatPoint(m),need=max(whead,RT_H);
		if(Moves(n)&&!IsLift(n)&&n.ceilingplane.ZatPoint(m)-nz<need&&o.ceilingplane.ZatPoint(m)-oz>=need)return true,oz-nz<=rstep&&nz-oz<=dlim?0:-1;
		return false,WayDynNow(li,v,v);
	}
	int WayDyn(SquadWay w,int li,vector2 v,vector2 e){
		vector2 v0=v;int c0=0;
		for(int i=0;i<dynm.size();i++){
			int k=dynm[i];bool wo;int c;[wo,c]=WayDynMore(k,v0);
			if(!wo&&w.wl.size()<96&&w.wl.Find(k)==w.wl.size()&&!WayDoor(k,v0)){w.wl.push(k);w.wx.push(v0.x);w.wy.push(v0.y);w.wv.push(c);}
			if(c<0)return -1;
			c0=max(c0,c);
		}
		[li,v]=WayDoorEdge(li,v,e);int c=WayDynNow(li,v,e);
		if(li>=0&&w.wl.size()<96&&w.wl.Find(li)==w.wl.size()&&!WayDoor(li,v)){w.wl.push(li);w.wx.push(v.x);w.wy.push(v.y);w.wv.push(c);}
		return c<0?c:max(c,c0);
	}
	//a shut moving part (pillar, wall, door) that nobody of them can open: no lift, and no side of it is a door they use
	bool ShutTight(Line ln){
		if(!ln.backsector||LineGap(ln)>=RT_H)return false;
		for(int k=0;k<2;k++){
			let s=k?ln.frontsector:ln.backsector;if(!Moves(s))continue;
			if(IsLift(s))return false;
			for(int i=0;i<s.lines.size();i++){
				let l=s.lines[i];if(l.backsector!=s||l.frontsector==s)continue;
				if(WayDoor(l.Index(),(l.v1.p+l.v2.p)*0.5+(l.delta.y,-l.delta.x).unit()*4))return false;
			}
		}
		return true;
	}
	//w is made again once line li, seen from v, opens or shuts
	void WayWatch(SquadWay w,int li,vector2 v){
		if(w.wl.size()>=96||w.wl.Find(li)!=w.wl.size())return;
		w.wl.push(li);w.wx.push(v.x);w.wy.push(v.y);w.wv.push(WayDynNow(li,v,v));
	}
	//link j too narrow for a wide body (Pain Lords, the bigger Imps; vw: Mancubi, with a little to spare), even walking a little beside it. Fixed walls only, worked out once per link
	transient array<int> wthin; //1 fits, 2 doesn't, the same times 4 for the very wide
	bool WayThin(SquadWay w,int j,vector2 a,vector2 b,bool vw){
		if(wthin.size()!=wzero.size())wthin.Copy(wzero);
		int m=vw?4:1,v=wthin[j]/m&3;if(v)return v==2;
		double rad=vw?29:17.8;vector2 d=b-a,n;double l=d.length();n=l>0.1?(-d.y,d.x)/l:(0,1);
		bool hit=false,dyn=false;array<int> none;
		for(int i=0;i<3&&!hit;i++){
			vector2 c=a+d*(i*0.5);let cs=level.PointInSector(c);if(Moves(cs)&&(IsLift(cs)||cs.ceilingplane.ZatPoint(c)-cs.floorplane.ZatPoint(c)<RT_H))continue;
			double z=cs.floorplane.ZatPoint(c);int k=0;bxdyn=false;bxopen=false;bxline=-1;bxlift=-1;bxmon=true;
			for(;k<29&&!BesideOk(c,c+n*(((k+1)/2)*2*(k%2?1:-1)),rad,z,none);k++);
			bxmon=false;
			if(k>28){
				if(bxdyn&&!bxopen&&(bxlift<0||!LiftOnWay(bxlift,a,b))){WayWatch(w,bxline>=0?bxline:bxlift,c);return true;} //beside pillars or walls only something elsewhere moves: too narrow until then, so not kept
				if(bxdyn)dyn=true;else hit=true;
			}
		}
		if(!dyn||hit)wthin[j]+=(hit?2:1)*m;
		return hit;
	}
	//the raised lift or floor of line li is where the walk from a to b goes, not something beside it
	bool LiftOnWay(int li,vector2 a,vector2 b){
		let ln=level.lines[li];vector2 d=b-a;double l=d.length();if(l>0.1)d/=l;
		for(int i=0;i<5;i++){
			let s=level.PointInSector(i==0?a:i==1?b:i==2?b+d*24:i==3?b+d*48:a-d*24);
			if((s==ln.frontsector||s==ln.backsector)&&IsLift(s))return true;
		}
		return false;
	}
	//the walk from a to b too tight a turn for a wide body: it has to follow it with only small steps to the side. Fixed walls only; right on the
	//line at a (give: so much beside it), a real turn between two walls that leave it hardly any room fails
	bool TurnTight(vector2 a,vector2 b,double rad,bool loose=false){
		vector2 d=b-a;double l=d.length();if(l<2)return false;
		d/=l;vector2 n=(-d.y,d.x);array<int> none;array<bool> was,now;was.resize(29);now.resize(29); //places beside the line, 2 apart
		int st=int(ceil(l/4));bxdyn=false;
		for(int i=0;i<=st;i++){
			vector2 c=a+d*(l*i/st);let cs=level.PointInSector(c);if(Moves(cs))return false; //doors and lifts have their own checks
			double z=cs.floorplane.ZatPoint(c);bool any=false;
			for(int s=0;s<29;s++){
				now[s]=false;
				bool can=i?was[s]||s&&was[s-1]||s<28&&was[s+1]:abs(s-14)<5;
				if(!can)continue;
				bxmon=true;if(!BoxHit(c+n*((s-14)*2),rad,z,none)){now[s]=true;any=true;}bxmon=false;
			}
			if(bxdyn)return false;
			if(!any){
				if(loose&&!i)return false;
				if(rad<20&&l>8&&(!i||i==st)){for(int s=0;s<29;s++)was[s]=abs(s-14)<5;continue;} //a crossing right beside a wall: it turns a little sooner or later there
				return true;
			}
			for(int s=0;s<29;s++)was[s]=now[s];
		}
		return false;
	}
	transient array<int> tkk,tkf,wturny; //turns worked out (in link, out link, sort); patches with one too tight: 1 wide, 2 very wide
	bool WayTurn(SquadWay w,int p,int k,int j){
		if(!WayCross(k))return false;vector2 a=xe,u=xe-xs;
		if(!WayCross(j))return false;vector2 b=xs,v=xe-xs;
		int vw=w.ver&8?1:0,o=j-lkfirst[p],key=o>=0&&o<64&&k<lkto.size()?(k*64+o)*2+vw:-1,slot=-1,hit=key>=0?CacheSlot(tkk,key,slot):-1;
		if(hit>=0)return tkf[hit]==1;
		double ul=u.length(),vl=v.length();bool corner=ul>0&&vl>0&&k<lkto.size()&&j<lkto.size()&&(u dot v)<ul*vl*0.7; //round a corner it needs a little more room than straight on
		bool t=TurnTight(a,b,vw?corner?33:29:corner?19:17.8);
		if(key>=0){if(tkf.size()!=RT_CACHESZ)tkf.resize(RT_CACHESZ);tkk[slot]=key;tkf[slot]=t;}
		if(t){if(wturny.size()!=px.size()){wturny.clear();wturny.resize(px.size());}wturny[p]|=1<<vw;}
		return t;
	}
	//link j walked by a monster of w's sort: extra cost, -1 no
	int WayLink(SquadWay w,int j){
		int f=lkflag[j];
		if(f&LK_CLIMB||f&LK_TLINE&&!tfree||!WayCross(j)||xrise>rstep||xdrop>dlim)return -1;
		int dl=dynline;vector2 a=xs,b=xe;if(f&LK_DYN)dynk.Copy(dynm);
		if(WayBarred(a,b)){if(barline>=0)WayWatch(w,barline,a);return -1;}
		if(w.ver&10&&WayThin(w,j,a,b,w.ver&8))return -1;
		int c=f&LK_DROP?32:0;
		if(f&LK_DYN){dynm.Copy(dynk);int d=WayDyn(w,dl,a,b);if(d<0)return -1;c+=d;}
		else if(whead>RT_H){
			Sector sa=SecIn(wsrc[j],a),sb=SecIn(lkto[j],b);
			if(min(sa.ceilingplane.ZatPoint(a),sb.ceilingplane.ZatPoint(b))-max(sa.floorplane.ZatPoint(a),sb.floorplane.ZatPoint(b))<whead)return -1;
		}
		return c;
	}
	//across patch p, in by link k and out by link j (fixed geometry: kept in the same cache as the marine search's, same keys)
	bool WayInside(SquadWay w,int p,int k,int j){
		if(!WayCross(k))return false;vector2 a=xe,a1=k<lkto.size()?InStep(xe,xs):xe;
		if(!WayCross(j))return false;vector2 b=xs,b1=j<lkto.size()?InStep(xs,xe):xs;
		int o=j-lkfirst[p],key=o<64?k*64+o:-1,slot=-1,hit=key>=0?CacheSlot(ikk,key,slot):-1,f;
		if(hit>=0){f=ikf[hit];dynline=ikd[hit];DynLoad(ikx[hit]);wrise=ikr[hit];wdrop=ikw[hit];}
		else{
			bool tf=tfree;tfree=true;f=Walk(p,p,a1,b1);tfree=tf; //kept for everybody: the flag tells
			if(key>=0){
				if(ikf.size()!=RT_CACHESZ){ikf.resize(RT_CACHESZ);ikd.resize(RT_CACHESZ);ikx.resize(RT_CACHESZ);ikr.resize(RT_CACHESZ);ikw.resize(RT_CACHESZ);}
				ikk[slot]=key;ikf[slot]=f;ikd[slot]=dynline;ikx[slot]=DynKeep();ikr[slot]=wrise;ikw[slot]=wdrop;
			}
		}
		if(f<0||f&LK_CLIMB||f&LK_TLINE&&!tfree||wrise>rstep||wdrop>dlim)return false;
		if(WayBarred(a,b)){if(barline>=0)WayWatch(w,barline,a);return false;}
		return !(f&LK_DYN)||WayDyn(w,dynline,a,b)>=0;
	}
	//across patch p from spot a to spot b, as it is now. No wall clearance: one of the two is where somebody stands, maybe right on a ledge
	bool WaySpots(int p,vector2 a,vector2 b){
		int f=Walk(p,p,a,b,0);
		if(f<0||f&LK_CLIMB||wrise>rstep||wdrop>dlim||WayBarred(a,b,0))return false;
		if(!(f&LK_DYN))return true;
		for(int i=0;i<dynm.size();i++){bool o;int c;[o,c]=WayDynMore(dynm[i],a);if(c<0)return false;}
		[dynline,a]=WayDoorEdge(dynline,a,b);return WayDynNow(dynline,a,b)>=0;
	}
	//both sides of a patch can differ: a ledge, or for tall ones a low ceiling edge, runs through it
	bool WayEdge(int p){
		if(pflag[p]&PF_EDGE||wbod>1&&wturny.size()&&wturny[p]&(wbod>2?2:1))return true; //a tight turn: another way across it may do
		if(whead<=RT_H)return false;
		int c=CellOf(px[p],py[p]);return c>=0&&wclow[c]<whead;
	}
	SquadWay WayMake(int pl,int ver,vector3 at,int g,SquadWay marks=null){
		let w=new("SquadWay");int np=px.size(),nl=wsrc.size();
		w.pl=pl;w.ver=ver;w.at=at;w.goalp=g;w.made=level.time;w.used=level.time;w.need=level.time;
		w.bp.Copy(wnone);w.dp.resize(np);w.dl.resize(nl);w.ls.Copy(wzero);
		if(marks)w.mk.Copy(marks.mk);
		w.bp[g]=-2;w.dp[g]=0;waymade++;
		double st=rstep;bool tf=tfree;rstep=ver&1?RT_STEP:24;whead=WayHead(ver);wbod=BodOf(ver);dlim=WayDropMax(ver);tfree=!sqai_mobtele;WayFrom(w,g,-1,0);rstep=st;tfree=tf;
		return w;
	}
	//floor p is settled by its crossing j (-1 = the place itself): what leads into it
	void WayFrom(SquadWay w,int p,int j,double d){
		bool edge=WayEdge(p);
		for(int i=wrfirst[p],e=wrfirst[p]+wrnum[p];i<e;i++){
			int k=wrlk[i],q=wsrc[k];
			if(w.ls[k]==2||w.bp[q]!=-1&&!WayEdge(q))continue;
			double nd=(px[q]-px[p],py[q]-py[p]).length();if(w.mk.size()&&w.mk[q])nd*=WAY_ALT;nd+=d;
			if(w.ls[k]==1&&w.dl[k]<=nd)continue;
			int c=WayLink(w,k);if(c<0)continue;
			nd+=c;if(w.ls[k]==1&&w.dl[k]<=nd)continue;
			if(edge&&(j>=0?!WayInside(w,p,k,j):!WayCross(k)||!WaySpots(p,xe,w.at.xy)))continue;
			if(w.ver&10&&j>=0&&WayTurn(w,p,k,j))continue;
			w.ls[k]=1;w.dl[k]=nd;HeapPush(w.hp,w.hf,k,nd);
		}
		if(ClimbOf(w.ver))ClimbFrom(w,p,j,d,edge);
		if(sqai_mobtele&&pflag[p]&PF_TELEIN)for(int t=0;t<tlto.size();t++){ //teleporters that come out here
			if(tlto[t]!=p)continue;
			int k=lkto.size()+t,q=tlfrom[t];
			if(w.ls[k]==2||w.bp[q]!=-1&&!WayEdge(q)||!WayTele(w,t))continue;
			double nd=(tlx[t]-px[q],tly[t]-py[q]).length()+(tdx[t]-px[p],tdy[t]-py[p]).length()+64;if(w.mk.size()&&w.mk[q])nd*=WAY_ALT;nd+=d;
			if(w.ls[k]==1&&w.dl[k]<=nd)continue;
			if(edge&&(j>=0?!WayInside(w,p,k,j):!WaySpots(p,(tdx[t],tdy[t]),w.at.xy)))continue;
			w.ls[k]=1;w.dl[k]=nd;HeapPush(w.hp,w.hf,k,nd);
		}
	}
	void WayRun(SquadWay w,double end){
		double st=rstep,s0=MSTimeF();bool tf=tfree;tfree=!sqai_mobtele;rstep=w.ver&1?RT_STEP:24;whead=WayHead(w.ver);wbod=BodOf(w.ver);dlim=WayDropMax(w.ver);
		while(w.hp.size()){
			double d=w.hf[0];int j=HeapPop(w.hp,w.hf);
			if(d>WAY_MAX){w.hp.clear();w.hf.clear();break;}
			int p=wsrc[j];
			if(w.ls[j]==2||d>w.dl[j]||w.bp[p]!=-1&&!WayEdge(p))continue;
			w.ls[j]=2;w.reach=d;w.pops++;
			if(w.bp[p]==-1){w.bp[p]=j;w.dp[p]=d;}
			WayFrom(w,p,j,d);
			if(WayOver(end))break;
		}
		if(!w.hp.size())w.state=1;
		rstep=st;tfree=tf;w.ms+=MSTimeF()-s0;
	}
	//each tic after the marine routes: goes on with the maps somebody asked more of
	void WaysTick(){
		if(!sqai_mobways||!done)return;
		if(waytelon!=sqai_mobtele){waytelon=sqai_mobtele;ways.clear();}
		double n0=MSTimeF(),end=multiplayer?min(work+WAY_MS*1000,RT_BUDGET*1000):n0+min(WAY_MS,RT_BUDGET-(n0-t0));
		if(WayOver(end,0))return;
		if(!WayPrep(end))return;
		PropBars(end);
		for(int i=0;i<ways.size();i++){
			let w=ways[i];
			if(level.time-w.used>TICRATE*20){ways.Delete(i);i--;continue;}
			if(w.nxt){ //the new one takes over once it reaches as far
				if(!w.nxt.state&&w.nxt.reach<w.reach)WayRun(w.nxt,end);
				if(w.nxt.state||w.nxt.reach>=w.reach){w.nxt.used=w.used;w.nxt.need=w.need;ways[i]=w.nxt;w=ways[i];}
			}else if(w.stale&&level.time-w.used<TICRATE&&level.time-w.made>=TICRATE*2&&level.time>=wayfree[w.pl]){wayfree[w.pl]=level.time+TICRATE;w.nxt=WayMake(w.pl,w.ver,w.at,w.goalp,w.mk.size()?w:null);}
			else if(!w.state&&level.time-w.need<=TICRATE)WayRun(w,end);
			if(w.wl.size()&&!w.stale&&level.time-w.used<TICRATE){ //one lift/door line a tic: still as it was?
				int k=w.wn++%w.wl.size();vector2 v=(w.wx[k],w.wy[k]);
				double st=rstep;rstep=w.ver&1?RT_STEP:24;whead=WayHead(w.ver);wbod=BodOf(w.ver);dlim=WayDropMax(w.ver);if((WayDynNow(w.wl[k],v,v)<0)!=(w.wv[k]<0))w.stale=true;rstep=st;
			}
			if(WayOver(end,0))break;
		}
		if(!multiplayer){double ms=MSTimeF()-n0;wayms+=ms;wayworst=max(wayworst,ms);}
	}
	static int WayVer(Actor a){double n=WayNeed(a),d=a.default.maxdropoffheight;return (a.maxstepheight>=RT_STEP?1:0)|(a.radius>21?8:a.radius>14.2?2:0)|(n>RT_H?min(255,int(ceil(n)))<<4:0)|(d>=RT_DROP?0:d>=48?1:2)<<16;}
	static int ClimbOf(int ver){return ver>>12&15;}
	transient double dlim; //the deepest drop the monsters of this map of ways take, set like whead
	static double WayDropMax(int ver){int k=ver>>16;return k>1?24:k?48:RT_DROP;}
	static double DropOf(Actor a){return WayDropMax(WayVer(a));}
	static int BodOf(int ver){return ver&8?4:ver&2?2:1;}
	static double WayHead(int ver){int n=ver>>4&255;return n?n:RT_H;}
	//own height, also while it is cut at a low opening or lies down
	static double WayFull(Actor a){let m=HDMobBase(a);return !m?a.height:m.squadhcap?m.squadhcap.full:m.liveheight;}
	//headroom its ways need
	static double WayNeed(Actor a){double h=WayFull(a);return h<=RT_H?RT_H:h<=WAY_CUT?WAY_LOW:h;}
	static double LineGap(Line ln){
		if(!ln.backsector)return 0;
		vector2 m=(ln.v1.p+ln.v2.p)*0.5;let f=ln.frontsector,b=ln.backsector;
		return min(f.ceilingplane.ZatPoint(m),b.ceilingplane.ZatPoint(m))-max(f.floorplane.ZatPoint(m),b.floorplane.ZatPoint(m));
	}
	//an opening lower than need on the straight line from a to b, in cell c (doors and lifts are looked at as they are now, elsewhere)
	bool WayLowIn(int c,vector2 a,vector2 b,double need){
		if(c<0||wclow[c]>=need)return false;
		for(int k=wlfirst[c];k>=0;k=wlnext[k]){
			let ln=level.lines[wlline[k]];
			if(LineGap(ln)<need&&SegT(a,b,ln.v1.p,ln.v2.p)>=0)return true;
		}
		return false;
	}
	bool WayLow(vector2 a,vector2 b,double need){
		if(need<=RT_H||wstage!=4)return false;
		int n=int((b-a).length()/(RT_CELL/4))+1,l=-1;
		for(int i=0;i<=n;i++){vector2 v=a+(b-a)*(double(i)/n);int c=CellOf(v.x,v.y);if(c!=l&&WayLowIn(c,a,b,need))return true;l=c;}
		return false;
	}
	bool WayLevel(vector2 v,double z){
		for(int i=0;i<4;i++){vector2 q=v+(i&1?1.5:-1.5,i&2?1.5:-1.5);if(abs(level.PointInSector(q).floorplane.ZatPoint(q)-z)>8)return false;}
		return true;
	}
	//a remembered place is a few units off: next to a ledge it can lie across the edge, where no way leads. Back to the nearest floor at the height it was seen at
	vector2 WaySettle(vector3 at){
		if(WayLevel(at.xy,at.z))return at.xy;
		for(double l=3;l<=24;l+=3)for(int k=0;k<8;k++){vector2 q=at.xy+Actor.AngleToVector(k*45,l);if(WayLevel(q,at.z))return q;}
		return at.xy;
	}
	//the map to the place nearest to at (where a monster remembers player pl), made if there is none; null = not now
	SquadWay WayTo(int pl,int ver,vector3 at){
		if(wstage!=4)return null;
		vector2 st=WaySettle(at);at=(st.x,st.y,at.z);
		SquadWay best=null,old=null,idle=null;double bd=WAY_NEAR;int n=0,places=0,ng=Near(at.xy);
		for(int i=0;i<ways.size();i++){
			let w=ways[i];if(w.pl!=pl)continue;
			places++;if(!idle||w.used<idle.used)idle=w;
			if(w.ver!=ver)continue;
			n++;
			double d=level.Vec2Diff(w.at.xy,at.xy).length();
			if(d<bd&&abs(w.at.z-at.z)<48&&(ng<0||w.goalp==ng||!w.state||w.bp[ng]!=-1&&w.dp[ng]<WAY_NEAR*3)){bd=d;best=w;} //near, but not behind a wall or up on something
			if(!old||w.used<old.used)old=w;
		}
		if(best){best.used=level.time;return best;}
		if(level.time<wayfree[pl]-(n?0:TICRATE*4/5))return null; //the first map for bodies of its size hardly waits: without one they only wander
		if(n>=WAY_PLACES||places>=WAY_PLACES*(n?4:6)){if(!n)old=idle;if(!old||level.time-old.used<TICRATE)return null;ways.Delete(ways.Find(old));}
		int g=Near(at.xy);if(g<0)return null;
		wayfree[pl]=level.time+TICRATE;
		let w=WayMake(pl,ver,at,g);ways.push(w);return w;
	}
	//the second way in to where map m leads, for a monster at v: made from the shortest way it would take, everything on and beside that counts as longer.
	//null = not ready (it goes on with m)
	SquadWay WayAlt(SquadWay m,vector2 v){
		int p=Near(v),n=0;if(p<0)return null;
		SquadWay old=null;
		for(int i=0;i<ways.size();i++){
			let w=ways[i];if(w.pl!=m.pl||w.ver!=(m.ver|4))continue;
			if(w.at==m.at){w.used=level.time;if(w.bp[p]!=-1||w.state)return w.bp[p]!=-1?w:null;w.need=level.time;return null;}
			n++;if(!old||w.used<old.used)old=w;
		}
		if(level.time<wayfree[m.pl])return null;
		int j=WayNext(m,p,v);if(j<0)return null;
		if(n>=WAY_PLACES){if(level.time-old.used<TICRATE)return null;ways.Delete(ways.Find(old));}
		let mk=new("SquadWay");mk.mk.Copy(wfalse);
		for(int i=0;i<400&&j>=0&&WayCross(j);i++){
			vector2 e=xe;
			for(int x=-1;x<2;x++)for(int y=-1;y<2;y++){int q=PatchAt(e.x+x*64,e.y+y*64);if(q>=0)mk.mk[q]=true;}
			j=WayAfter(m,j);
		}
		if(j!=-2)return null;
		wayfree[m.pl]=level.time+TICRATE;
		let w=WayMake(m.pl,m.ver|4,m.at,m.goalp,mk);ways.push(w);return null;
	}
	//the crossing a monster at v in patch p takes next: link index, -2 straight to the place, -1 none (known), -3 not worked out yet
	int WayNext(SquadWay w,int p,vector2 v){
		double st=rstep;bool tf=tfree;tfree=!sqai_mobtele;rstep=w.ver&1?RT_STEP:24;whead=WayHead(w.ver);wbod=BodOf(w.ver);dlim=WayDropMax(w.ver);int r=-1;
		if(!WayEdge(p))r=w.bp[p];
		else if(p==w.goalp&&WaySpots(p,v,w.at.xy))r=-2;
		else{ //nearest way out that can be walked to from where it stands
			double lo=-1;
			for(int t=0;t<4&&r==-1;t++){
				double b=1e9;int bj=-1;
				for(int j=lkfirst[p],e=lkfirst[p]+lknum[p];j<e;j++){if(w.ls[j]!=2||!WayCross(j))continue;double d=w.dl[j]+(xs-v).length();if(d>lo&&d<b){b=d;bj=j;}}
				if(pflag[p]&PF_TELE)for(int i=0;i<tlfrom.size();i++){int j=lkto.size()+i;if(tlfrom[i]!=p||w.ls[j]!=2||!WayCross(j))continue;double d=w.dl[j]+(xs-v).length();if(d>lo&&d<b){b=d;bj=j;}}
				if(ClimbOf(w.ver))for(int c=cloutf[p];c>=0;c=cloutn[c]){int j=ClBase()+c;if(w.ls[j]!=2)continue;ClimbCross(c);double d=w.dl[j]+(xs-v).length();if(d>lo&&d<b){b=d;bj=j;}}
				if(bj<0)break;
				lo=b;WayCross(bj);if(WaySpots(p,v,bj<lkto.size()?InStep(xs,xe):xs)){vector2 o=xs;if(wbod<2||!TurnTight(v,o,wbod>2?29:17.8,true))r=bj;}
			}
		}
		rstep=st;tfree=tf;
		return r==-1&&!w.state?-3:r;
	}
}
//What one monster keeps while it follows a map of ways
class SquadMobWay play{
	int cside,cstick; //round a wall's corner: side, kept until
	transient SquadWay w;
	int lost,lostchk; //when it was found to have lost track of you (0 = it hasn't), next check for a noise
	bool on,have; //follows it; has a spot to walk to
	bool drop; //the spot is down a drop its own chase would refuse
	vector2 gat; //where it was when it last got closer
	vector2 prev; //where it was the last time: a jump = it came out of a teleporter
	vector2 to,wasat,last,rolled;vector3 been; //spot; where it was at the last progress check; the place it hunted then; place it already got to
	double best;int gain,seen,chk,off,look,upd,heal,calls,fails; //closest it got; since when; last sight of its target; next checks (level.time)
	bool arrived;
	bool none; //no way at all from where it stood
	bool alt; //takes the second way in
	bool tail; //somebody walks close ahead of it
	int pside,pstick; //the side it goes round a prop on (-1/1), kept until
	bool open; //the spot is on open floor: room to walk beside the way and to weave
	double lane,weave,crowd;int wait; //how far beside the way it walks; how far off its line it heads now (degrees); tics it bumps about after losing sight (-1 not rolled)
}
extend class SquadWay{transient array<int> ln;} //per link: the one after it (+4, 0 = not worked out yet), once for everybody
extend class SquadRouteHandler{
	//a straight walk for its body over plain floor, nothing it can't step up, no drop, no door or lift. Round clearance is enough: testing
	//the exact square body brought no more of them there, a clipped corner just slides them along
	bool WayStraight(Actor a,vector2 to){int f=WalkAs(a,a.pos.xy,to);return f>=0&&!(f&(LK_CLIMB|LK_DROP|LK_DYN))&&wdrop<=DropOf(a)&&!WayLow(a.pos.xy,to,WayNeed(a));}
	//a spot moved off the walls near it until this body has room there (between two walls: the middle), kept if the floor is the same
	vector2 WayRoom(Actor a,vector2 v){
		double need=a.radius*1.2+2;vector2 o=v;
		for(int i=0;i<4;i++){
			double worst=need;vector2 off=(0,0);int c0=-1;
			for(int k=0;k<4;k++){
				int c=CellOf(v.x+(k&1?need:-need),v.y+(k&2?need:-need));if(c<0||c==c0)continue;c0=c;
				for(int n=cstart[c],e=cstart[c]+ccount[c];n<e;n++){
					if(!(lflag[clines[n]]&LF_HARD))continue;
					let ln=level.lines[clines[n]];vector2 w=v-ln.v1.p;
					vector2 q=ln.v1.p+ln.delta*clamp((w dot ln.delta)/max(0.01,ln.delta dot ln.delta),0,1);double d=(v-q).length();
					if(d<worst&&d>0.01){worst=d;off=(v-q)/d;}
				}
			}
			if(worst>=need-0.5)break;
			v+=off*(need-worst)*(i<2?1:0.5);
		}
		if(v==o)return o;
		return abs(level.PointInSector(v).floorplane.ZatPoint(v)-level.PointInSector(o).floorplane.ZatPoint(o))<=8?v:o;
	}
	//beside the way instead of on it, each monster on its own side: only where its body has room there and can get back on the way
	void WayLane(Actor a,SquadMobWay m){
		vector2 d=m.to-a.pos.xy;double l=d.length();
		if(abs(m.lane)<8||l<abs(m.lane)*2)return;
		d=(-d.y,d.x)/l*m.lane;
		for(int i=0;i<2;i++){
			vector2 q=m.to+d;int f;
			if(WayStraight(a,q)&&(f=WalkAs(a,q,m.to))>=0&&!(f&(LK_CLIMB|LK_DROP|LK_DYN))&&wdrop<=DropOf(a)){m.to=q;return;}
			d*=0.5;
		}
	}
	//who walks close beside it: above 0 = room on its left, below 0 = on its right, 0 nobody near
	double WayCrowd(HDMobBase a,vector2 to){
		double l=to.length(),r=0;a.squadmw.tail=false;if(l<1)return 0;
		vector2 u=to/l;let it=BlockThingsIterator.Create(a,111);
		while(it.Next()){
			let o=HDMobBase(it.thing);if(!o||o==a||o.health<1||o.bfriendly!=a.bfriendly)continue;
			vector2 d=level.Vec2Diff(a.pos.xy,o.pos.xy);double dl=d.length();
			if(dl>111||abs(o.pos.z-a.pos.z)>64)continue;
			if(dl<80&&(u dot d)>dl*0.7)a.squadmw.tail=true;
			double side=u.x*d.y-u.y*d.x;if(abs(side)<4)side=a.squadmw.lane>0?-1:1; //right in front or behind: to its own side
			r+=(side>0?-1:1)*(1-dl/140);
		}
		return r;
	}
	//HD's own 10 to 40 degrees off the straight line, where there is floor for it
	double WayWeave(HDMobBase a,vector2 to){
		double g=a.DecideOnHandedness(-frandom[sqway](10,40)),l=min(to.length(),111);
		if(a.squadmw.crowd)g=a.squadmw.crowd>0?abs(g):-abs(g);
		if(to.length()<96)return 0;
		vector2 u=to.unit()*l;
		for(int i=0;i<2;i++){if(WayStraight(a,a.pos.xy+Actor.RotateVector(u,g)))return g;g*=-0.5;}
		return 0;
	}
	int WayAfter(SquadWay w,int j){
		if(w.ln.size()!=wzero.size()){w.ln.Copy(wzero);}
		if(w.ln[j])return w.ln[j]-4;
		if(!WayCross(j))return -1;
		int r=WayNext(w,WayDest(j),xe);if(r!=-3)w.ln[j]=r+4;
		return r;
	}
	bool WayTeleNow(SquadWay w,int t){double st=rstep;rstep=w.ver&1?RT_STEP:24;whead=WayHead(w.ver);wbod=BodOf(w.ver);dlim=WayDropMax(w.ver);bool r=WayTele(w,t);rstep=st;return r;}
	//the highest floor its body touches: a wide one on the side of a staircase hangs from the upper step
	double HighUnder(Actor a){
		double z=a.pos.z,e=a.radius-0.5;
		for(int i=0;i<4;i++){vector2 q=a.pos.xy+(i&1?e:-e,i&2?e:-e);double f=level.PointInSector(q).floorplane.ZatPoint(q);if(f>z&&f<=a.pos.z+a.maxstepheight)z=f;}
		return z;
	}
	//the highest floor under its body if it stood at c, more: that much wider
	double BodyFloor(Actor a,vector2 c,double more=0){
		double z=-1e9,e=a.radius+more-0.01;
		for(int i=-2;i<3;i++)for(int k=-2;k<3;k++){vector2 q=c+(i,k)*(e*0.5);z=max(z,level.PointInSector(q).floorplane.ZatPoint(q));}
		return z;
	}
	//half over a ledge: its middle is past the edge but a part of its body still rests on top, deeper than it steps down. The nearest spot
	//where all of it hangs free, towards aim if there is a choice. False: not hanging, or no room to drop
	bool,vector2 HangOff(Actor a,vector2 aim){
		vector2 o=a.pos.xy;double f=a.pos.z-FloorAt(o);
		if(f<=RT_STEP+8||f>min(RT_DROP,a.maxdropoffheight)||a.pos.z>a.floorz||BodyFloor(a,o)<a.pos.z-1)return false,o;
		vector2 u=aim-o;if(u!=(0,0))u=u.unit();
		for(double l=2;l<=a.radius*2+6;l+=2){
			double best=-9;vector2 r;
			for(int k=0;k<8;k++){
				vector2 d=(cos(k*45),sin(k*45)),q=o+d*l;double sc=d dot u;
				if(sc<=best||BodyFloor(a,q,1)>min(a.pos.z-24,FloorAt(q)+24)||a.pos.z-FloorAt(q)>RT_DROP||!a.CheckMove(q))continue;
				best=sc;r=q;
			}
			if(best>-9)return true,r;
		}
		return false,o;
	}
	//on a floor that isn't where the map has it: can it step off at the end of its way over it, as high as it is now
	bool OffLift(SquadWay w,int j,Actor a){
		let s=level.PointInSector(a.pos.xy);double up=w.ver&1?RT_STEP:24;
		for(int i=0;i<24&&j>=0;i++){
			if(j>=lkto.size())return j<ClBase(); //a teleporter; climbs were worked out for the old height
			if(!WayCross(j))return false;
			vector2 f=xs,t=xe;
			if(level.PointInSector(t)!=s){double d=FloorAt(t)-FloorAt(f);return d<=up&&-d<=WayDropMax(w.ver);}
			j=WayAfter(w,j);
		}
		return j!=-1;
	}
	//where a monster on this map of ways walks now. 1 found, 0 not worked out yet, -1 no way, 2 the place itself
	int WaySpot(SquadWay w,Actor a,SquadMobWay m){
		int p=Near(a.pos.xy);
		if(p>=0&&a.pos.z-FloorAt(a.pos.xy)>RT_STEP+8){ //started over an edge: on until its whole body is past it, or it would hang there for good
			int n=WayNext(w,p,a.pos.xy);if(n==-3){w.need=level.time;return 0;}
			if(n!=-1){
				vector2 q=w.at.xy;if(n>=0&&WayCross(n))q=xe;
				bool hg;[hg,q]=HangOff(a,q);
				if(hg){m.to=q;m.drop=true;m.open=false;m.none=false;m.crowd=0;m.tail=false;SquadAILog.Every(HDMobBase(a),"wayhang",20,"way round: half over a ledge, goes on until it drops");return 1;}
			}
		}
		if(p<0||abs((sqai_mobwayclimb&&pflag[p]&PF_EDGE?FloorAt(a.pos.xy):FloorOf(p))-a.pos.z)>RT_STEP+8)return -1; //on top of a ledge that runs through its patch: its own side counts
		int j=WayNext(w,p,a.pos.xy);
		if(abs(FloorOf(p)-pz[p])>8&&j>=0){
			if(!OffLift(w,j,a)){m.drop=false;m.none=false;return -1;}
			SquadAILog.Every(HDMobBase(a),"wayoff",20,"way round: on a lift that is not where the map had it, steps off");
		}
		m.drop=false;m.open=false;m.none=j==-1;
		if(j==-3){w.need=level.time;return 0;}
		if(j==-1||j>=0&&!WayCross(j))return -1;
		if(j==-2){m.to=w.at.xy;return 2;}
		if(j>=ClBase()){ClimbPick(w,HDMobBase(a),m,j,false);return 1;}
		if(j>=lkto.size()){ //teleporter: up to the front of its line, then straight over it
			int t=j-lkto.size();
			if(!WayTeleNow(w,t)){w.stale=true;return -1;} //used up, shut or switched off since
			vector2 fr=xs,mid=(tlx[t],tly[t]);
			m.crowd=0;m.tail=false;
			m.to=(fr-a.pos.xy).length()>a.radius+8&&(mid-a.pos.xy).length()>22?fr:mid+(mid-fr)*1.2;
			double tf=a.pos.z-level.PointInSector(m.to).floorplane.ZatPoint(m.to);m.drop=tf>24&&tf<=RT_DROP; //its line can lie on the edge of a pit
			return 1;
		}
		vector2 s0=xs,e0=xe;bool dr=(lkflag[j]&LK_DROP)!=0,shut=(lkflag[j]&LK_DYN)!=0;
		//farther along the way if it can walk there straight, so it doesn't go from tile to tile
		vector2 f1=e0,f2=e0;int n=0,k=j,l1=j,used=j;
		if(!dr&&!shut)for(;n<6;n++){
			k=WayAfter(w,k);if(k>=ClBase()&&ClimbPick(w,HDMobBase(a),m,k,true))return 1;
			if(k<0||k>=lkto.size()||lkflag[k]&(LK_DROP|LK_DYN)||!WayCross(k))break;
			f1=xe;l1=k;if(n==2)f2=xe;
		}
		if(n>0&&WayStraight(a,f1)){m.to=f1;m.open=true;used=l1;}
		else if(n>3&&WayStraight(a,f2)){m.to=f2;m.open=true;}
		else if((s0-a.pos.xy).length()>a.radius+8&&(e0-a.pos.xy).length()>(e0-s0).length()+2)m.to=s0; //a body can't stand closer than its own width to a shut door
		else{m.to=e0;m.drop=dr;}
		if(!dr&&!shut){
			vector2 raw=m.to;m.to=WayRoom(a,raw);
			//as close to a shut door as its body gets: on through it, or it would circle here for good
			if(m.to!=raw&&(m.to-a.pos.xy).length()<12){
				k=WayAfter(w,used);
				if(k>=0&&k<lkto.size()&&lkflag[k]&LK_DYN&&WayCross(k)){m.to=xe;m.open=false;m.drop=(lkflag[k]&LK_DROP)!=0;}
			}
		}
		m.crowd=0;m.tail=false;
		if(m.open&&sqai_mobwaylane){
			let b=HDMobBase(a);if(b)m.crowd=WayCrowd(b,m.to-a.pos.xy);
			if(m.crowd*m.lane<0)m.lane=-m.lane; //somebody on that side: the other one
			if(m.crowd&&abs(m.lane)<46)m.lane=m.crowd>0?46:-46;
			WayLane(a,m);
		}
		if(!m.drop){ //over a ledge its own chase would stop at
			double hu=HighUnder(a),f=hu-level.PointInSector(m.to).floorplane.ZatPoint(m.to);m.drop=f>24&&f<=RT_DROP;
			vector2 dv=m.to-a.pos.xy;double dl=dv.length();
			if(!m.drop&&m.open&&dl>a.radius+8){ //the bottom of a staircase is too far down to compare with: the step right ahead
				vector2 q=a.pos.xy+dv/dl*(a.radius+8);f=hu-level.PointInSector(q).floorplane.ZatPoint(q);m.drop=f>24&&f<=RT_DROP;
			}
		}
		return 1;
	}
}
extend class HDMobBase{
	SquadMobWay squadmw;int squadmwno; //0 not looked at yet, 1 can use the map of ways, 2 never
	//from A_HDChase once it chose its direction (build.py MOB_WAYS): the way round to its target if it needs one, else v as it was. Wandering counts too: Pain Lords stroll like that while their target is out of sight
	vector2 SquadWayDir(vector2 v,int flags){
		v=SquadWayOn(v,flags);
		if(sqai_mobways&&!(flags&CHF_DONTMOVE))SquadDuck(v);
		return v;
	}
	//a body a little too tall for the opening right ahead (or the one it stands in) is cut to it until it is through (SquadHeightCap)
	void SquadDuck(vector2 d){
		if(max(liveheight,height)<=SquadRouteHandler.WAY_LOW&&!squadhcap||health<1||d==(0,0))return;
		double full=SquadRouteHandler.WayFull(self);
		if(full<=SquadRouteHandler.WAY_LOW||full>SquadRouteHandler.WAY_CUT)return;
		double o=ceilingz-floorz;bool low=o>=SquadRouteHandler.WAY_LOW&&o<full;double dkc[96],dkf[96];
		vector2 u=d.unit(),w=(-u.y,u.x)*(radius*0.9);
		int span=int(ceil(radius*2/8)),n=0; //its whole length counts: under a door frame and against a step behind it at once is a low opening too
		for(double l=-radius;l<=radius+48&&!low&&n<32;l+=8){
			for(int i=0;i<3&&!low;i++){
				vector2 q=pos.xy+u*l+w*(i-1);let s=level.PointInSector(q);int at=i*32+n;
				double c=s.ceilingplane.ZatPoint(q),f=s.floorplane.ZatPoint(q);dkc[at]=c;dkf[at]=f;
				if(l<0)continue;
				f=max(f,floorz);
				for(int k=0;k<=span&&k<=n&&!low;k++){c=min(c,dkc[at-k]);f=max(f,dkf[at-k]);low=c-f>=SquadRouteHandler.WAY_LOW&&c-f<full;}
			}
			n++;
		}
		if(!low)return;
		if(!squadhcap)SquadAILog.Every(self,"duck",20,String.Format("way round: ducks through a low opening (%.0f tall)",full));
		let c=SquadHeightCap.Cap(self,SquadRouteHandler.WAY_LOW);c.held=max(c.held,level.time+12); //until its next steps
	}
	vector2 SquadWayOn(vector2 v,int flags){
		if(squadmw&&squadmw.climb&&squadmw.clup){vector2 c=SquadClimbDir();if(c!=(0,0))return c;} //on the wall
		vector2 bl=SquadBloodDir(flags);if(bl!=(0,0))return bl; //follows blood (mobblood.zs)
		if(
			squadmwno>1||!sqai_mobways||!target||!target.player||target.health<1||goal
			||bfriendly||bfrightened||threat||squadpainp||target.bfrightening||flags&(CHF_FLEE|CHF_DONTMOVE|CHF_DONTCHANGEMOVEPOS)
			||meleethreshold<0&&lasttargetdist<-meleethreshold||pos.z>floorz
		)return v;
		if(!squadmwno){squadmwno=bfloat||radius>20&&!(self is "Mancubus")&&!(self is "SatanRobo")||self is "HDOperator"||SquadLadder.IsMarine(self)?2:1;if(squadmwno>1)return v;}
		int t=level.time;let m=squadmw;
		if(!m){m=new("SquadMobWay");squadmw=m;m.best=1e9;m.gain=t;m.gat=pos.xy;m.seen=t-18;m.wait=-1;m.lane=frandom[sqway](-92,92);m.alt=SquadAI.Roll(sqai_mobwayaltn);m.clyes=sqai_mobwayclimb&&SquadAI.Roll(sqai_mobwayclimbn);m.wasat=pos.xy;m.last=lasttargetpos.xy;m.rolled=m.last;}
		if(targetinsight){m.seen=t;m.wait=-1;}
		else if(m.wait<0)m.wait=sqai_mobwaywait?random[sqway](0,TICRATE*4):0;
		if(t<m.off)return v;
		if(!SquadAI.Known(lasttargetpos)){ //lost track of you: HD's own wandering till it hears you again
			if(!m.lost){m.lost=t;m.on=false;m.have=false;SquadAILog.Every(self,"lost",60,"lost track of you");}
			if(t<m.lostchk)return v;
			m.lostchk=t+8;if(!SquadLostHears(m.lost))return v;
		}
		m.lost=0;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return v;
		if(t>=m.chk){
			m.chk=t+20+(int(abs(pos.x))&7);
			double d=level.Vec2Diff(pos.xy,lasttargetpos.xy).length();
			if(level.Vec2Diff(m.last,lasttargetpos.xy).length()>111){
				if(level.Vec2Diff(m.rolled,lasttargetpos.xy).length()>555){m.rolled=lasttargetpos.xy;m.alt=SquadAI.Roll(sqai_mobwayaltn);m.clyes=sqai_mobwayclimb&&SquadAI.Roll(sqai_mobwayclimbn);m.clneed=0;m.clno=0;m.clfail=0;} //you are somewhere else (15 m): it chooses again
				m.last=lasttargetpos.xy;
				if(d<m.best-32){if(level.Vec2Diff(m.gat,m.last).length()-d>16){m.gain=t;m.gat=pos.xy;}m.best=d;} //you moved, but it is gaining on you, by steps of its own
				else m.best=max(m.best,d);
			}
			else if(d<m.best-32){m.best=d;m.gain=t;m.gat=pos.xy;}
			if(m.arrived&&level.Vec3Diff(m.been,lasttargetpos).length()>111)m.arrived=false;
			bool was=m.on;
			m.on=!m.arrived&&(m.on||(t-m.seen>18?t-m.seen>18+max(0,m.wait):t-m.gain>=TICRATE*2))&&(d>640||t<squaddsalt||!h.WayStraight(self,lasttargetpos.xy));
			if(m.on&&!was){m.have=false;m.w=null;m.upd=0;m.calls=0;m.wasat=pos.xy;m.fails=0;SquadAILog.Every(self,"way",20,String.Format("way round: heads for where it knows you, %.0f m off",d/HDCONST_ONEMETRE));}
			if(!m.on&&was){m.best=d;m.gain=t;m.gat=pos.xy;}
		}
		if(!m.on){if(m.climb)SquadClimbEnd();return v;}
		if(t>=m.heal&&!targetinsight&&findstate("heal")){ //something to raise goes first, as in HD's chase
			m.heal=t+TICRATE*2;
			let it=BlockThingsIterator.Create(self,HDCONST_SPEEDOFSOUND);
			while(it.Next())if(HDMobBase.CanHealThis(self,it.thing,0)){m.off=m.heal;m.have=false;return v;}
		}
		if(!m.w||t>=m.upd){
			int g=t<m.clno?0:h.ClimbGroup(self);bool up=g&&(m.clyes||t<m.clneed);
			let w=h.WayTo(target.PlayerNumber(),SquadRouteHandler.WayVer(self)|(up?g<<12:0),lasttargetpos);
			if(w&&g&&!up)SquadAILog.Every(self,"waylong",60,"way round: won't climb if there is another way");
			if(w&&(m.alt||t<squaddsalt)&&sqai_mobwayalt){let v2=h.WayAlt(w,pos.xy);if(v2){w.used=t;w=v2;}}
			if(w!=m.w)m.have=false;
			m.w=w;m.upd=t+(w?TICRATE:8);
			if(!w){m.off=t+8;return v;}
		}
		m.w.used=t;
		if(++m.calls>=10){ //ten steps and still here: somebody or something is in the way, HD's own turning for a moment
			m.calls=0;bool stuck=level.Vec2Diff(m.wasat,pos.xy).length()<(flags&CHF_WANDER?8:24);m.wasat=pos.xy;
			if(stuck&&m.climb){SquadClimbEnd(true);return v;}
			if(stuck){m.have=false;m.fails++;
				if(m.fails>3)SquadAILog.Every(self,"waystuck",10,"way round: gives up for 5 s, blocked by "..SquadMobLog.Blk(self));
				if(m.fails==2&&sqai_mobwayalt&&blockingmobj&&blockingmobj.bismonster&&blockingmobj.health>0)m.alt=!m.alt; //behind others in a doorway: the other way in
				m.off=t+(m.fails>3?TICRATE*5:12+8*m.fails);if(m.fails>3)m.fails=0;return v;}
			m.fails=0;
		}
		if(level.Vec2Diff(m.prev,pos.xy).length()>96){m.have=false;m.climb=false;}
		m.prev=pos.xy;
		if(m.climb){vector2 c=SquadClimbDir();if(c!=(0,0))return c;if(!m.w)return v;}
		vector2 to=level.Vec2Diff(pos.xy,m.to);
		if(!m.have||t>=m.look||to.length()<radius+4){
			int r=h.WaySpot(m.w,self,m);
			m.have=r>0;m.look=t+TICRATE;
			if(r<0&&m.none&&sqai_mobwayclimb){
				if(t<m.clno)m.clno=0; //nothing but the climb it gave up: tries again after the 3 s
				else if(!SquadRouteHandler.ClimbOf(m.w.ver)&&t>=m.clneed&&h.ClimbGroup(self)){m.clneed=t+TICRATE*20;m.upd=0;m.off=t+4;return v;} //no way without a climb
			}
			if(r<=0){if(r)SquadAILog.Every(self,"wayno",10,"way round: gives up for 3 s, no way from here");m.off=t+(r?TICRATE*3:4);return v;}
			if(m.climb){vector2 c=SquadClimbDir();if(c!=(0,0))return c;}
			to=level.Vec2Diff(pos.xy,m.to);
			m.weave=m.open&&sqai_mobwayweave?h.WayWeave(self,to):0;
			if(r==2&&to.length()<48){m.arrived=true;m.been=lasttargetpos;m.on=false;m.have=false;return v;} //there: HD's own behaviour takes over
			if(r==1&&m.open&&m.tail&&random[sqway](0,2)){m.off=t+random[sqway](12,35);m.have=false;return v;} //too close behind another one: HD's own wandering for up to a second, so it falls back
		}
		if(to==(0,0))return v;
		if(m.drop||vel.xy.length()<1&&SquadStairs(radius+6))bnodropoff=false; //stairs too: a wide body hangs over several steps
		to=to.unit();
		if(m.weave&&m.open)to=RotateVector(to,m.weave);
		return SquadWayProp(m,to)*1024;
	}
	//room for a step of l that way, and for the first unit of it: a body touching a corner has room 8 units on, but every small move it really makes hits the corner
	bool SquadStepFree(vector2 d,double l,int fl=0){return CheckMove(pos.xy+d,fl)&&CheckMove(pos.xy+d*l,fl);}
	//a solid prop (torch, pillar, barrel) right ahead, which the map of ways doesn't know: along its edge, the nearer side first and kept
	//for a second, the other side if that one is shut. Looks only at what stands there now, so a barrel that is gone needs nothing
	vector2 SquadWayProp(SquadMobWay m,vector2 to){
		double l=max(8,speed);
		blockingmobj=null;
		if(SquadStepFree(to,l))return m.drop||!bnodropoff||vel.xy.length()>=1||SquadFirm(pos.xy+to)&&SquadFirm(pos.xy+to*l)?to:SquadWayBrink(m,to,l);
		let b=blockingmobj;if(!b)return SquadWayCorner(m,to,l);if(!SquadAI.Prop(b,target))return to;
		vector2 aw=level.Vec2Diff(b.pos.xy,pos.xy);if(aw==(0,0))return to;
		aw=aw.unit();
		if(m.fails>1&&SquadWayShove(b,aw)){blockingmobj=b;return to;} //walked round it twice and still not past: no way round for this body
		if(!m.pside||level.time>=m.pstick&&abs(RotateVector(aw,90) dot to)>0.1)m.pside=RotateVector(aw,90) dot to>=0?1:-1;
		int fl=m.drop?0:PCM_DROPOFF;
		for(int k=0;k<2;k++){
			int sd=k?-m.pside:m.pside;vector2 t=RotateVector(aw,90*sd);
			for(int i=0;i<4;i++){ //along the edge, a little away from it, then closer in
				vector2 d=RotateVector(t,sd*(i==0?0:i==1?30:i==2?-30:-60));
				if(SquadStepFree(d,l,fl)){m.pside=sd;m.pstick=level.time+TICRATE;blockingmobj=b;return d;}
			}
		}
		SquadWayShove(b,aw);
		blockingmobj=b;return to; //wedged: HD's own turning after the progress check
	}
	//a part of its body would hang over a drop too deep for it, like beside the first step of a staircase: sideways first, to where all of it has floor
	bool SquadFirm(vector2 q){FCheckPosition tm;return CheckMove(q,0,tm)&&tm.floorz-tm.dropoffz<=maxdropoffheight;} //CheckMove alone says nothing about drops
	vector2 SquadWayBrink(SquadMobWay m,vector2 to,double l){
		bool hang=!SquadFirm(pos.xy); //hangs over it already: any step that ends on firm floor
		int sd=level.time<m.cstick?m.cside:0;
		for(double o=4;o<=radius+12&&!sd;o+=4)for(int i=-1;i<2;i+=2){
			vector2 q=pos.xy+RotateVector(to,90*i)*o;
			if(SquadFirm(q)&&SquadFirm(q+to*l)){sd=i;m.cside=i;m.cstick=level.time+TICRATE;break;}
		}
		if(sd)for(int i=0;i<4;i++){
			vector2 d=RotateVector(to,sd*(i==0?45:i==1?70:i==2?90:115));
			if(SquadStepFree(d,l)&&SquadFirm(pos.xy+d*l)&&(hang||SquadFirm(pos.xy+d))){if(hang)bnodropoff=false;blockingmobj=null;return d;}
		}
		blockingmobj=null;return to;
	}
	//a wall's corner catches its body on the way to a spot past it: sideways first, the side that is clear soonest, kept for a second
	vector2 SquadWayCorner(SquadMobWay m,vector2 to,double l){
		let h=SquadRouteHandler.Get();let bl=blockingline;
		if(!bl||!h||bl.Index()>=h.lflag.size()||!(h.lflag[bl.Index()]&SquadRouteHandler.LF_HARD))return to; //doors and lifts open or come by themselves
		int fl=m.drop?0:PCM_DROPOFF;int sd=level.time<m.cstick?m.cside:0;
		for(double o=4;o<=radius+12&&!sd;o+=4)for(int i=-1;i<2;i+=2){
			vector2 q=pos.xy+RotateVector(to,90*i)*o;
			if(CheckMove(q,fl)&&CheckMove(q+to*l,fl)){sd=i;m.cside=i;m.cstick=level.time+TICRATE;break;}
		}
		if(sd)for(int i=0;i<4;i++){
			vector2 d=RotateVector(to,sd*(i==0?45:i==1?70:i==2?90:115));
			if(SquadStepFree(d,l,fl))return d;
		}
		blockingline=bl;blockingmobj=null;return to;
	}
	//what a player's fists can drag (HD's limit: mass 1400) slides away from it, heavier things slower: barrels, lamps, torches, columns,
	//heads on sticks. Not what hangs from the ceiling. Straight ahead or past to one side; never into a wall or over a ledge. Too much for a Babuin
	static bool SquadMovable(actor b){return b.mass<=1400&&!b.bspawnceiling&&(b is "HDBarrel"||b.bpushable||!b.bshootable||b.bnodamage);}
	bool SquadWayShove(actor b,vector2 aw){
		if(self is "Babuin"||!b||!SquadMovable(b))return false;
		for(int i=0;i<3;i++){
			vector2 d=i?RotateVector(aw,i==1?50:-50):aw;
			if(!b.CheckMove(b.pos.xy+d*4,PCM_DROPOFF))continue;
			double v=clamp(2.*mass/max(1,b.mass),1,4),w=b.vel.xy dot d;
			if(w<v)b.vel.xy+=d*(v-w);
			SquadAILog.Every(self,"wayshove",10,"shoves "..b.GetClassName().." out of the way");
			return true;
		}
		return false;
	}
}
