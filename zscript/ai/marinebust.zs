//door busters (sqai_bust): a marine heading for you out of sight (chase, flank or walk-round route, rush, HD's own chase), with you hurt (health at or under sqai_busthp) or right
//after one of its bullets hit you (you broke its line of sight within sqai_bustwindow s of the hit), that reaches a shut door
//on its route (never a key door, never a lift) plants one of HD's door busters on it instead of opening it. It walks back the
//way it came till it is sqai_bustsafe m off (out of view of the buster when the route allows), waits for teammates to clear,
//sets it off, then rushes through (sqai_bustnade in 10: a frag through the hole first). Teammates near the door hold back
//meanwhile, ones inside that range step away first. sqai_bustcarry in 10 marines carry one; an unused one drops sqai_bustdrop in 50 on death.
//It uses it sqai_bustroll in 10 times at a door it could bust (morale: SquadBustChance), rolled last so other refusals keep the roll; no = opens it, again in 10 s.
//Seeing you mid-way ends it (you within 4 m of the buster and it far enough: sets it off at once; the buster stays on the door), except a frag
//it already meant to throw: that one still flies, at you if it sees you.
extend class SquadRouteHandler{
	array<HDMobBase> bustby;array<int> bustsec; //marines busting a door now, the door's sector
	array<int> bustkeys; //per sector: 0 not checked, 1 a key door, 2 no key
	HDMobBase BustOn(int sec){
		for(int i=bustby.size()-1;i>=0;i--){
			if(!bustby[i]||bustby[i].health<1||!bustby[i].squadbustph){bustby.delete(i);bustsec.delete(i);continue;}
			if(bustsec[i]==sec)return bustby[i];
		}
		return null;
	}
	static bool BustLocked(Line l){int s=l.special;return l.locknumber>0||s==13&&l.args[3]||s==202&&l.args[4]||(s==83||s==85)&&l.args[4];} //Door_LockedRaise, Generic_Door, ACS_LockedExecute(Door)
	static bool BustAcs(int s){return s>=80&&s<=85||s==226;} //arg 0 is a script number, not a tag
	//a key door: a locked line on it, or a locked line elsewhere aimed at it by tag
	bool BustKey(int sec){
		if(bustkeys.size()!=level.sectors.size()){bustkeys.clear();for(int i=0;i<level.sectors.size();i++)bustkeys.push(0);}
		if(bustkeys[sec])return bustkeys[sec]==1;
		Sector ds=level.sectors[sec];bool key=false;
		for(int i=0;i<ds.lines.size()&&!key;i++)if(BustLocked(ds.lines[i]))key=true;
		for(int i=0;i<level.lines.size()&&!key;i++){
			let l=level.lines[i];
			if(!BustLocked(l)||BustAcs(l.special)||!l.args[0])continue;
			let it=level.CreateSectorTagIterator(l.args[0]);int s;
			while((s=it.Next())>=0)if(s==sec){key=true;break;}
		}
		bustkeys[sec]=key?1:2;
		return key;
	}
}
extend class HDMobBase{
	int squaddbs;bool squaddbset; //door busters carried (rolled the first time it matters)
	int squadbusthit,squadbustseen; //level.time one of its bullets last hit its player target / it last saw that target (only tracked for a minute after a hit)
	int squadbustph,squadbustt0,squadbustno,squadbustli,squadbustsec,squadbusttic;bool squadbusthold; //phase (0 none, 1 planting, 2 backing off, 3 waiting to set it off, 4 just went off, 5 frag wind-up, 6 frag thrown); phase start; no new try till; door line, its sector
	vector2 squadbustdoor,squadbustback,squadbustside;vector3 squadbustnadeat;DoorBusterPlanted squadbustdb; //door spot, where to back off to, unit vector from the door to its own side, frag spot
	vector2 squadbustaway,squadbustback2;int squadbustlook,squadbustblock,squadbustawayre;bool squadbustyield;
	bool squadbustnouse,squadbustcuw; //door use switched off (HD's chase opens a door it is blocked by even when told not to move), its own setting //teammate stepping away from someone else's buster: its spot, next look
	virtual bool SquadBustZed(){return false;} //raised as a zombie (SquadQuickReact)
	virtual void SquadBustRush(){} //rush through the hole (SquadQuickReact)
	virtual bool SquadBustRushTo(vector3 spot,double r){return false;} //rushing through a busted door toward spot (within r + 4 m of where it heads): frags/grenades keep off it (SquadQuickReact)
	virtual bool SquadBustJoin(vector3 ltp,double lth){return false;} //a teammate's buster went off nearby: true = rushes through with it (SquadQuickReact)
	bool squadbustfpnear; //its frag spot reaches only a spot by you, not you
	vector2 squadbustfp; //where it steps to for a frag at you (SquadBustFragPos)
	bool squadbustyou,squadbustnear;int squadbustgone,squadbustrushtil; //its frag spot is you; when its frag went off (phase 6); its rush through the hole lasts till (no flank meanwhile)
	virtual int SquadBustNadeOk(vector3 spot){return 1;} //0 = a frag it can lob there: winds up (SquadNades); 1 none, 2 a teammate near the spot, 3 no clear arc
	virtual bool SquadBustThrow(vector3 spot){return false;}
	virtual void SquadBustHideFrag(){} //frag wind-up dropped: out of its hand (SquadNades)
	virtual bool SquadBustArcAt(vector3 spot){return false;} //a frag through the hole could reach spot from here, straight or banked (SquadNades; no wind-up) //false = no clear arc after all, frag kept
	void SquadBustHitNote(bool boom){if(!boom)squadbusthit=level.time;} //SquadHitPlayer: bullets only
	//chance (in 10) it uses its buster at a door it could bust: morale full (10) sqai_mrbustmax, high sqai_mrbust0, else sqai_bustroll
	double SquadBustChance(){
		if(sqai_mrfx&&SquadMoraleHandler.Of(bfriendly?1:0)>=10)return sqai_mrbustmax;
		return SquadMoodV(sqai_bustroll,"sqai_mrbust");
	}
	bool SquadBustHas(){
		if(!squaddbset){squaddbset=true;squaddbs=SquadAI.Roll(sqai_bustcarry)?1:0;}
		return squaddbs>0;
	}
	void SquadBustDrop(){if(SquadBustHas()&&frandom(0,50)<sqai_bustdrop)DropNewItem("DoorBuster");} //death: an unused one falls out sqai_bustdrop in 50
	static bool SquadBustPl(actor t){return t&&(t.player||t is "BotBot");}
	static vector2 SquadBustNearest(Line l,vector2 p,double edge=0){ //edge: keep that share of the line off each end
		vector2 d=l.delta;double ll=d dot d;
		double t=ll>0?clamp(((p-l.v1.p) dot d)/ll,edge,1.-edge):0.5;
		return l.v1.p+d*t;
	}
	//a clear view between a spot on the floor and the door spot (props stop it, monsters don't)
	bool SquadBustView(vector2 from,double fz){
		vector3 a=(from,fz+40),b=(squadbustdoor+squadbustside*8,0);
		b.z=level.PointInSector(b.xy).floorplane.ZAtPoint(b.xy)+24;
		vector3 dd=level.Vec3Diff(a,b);double l=dd.length();if(l<1)return true;
		let tr=new("SquadArcTracer");
		return !tr.Trace(a,level.PointInSector(a.xy),dd/l,l,0)||tr.results.HitType==TRACE_HitNone;
	}
	//HD's chase walked it into a line it would open (mob_ai.zs patch): true = busts it instead, the line stays shut. Only heading for its
	//target's last spot out of sight (a rush, fighting from cover, HD's own chase), never running away
	bool SquadBustBump(Line ln,vector2 vecto,int flags){
		if(!ln||!ln.special||!(ln.activation&SPAC_Use))return false;
		if(SquadBustMateDoor(ln))return true; //a teammate's buster going on this door: never opened under it
		if(flags&CHF_FLEE||bfrightened||squadbustph||level.time<squadbustno||!sqai_bust||!SquadTeammate()||!SquadBustPl(target))return false;
		if((vecto dot level.Vec2Diff(pos.xy,lasttargetpos.xy))<=0||checksight(target))return false;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return false;
		Sector ds=h.Moves(ln.frontsector)||!ln.backsector?ln.frontsector:ln.backsector;
		if(!h.Moves(ds)||h.LineOpen(ln.Index(),pos.xy))return false;
		return SquadBustAt(null,ln.Index(),ds.Index());
	}
	//a teammate planting or about to set off a buster on this door (either side's sector)
	bool SquadBustMateDoor(Line ln){
		let h=SquadRouteHandler.Get();if(!h||!h.bustby.size())return false;
		for(int k=0;k<2;k++){
			Sector s=k?ln.backsector:ln.frontsector;if(!s)continue;
			let bb=h.BustOn(s.Index());if(bb&&bb!=self&&bb.squadbustph>=1&&bb.squadbustph<=3)return true;
		}
		return false;
	}
	//a teammate within the frag's flight line (to spot) or near where it lands: the arc check ignores actors, a frag hitting one drops at its feet
	bool SquadBustMateInPath(vector3 spot){
		if(SquadBlastTeam(spot,sqai_teamfrag*HDCONST_ONEMETRE))return true;
		vector2 a=pos.xy,d=level.Vec2Diff(a,spot.xy);double l=d.length();if(l<1)return false;vector2 u=d/l;
		let it=BlockThingsIterator.Create(self,l+64);
		while(it.Next()){
			let o=it.thing;
			if(o==self||o==target||o.health<1||!(o.bismonster&&o.bshootable&&o.bfriendly==bfriendly||bfriendly&&o.player))continue;
			vector2 v=level.Vec2Diff(a,o.pos.xy);double t=v dot u;if(t<0||t>l)continue;
			if((v-u*t).length()<o.radius+24)return true;
		}
		return false;
	}
	//the walker reached shut door line li (moves sector sec) on a route toward its target (chase, flank, walking round down after it), first in line;
	//w null = HD's chase walked into it (SquadBustBump): true = it busts it (the walker holds)
	bool SquadBustAt(SquadRouteWalker w,int li,int sec){
		if(w&&!(squadrwby==SRW_CHASE||squadrwby==SRW_FLANK||squadrwby==SRW_LEDGE&&squadwkfor==3))return false;
		if(squadbustph||level.time<squadbustno||!sqai_bust||hd_nodoorbuster==1||health<1||SquadBustZed()||!SquadBustPl(target)||target.health<1)return false;
		squadbustno=level.time+TICRATE;
		bool hurt=target.health<=sqai_busthp;
		bool hit=squadbusthit&&level.time-squadbusthit<TICRATE*60&&squadbustseen>=squadbusthit&&squadbustseen-squadbusthit<=sqai_bustwindow*TICRATE;
		if(!hurt&&!hit||!SquadBustHas())return false;
		let h=SquadRouteHandler.Get();
		if(!h||w&&!w.rt||h.IsLift(level.sectors[sec])||h.BustOn(sec)||h.BustKey(sec)){squadbustno=level.time+TICRATE*5;return false;}
		Line ln=level.lines[li];double m=HDCONST_ONEMETRE;
		squadbustdoor=SquadBustNearest(ln,pos.xy);
		vector2 nrm=(ln.delta.y,-ln.delta.x).unit(); //front side
		squadbustside=level.PointOnLineSide(pos.xy,ln)==0?nrm:-nrm;
		if(SquadBustMateThrough(m)){squadbustno=level.time+TICRATE*5;SquadAILog.Mob(self,String.Format("door buster: teammate already through line %d, opens it",li));return false;} //nobody to reach: the blast would only hit the teammate
		//where to back off to, sqai_bustsafe m+ from the door (4 m at least): a spot on its side of the door within a straight walk out of view of
		//the door, else a route point behind it out of view, else the straight-walk spot, else the route point that far, else the farthest seen.
		//squadbustback2: a straight-walk spot kept for when the walk back would lead through the door itself
		double safe=sqai_bustsafe*m,fd=0;vector2 far=pos.xy,sfar=pos.xy,rfar=pos.xy,pick=pos.xy;bool sgot=false,rgot=false,hid=false;
		double a0=VectorAngle(squadbustside.x,squadbustside.y);
		for(int j=0;j<3&&!hid;j++)for(int k=0;k<9;k++){
			vector2 c=squadbustdoor+AngleToVector(a0+(k&1?1:-1)*((k+1)/2)*22.5,safe*(j==2?0.55:j?0.75:1.));
			int sw=h.Walk(-1,-1,pos.xy,c,radius,true);
			if(sw<0||sw&SquadRouteHandler.LK_DYN)continue;
			if(!SquadBustView(c,level.PointInSector(c).floorplane.ZAtPoint(c))){pick=c;hid=true;break;}
			if(!sgot&&!j){sfar=c;sgot=true;}
			double d=(c-squadbustdoor).length();if(d>fd){fd=d;far=c;}
		}
		squadbustback2=sgot?sfar:fd>=4*m?far:(0,0);
		for(int k=w?min(w.wi,w.rt.wx.size())-1:-2;k>=-1&&!hid;k--){
			vector2 q=k>=0?(w.rt.wx[k],w.rt.wy[k]):w.rt.from;
			double d=(q-squadbustdoor).length();
			if(d>fd){fd=d;far=q;}
			if(d<safe)continue;
			if(!rgot){rfar=q;rgot=true;}
			if(!SquadBustView(q,level.PointInSector(q).floorplane.ZAtPoint(q))){pick=q;hid=true;break;}
			if(d>safe*2.5)break;
		}
		if(!hid&&!sgot&&!rgot&&fd<4*m){squadbustno=level.time+TICRATE*10;SquadAILog.Mob(self,String.Format("door buster: no room to back off (%.1f m)",fd/m));return false;}
		double ch=SquadBustChance();
		if(!SquadAI.Roll(ch)){squadbustno=level.time+TICRATE*10;SquadAILog.Mob(self,String.Format("door buster: rolled no (%.1f in 10) at line %d, opens it",ch,li));return false;} //tries again 10 s later
		squadbustback=hid?pick:sgot?sfar:rgot?rfar:far;bool gotfirst=hid||sgot||rgot;
		squadbustph=1;squadbustt0=level.time;squadbustli=li;squadbustsec=sec;squadbustdb=null;
		h.bustby.push(self);h.bustsec.push(sec);
		SquadAILog.Mob(self,String.Format("door buster: plants it on line %d (%s), backs off %.1f m%s",li,hurt?"you hurt":"hit you",(squadbustback-squadbustdoor).length()/m,hid?" out of view":gotfirst?"":" (all it has)"));
		return true;
	}
	void SquadBustEnd(string why){
		if(why!="")SquadAILog.Mob(self,String.Format("door buster: %s",why));
		squadbustph=0;SquadRwEnd(SRW_BUST);squadchnext=level.time;
	}
	bool SquadBustFace(vector2 at,double turn=20){angle+=clamp(deltaangle(angle,VectorAngle(at.x-pos.x,at.y-pos.y)),-turn,turn);return abs(deltaangle(angle,VectorAngle(at.x-pos.x,at.y-pos.y)))<5;}
	bool SquadBustPlant(){
		Line ln=level.lines[squadbustli];
		double oz=min(height*0.6,ceilingz-pos.z-8);
		flinetracedata dlt;Sector ds=level.sectors[squadbustsec];bool ok=false;
		for(int k=0;k<4&&!ok;k++){ //a door edge right at a corner: the trace can graze past it
			vector2 at=k?ln.v1.p+ln.delta*(k==1?0.5:k==2?0.25:0.75):SquadBustNearest(ln,pos.xy,0.2);
			double a=VectorAngle(at.x-pos.x,at.y-pos.y);
			LineTrace(a,radius+80,0,TRF_THRUACTORS,offsetz:oz,data:dlt);
			ok=dlt.hitline&&dlt.hitline.backsector&&!HDF.linetracehitsky(dlt)&&(dlt.hitline.frontsector==ds||dlt.hitline.backsector==ds); //a door face (two-sided), never the one-sided track wall beside it
			if(ok){angle=a;squadbustdoor=at;}
		}
		if(!ok)return false;
		vector3 spot=dlt.hitlocation-dlt.hitdir*3;
		let ddd=DoorBusterPlanted(spawn("DoorBusterPlanted",spot,ALLOW_REPLACE));
		if(!ddd)return false;
		//as HD's own plant (DoorBuster.A_PlantDB)
		ddd.botid=1;ddd.ChangeTid(HDDB_TID);ddd.A_StartSound("doorbuster/stick",CHAN_BODY);
		ddd.stuckline=dlt.hitline;ddd.master=self;ddd.detonating=false;ddd.squadmarine=true;
		let delta=dlt.hitline.delta;if(dlt.lineside==line.back)delta=-delta;
		ddd.angle=VectorAngle(-delta.y,delta.x);
		if(!dlt.hitline.backsector){ddd.stuckheight=ddd.pos.z;ddd.stucktier=0;}
		else{
			sector os=hdmath.oppositesector(dlt.hitline,dlt.hitsector);
			ddd.stuckpoint=spot.xy;ddd.stuckbacksector=os;
			double cz=os.ceilingplane.zatpoint(spot.xy),fz=os.floorplane.zatpoint(spot.xy),dz=ddd.pos.z;
			if(dz-ddd.height>cz){ddd.stuckheight=dz-ddd.height-cz;ddd.stucktier=1;}
			else if(dz<fz){ddd.stuckheight=dz-fz;ddd.stucktier=-1;}
			else{ddd.stuckheight=dz;ddd.stucktier=0;}
		}
		squadbustdb=ddd;squaddbs--;
		return true;
	}
	//a teammate within sqai_bustsafe m of the door on its far side (squadbustdoor/squadbustside set): already through to you
	bool SquadBustMateThrough(double m){
		double r=sqai_bustsafe*m;
		let it=BlockThingsIterator.CreateFromPos(squadbustdoor.x,squadbustdoor.y,pos.z,0,r,false);
		while(it.Next()){
			let a=HDMobBase(it.thing);
			if(!a||a==self||a.health<1||a.bfriendly!=bfriendly||!a.SquadTeammate())continue;
			vector2 d=level.Vec2Diff(squadbustdoor,a.pos.xy);
			if(d.length()<r+a.radius&&(d dot squadbustside)<0)return true;
		}
		return false;
	}
	bool SquadBustMates(double r){ //a teammate within r of the buster, in view of the door
		vector3 s=squadbustdb.pos;
		let it=BlockThingsIterator.CreateFromPos(s.x,s.y,s.z,0,r,false);
		while(it.Next()){let a=HDMobBase(it.thing);if(a&&a!=self&&a.health>0&&a.bfriendly==bfriendly&&a.SquadTeammate()&&level.Vec3Diff(s,a.pos).length()<r+a.radius&&SquadBustView(a.pos.xy,a.pos.z))return true;} //out of the door's view counts as clear (as its own back-off spot)
		return false;
	}
	//frag spot through the hole: where you really are (it cheats: the blast just went off, it lobs at you), else 5 then 3 m past the door; true = winding up (squadbustnadeat).
	//first: rolled now (squadbustnadeat = (0,0,0) if it has no frag at all, else a spot to keep trying)
	//youonly: only at you (squadbustnadeat = you if it has a frag and wants a closer try, else (0,0,0))
	bool SquadBustNadeSpot(bool first,bool youonly=false,bool near=true){ //near: a spot by you will do
		double m=HDCONST_ONEMETRE;
		vector3 spot=target.pos;int why=SquadBustNadeOk(spot),whyn=3;
		if(why==3&&near){ //no arc at you: a spot by you it can reach (you round a corner past the door)
			array<double> nx;array<double> ny;array<double> nz;SquadBustByYou(nx,ny,nz);
			if(!nx.size())whyn=4;
			for(int i=0;i<nx.size()&&whyn;i++){vector3 p=(nx[i],ny[i],nz[i]);whyn=SquadBustNadeOk(p);if(!whyn)spot=p;}
		}
		squadbustyou=!why||!whyn;squadbustnear=why&&!whyn;
		if(squadbustyou){squadbustnadeat=spot;return true;}
		if(youonly){squadbustnadeat=why==1?(0,0,0):spot;return false;}
		int why2=3;
		for(int k=5;k>=3&&why2;k-=2){
			vector2 fx=squadbustdoor-squadbustside*k*m;spot=(fx,level.PointInSector(fx).floorplane.ZAtPoint(fx));
			if(k==5&&level.PointInSector(fx)!=level.PointInSector(squadbustdoor-squadbustside*m))continue; //5 m only in the same room
			why2=SquadBustNadeOk(spot);
		}
		if(!why2){squadbustnadeat=spot;return true;}
		if(first){
			Sector ds=level.sectors[squadbustsec];vector2 c=ds.centerspot;
			SquadAILog.Mob(self,String.Format("door buster: no frag from %.1f m (your spot: %d, by you: %d, past the door: %d; hole %.0f high)",level.Vec2Diff(pos.xy,squadbustdoor).length()/m,why,whyn,why2,ds.ceilingplane.ZAtPoint(c)-ds.floorplane.ZAtPoint(c)));
			squadbustnadeat=why==1&&why2==1?(0,0,0):spot;
		}
		return false;
	}
	//spots 1.5 and 3 m from you a frag through the hole still gets you from (you round a corner past the door): open line on to you and from just
	//past the door, the 4 nearest that point first (easiest arc). Its frag aims there when no arc reaches you
	void SquadBustByYou(array<double> nx,array<double> ny,array<double> nz){
		double m=HDCONST_ONEMETRE;vector3 you=target.pos,yc=you+(0,0,target.height*0.5);
		vector2 hole=squadbustdoor-squadbustside*m;vector3 h3=(hole,level.PointInSector(hole).floorplane.ZAtPoint(hole)+32);
		let tr=new("SquadArcTracer");array<double> nd;
		for(int r=1;r<=2;r++)for(int k=0;k<8;k++){
			vector2 p=you.xy+AngleToVector(k*45,r*1.5*m);
			sector ps=level.PointInSector(p);double pz=ps.floorplane.ZAtPoint(p);
			if(!level.IsPointInLevel((p,pz+1))||abs(pz-you.z)>24||ps.ceilingplane.ZAtPoint(p)-pz<24)continue;
			vector3 a=(p,pz+8);
			if(SquadBustShut(tr,a,yc)||SquadBustShut(tr,a,h3))continue;
			double d=level.Vec2Diff(hole,p).length();int at=0;while(at<nd.size()&&nd[at]<=d)at++;
			nd.insert(at,d);nx.insert(at,p.x);ny.insert(at,p.y);nz.insert(at,pz);
		}
		while(nx.size()>4){nx.pop();ny.pop();nz.pop();}
	}
	bool SquadBustShut(SquadArcTracer tr,vector3 a,vector3 b){vector3 d=level.Vec3Diff(a,b);double l=d.length();return l>1&&tr.Trace(a,level.PointInSector(a.xy),d/l,l,0)&&tr.results.HitType!=TRACE_HitNone;}
	//a spot in front of the blown door it could throw a frag at you from (it cheats: knows where you are): 1.5, 2.25, 3 and 4.5 m out, the door's middle,
	//a sixth and a third of its width to each side (a frag through the hole round a corner needs the right angle), nearest to it first; none = 4.5 m out in the middle
	vector2 SquadBustFragPos(){
		double m=HDCONST_ONEMETRE;
		vector2 dl=level.lines[squadbustli].delta,across=dl.unit();double hw=dl.length()/6;
		vector3 back=pos;
		vector2 best=squadbustdoor+squadbustside*4.5*m;bool got=false;
		array<double> nx;array<double> ny;array<double> nz;SquadBustByYou(nx,ny,nz);
		squadbustfpnear=false;
		for(int pass=0;pass<2&&!got;pass++){ //every spot for a throw at you first, then for one by you (no spot reaches you)
		if(pass&&!nx.size())break;
		array<double> cx;array<double> cy;array<double> cd;
		for(int i=0;i<20;i++){
			int ro=i/5;double fo=ro==0?1.5:ro==1?2.25:ro==2?3.:4.5;
			vector2 p=squadbustdoor+squadbustside*fo*m+across*hw*((i%5)-2);
			cx.push(p.x);cy.push(p.y);cd.push(level.Vec2Diff(back.xy,p).length());
		}
		squadbustfpnear=pass;
		while(cd.size()&&!got){ //nearest first; the throw must also work 10 units off each way (it never stops exactly on the spot)
			int b=0;for(int i=1;i<cd.size();i++)if(cd[i]<cd[b])b=i;
			vector2 p=(cx[b],cy[b]);cx.delete(b);cy.delete(b);cd.delete(b);
			bool ok=true;int tgt=-1;
			for(int k=0;k<5&&ok;k++){
				vector2 q=p+(k==1?across:k==2?-across:k==3?squadbustside:k==4?-squadbustside:(0,0))*10;
				sector qs=level.PointInSector(q);double qz=qs.floorplane.ZAtPoint(q);
				if(!level.IsPointInLevel((q,qz))||abs(qz-floorz)>24||qs.ceilingplane.ZAtPoint(q)-qz<height){ok=false;break;}
				SetXYZ((q,qz));
				ok=CheckPosition(q);
				if(ok&&!k){ok=false;for(int j=pass?0:-1;j<(pass?nx.size():0)&&!ok;j++)if(SquadBustArcAt(j<0?target.pos:(nx[j],ny[j],nz[j]))){ok=true;tgt=j;}} //the middle picks the spot, the 4 off it must reach it too
				else if(ok)ok=SquadBustArcAt(tgt<0?target.pos:(nx[tgt],ny[tgt],nz[tgt]));
				SetXYZ(back);
			}
			if(ok){best=p;got=true;}
		}
		}
		SquadAILog.Mob(self,String.Format("door buster: %s",!got?"no spot with a frag throw at you, steps up anyway":squadbustfpnear?"steps to a spot with a frag throw by you (none reaches you)":"steps to a spot with a frag throw at you"));
		return best;
	}
	void SquadBustBoom(){
		squadbustdb.bincombat=true;squadbustdb.setstatelabel("death"); //as HD's detonator (SetDB)
		squadbustph=4;squadbustt0=level.time;
		SquadAILog.Mob(self,String.Format("door buster: sets it off %.1f m away",Distance2D(squadbustdb)/HDCONST_ONEMETRE));
	}
	//every chase tic (quickreact.zs early in A_HDChase, SquadRouteChase for the others): true = it stands (or its bust walk moves it), the caller runs its chase with CHF_DONTMOVE
	void SquadBustUse(bool off){
		if(off&&!squadbustnouse){squadbustcuw=bcanusewalls;bcanusewalls=false;squadbustnouse=true;}
		else if(!off&&squadbustnouse){bcanusewalls=squadbustcuw;squadbustnouse=false;}
	}
	bool SquadBustStep(double speedmult){
		if(squadbusttic==level.time)return squadbusthold;
		squadbusttic=level.time;
		squadbusthold=SquadBustStep2(speedmult);
		SquadBustUse(squadbusthold&&(squadbustph>=1&&squadbustph<=3||!squadbustph)); //planting, backing off, waiting / keeping clear of a teammate's buster
		return squadbusthold;
	}
	bool SquadBustStep2(double speedmult){
		squadbusthold=false;
		bool seen=false;
		if(squadbusthit&&target&&level.time-squadbusthit<TICRATE*60){seen=checksight(target);if(seen)squadbustseen=level.time;}
		if(!squadbustph){squadbusthold=SquadBustGiveWay();return squadbusthold;}
		double m=HDCONST_ONEMETRE;
		if(health<1||!SquadBustPl(target)||target.health<1||SquadBustZed()){SquadBustEnd("target gone");return false;}
		if(squadbustph>=2&&squadbustph<=3&&(!squadbustdb||!squadbustdb.stuckline)){SquadBustEnd("buster knocked off the door");return false;}
		if(!squadbusthit||level.time-squadbusthit>=TICRATE*60)seen=checksight(target);
		if(seen&&squadbustph!=5&&squadbustph!=7&&!(squadbustph==6&&SquadBustOwnFrag()>=0)){ //a frag it meant to throw goes on (at you, if it sees you); one in the air or rolling: it waits it out where it is
			if(squadbustph>=2&&squadbustph<=3&&target.Distance3D(squadbustdb)<4*m&&Distance3D(squadbustdb)>=sqai_bustsafe*m*0.6){SquadBustBoom();squadbusthold=true;return true;} //you right at it: now
			SquadBustEnd(String.Format("sees its target (phase %d)",squadbustph));return false;
		}
		let h=SquadRouteHandler.Get();
		int t=level.time-squadbustt0;
		squadbusthold=true;
		let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see"); //HD's unseen-target search wanders off (and opens the door)
		if(squadbustph==1){ //face the door, plant it
			if(SquadRwOf(SRW_CHASE))SquadChStop(0,"door buster"); //a flank or walk-round route: its owner picks it up again from here afterwards
			vel.xy*=0.5;
			SquadBustFace(squadbustdoor);
			if(t<18)return true;
			if(h&&h.LineOpen(squadbustli,squadbustdoor+squadbustside*(radius+16))){squadbustno=level.time+TICRATE*5;SquadBustEnd("door opened before it planted");return false;}
			if(!SquadBustPlant()){squadbustno=level.time+TICRATE*10;SquadBustEnd("couldn't plant it");return false;}
			SquadRwGo(SRW_BUST,squadbustback,max(speedmult,1.));
			squadbustph=2;squadbustt0=level.time;return true;
		}
		if(squadbustph==2){ //back off
			double d=Distance2D(squadbustdb);
			int r=SquadRwStep(SRW_BUST,squadbustback,max(speedmult,1.));
			if(r==3)SquadRwAgain();
			if(squadbustblock>=squadbustt0&&squadbustback2!=(0,0)&&squadbustback!=squadbustback2){ //the walk back led through the door itself: the straight-walk spot instead
				squadbustback=squadbustback2;SquadRwGo(SRW_BUST,squadbustback,max(speedmult,1.));
				SquadAILog.Mob(self,"door buster: walk back led through the door, backs off straight instead");return true;
			}
			bool there=r==2||r<=0||t>TICRATE*12||d>=sqai_bustsafe*m&&!(t%8)&&!SquadBustView(pos.xy,pos.z);
			if(!there)return true;
			SquadRwEnd(SRW_BUST);vel.xy*=0.3;
			if(d<4*m){SquadBustEnd(String.Format("couldn't back off (%.1f m), leaves it",d/m));return false;}
			squadbustph=3;squadbustt0=level.time;return true;
		}
		if(squadbustph==3){ //teammates clear: set it off
			SquadBustFace(squadbustdoor,10);
			if(t<15)return true;
			if(!SquadBustMates(sqai_bustsafe*m)){SquadBustBoom();return true;}
			if(t>TICRATE*12){SquadBustEnd("teammates stayed near it, leaves it");return false;}
			return true;
		}
		if(squadbustph==4){ //the blast: through, frag first or not
			if(t<20)return true;
			vector2 near=squadbustdoor+squadbustside*(radius+16);
			if(!h||!h.LineOpen(squadbustli,near)){SquadBustEnd("door held, opens it as usual");return false;}
			squadbustnadeat=(0,0,0);
			if(SquadAI.Roll(sqai_bustnade)&&SquadBustNadeSpot(true,true,false)){squadbustph=5;squadbustt0=level.time;return true;}
			if(squadbustnadeat!=(0,0,0)){ //wants a frag but no throw at you from here: to a spot in front of the door that has one (else 4.5 m in front) for up to 3 s, then past the door will do
				squadbustfp=SquadBustFragPos();
				SquadRwGo(SRW_BUST,squadbustfp,max(speedmult,1.));
				squadbustph=7;squadbustt0=level.time;return true;
			}
			SquadAILog.Mob(self,"door buster: door gone, rushes");
			SquadBustEnd("");SquadBustRush();return false;
		}
		if(squadbustph==5){ //frag wind-up
			SquadBustFace(squadbustnadeat.xy);vel.xy=(0,0); //stands still: the arc it checked holds
			if(t<18)return true;
			if(SquadBustMateInPath(squadbustyou&&!squadbustnear?target.pos:squadbustnadeat)){ //waits up to 3 s for the teammate to move
				if(t==18)SquadAILog.Mob(self,"door buster: teammate in the frag's way, waits");
				if(t<TICRATE*3)return true;
				SquadBustHideFrag();SquadBustEnd("teammate stayed in the frag's way, keeps the frag and rushes");SquadBustRush();return false;
			}
			bool thr=squadbustyou&&!squadbustnear&&SquadBustThrow(target.pos); //at you: where you are by now
			if(!thr&&!SquadBustThrow(squadbustnadeat)){SquadBustEnd("arc blocked at the throw, keeps the frag and rushes");SquadBustRush();return false;}
			SquadAILog.Mob(self,String.Format("door buster: frag %s",squadbustnear?"by you (no arc reaches you)":squadbustyou?"at you":"past the door")); //a bank throw logs its own line
			squadbustph=6;squadbustt0=level.time;squadbustgone=0;return true;
		}
		if(squadbustph==7){ //stepping closer for a clear frag throw
			int r=SquadRwStep(SRW_BUST,squadbustfp,max(speedmult,1.));
			if(!(t%4)&&SquadBustNadeSpot(false,true,squadbustfpnear)){SquadRwEnd(SRW_BUST);vel.xy=(0,0);squadbustph=5;squadbustt0=level.time;return true;}
			if(r!=1&&r!=3||t>TICRATE*3){
				SquadRwEnd(SRW_BUST);
				if(SquadBustNadeSpot(true)){vel.xy*=0.3;squadbustph=5;squadbustt0=level.time;return true;} //past the door then
				SquadAILog.Mob(self,"door buster: no clear frag throw, rushes");SquadBustEnd("");SquadBustRush();return false;
			}
			return true;
		}
		if(squadbustph==6){ //till its frag has gone off (at most 6 s), then rush; its frag close by (a bounce off the frame): HD's fear moves it off meanwhile
			double fd=SquadBustOwnFrag();
			if(fd<0&&!squadbustgone)squadbustgone=level.time;
			if(squadbustgone&&level.time-squadbustgone>=TICRATE&&t>=20||t>TICRATE*6){SquadBustEnd(fd<0?"rushes 1 s after its frag went off":"frag still live after 6 s, rushes");SquadBustRush();return false;} //1 s after the blast
			if(fd<8*m&&SquadBustOwnFrag(true)>=0){squadbusthold=false;return false;} //landed close (only a roller: right after the throw the frag is still by its hand)
			return true;
		}
		SquadBustEnd("");return false;
	}
	//distance to its own live frag (thrown or rolling), -1 = none left
	double SquadBustOwnFrag(bool landed=false){ //landed: rolling ones only
		double best=-1;
		for(int k=landed;k<2;k++){
			let it=ThinkerIterator.Create(k?"HDFragGrenadeRoller":"HDFragGrenade");Actor a;
			while(a=Actor(it.Next())){if(a.target!=self||a.bnointeraction)continue;double d=Distance3D(a);if(best<0||d<best)best=d;}
		}
		return best;
	}
	//someone else's buster: within sqai_bustsafe m of it = steps away, within 2 m more = waits
	bool SquadBustGiveWay(){
		let w=SquadRwOf(SRW_BUST);
		if(level.time<squadbustlook)return squadbustyield;
		squadbustyield=SquadBustYield2(w);return squadbustyield;
	}
	bool SquadBustYield2(SquadRouteWalker w){
		squadbustlook=level.time+4;
		let h=SquadRouteHandler.Get();
		if(!h||!h.bustby.size()||health<1){if(w)SquadRwEnd(SRW_BUST);return false;}
		double m=HDCONST_ONEMETRE,safe=sqai_bustsafe*m;HDMobBase by=null;
		for(int i=0;i<h.bustby.size();i++){
			let b=h.bustby[i];
			if(!b||b==self||b.health<1||b.squadbustph<1||b.squadbustph>7||b.bfriendly!=bfriendly)continue;
			if(level.Vec2Diff(pos.xy,b.squadbustdoor).length()<safe+2*m){by=b;break;}
		}
		if(!by||target&&checksight(target)){if(w)SquadRwEnd(SRW_BUST);return false;}
		squadbustlook=level.time+1;squadbustyield=true;squadbusthold=true; //the see state's chase call runs inside SetStateLabel: it must hold too (else it starts a reload HD's chase cancels next)
		let rs=FindState("roam");if(rs&&InStateSequence(curstate,rs))SetStateLabel("see");
		if(SquadRwOf(SRW_CHASE))SquadChStop(0,"teammate's door buster");
		vector2 dv=level.Vec2Diff(by.squadbustdoor,pos.xy);double d=dv.length();
		if(d>=safe+radius+8||!by.SquadBustView(pos.xy,pos.z)){if(w)SquadRwEnd(SRW_BUST);vel.xy*=0.5;return true;} //the planter counts a teammate within safe + its radius of the buster and in view of the door as near
		if(w){if(SquadRwStep(SRW_BUST,squadbustaway)==1)return true;SquadRwEnd(SRW_BUST);vel.xy*=0.5;return true;}
		double a0=d>1?VectorAngle(dv.x,dv.y):VectorAngle(by.squadbustside.x,by.squadbustside.y);
		for(int j=0;j<3;j++)for(int k=0;k<12;k++){ //a straight walk: far enough, else nearer but out of the door's view
			vector2 c=by.squadbustdoor+AngleToVector(a0+(k&1?1:-1)*((k+1)/2)*30,j?safe*(j==1?0.75:0.55):safe+1.5*m);
			int sw=h.Walk(-1,-1,pos.xy,c,radius,true);
			if(sw<0||sw&SquadRouteHandler.LK_DYN||j&&by.SquadBustView(c,level.PointInSector(c).floorplane.ZAtPoint(c)))continue;
			squadbustaway=c;SquadRwGo(SRW_BUST,c,1.5);
			return true;
		}
		if(level.time>=squadbustawayre&&(by.squadbustback-by.squadbustdoor).length()>=radius){ //none: a route to the planter's own back-off spot
			squadbustawayre=level.time+TICRATE*2; //a failed walk tries again in 2 s, not every tic
			squadbustaway=by.squadbustback;SquadRwGo(SRW_BUST,squadbustaway,1.5);
			return true;
		}
		vel.xy*=0.5;return true;
	}
}
//a marine's buster knocked off its door breaks apart instead of dropping a pickup
extend class DoorBusterPlanted{
	bool squadmarine;
	bool SquadBustBreak(){
		if(!squadmarine)return false;
		A_SpawnChunks("BigWallChunk",15);
		A_StartSound("weapons/bigcrack",CHAN_BODY,CHANF_OVERLAP);
		return true;
	}
}
