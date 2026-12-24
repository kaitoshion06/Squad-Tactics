//Climbs in the map of ways (monsterways.zs): places along ledges where HD's own wall climb (HDMobBase.CheckClimb) gets a monster up. Who climbs
//how high is HD's: the climber flag, and as high as its default maxdropoffheight unless climbpastdropoff. A climb is a one-way crossing like a
//link, numbered after the links and the teleporters. Marines never use these. Fixed ledges only, nothing that moves, main floors only.
class SquadClimbMark:Actor{default{+nointeraction +noblockmap +dontsplash radius 1;height 1;}} //stands in for the target straight past the wall while HD's climb looks where to go
extend class SquadRouteHandler{
	const CL_OUT=22; //low and high spot this far from the ledge line: a little more than the widest climber
	const CL_STEP=40; //places along a ledge this far apart
	static const double CLMAX[]={0,48,64,96,128,1e9}; //height groups
	transient array<int> clfrom,clto,clfit,cloutf,cloutn,clinf,clinn,clcf,clcn; //from/to patch; bodies it has room for (1 normal, 2 wide); lists: out of a patch, into a patch, per cell
	transient array<double> clx,cly,cldx,cldy,clh,clz,clg; //spot on the ledge line, way up it faces, height, top floor, opening above it
	transient int clit,clhave; //next line to look at + 1; height groups there are any climbs of
	transient array<HDMobBase> clmen;
	SquadClimbMark clmark; //saved, or every loaded game would leave one behind
	int ClBase(){return lkto.size()+tlfrom.size();}
	bool ClimbPrep(double end){
		if(!clit){
			clfrom.clear();clto.clear();clfit.clear();cloutn.clear();clinn.clear();clcn.clear();clx.clear();cly.clear();cldx.clear();cldy.clear();clh.clear();clz.clear();clg.clear();clhave=0;clmen.clear();
			cloutf.clear();clinf.clear();clcf.clear();clit=1;
		}
		while(cloutf.size()<px.size()){cloutf.push(-1);clinf.push(-1);if(!(cloutf.size()&127)&&WayOver(end,0.5))return false;}
		while(clcf.size()<gw*gh){clcf.push(-1);if(!(clcf.size()&127)&&WayOver(end,0.5))return false;}
		while(clit<=level.lines.size()){ClimbsOf(clit-1);clit++;if(WayOver(end,3))return false;}
		return true;
	}
	void ClimbsOf(int li){
		let ln=level.lines[li];
		if(!ln.backsector||lflag[li]&(LF_BLOCK|LF_ONEWAY|LF_PASS|LF_MOVE|LF_TRICK)||ln.flags&WAY_BMF||Moves(ln.frontsector)||Moves(ln.backsector))return;
		double len=ln.delta.length();if(len<16)return;
		vector2 u=ln.delta/len,nf=(u.y,-u.x);array<int> none;
		int ns=clamp(int(len/CL_STEP),1,128);
		for(int k=0;k<ns;k++){
			vector2 m=ln.v1.p+u*(len*(k+0.5)/ns);
			double zf=ln.frontsector.floorplane.ZatPoint(m),zb=ln.backsector.floorplane.ZatPoint(m);
			if(abs(zf-zb)<=24)continue;
			vector2 nh=zf>zb?nf:-nf;double zh=max(zf,zb),zl=min(zf,zb);
			vector2 hp=m+nh*CL_OUT,lp=m-nh*CL_OUT;
			int ph=Stand(hp,zh),pl=Stand(lp,zl);if(ph<0||pl<0||ph==pl)continue;
			double g=min(CeilAt(lp),CeilAt(hp))-zh;if(g<RT_H)continue;
			int fit=0;
			bxmon=true;
			for(int b=1;b<3;b++){double r=b==1?14.2:20;if(!BoxHit(lp,r,zl,none)&&!BoxHit(m+nh*(r+2),r,zh,none))fit|=b;}
			bxmon=false;
			if(!fit)continue;
			int c=clfrom.size(),ce=CellOf(m.x,m.y);if(ce<0)continue;
			clfrom.push(pl);clto.push(ph);clfit.push(fit);clx.push(m.x);cly.push(m.y);cldx.push(nh.x);cldy.push(nh.y);clh.push(zh-zl);clz.push(zh);clg.push(g);
			cloutn.push(cloutf[pl]);cloutf[pl]=c;clinn.push(clinf[ph]);clinf[ph]=c;clcn.push(clcf[ce]);clcf[ce]=c;
			for(int i=1;i<6;i++)if(zh-zl<=CLMAX[i]){clhave|=1<<i;break;}
		}
	}
	//its height group (0 = it doesn't climb), the lowest one that gives it the same climbs on this map: so few different maps of ways are made
	int ClimbGroup(HDMobBase m){
		if(!sqai_mobwayclimb||!m.bclimber||m.radius>21)return 0;
		double d=m.default.maxdropoffheight;int g=m.bclimbpastdropoff?5:d>=128?4:d>=96?3:d>=64?2:d>=48?1:0;
		while(g>0&&!(clhave&(1<<g)))g--;
		return g;
	}
	bool ClimbFits(int ver,int c){return clh[c]<=CLMAX[ClimbOf(ver)]&&clh[c]>(ver&1?RT_STEP:24)&&!(ver&8)&&clfit[c]&(ver&2?2:1)&&clg[c]>=WayHead(ver);}
	bool ClimbCross(int c){
		vector2 m=(clx[c],cly[c]),d=(cldx[c],cldy[c])*CL_OUT;
		xs=m-d;xe=m+d;xfl=0;dynline=-1;dynm.clear();xrise=0;xdrop=0;return true;
	}
	//floor p is settled by its crossing j: the climbs that end on it (WayFrom)
	void ClimbFrom(SquadWay w,int p,int j,double d,bool edge){
		for(int c=clinf[p];c>=0;c=clinn[c]){
			int k=ClBase()+c,q=clfrom[c];
			if(w.ls[k]==2||w.bp[q]!=-1&&!WayEdge(q)||!ClimbFits(w.ver,c))continue;
			ClimbCross(c);vector2 lo=xs,hi=xe;
			double nd=(lo.x-px[q],lo.y-py[q]).length()+(hi.x-px[p],hi.y-py[p]).length()+48+clh[c];if(w.mk.size()&&w.mk[q])nd*=WAY_ALT;nd+=d;
			if(w.ls[k]==1&&w.dl[k]<=nd)continue;
			if(edge&&(j>=0?!WayInside(w,p,k,j):!WaySpots(p,hi,w.at.xy)))continue;
			w.ls[k]=1;w.dl[k]=nd;HeapPush(w.hp,w.hf,k,nd);
		}
	}
	//another monster climbs there or is on its way to it (up: only one that is on the wall right now)
	bool ClimbTaken(vector2 v,HDMobBase who,bool up=false){
		bool r=false;
		for(int i=clmen.size()-1;i>=0;i--){
			let o=clmen[i];
			if(!o||o.health<1||!o.squadmw||!o.squadmw.climb){clmen.Delete(i);continue;}
			if(o!=who&&(!up||o.squadmw.clup)&&(o.squadmw.clat-v).length()<48)r=true;
		}
		return r;
	}
	//its way goes up by climb crossing j: its own place along that ledge, at random, that it can walk straight to. ahead = not there yet, false if there is none
	bool ClimbPick(SquadWay w,HDMobBase a,SquadMobWay m,int j,bool ahead){
		int c0=j-ClBase(),got=-1;ClimbCross(c0);
		vector2 m0=(clx[c0],cly[c0]),hi0=xe;int ce=CellOf(m0.x,m0.y);
		for(int pass=0;pass<2&&got<0;pass++){ //second: a place somebody else uses, or where it failed before
			array<int> ca;
			for(int dy=-3;dy<4;dy++)for(int dx=-3;dx<4;dx++){
				int cx=ce%gw+dx,cy=ce/gw+dy;if(cx<0||cy<0||cx>=gw||cy>=gh)continue;
				for(int c=clcf[cy*gw+cx];c>=0;c=clcn[c]){
					vector2 v=(clx[c],cly[c]);
					if((v-m0).length()>400||abs(clz[c]-clz[c0])>24||abs(clz[c]-clh[c]-clz[c0]+clh[c0])>24||!ClimbFits(w.ver,c))continue;
					if(!pass&&((v-m.clbad).length()<32||ClimbTaken(v,a)))continue;
					ca.push(c);
				}
			}
			for(int n=0;n<10&&ca.size()&&got<0;n++){
				int i=random[sqway](0,ca.size()-1),c=ca[i];ca.Delete(i);
				ClimbCross(c);vector2 lo=xs,hi=xe;
				if(!WayStraight(a,lo))continue;
				if(c!=c0){ //the same floor on top: walks to the first place's top, or is known to be no farther from the end
					int q=clto[c];
					if(pflag[q]&PF_EDGE||w.bp[q]==-1||w.dp[q]>=w.dl[j]){int f=WalkAs(a,hi,hi0);if(f<0||f&(LK_CLIMB|LK_DROP|LK_DYN))continue;}
				}
				got=c;
			}
		}
		if(got<0){if(ahead)return false;got=c0;}
		m.climb=true;m.clup=false;m.clt=level.time;m.clat=(clx[got],cly[got]);m.cldir=(cldx[got],cldy[got]);m.cltop=clz[got];m.clhigh=clh[got];
		m.to=m.clat-m.cldir*CL_OUT;m.drop=false;m.open=false;
		if(clmen.Find(a)==clmen.size())clmen.push(a);
		return true;
	}
	SquadClimbMark ClimbMark(vector3 v){
		if(!clmark)clmark=SquadClimbMark(Actor.Spawn("SquadClimbMark",v));
		if(clmark)clmark.SetOrigin(v,false);
		return clmark;
	}
}
extend class SquadMobWay{
	bool climb,clup; //has a place to climb; is on the wall
	bool clyes; //its roll: climbs although there is another way
	vector2 clat,cldir,clbad;double cltop,clhigh; //the place on the ledge line, the way up; where it failed last; top floor, height
	int clt,cllast,clfail,clno,clneed; //since when; last step up; failed climbs in a row; no climbs till; there is no way without one, till
}
extend class HDMobBase{
	void SquadClimbEnd(bool failed=false){
		let m=squadmw;if(!m)return;
		m.climb=false;m.clup=false;m.have=false;
		if(!failed)return;
		m.clbad=m.clat;
		if(++m.clfail<2){SquadAILog.Every(self,"climbfail",3,"way round: a climb failed, tries another place");return;}
		m.clfail=0;m.clneed=0;m.clno=level.time+TICRATE*30;m.w=null;m.upd=0;
		SquadAILog.Every(self,"climbno",10,"way round: gave up climbing, takes the other way");
	}
	//its way goes up a step the map of ways takes for walkable but its own legs don't (a Babuin steps up about 19): HD's climb along the way, whichever side you are on
	bool SquadStepClimb(int flags){
		let m=squadmw;
		if(!m.on||!m.have||maxstepheight>=24||!sqai_mobways||threat||bfrightened||goal||!target||!target.player||target.health<1||squadpainp||flags&(CHF_FLEE|CHF_DONTMOVE|CHF_DONTCHANGEMOVEPOS)||distance3dsquared(target)<=meleerange*meleerange)return false;
		vector2 d=level.Vec2Diff(pos.xy,m.to);if(d.length()<1)return false;
		double an=angle;angle=VectorAngle(d.x,d.y);
		double up=GetZAt(radius*HDCONST_SQRTTWO+1)-pos.z;
		if(up>maxstepheight&&up<=24){
			let h=SquadRouteHandler.Get();let k=h?h.ClimbMark((pos.xy+d.unit()*1024,pos.z)):null;
			if(k){
				let tg=target;target=k;bool r=CheckClimb();target=tg;
				if(r){m.calls=0;SquadAILog.Every(self,"stepup",10,"way round: climbs a step too tall for it");return true;}
			}
		}
		angle=an;return false;
	}
	//HD's own climb (build.py OWN_CLIMB): not up to where it could neither get down again nor go on to you from the top
	int squadclt; //last tic of a climb that may go on
	bool SquadClimbOk(){
		bool air=pos.z>floorz&&!bonmobj;
		if(air&&level.time-squadclt<15){squadclt=level.time;return true;}
		if(!SquadClimbWay(air))return false;
		if(GetZAt(radius*HDCONST_SQRTTWO+1)>pos.z+maxstepheight)squadclt=level.time; //a wall it may climb, not just open floor
		return true;
	}
	//air: falling, it would catch hold of the wall
	bool SquadClimbWay(bool air){
		if(!sqai_mobways||!sqai_mobwayclimb||threat||bfrightened||!target||!target.player||target.health<1||target.bfrightening||bfriendly||bfloat||self is "HDOperator"||SquadLadder.IsMarine(self))return true;
		double z0=air?floorz:pos.z,up=GetZAt(radius*HDCONST_SQRTTWO+1)-z0;
		int ver=SquadRouteHandler.WayVer(self);
		if(up<=SquadRouteHandler.WayDropMax(ver)||!bclimbpastdropoff&&up>default.maxdropoffheight)return true; //it can jump back down, or HD says no anyway
		let h=SquadRouteHandler.Get();if(!h||!h.done)return true;
		double z=z0+up;
		if(abs(target.pos.z-z)<24&&Distance2D(target)<256)return true; //you are up there
		if(!SquadAI.Known(lasttargetpos))return false;
		int p=h.Near(pos.xy+(cos(angle),sin(angle))*(radius*HDCONST_SQRTTWO+SquadRouteHandler.CL_OUT));
		if(p<0)return false;
		let w=h.WayTo(target.PlayerNumber(),ver|h.ClimbGroup(self)<<12,lasttargetpos);
		if(!w)return false; //not worked out yet: a moment later
		if(p==w.goalp||w.bp[p]!=-1)return true;
		if(!w.state)w.need=level.time;
		else SquadAILog.Every(self,"climbdead",20,"way round: stays down, no way on from the top");
		return false;
	}
	//in place of CheckClimb in A_HDChase (build.py MOB_WAYS): at its planned place it goes up with HD's own climb, whichever side you are on
	bool SquadWayClimb(int flags){
		let m=squadmw;if(!m||!m.climb)return m&&SquadStepClimb(flags)||CheckClimb();
		if(!sqai_mobways||!sqai_mobwayclimb||threat||bfrightened||goal||!target||!target.player||target.health<1||squadpainp||flags&(CHF_FLEE|CHF_DONTMOVE|CHF_DONTCHANGEMOVEPOS)||distance3dsquared(target)<=meleerange*meleerange){SquadClimbEnd();return CheckClimb();}
		vector2 d=level.Vec2Diff(pos.xy,m.clat);double n=d dot m.cldir,s=abs(d.x*m.cldir.y-d.y*m.cldir.x);
		let h=SquadRouteHandler.Get();
		if(!h||n>radius*HDCONST_SQRTTWO+1||n<-radius||s>20||pos.z>=m.cltop-maxstepheight||!m.clup&&h.ClimbTaken(m.clat,self,true))return !m.clup&&CheckClimb();
		if(m.clup&&level.time-m.clt>TICRATE*3+m.clhigh){SquadClimbEnd(true);return false;} //pinned on the wall: HD climbs about 3 units a tic
		let k=h.ClimbMark((pos.xy+m.cldir*1024,pos.z));if(!k)return CheckClimb();
		double an=angle;angle=VectorAngle(m.cldir.x,m.cldir.y);
		let tg=target;target=k;bool r=CheckClimb();target=tg;
		if(!r){if(!m.clup)angle=an;return false;}
		if(!m.clup){m.clup=true;m.clt=level.time;SquadAILog.Every(self,"climb",3,String.Format("way round: climbs a ledge, %.1f m high",m.clhigh/HDCONST_ONEMETRE));}
		m.cllast=level.time;m.calls=0;return true;
	}
	//where it heads for its climb: to the place, against the wall, and once up away from the edge. (0,0) = over
	vector2 SquadClimbDir(){
		let m=squadmw;int t=level.time;
		vector2 d=level.Vec2Diff(pos.xy,m.clat);double n=d dot m.cldir,s=abs(d.x*m.cldir.y-d.y*m.cldir.x);
		bool ground=pos.z<=floorz;
		if(ground&&pos.z>=m.cltop-8&&n<0){
			if(n<-12){m.clfail=0;m.fails=0;SquadClimbEnd();return (0,0);}
		}else if(m.clup?t-m.clt>TICRATE*10||ground&&pos.z<m.cltop-8&&t-m.cllast>14:t-m.clt>TICRATE*20){SquadClimbEnd(true);return (0,0);}
		if(!m.clup&&n>0&&(n>48||s>12)){
			vector2 to=d-m.cldir*SquadRouteHandler.CL_OUT;
			if(to.length()>6)return SquadWayProp(m,to.unit())*1024;
		}
		bnodropoff=false;
		return (d+m.cldir*30).unit()*1024;
	}
}
