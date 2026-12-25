//Searching marines gas dead-end rooms (sqai_srchgas; marinesearch.zs picks the rooms, marinebust.zs has the door version and the wait).
//Dead end: one way in and out, at most 24 m across. The way in is blocked on the walkable map and everything that can still be walked to from
//the room's look spot is looked over: a lift, teleporter, any drop or any other way on = no dead end. Doors count as walls, wherever they lead.
//Openings under 2 m wide part rooms as in the search, else under 4 m (wideof). Remembered per room for the map.
//Small rooms with more ways out (sqai_srchgassm): gassed to block them, no waiting. SmallOf has the room rules, the way in is the one the marine comes by.
//Open way in: phases 21 (beside the opening, can out, throws) and 22 (back to a spot that sees the opening), then 15 like door gas.
class SquadDeadEnd{
	int area,line,door,lk;bool dead,wide;string why; //line, door sector: -1 = none; its look spot; found with openings up to 4 m
	vector2 at,inw,from;double hw;array<int> pts; //middle of the opening, unit vector into the room, last spot before it, half its width; every patch inside
	double Dist(vector2 v){return level.Vec2Diff(at,v).length();}
	vector2 Front(double d){return at-inw*d;}
}
class SquadSmallRoom{double size;string why;} //metres across; why it doesn't count, whatever its size limit ("" = it does)
extend class SquadRouteHandler{
	transient bool rwon;transient int rwsec;transient array<bool> rwall; //Reach never enters these patches nor crosses this door sector (-1 none)
	bool SecCross(int s,vector2 a,vector2 b){let ls=level.sectors[s];for(int i=0;i<ls.lines.size();i++)if(SegT(a,b,ls.lines[i].v1.p,ls.lines[i].v2.p)>=0)return true;return false;}
	bool IsDoor(int s){return Mover(s)&&!IsLift(level.sectors[s]);}
	bool DoorIn(vector2 a,vector2 b){ //a door sector's edge on the way a-b
		if((b-a).length()<0.5||!(Walk(-1,-1,a,b,0,true)&LK_DYN)||dynline<0)return false;
		int s=DynMover();return s>=0&&IsDoor(s);
	}
	bool RwStop(int p,int n,int f,bool edge,vector2 ein){
		if(rwall[n])return true;
		if(IsDoor(psec[n]))return true;
		if(rwsec<0&&!(f&LK_DYN))return false;
		if(!Crossing(p,n))return true;
		vector2 a=xs,b=xe,c=edge?ein:(px[p],py[p]);
		if(f&LK_DYN&&(DoorIn(c,a)||DoorIn(a,b)))return true;
		return rwsec>=0&&(SecCross(rwsec,a,b)||psec[n]==rwsec||SecCross(rwsec,c,a));
	}
	//sectors a line really opens or moves (doors, lifts, floors, crushers; locked and one-shot ones too). Moves() also has every sector behind any line with an action
	transient array<bool> rmover;
	static bool MoveSpec(int s){return s>=10&&s<=14||s>=20&&s<=69&&s!=39&&!(s>=48&&s<=59)||s>=94&&s<=106&&s!=100&&s!=101&&s!=102&&s!=103||s>=168&&s<=172||s>=192&&s<=207||s==228||s>=238&&s<=242||s>=245&&s<=280;}
	bool Mover(int s){
		int ns=level.sectors.size();
		if(rmover.size()!=ns){
			rmover.clear();for(int i=0;i<ns;i++)rmover.push(tfirst[i]>=0);
			for(int i=0;i<level.lines.size();i++){
				let l=level.lines[i];if(!MoveSpec(l.special))continue;
				if(!l.args[0]){if(l.backsector)rmover[l.backsector.Index()]=true;continue;}
				let si=level.CreateSectorTagIterator(l.args[0]);int k;while((k=si.Next())>=0)rmover[k]=true;
			}
		}
		return rmover[s];
	}
	//the first really moving sector the last Walk crossed the edge of, -1 none
	int DynMover(){
		for(int i=-1;i<int(dynm.size());i++){
			int li=i<0?dynline:dynm[i];if(li<0)continue;let l=level.lines[li];
			if(Mover(l.frontsector.Index()))return l.frontsector.Index();
			if(l.backsector&&Mover(l.backsector.Index()))return l.backsector.Index();
		}
		return -1;
	}
	//none of them moves: can a player get over them from a as they are? rdrop: the deepest fall
	transient double rdrop;
	bool DynStill(vector2 a){
		rdrop=0;
		for(int i=-1;i<int(dynm.size());i++){
			int li=i<0?dynline:dynm[i];if(li<0)continue;let l=level.lines[li];if(!l.backsector)return false;
			vector2 v=(l.v1.p+l.v2.p)*0.5;double f=l.frontsector.floorplane.ZatPoint(v),b=l.backsector.floorplane.ZatPoint(v),up=FrontOf(a,l)?b-f:f-b;
			if(up>RT_CLIMB||min(l.frontsector.ceilingplane.ZatPoint(v),l.backsector.ceilingplane.ZatPoint(v))-max(f,b)<RT_H)return false;
			rdrop=max(rdrop,-up);
		}
		return true;
	}
	bool RReached(int p){return rst[p]==rid+1;}
}
extend class SquadSearchHandler{
	transient array<int> wideof;transient int nwide; //per sector: its room when openings under 4 m part them
	transient array<SquadDeadEnd> deads;transient vector2 dstart; //where the look over starts: just inside the look spot's square, on the side the walk comes in
	SquadDeadEnd DeadOf(vector2 spot,int lp){
		let h=SquadRouteHandler.Get();
		if(!h||!h.done||!roomsok||lp<0||lp>=parea.size())return null;
		if(parea[lp]<0)return null;
		let e=DeadTry(h,spot,lp,false);
		if(e.dead||nwide<=nrooms)return e;
		//wider openings: the biggest parts of its search area, the biggest dead end of them
		int a=parea[lp];array<int> ws,wn;array<double> wx,wy;
		for(int p=0;p<parea.size();p++){
			if(parea[p]!=a)continue;
			int w=wideof[h.psec[p]],k=ws.Find(w);if(k==ws.size()){ws.push(w);wn.push(0);wx.push(0);wy.push(0);}
			wn[k]++;wx[k]+=h.px[p];wy[k]+=h.py[p];
		}
		if(ws.size()<2)return e;
		SquadDeadEnd best;
		for(int n=0;n<4;n++){
			int b=-1;for(int i=0;i<ws.size();i++)if(wn[i]>=6&&(b<0||wn[i]>wn[b]))b=i;
			if(b<0)break;
			vector2 c=(wx[b],wy[b])/wn[b];wn[b]=0;int q=-1;double qd=1e9;
			for(int p=0;p<parea.size();p++){if(parea[p]!=a||wideof[h.psec[p]]!=ws[b])continue;double d=(h.px[p]-c.x,h.py[p]-c.y).length();if(d<qd){qd=d;q=p;}}
			let x=DeadTry(h,spot,q,true);
			if(x.dead&&(!best||x.pts.size()>best.pts.size()))best=x;
		}
		return best?best:e;
	}
	int RoomAs(int s,bool wide){return wide?wideof[s]:roomof[s];}
	//one room of the search: small, under a roof, no hallway, no recess? Remembered for the map
	transient array<SquadSmallRoom> smalls;
	SquadSmallRoom SmallOf(int r){
		let h=SquadRouteHandler.Get();if(!h||!h.done||!roomsok||r<0||r>=nrooms)return null;
		if(smalls.size()!=nrooms){smalls.clear();smalls.resize(nrooms);}
		if(smalls[r])return smalls[r];
		let e=new("SquadSmallRoom");smalls[r]=e;double m=HDCONST_ONEMETRE;
		int n=0,sky=0;double x0=1e9,y0=1e9,x1=-1e9,y1=-1e9,ar=0;
		for(int p=0;p<h.px.size();p++){
			if(roomof[h.psec[p]]!=r||!h.lknum[p]||!level.IsPointInLevel((h.px[p],h.py[p],h.FloorOf(p)+1)))continue;
			double q=h.psz[p]*0.5;n++;ar+=h.psz[p]*h.psz[p];x0=min(x0,h.px[p]-q);x1=max(x1,h.px[p]+q);y0=min(y0,h.py[p]-q);y1=max(y1,h.py[p]+q);
			if(level.sectors[h.psec[p]].GetTexture(Sector.ceiling)==skyflatnum)sky++;
		}
		if(!n){e.why="no floor to walk on";return e;}
		double sx=(x1-x0)/m,sy=(y1-y0)/m,big=max(sx,sy),sm=min(sx,sy);ar/=m*m;e.size=big;
		if(big>20.5)e.why="too big";
		else if(sky*2>n)e.why="under open sky";
		else if(sm<4)e.why="only a niche";
		else if(ar<0.5*sx*sy||big>2.5*sm)e.why="a hallway";
		if(e.why!="")return e;
		//open width toward each room next to it (3/4 m headroom, shut doors don't count), the widest one
		array<int> nb;array<double> nw;double op=0;
		for(int i=0;i<level.lines.size();i++){
			let l=level.lines[i];if(!l.backsector||l.flags&Line.ML_BLOCKING)continue;
			int a=roomof[l.frontsector.Index()],b=roomof[l.backsector.Index()];if(a==b||a!=r&&b!=r)continue;
			vector2 v=(l.v1.p+l.v2.p)*0.5;
			if(min(l.frontsector.ceilingplane.ZatPoint(v),l.backsector.ceilingplane.ZatPoint(v))-max(l.frontsector.floorplane.ZatPoint(v),l.backsector.floorplane.ZatPoint(v))<28)continue;
			int o=a==r?b:a,k=nb.Find(o);if(k==nb.size()){nb.push(o);nw.push(0);}
			nw[k]+=l.delta.length()/m;op=max(op,nw[k]);
		}
		if(op*op>1.3*ar||big<6&&op>0.5*big||op>2*big)e.why="open on one side";
		return e;
	}
	//the way into room r (its spot lp) on the walk from spot: the opening, the spots before it (b0: the first patch outside, -1 at a door)
	SquadDeadEnd,int WayIn(SquadRouteHandler h,vector2 spot,int lp,bool wide,bool lift=false){ //lift: one may lead in
		int r=RoomAs(h.psec[lp],wide); //the whole room: a big one can be several search areas
		let e=new("SquadDeadEnd");e.area=r;e.line=e.door=-1;e.lk=lp;e.wide=wide;
		array<int> op,ch;array<double> od;
		int st=h.Reach(spot,1e6,op,od,20000);
		if(st<0||!h.RReached(lp)){e.why="no walk from your last spot";return e,-1;}
		for(int p=lp;p>=0;p=h.rpar[p])ch.push(p); //look spot first, your last spot last
		//the way in: the first door on the walk back out, or where it leaves the room
		if(h.Mover(h.psec[lp])){e.why="its floor moves";return e,-1;}
		dstart=(h.px[lp],h.py[lp]);
		int b0=-1;vector2 cur=(h.px[lp],h.py[lp]),x=cur;
		for(int i=0;i+1<ch.size();i++){
			int c=ch[i],q=ch[i+1];
			if(!h.Crossing(q,c))break;
			vector2 xi=h.xe,xo=h.xs;if(!i&&(xi-cur).length()>2)dstart=xi+(cur-xi).unit();int ds=DoorOn(h,cur,xi);if(ds<0)ds=DoorOn(h,xi,xo);
			if(ds>=0){ //on out to a spot past the door
				e.door=ds;vector2 o=xo;
				for(int k=i+1;k<ch.size()&&level.PointInSector(o).Index()==ds;k++)o=k+1<ch.size()&&h.Crossing(ch[k+1],ch[k])?h.xs:(h.px[ch[k]],h.py[ch[k]]);
				e.from=o;x=cur;break;
			}
			cur=xo;
			if(RoomAs(h.psec[q],wide)!=r){b0=q;x=(xi+xo)*0.5;e.from=xo;break;}
		}
		if(e.door<0&&b0<0){e.why="your last spot is inside";return e,-1;}
		if(!lift&&e.door>=0&&h.IsLift(level.sectors[e.door])){e.why="a lift leads in";return e,-1;}
		//the opening's own line
		double bd=1e9;
		if(e.door>=0){
			let ls=level.sectors[e.door];
			for(int i=0;i<ls.lines.size();i++){let l=ls.lines[i];if(!l.backsector)continue;double t=SquadRouteHandler.SegT(e.from,x,l.v1.p,l.v2.p);if(t>=0&&t<bd){bd=t;e.line=l.Index();}}
			if(e.line<0)for(int i=0;i<ls.lines.size();i++){let l=ls.lines[i];if(!l.backsector)continue;double d=SquadRouteHandler.PtSeg(e.from,l.v1.p,l.v2.p);if(d<bd){bd=d;e.line=l.Index();}}
		}else{
			for(int i=0;i<level.lines.size();i++){
				let l=level.lines[i];if(!l.backsector||(RoomAs(l.frontsector.Index(),wide)==r)==(RoomAs(l.backsector.Index(),wide)==r))continue;
				double d=SquadRouteHandler.PtSeg(x,l.v1.p,l.v2.p);if(d<64&&d<bd){bd=d;e.line=i;}
			}
		}
		if(e.line<0){e.why="no clear opening";return e,-1;}
		let ln=level.lines[e.line];
		e.at=(ln.v1.p+ln.v2.p)*0.5;e.hw=ln.delta.length()*0.5;
		vector2 nr=(ln.delta.y,-ln.delta.x).unit(); //front side
		if(e.door>=0)e.inw=level.PointOnLineSide(e.from,ln)==0?-nr:nr;
		else e.inw=RoomAs(ln.frontsector.Index(),wide)==r?nr:-nr;
		return e,b0;
	}
	SquadDeadEnd DeadTry(SquadRouteHandler h,vector2 spot,int lp,bool wide){
		SquadDeadEnd e;int b0;[e,b0]=WayIn(h,spot,lp,wide);
		if(e.why!="")return e;
		int r=e.area;array<double> od;
		for(int i=0;i<deads.size();i++){let o=deads[i];if(o.area==r&&o.wide==wide&&o.line==e.line&&(o.inw dot e.inw)>0)return o;}
		//block it
		int np=h.px.size();h.rwall.resize(np);for(int i=0;i<np;i++)h.rwall[i]=false;
		if(b0>=0){ //every spot right outside this opening (a second opening beside a pillar isn't joined to them)
			array<int> os,todo;
			for(int p=0;p<np;p++){if(RoomAs(h.psec[p],wide)!=r)continue;for(int j=h.lkfirst[p],z=h.lkfirst[p]+h.lknum[p];j<z;j++){int n=h.lkto[j];if(RoomAs(h.psec[n],wide)!=r&&os.Find(n)==os.size())os.push(n);}}
			h.rwall[b0]=true;todo.push(b0);
			while(todo.size()){
				int a=todo[todo.size()-1];todo.pop();
				for(int i=0;i<os.size();i++){
					int n=os[i];if(h.rwall[n])continue;
					double m=(h.psz[a]+h.psz[n])*0.5+1;
					if(abs(h.px[a]-h.px[n])<=m&&abs(h.py[a]-h.py[n])<=m&&abs(h.FloorOf(a)-h.FloorOf(n))<=SquadRouteHandler.RT_STEP){h.rwall[n]=true;todo.push(n);}
				}
			}
		}
		h.rwsec=e.door;h.rwon=true;
		int r2=h.Reach(dstart,1e6,e.pts,od,3000);
		h.rwon=false;
		e.why=r2<0?"off the map":DeadWhy(h,e,lp);e.dead=e.why=="";
		deads.push(e);
		return e;
	}
	static int DoorOn(SquadRouteHandler h,vector2 a,vector2 b){ //sector that moves on the way a-b
		Sector s=level.PointInSector(a);if(h.Mover(s.Index()))return s.Index();
		if((b-a).length()<0.5||!(h.Walk(-1,-1,a,b,0,true)&SquadRouteHandler.LK_DYN)||h.dynline<0)return -1;
		return h.DynMover();
	}
	//looks over everything the blocked Reach got to: "" = dead end
	string DeadWhy(SquadRouteHandler h,SquadDeadEnd e,int lp){
		if(e.pts.size()>=3000)return "too big";
		double x0=1e9,y0=1e9,x1=-1e9,y1=-1e9;
		for(int i=0;i<e.pts.size();i++){int p=e.pts[i];double q=h.psz[p]*0.5;x0=min(x0,h.px[p]-q);x1=max(x1,h.px[p]+q);y0=min(y0,h.py[p]-q);y1=max(y1,h.py[p]+q);}
		if(max(x1-x0,y1-y0)>24*HDCONST_ONEMETRE)return "gets out, or too big";
		if(e.wide&&min(x1-x0,y1-y0)<4*HDCONST_ONEMETRE)return "only a niche";
		double st=h.rstep;bool tf=h.tfree;h.rstep=SquadRouteHandler.RT_STEP;h.tfree=false;
		string w="";
		for(int i=0;i<e.pts.size()&&w=="";i++)w=DeadPatch(h,e,e.pts[i],lp);
		h.rstep=st;h.tfree=tf;h.rfall=false;
		return w;
	}
	string DeadPatch(SquadRouteHandler h,SquadDeadEnd e,int p,int lp){
		if(h.Mover(h.psec[p])&&h.IsLift(level.sectors[h.psec[p]]))return "a lift";
		double q=h.psz[p]*0.5;vector2 c=(h.px[p],h.py[p]),ein;bool edge;
		[edge,ein]=h.EntryOf(p,h.rpar[p],-1,dstart);
		h.rfall=true;
		for(int side=0;side<4;side++){
			vector2 nrm=side==0?(1,0):side==1?(-1,0):side==2?(0,1):(0,-1),along=(abs(nrm.y),abs(nrm.x));
			for(double o=-q+h.minsz*0.5;o<q;o+=h.minsz){
				vector2 v=c+nrm*q+along*o;
				int n=h.PatchAt(v.x+nrm.x*0.5,v.y+nrm.y*0.5);
				if(n<0||h.RReached(n)||h.rwall[n]||h.IsDoor(h.psec[n]))continue;
				vector2 a=v-nrm*min(q,8),b=v+nrm*min(h.psz[n]*0.5,8);
				if(edge&&(ein-a).length()>1){int f0=h.Walk(p,p,ein,a);if(f0<0||f0&SquadRouteHandler.LK_DYN&&h.DoorIn(ein,a)||h.wrise>SquadRouteHandler.RT_CLIMB||e.door>=0&&h.SecCross(e.door,ein,a))continue;}
				int f=h.Walk(p,n,a,b);
				if(f<0){if(h.why==3&&h.whyline>=0&&h.lflag[h.whyline]&SquadRouteHandler.LF_ONEWAY)return "a teleporter";continue;}
				if(e.door>=0&&h.SecCross(e.door,a,b))continue; //the way in
				if(h.wrise>SquadRouteHandler.RT_CLIMB)continue;
				double dr=h.wdrop;
				if(f&SquadRouteHandler.LK_DYN){int ms=h.DynMover();if(ms>=0){if(h.IsDoor(ms))continue;return "a lift";}if(!h.DynStill(a))continue;dr=max(dr,h.rdrop);}
				return dr>SquadRouteHandler.RT_STEP?"a ledge or window":"another way out";
			}
		}
		return "";
	}
}
extend class SquadSearchGroup{
	array<int> rgas,rgast;array<double> rgx,rgy,rgz,rgex,rgey; //per room: 0 not rolled, 1 no gas, 2 gets gassed, 3 gas in it, 4 the gas is gone; when; where the can went; a spot just inside
	int smat; //when one of them last threw into a small room, 0 = nothing to listen for
	void GasSync(){while(rgas.size()<rooms.size()){rgas.push(0);rgast.push(0);rgx.push(0);rgy.push(0);rgz.push(0);rgex.push(0);rgey.push(0);}}
	void GasSame(int i,SquadDeadEnd e){ //the other search areas inside the same dead end (side closets, parts of the room): as i
		GasSync();if(!e||i<0||i>=rgas.size())return;
		for(int j=0;j<rooms.size();j++){
			if(j==i||rgas[j]==rgas[i]||e.pts.Find(rlp[j])>=e.pts.size())continue;
			rgas[j]=rgas[i];rgast[j]=rgast[i];rgx[j]=rgx[i];rgy[j]=rgy[i];rgz[j]=rgz[i];rgex[j]=rgex[i];rgey[j]=rgey[i];
		}
	}
	void SmallSame(int i,int r){ //the other search areas of the same small room
		let sh=SquadSearchHandler.Get();let h=SquadRouteHandler.Get();GasSync();if(!sh||!h||!sh.roomsok||i<0||i>=rgas.size())return;
		for(int j=0;j<rooms.size();j++){
			if(j==i||rgas[j]==rgas[i]||rlp[j]>=h.px.size()||sh.roomof[h.psec[rlp[j]]]!=r)continue;
			rgas[j]=rgas[i];rgast[j]=rgast[i];rgx[j]=rgx[i];rgy[j]=rgy[i];rgz[j]=rgz[i];rgex[j]=rgex[i];rgey[j]=rgey[i];
		}
	}
	int GasSt(int i){return i>=0&&i<rgas.size()?rgas[i]:0;}
	bool InRoom(int i){ //a can that bounced elsewhere in there still hisses, or its cloud hangs on
		let sh=SquadSearchHandler.Get();let h=SquadRouteHandler.Get();let c=SquadSmokeHandler(EventHandler.Find("SquadSmokeHandler"));
		if(!sh||!h||!c||!sh.roomsok||rlp[i]>=h.px.size())return false;
		int r=sh.roomof[h.psec[rlp[i]]];
		for(int j=0;j<c.clouds.size();j++){let o=c.clouds[j];if(o&&o.gas&&sh.roomof[level.PointInSector(o.at.xy).Index()]==r&&(o.age<o.emit||o.Holds((o.at.xy,o.at.z+HDCONST_ONEMETRE))))return true;}
		return false;
	}
	bool GasOn(int i){ //nobody goes in
		if(GasSt(i)!=3)return false;
		double m=HDCONST_ONEMETRE;int t=level.time-rgast[i];
		if(t<TICRATE*3)return true;
		for(int j=0;j<mem.size();j++){let o=mem[j];if(o&&o.health>0&&o.squadbustsr&&o.squadbustph>=13&&level.Vec2Diff(o.squadgdspot.xy,(rgx[i],rgy[i])).length()<64)return true;} //its thrower still waits for it to clear
		vector2 x=(rgex[i],rgey[i]);let gh=SquadGasHandler.Get();
		if(t<TICRATE*(sqai_gassecs+60)&&(SquadGas.CloudAt((rgx[i],rgy[i],rgz[i]+m))||SquadGas.CloudAt((x,SquadSearchHandler.FloorAt(x)+m))||gh&&gh.Pending((rgx[i],rgy[i]),6*m)))return true;
		if(InRoom(i))return true;
		rgas[i]=4;
		for(int j=0;j<mem.size();j++)if(mem[j]&&mem[j].health>0){SquadAILog.Mob(mem[j],String.Format("search gas: the gas in room %d is gone",rooms[i]));break;}
		return false;
	}
	bool Headed(int i){
		let h=SquadRouteHandler.Get();if(dir==(0,0)||!h||rlp[i]>=h.px.size())return false;
		vector2 d=level.Vec2Diff(spot.xy,(h.px[rlp[i]],h.py[rlp[i]]));double l=d.length();
		return l>1&&((d/l) dot dir)>0.5;
	}
}
extend class HDMobBase{
	bool squadbustsr,squadsgin;int squadsgmode,squadsgsec,squadsgmoves; //this gas run comes from the search roll; gas reached its waiting spot; 0 none, 1 open way in, 2 shut door, 3 a small room to block; that door; waiting spots used up
	vector2 squadsgfrom,squadsgwait,squadsgat,squadsginw,squadsglook;
	int squadsgrm,squadsgquiet; //mode 3: the room, its can has to land in it; when it threw: no shout to teammates about your spot, it has no idea where you are
	virtual void SquadSgThrown(){}
	virtual void SquadSgEnd(){}
	virtual bool SquadSgOver(int how){return false;} //1 goes in, 2 counts it as checked, 3 leaves the room till the gas is gone
	virtual bool SquadSgHears(){return false;}
	virtual SquadDeadEnd SquadSgDead(){return null;}
	bool SquadSgDoor(int sec){return squadsgmode==2&&squadsgsec==sec&&SquadSrPhase()==SSR_SEARCH;}
	//where the can goes from where it stands: the look spot, else 5, 4 or 3 m straight in
	bool SquadSgPick(){
		double m=HDCONST_ONEMETRE;squadgdyou=false;
		for(int k=6;k>=3;k--){
			vector2 v=k==6?squadsglook:squadsgat+squadsginw*k*m;
			if(k==6&&level.Vec2Diff(squadsgat,v).length()<3*m)continue;
			if(k<6&&level.PointInSector(v)!=level.PointInSector(squadsglook)&&SquadBustShut(new("SquadArcTracer"),(v,SquadSearchHandler.FloorAt(v)+24),(squadsgat+squadsginw*16,SquadSearchHandler.FloorAt(squadsgat+squadsginw*16)+32)))continue; //behind a wall
			if(squadsgmode==3){let sh=SquadSearchHandler.Get();if(!sh||!sh.roomsok||sh.roomof[level.PointInSector(v).Index()]!=squadsgrm)continue;} //past its far side
			vector3 p=(v,SquadSearchHandler.FloorAt(v));
			if(level.IsPointInLevel(p+(0,0,1))&&SquadGasDoorArc(p)){squadgdspot=p;return true;}
		}
		squadgdspot=(0,0,0);return false;
	}
	//beside the opening, out of the straight line through it, with a throw from there; else further back, else right in front
	bool SquadSgPickFrom(SquadRouteHandler h,SquadDeadEnd e){
		vector2 u=(-e.inw.y,e.inw.x),f=e.Front(radius+20);vector3 back=pos;
		double sd=level.Vec2Diff(e.at,pos.xy) dot u;bool got=false;
		for(int j=0;j<4&&!got;j++)for(int k=0;k<(j==3?1:2)&&!got;k++){
			double sg=(k==0)==(sd>=0)?1:-1;
			vector2 c=j==3?e.Front(radius+32):e.at+u*sg*(e.hw+(j==1?-8:radius+4))-e.inw*(j==2?radius+56:radius+12);
			int sw=h.Walk(-1,-1,f,c,radius,true);
			if((f-c).length()>1&&(sw<0||sw&SquadRouteHandler.LK_DYN)||SquadCrushSpot(c)||h.Near(c)<0)continue;
			SetXYZ((c,SquadSearchHandler.FloorAt(c)));
			if(CheckPosition(c)&&SquadSgPick()){squadsgfrom=c;got=true;}
			SetXYZ(back);
		}
		CheckPosition(back.xy);
		return got;
	}
	//8-20 m from the opening with a clear view of it; gas that drifts over it makes it walk out by itself (SquadSgDrift)
	bool SquadSgWaitSpot(SquadRouteHandler h,SquadDeadEnd e,vector2 gas){
		double m=HDCONST_ONEMETRE;array<int> op;array<double> od,sc;
		if(h.Reach(e.Front(radius+20),30*m,op,od,4000)<0)return false;
		for(int i=0;i<op.size();i++){
			int p=op[i];vector2 v=(h.px[p],h.py[p]);double d=e.Dist(v);
			sc.push(d<8*m||d>20*m||h.Shifts(p)||e.pts.Find(p)<e.pts.size()?-1:od[i]);
		}
		let tr=new("SquadArcTracer");vector2 x=e.Front(8);vector3 at=(x,SquadSearchHandler.FloorAt(x)+32);
		for(int n=0;n<60;n++){
			int b=-1;for(int i=0;i<sc.size();i++)if(sc[i]>=0&&(b<0||sc[i]<sc[b]))b=i;
			if(b<0)return false;
			int p=op[b];sc[b]=-1;vector2 v=(h.px[p],h.py[p]);double fz=h.FloorOf(p);
			if(SquadCrushSpot(v)||SquadBustShut(tr,(v,fz+height*0.85),at)||SquadGas.CloudAt((v,fz+height*0.85)))continue;
			squadsgwait=v;return true;
		}
		return false;
	}
	void SquadSgStart(){
		let h=SquadRouteHandler.Get();if(!h)return;
		squadbustph=21;squadbustt0=level.time;squadbustsr=true;squadbustgas=true;squadbustdoor=squadsgat;squadbustside=-squadsginw;squadbustback=squadsgwait;squadbustback2=(0,0);
		squadbustli=-1;squadbustsec=-1;squadbustdb=null;squadgdgo=false;squadgdwind=0;squadgdcan=null;squadgdspot=(0,0,0);squadsgin=false;squadsgmoves=0;
		h.bustby.push(self);h.bustsec.push(-1);
		SquadRwEnd(SRW_SEARCH);
	}
	bool SquadSgStep(SquadRouteHandler h,int t,double speedmult){
		double m=HDCONST_ONEMETRE;
		if(squadbustph==21){
			vel.xy*=0.5;
			if(!squadgdwind){
				squadgdwind=level.time;SquadGasDoorShow(true);
				SquadAILog.Mob(self,"search gas: can out beside the way in");
			}
			if(!(t%4)||squadgdspot==(0,0,0))SquadSgPick();
			if(squadgdspot==(0,0,0)){ //stopped a little off its spot: right onto it
				SquadBustFace(squadsgat+squadsginw*3*m);
				if(t>TICRATE*3){SquadBustEnd("no throw into the room, keeps the can");return false;}
				if(!squadgdgo){squadgdgo=true;SquadRwGo(SRW_BUST,squadsgfrom,max(speedmult,1.));}
				int r=SquadRwStep(SRW_BUST,squadsgfrom,max(speedmult,1.));if(r==3)SquadRwAgain();else if(r!=1)SquadRwEnd(SRW_BUST);
				return true;
			}
			if(squadgdgo){squadgdgo=false;SquadRwEnd(SRW_BUST);}
			vel.xy=(0,0);SquadBustFace(squadgdspot.xy);
			if(level.time-squadgdwind<30)return true;
			string why=SquadGasDoorSkip(squadgdspot,null,true,true);
			if(why!=""){SquadBustEnd("keeps the can: "..why);return false;}
			squadgdwind=0;
			if(squadsgmode==3)squadsgquiet=level.time;
			let c=SquadGasDoorThrow(squadgdspot);
			if(!c){SquadBustEnd("arc blocked at the throw, keeps the can");return false;}
			squadgdcan=c;squadgdthrew=level.time;SquadSgThrown();
			SquadAILog.Mob(self,String.Format("search gas: thrown %.1f m into the room",level.Vec2Diff(squadsgat,squadgdspot.xy).length()/m));
			if(squadsgmode==3){
				let g=SquadSrGroupOf();if(g)g.smat=level.time;
				SquadAILog.Mob(self,"search gas: room blocked, moves on");SquadBustEnd("");SquadSgOver(3);return false;
			}
			squadbustph=22;squadbustt0=level.time;return true;
		}
		if(squadsgmode==3){SquadBustEnd("");SquadSgOver(3);return false;} //dropped at its feet: moves on too
		//22: to its waiting spot
		if(!squadgdgo){squadgdgo=true;SquadRwGo(SRW_BUST,squadsgwait,max(speedmult,1.));SquadGasDoorAmbush();}
		int r=SquadRwStep(SRW_BUST,squadsgwait,max(speedmult,1.));
		if(r==3)SquadRwAgain();
		if((r==1||r==3)&&t<TICRATE*10)return true;
		SquadRwEnd(SRW_BUST);vel.xy*=0.3;squadgdgo=false;squadgdclear=0;
		SquadAILog.Mob(self,String.Format("search gas: waits %.1f m from the way in",level.Vec2Diff(pos.xy,squadsgat).length()/m));
		squadbustph=15;squadbustt0=level.time;return true;
	}
	//waiting for a room gassed from outside, no door to shut: gas that reaches it = one other spot, the second time it goes on searching. True = this step is over
	bool SquadSgDrift(SquadRouteHandler h){
		if(squadsgmode!=1)return false;
		if(SquadGas.CloudAt(SquadGas.Eye(self))){squadsgin=true;return false;}
		if(!squadsgin)return false;
		squadsgin=false;
		let e=SquadSgDead();
		if(++squadsgmoves>1||!e||!SquadSgWaitSpot(h,e,squadgdspot.xy)){SquadBustEnd("the gas drifts over it, stops waiting");SquadSgOver(3);return true;}
		SquadAILog.Mob(self,"search gas: the gas drifted over it, waits somewhere else");
		squadbustph=22;squadbustt0=level.time;squadgdgo=false;squadbusthold=true;return true;
	}
}
