// Pain Lords (Baron) and Knaves, hostile ones only. "Pain" = either kind (HD's PainMonster).
// Shield breaks: both charge a player within sqai_painchargem m they can walk to, sqai_painchargen in 10 times; a Knave that doesn't may fall back out of sight (never with another Pain near).
// A charge shoves smaller monsters in the way aside (sqai_painshove): no damage, they play their pain animation while they slide.
// A Knave does the same while just walking (sqai_painwalk in 10, one roll for each it runs into).
// Knave: sends Imps and Babuins after a player it sees.
// Pain Lord: blasts the corner its target went behind, holds the room, sends Knaves, Imps and Babuins after a player it sees.
// A Pain dies: small demons near it may panic. One plan at a time per monster (squadpainp), HD's chase keeps running under it for its eyes, claws and shots.
extend class HDMobBase{
	SquadPainPlan squadpainp;
	int squadpncorner;vector3 squadpnaim; //Pain Lord's corner shot: 1 winding up, 2 fired; the spot it aims at
	int SquadPainChase(){return squadpainp?squadpainp.Chase():0;} //at the start of every chase call: 1 = no shots, 2 = no claws, 4 = the plan does the walking
	bool SquadCornerBall(){ //Baron's MissileSkull: true = the ball went to the corner, not to its target
		if(squadpncorner!=1)return false;
		squadpncorner=2;
		vector3 d=level.Vec3Diff(pos+(0,0,34),squadpnaim);
		angle=atan2(d.y,d.x);pitch=-atan2(d.z,d.xy.length());
		A_SpawnProjectile("BelphBall",34,0,0,CMF_AIMDIRECTION,pitch);
		return true;
	}
	//the small ones a Pain's death may scare: Imps, Babuins, Shotgunners, Zombiemen of its own side; never our marines, never anything bigger
	bool SquadPainSmall(){
		return health>0&&!bdormant&&!SquadLadder.IsMarine(self)&&(self is "FighterImp"||self is "Babuin"||self is "ZombieShotgunner"||self is "ZombieStormtrooper"||self is "UndeadHomeboy");
	}
	SquadPainShoved squadpnshoved; //being shoved aside by a Pain
	//small enough to be shoved, and standing on its feet
	bool SquadPainLight(){
		return bismonster&&bsolid&&health>0&&mass<=300&&!bboss&&!bfloat&&!bnogravity&&(pos.z<=floorz||bonmobj)&&inpainablesequence(self)
			&&!(self is "PainMonster"||self is "Necromancer"||self is "Putto"||self is "HDBarrel")&&!SquadGrip();
	}
	//a Knave on the walk: does it shove this one? The roll stands till the two have been apart for 3 s
	Actor squadpnwby;int squadpnwtil;bool squadpnwyes;
	bool SquadWalkShoves(HDMobBase a){
		if(!(self is "Knave")||bfriendly||sqai_painwalk<=0||!a||a==target||a.bdormant||a.bambush||!a.squadpnshoved&&!a.SquadPainLight())return false;
		if(a.squadpnwby!=self||level.time>=a.squadpnwtil){a.squadpnwby=self;a.squadpnwyes=SquadAI.Roll(sqai_painwalk);}
		a.squadpnwtil=level.time+TICRATE*3;
		return a.squadpnwyes;
	}
	//HD's chase looking n steps of its own radius ahead along way, blocked by b: true = walks on, b gets shoved once it is right in front
	bool SquadPainBump(Actor b,vector2 way,int n,int flags){
		let a=HDMobBase(b);
		if(!a||flags&CHF_DONTMOVE||!(self is "Knave")||way==(0,0)||!SquadWalkShoves(a))return false;
		if(a.squadpnshoved)return level.time-a.squadpnshoved.at<=12;
		return n>1||SquadPainShoved.Shove(self,a,way.unit(),clamp(vel.xy.length(),4,6));
	}
	//walking a plan's or a route's way along dir at v a tic: shoves whoever is right in front; true = keep going straight, false = nobody there or it has to walk round
	bool SquadBarge(vector2 dir,double v){
		bool charge=squadpainp&&squadpainp.kind==SquadPainPlan.PN_CHARGE;
		if(charge?!sqai_painshove:!(self is "Knave"))return false;
		bool go=false;v=max(v,4);
		let it=BlockThingsIterator.Create(self,128);
		while(it.Next()){
			let a=HDMobBase(it.thing);
			if(!a||a==self||!a.bsolid||a.health<1||a.pos.z>=pos.z+height||pos.z>=a.pos.z+a.height)continue;
			vector2 d=level.Vec2Diff(pos.xy,a.pos.xy);if((d dot dir)<=0)continue;
			double r=radius+a.radius;
			vector2 q=d-dir*v,w=q-dir*v; //where it stands after one and two steps
			if((abs(q.x)>=r||abs(q.y)>=r)&&(abs(w.x)>=r||abs(w.y)>=r))continue;
			if(!charge&&!SquadWalkShoves(a))return false;
			if(a.squadpnshoved){if(level.time-a.squadpnshoved.at>12)return false;} //stuck in front of it
			else if(!SquadPainShoved.Shove(self,a,dir,v))return false;
			go=true;
		}
		return go;
	}
}
//One small monster sliding out of a Pain's way
class SquadPainShoved:Thinker{
	const PUSHTICS=6;
	HDMobBase mo;vector2 push;int at,painframe;
	static bool Open(HDMobBase a,HDMobBase by,vector2 q){
		for(int k=1;k<4;k+=2)if(!a.CheckMove(a.pos.xy+q*k)&&a.blockingmobj!=by)return false;
		return true;
	}
	static bool Shove(HDMobBase by,HDMobBase a,vector2 dir,double v,int deep=0){
		if(!a||a.squadpnshoved||!a.SquadPainLight())return false;
		vector2 d=level.Vec2Diff(by.pos.xy,a.pos.xy);
		double lat=dir.x*d.y-dir.y*d.x,s=abs(lat)<2?randompick(-1,1):lat>0?1:-1;
		vector2 q;bool ok=false;
		for(int i=0;i<3&&!ok;i++){ //the side it already stands on, the other side, straight ahead
			q=i==2?dir:dir*0.6+Actor.RotateVector(dir,i?-90*s:90*s)*0.8;
			q*=v*1.7;ok=Open(a,by,q);
		}
		if(!ok){ //somebody small right behind it goes too
			if(deep>2||a.CheckMove(a.pos.xy+q))return false;
			if(!Shove(by,HDMobBase(a.blockingmobj),dir,v,deep+1))return false;
		}
		let p=new("SquadPainShoved");
		p.mo=a;p.push=q;p.at=level.time;p.painframe=-1;a.squadpnshoved=p;
		if(HDMobBase.forcepain(a)&&a)p.painframe=a.frame;
		if(!a)return true;
		a.vel.xy=q;
		a.A_StartSound("weapons/smack",CHAN_BODY,CHANF_OVERLAP,0.6);
		SquadAILog.Mob(a,String.Format("shoved aside by a %s %s",by.squadpainp&&by.squadpainp.kind==SquadPainPlan.PN_CHARGE?"charging":"walking",by is "Baron"?"Pain Lord":"Knave"));
		return true;
	}
	override void Tick(){
		if(!mo||mo.health<1){Destroy();return;}
		if(mo.isFrozen()||level.isFrozen()){at++;return;}
		int age=level.time-at;
		if(age<PUSHTICS)mo.vel.xy=push;else mo.vel.xy*=0.75;
		if(!mo.CheckMove(mo.pos.xy+mo.vel.xy)&&!mo.blockingmobj)mo.vel.xy=(0,0); //a wall or a ledge: never shoved off it
		if(age>25||age>PUSHTICS&&mo.vel.xy.length()<1){mo.squadpnshoved=null;Destroy();return;}
		//holds the last pain picture until the slide ends
		if(painframe<0||mo.frame!=painframe||mo.tics!=1||!mo.InStateSequence(mo.curstate,mo.FindState("pain")))return;
		let n=mo.curstate.nextstate;
		if(!n||n.frame!=painframe||!n.tics)mo.tics=2;
	}
}
class SquadPainPlan:Thinker{
	enum PainKind{PN_PANIC,PN_CHARGE,PN_BACK,PN_ORDER,PN_ROOM,PN_OWN=10} //from PN_OWN on: Imps' and Ninja Pirates' own plans (imps.zs), an order or a panic replaces them
	HDMobBase mo;Actor foe;int kind,ph,til,chk,shots,nextat,badtil,slide,stuckn;
	int wallhits; //straight walk: tics the map itself was in the way, lately
	vector3 seen,heading;vector2 spot,last,goal;double mps;bool straight;
	transient SquadRoute ask;
	static SquadPainPlan Start(HDMobBase mo,Actor foe,int kind,double secs,double mps){
		if(mo.squadpainp)mo.squadpainp.Finish("");
		let p=new("SquadPainPlan");
		p.mo=mo;p.foe=foe;p.kind=kind;p.til=level.time+int(secs*TICRATE);p.mps=mps;p.last=mo.pos.xy;
		mo.squadpainp=p;return p;
	}
	void Finish(string why){
		if(mo){
			if(why!="")SquadAILog.Mob(mo,why);
			mo.SquadRwEnd(HDMobBase.SRW_PAIN);
			mo.squadpncorner=0;
			if(mo.squadpainp==self)mo.squadpainp=null;
		}
		if(ask)ask.cancel=true;
		Destroy();
	}
	virtual void RouteKeep(SquadRoute r){} //a circle its route walk has to stay out of
	virtual bool KeepOff(vector2 to){return false;} //not straight there
	virtual int Chase(){
		if(!mo)return 0;
		if(nade)return 7;
		switch(kind){
		case PN_PANIC:return 7;
		case PN_CHARGE:return ph?5:0;
		case PN_BACK:return ph==1&&random(0,5)?5:4; //throws now and then on the way
		}
		return 4;
	}
	//a live frag on the floor within HD's own scare distance, in view: gets away from it first, the plan goes on after the blast. HD itself forgets a cold frag within a few tics.
	//A charge goes through; Imps' and Ninja Pirates' own plans look after themselves
	Actor nade;vector2 nadeto;vector3 nadec;int nadechk; //nadec: where it will blow, as last worked out
	bool Danger(){
		if(kind==PN_CHARGE||kind>=PN_OWN||mo.bnofear)return false;
		if(!nade&&level.time>=nadechk){
			nadechk=level.time+5;
			let it=BlockThingsIterator.Create(mo,512);double best=512;
			while(it.Next()){
				let g=HDFragGrenadeRoller(it.thing);if(!g||g.bnointeraction||SquadSmoke.IsCan(g))continue; //smoke cans are harmless, tear gas has its own scare
				double d=mo.Distance3D(g);if(d<best&&mo.CheckSight(g)){best=d;nade=g;}
			}
			if(nade){nadec=SquadRushHandler.FragCentre(nade);NadeSpot();SquadAILog.Mob(mo,String.Format("plan waits: runs from a grenade %.1f m off",best/HDCONST_ONEMETRE));}
		}
		if(nade&&nade.bnointeraction)nade=null;
		if(nade&&level.time>=nadechk){ //bounced or kicked since: another spot
			nadechk=level.time+5;
			vector3 c=SquadRushHandler.FragCentre(nade);
			if(level.Vec3Diff(nadec,c).length()>HDCONST_ONEMETRE){nadec=c;NadeSpot();}
		}
		return !!nade;
	}
	//nearest spot in walking reach out of the frag's sight or 13 m off, not past the frag; none = the farthest
	void NadeSpot(){
		nadeto=mo.pos.xy;
		let h=SquadRouteHandler.Get();if(!h||!h.done)return;
		double mt=HDCONST_ONEMETRE,far=-1;
		array<int> op;array<double> od;if(h.ReachAs(mo,mo.pos.xy,13*mt,op,od)<0)return;
		vector2 tg=level.Vec2Diff(mo.pos.xy,nadec.xy);double gl=tg.length();
		int looks=0;
		for(int i=0;i<op.size();i++){
			int p=op[i];if(h.psz[p]<32||h.Shifts(p))continue;
			vector2 v=(h.px[p],h.py[p]),d=level.Vec2Diff(mo.pos.xy,v);double l=d.length(),gd=level.Vec2Diff(nadec.xy,v).length();
			if(l<mo.radius||gd<gl||gl>1&&(d dot tg)>l*gl*0.5)continue;
			if(gd>=13*mt||looks<150&&++looks&&!SquadWire.Sees(nadec+(0,0,4),(v,h.FloorOf(p)+mo.height*0.6),1e9)){nadeto=v;return;}
			if(gd>far){far=gd;nadeto=v;}
		}
	}
	void NadeRun(){
		if(!Ready())return;
		if(Seq("spawn")||!(mo is "Babuin")&&Seq("roam"))mo.SetStateLabel("see");
		if(!mo||mo.health<1||!Chasing())return;
		double was=mps;mps=max(mps,5.5);
		int r=level.Vec2Diff(mo.pos.xy,nadeto).length()>mo.radius?Move(nadeto):2;
		mps=was;
		if(r!=1)mo.vel.xy*=0.6;
	}
	bool Seq(statelabel s){let st=mo.FindState(s);return st&&mo.InStateSequence(mo.curstate,st);}
	bool Chasing(){return Seq("see")&&(mo is "Babuin"||!Seq("roam"));}
	bool Ready(){return (mo.pos.z<=mo.floorz||mo.bonmobj)&&HDMobBase.inpainablesequence(mo)&&!Seq("pain")&&!mo.SquadGrip();}
	void Turn(double a,double most=12){mo.angle+=clamp(Actor.deltaangle(mo.angle,a),-most,most);}
	bool Detour(vector2 to){ //its walk is a far longer way than straight there
		let w=mo.SquadRwOf(HDMobBase.SRW_PAIN);
		return w&&w.rt&&w.rt.state==2&&w.wi<2&&w.rt.Len()>2.5*level.Vec2Diff(mo.pos.xy,to).length()+8*HDCONST_ONEMETRE;
	}
	//one tic toward to: 1 on the way, 2 there, -1 no walking path
	int Move(vector2 to,bool face=true){
		let h=SquadRouteHandler.Get();if(!h||!h.done)return -1;
		if(level.Vec2Diff(goal,to).length()>mo.radius)mo.SquadRwEnd(HDMobBase.SRW_PAIN); //another spot than last time: the walk to the old one, done or failed, says nothing about it
		goal=to;
		double v=mps*HDCONST_ONEMETRE/TICRATE;
		vector2 d=level.Vec2Diff(mo.pos.xy,to);double l=d.length();
		if(l<mo.radius)return 2;
		if(level.time>=chk){
			chk=level.time+8;
			int sw=level.time<badtil?-1:h.WalkAs(mo,mo.pos.xy,to);
			straight=sw>=0&&!KeepOff(to)&&!(sw&(SquadRouteHandler.LK_DYN|SquadRouteHandler.LK_CLIMB))&&!SquadRouteHandler.WireOnLine(mo.pos.xy,to,mo.bfriendly,mo)&&!SquadAvoid.OnLine(mo,mo.pos.xy,to);
		}
		if(!straight){
			double mult=v/(max(mo.speed,1)*0.29);
			int r=mo.SquadRwStep(HDMobBase.SRW_PAIN,to,mult);
			//a walk that ended says nothing about to if to has moved on since (a player running): a new one from here
			double off=r==2||r==-1?level.Vec2Diff(mo.squadrwspot,to).length():0;
			if(r==1||r==2&&off<=mo.radius||r==-1&&off<=3*HDCONST_ONEMETRE)return r;
			mo.SquadRwGo(HDMobBase.SRW_PAIN,to,mult,face,12);
			return 1;
		}
		mo.SquadRwEnd(HDMobBase.SRW_PAIN);
		if(SquadGas.Ahead(mo)){mo.vel.xy=(0,0);return 1;} //waits for the gas to drift off
		vector2 dir=d/l;
		bool ok=mo.SquadBarge(dir,v)||mo.CheckMove(mo.pos.xy+dir*max(v,4))||mo.blockingmobj&&mo.blockingmobj==foe;
		if(ok||mo.blockingmobj)wallhits=max(wallhits-1,0);
		else if((wallhits+=2)>8){wallhits=0;badtil=level.time+TICRATE*2;chk=0;} //a line that stops monsters, which only a route walk gets over
		if(!ok){
			if(!slide)slide=randompick(-1,1);
			for(int i=0;i<6&&!ok;i++){
				vector2 q=Actor.RotateVector(dir,(i%2?-slide:slide)*(i/2+1)*30.);
				if(mo.CheckMove(mo.pos.xy+q*max(v,4))){dir=q;ok=true;if(i%2)slide=-slide;}
			}
		}
		if(ok)mo.vel.xy=dir*min(v,l);else mo.vel.xy*=0.5;
		if((mo.pos.xy-last).length()<v*0.25){if(++stuckn>8){stuckn=0;badtil=level.time+TICRATE;chk=0;}}else stuckn=0; //stuck: by route for a second
		last=mo.pos.xy;
		if(face)Turn(atan2(dir.y,dir.x),20);
		return 1;
	}
	//nearest spot in walking reach that foe can't see, not much nearer to it than now, not past it
	array<double> seenx,seeny; //hiding spots that turned out to be in view
	bool Hide(double far){
		let h=SquadRouteHandler.Get();if(!h||!h.done||!foe)return false;
		array<int> op;array<double> od;if(h.ReachAs(mo,mo.pos.xy,far*HDCONST_ONEMETRE,op,od)<0)return false;
		vector3 eye=HDMobBase.SquadEyeOf(foe);
		vector2 tf=level.Vec2Diff(mo.pos.xy,foe.pos.xy);double fl=tf.length();
		int looks=0;
		for(int i=0;i<op.size();i++){
			int p=op[i];if(h.psz[p]<32||h.Shifts(p))continue;
			vector2 v=(h.px[p],h.py[p]);
			bool was=false;for(int j=0;j<seenx.size();j++)if(level.Vec2Diff(v,(seenx[j],seeny[j])).length()<2*HDCONST_ONEMETRE)was=true;
			if(was)continue;
			if(level.Vec2Diff(v,foe.pos.xy).length()<max(fl*0.7,min(fl,6*HDCONST_ONEMETRE)))continue;
			vector2 d=level.Vec2Diff(mo.pos.xy,v);double l=d.length();
			if(l<HDCONST_ONEMETRE||fl>0&&(d dot tf)>l*fl*0.7)continue;
			if(looks>250&&i%6)continue; //farther out fewer spots will do
			if(++looks>400)break;
			if(SquadWire.Sees(eye,(v,h.FloorOf(p)+mo.height*0.85),1e9)||SquadWire.Sees(eye,(v,h.FloorOf(p)+16),1e9))continue;
			vector2 sd=Actor.RotateVector(level.Vec2Diff(v,foe.pos.xy).unit(),90)*mo.radius*1.8; //its whole width out of sight
			if(SquadWire.Sees(eye,(v+sd,h.FloorOf(p)+mo.height*0.85),1e9)||SquadWire.Sees(eye,(v-sd,h.FloorOf(p)+mo.height*0.85),1e9))continue;
			spot=v;return true;
		}
		return false;
	}
	//way round for an order: 4-9 m from the player's spot, well off the line from the one who gave it to it
	bool Side(Actor lord){
		let h=SquadRouteHandler.Get();if(!h||!h.done)return false;
		double mt=HDCONST_ONEMETRE;
		array<int> op;array<double> od;if(h.ReachAs(mo,seen.xy,9*mt,op,od)<0)return false;
		int g=h.Near(mo.pos.xy);if(g<0)return false;
		vector2 tl=level.Vec2Diff(seen.xy,lord.pos.xy);double ll=max(tl.length(),1),best=1e9;
		for(int i=0;i<op.size();i++){
			int p=op[i];if(od[i]<4*mt||h.psz[p]<32||h.pgrp[p]!=h.pgrp[g])continue;
			vector2 v=(h.px[p],h.py[p]);
			vector2 d=level.Vec2Diff(seen.xy,v);
			if((d dot tl)>d.length()*ll*0.35)continue; //under about 70 degrees off the caller's side
			double c=level.Vec2Diff(mo.pos.xy,v).length();
			if(c<best){best=c;spot=v;}
		}
		return best<1e9;
	}
	//the floor by the edge it went behind: from its last seen spot along the way it moved, the last bit the Lord's shot still reaches
	bool Corner(){
		double mt=HDCONST_ONEMETRE;
		vector3 gun=mo.pos+(0,0,34);bool got=false;
		vector2 dir=heading.xy.length()>0.5?heading.xy.unit():(0,0);
		for(double s=0;s<=2*mt;s+=8){
			vector2 c=seen.xy+dir*s;
			double fz=level.PointInSector(c).floorplane.ZAtPoint(c);
			if(abs(fz-seen.z)>24)break;
			if(SquadWire.Sees(gun,(c,fz+2),1e9)){mo.squadpnaim=(c,fz+2);got=true;}
			else if(got)break;
			if(dir==(0,0))break;
		}
		if(!got)return false;
		vector3 d=level.Vec3Diff(gun,mo.squadpnaim);double l=d.length();
		if(l<3.5*mt||l>sqai_paincornerm*mt)return false; //never in its own blast
		FLineTraceData t;
		if(mo.LineTrace(atan2(d.y,d.x),l,-atan2(d.z,d.xy.length()),0,34,data:t)&&t.HitActor&&t.HitActor!=foe)return false;
		let it=BlockThingsIterator.CreateFromPos(mo.squadpnaim.x,mo.squadpnaim.y,mo.squadpnaim.z,128,128,false);
		while(it.Next()){
			let a=it.thing;
			if(a&&a!=mo&&a.bismonster&&a.health>0&&!a.IsHostile(mo)&&level.Vec3Diff(a.pos,mo.squadpnaim).length()<110)return false;
		}
		return true;
	}
	bool Cover(){ //spot to hold: sees where its target went, 5-20 m from it, nearest walk
		let h=SquadRouteHandler.Get();if(!h||!h.done)return false;
		double mt=HDCONST_ONEMETRE;
		array<int> op;array<double> od;if(h.ReachAs(mo,mo.pos.xy,15*mt,op,od)<0)return false;
		int looks=0;
		for(int i=0;i<op.size();i++){
			int p=op[i];if(h.psz[p]<32||h.Shifts(p))continue;
			vector2 v=(h.px[p],h.py[p]);double d=level.Vec2Diff(v,seen.xy).length();
			if(d<5*mt||d>20*mt)continue;
			if(++looks>90)return false;
			if(SquadWire.Sees((v,h.FloorOf(p)+mo.height*0.85),seen+(0,0,40),1e9)){spot=v;return true;}
		}
		return false;
	}
	override void Tick(){
		if(!mo||mo.health<1||mo.bdormant){Finish("");return;}
		if(mo.isFrozen()||level.isFrozen()){til++;return;}
		if(Danger()){
			til++;mo.squadpncorner=0;NadeRun();
			return;
		}
		switch(kind){
		case PN_PANIC:Panic();break;
		case PN_CHARGE:Charge();break;
		case PN_BACK:Back();break;
		case PN_ORDER:Order();break;
		case PN_ROOM:Room();break;
		}
	}
	void Panic(){
		if(level.time>=til){Finish("panic over");return;}
		if(!Ready())return;
		if(mo is "Babuin"?Seq("missile")||Seq("spawn"):!Chasing()&&!Seq("reload"))mo.SetStateLabel("see");
		if(!mo||mo.health<1)return;
		if(!ph)ph=Hide(25)?1:2;
		if(ph==1){
			int r=Move(spot);
			if(r==2||r<0){if(foe&&mo.CheckSight(foe))ph=r<0?2:0;else mo.vel.xy*=0.6;} //there: stays hidden till it is over, on to the next spot once found
			return;
		}
		if(!foe)return;
		vector2 aw=level.Vec2Diff(foe.pos.xy,mo.pos.xy);double l=aw.length();if(l<1)return; //nowhere to hide: just away
		double v=mps*HDCONST_ONEMETRE/TICRATE;aw/=l;if(!slide)slide=randompick(-1,1);
		for(int i=0;i<7;i++){
			vector2 q=!i?aw:Actor.RotateVector(aw,(i%2?slide:-slide)*((i+1)/2)*30.);
			if(mo.CheckMove(mo.pos.xy+q*max(v,4))){mo.vel.xy=q*v;Turn(atan2(q.y,q.x),20);break;}
		}
	}
	//HD's chase never claws while stunned (counts as blind) or scared: a charge does, at the same reach. An invisible player and smoke are left to HD's own check
	bool Claw(){
		if(foe.bshadow||foe.bspecialfiredamage||mo.SquadLatMobHeld()||mo.Distance3D(foe)>=mo.meleerange+foe.radius*2+mo.radius||!mo.CheckSight(foe)||SquadSmoke.Hides(mo,foe))return false;
		if(mo.stunned>mo.mass/2)SquadAILog.Every(mo,"painclaw",3,"charge: claws though stunned");
		else if(mo.threat)SquadAILog.Every(mo,"painclaw",3,"charge: claws though scared");
		vector3 d=level.Vec3Diff(mo.pos,foe.pos);if(d.length()>0)mo.vel+=d.unit()*mo.speed*0.3;
		mo.SetStateLabel("melee");
		return true;
	}
	void Charge(){
		if(!foe||foe.health<1){Finish("charge over: nobody left to charge");return;}
		if(!ph){ //no straight walk: is there a way round it can finish in time
			if(ask&&ask.state<2&&level.time<nextat)return;
			if(!ask||ask.state!=2||ask.Len()>mps*HDCONST_ONEMETRE*sqai_painchargesecs){
				let m=PainMonster(mo);Finish("shield broke: no walking path to charge");
				if(m)m.SquadPainBack();
				return;
			}
			ph=1;til=level.time+int(sqai_painchargesecs*TICRATE);
			SquadAILog.Mob(mo,String.Format("shield broke: charges by a %.1f m way round",ask.Len()/HDCONST_ONEMETRE));
			mo.A_Vocalize(mo.seesound);
		}
		if(level.time>=til){Finish("charge over");return;}
		mo.target=foe;mo.lasttargetpos=foe.pos;
		if(!Ready()||Seq("melee"))return;
		if(Claw())return;
		if(!Chasing())mo.SetStateLabel("see");
		if(!mo||mo.health<1)return;
		if(mo.Distance2D(foe)<mo.radius+foe.radius+10){Turn(mo.AngleTo(foe),20);return;}
		if(Move(foe.pos.xy)<0)Finish("charge over: can't get to the player");
	}
	void Back(){
		if(!foe||foe.health<1){Finish("falling back over: nobody to hide from");return;}
		let m=PainMonster(mo);
		if(!(level.time%10)){
			if(m&&m.SquadPainNear(sqai_painbackm)){Finish("falling back over: another one is near");return;}
			if(mo.Distance3D(foe)<4*HDCONST_ONEMETRE&&mo.CheckSight(foe)){Finish("falling back over: cornered, fights");return;}
			if(m&&m.squadshup&&level.time>=nextat){Finish("falling back over: shield is up again");return;}
			if(ph==2&&mo.CheckSight(foe)){
				if(shots<3&&level.time<chk+TICRATE){seenx.push(spot.x);seeny.push(spot.y);if(Hide(40)){shots++;ph=1;return;}} //only just there and still in view: a better spot
				Finish("falling back over: found, fights");return;
			}
		}
		if(level.time>=til){Finish("falling back over: waited long enough");return;}
		if(!Ready())return;
		if(ph==1){
			if(Seq("roam")||Seq("spawn"))mo.SetStateLabel("see");
			if(!Chasing())return; //throwing
			int r=Move(spot);
			if(r==2){ph=2;chk=level.time;}else if(r<0)Finish("falling back over: can't get there");
			return;
		}
		mo.vel.xy*=0.6;Turn(mo.AngleTo(foe));
	}
	void Order(){
		if(!foe||foe.health<1||level.time>=til){Finish("Pain order over");return;}
		if(mo.target==foe&&mo.targetinsight){Finish("Pain order: found the player");return;}
		if(!Ready())return;
		if(Seq("spawn")||!(mo is "Babuin")&&Seq("roam"))mo.SetStateLabel("see");
		if(!mo||mo.health<1||!Seq("see"))return;
		if(ph==1){
			if(Detour(seen.xy))ph=2; //too long a way round
			else{if(Move(spot)!=1)ph=2;return;}
		}
		int r=Move(seen.xy);
		if(r!=1)Finish(r==2?"Pain order: got to the spot":"Pain order: no walking path, normal chase");
	}
	void Room(){
		if(!foe||foe.health<1||mo.target&&mo.target!=foe){Finish("room: other business");return;}
		if(mo.targetinsight){Finish("room: sees the player again");return;}
		if(!Ready()||Seq("spawn"))return;
		double toseen=atan2(seen.y-mo.pos.y,seen.x-mo.pos.x);
		if(!ph){ //corner shots
			if(mo.squadpncorner==1){Turn(toseen,20);if(level.time>nextat)mo.squadpncorner=0;return;}
			if(mo.squadpncorner==2){if(Seq("see")){mo.squadpncorner=0;shots++;nextat=level.time+TICRATE*3;}return;}
			mo.vel.xy*=0.6;Turn(toseen);
			if(level.time<nextat)return;
			if(shots>=2||!sqai_paincorner){ph=1;return;}
			if(mo.firefatigue>=HDCONST_MAXFIREFATIGUE||!Seq("see"))return; //worn out: a moment's rest first
			if(!Corner()){ph=1;return;}
			mo.squadpncorner=1;nextat=level.time+TICRATE*2;
			SquadAILog.Mob(mo,String.Format("blasts the corner the player went behind, %.1f m off",level.Vec3Diff(mo.pos,mo.squadpnaim).length()/HDCONST_ONEMETRE));
			mo.SetStateLabel("MissileSkull");
			return;
		}
		if(!Seq("see"))return;
		if(!sqai_painroom){Finish("");return;}
		switch(ph){
		case 1:
			if(level.Vec2Diff(mo.pos.xy,seen.xy).length()>=4*HDCONST_ONEMETRE&&SquadWire.Sees(mo.pos+(0,0,mo.height*0.85),seen+(0,0,40),1e9)||!Cover())ph=3;
			else ph=2;
			break;
		case 2:
			if(Move(spot)!=1)ph=3;
			break;
		case 3:
			ph=4;til=level.time+int(sqai_painhold*TICRATE);
			SquadAILog.Mob(mo,"room: holds a spot that covers where the player went");
			break;
		case 4:
			mo.vel.xy*=0.6;
			Turn(foe.bspawnsoundsource&&mo.Distance3D(foe)<HDCONST_MOBSOUNDRANGE?mo.AngleTo(foe):toseen);
			if(level.time>=til){ph=5;SquadAILog.Mob(mo,"room: goes to where it last saw the player");}
			break;
		case 5:
			int r=Move(seen.xy);
			if(r!=1||Detour(seen.xy)){
				if(r<0)SquadAILog.Mob(mo,"room: no walking path there, looks around");
				mo.SquadRwEnd(HDMobBase.SRW_PAIN);ph=6;til=level.time+TICRATE*3;
			}
			break;
		case 6:
			mo.vel.xy*=0.6;mo.angle+=5;
			if(level.time>=til)Finish("room: gives up");
			break;
		}
	}
}
extend class PainMonster{
	HDMagicShield squadsh;bool squadshup,squadroomed;int squadpnalive;bool squadpnscared; //tics alive in a row; it has died before
	vector3 squadseen,squadseenvel;int squadseenat,squadorderat;
	bool SquadPainNear(double m){ //another living Pain of its side within m metres
		let it=BlockThingsIterator.Create(self,m*HDCONST_ONEMETRE);
		while(it.Next()){let a=PainMonster(it.thing);if(a&&a!=self&&a.health>0&&a.bfriendly==bfriendly&&Distance3D(a)<=m*HDCONST_ONEMETRE)return true;}
		return false;
	}
	void SquadPainBack(){
		if(!(self is "Knave")||!target||target.health<1||!SquadAI.Roll(sqai_painback)||SquadPainNear(sqai_painbackm))return;
		let p=SquadPainPlan.Start(self,target,SquadPainPlan.PN_BACK,20,4.5);
		if(!p.Hide(40)){p.Finish("shield broke: nowhere to fall back to");return;}
		p.ph=1;p.nextat=level.time+TICRATE*8; //HD brings a first broken shield back after 2 s: stays away 8 s at least
		SquadAILog.Mob(self,"shield broke: falls back");
	}
	void SquadShieldBroke(){
		if(bdormant||!inpainablesequence(self)||squadpainp&&squadpainp.kind==SquadPainPlan.PN_CHARGE)return; //a charge under way keeps its own end
		Actor who=null;double best=sqai_painchargem*HDCONST_ONEMETRE;
		if(sqai_paincharge)for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i])continue;
			let p=players[i].mo;if(!p||p.health<1||!IsHostile(p))continue;
			double d=Distance3D(p);if(d<=best){best=d;who=p;}
		}
		let h=SquadRouteHandler.Get();
		if(!who||!h||!h.done){SquadPainBack();return;}
		if(!SquadAI.Roll(sqai_painchargen)){SquadAILog.Mob(self,"shield broke: no charge this time");SquadPainBack();return;}
		double spd=self is "Baron"?4.5:6;
		int sw=h.WalkAs(self,pos.xy,who.pos.xy);
		let p=SquadPainPlan.Start(self,who,SquadPainPlan.PN_CHARGE,sqai_painchargesecs,spd);
		if(sw>=0&&!(sw&(SquadRouteHandler.LK_DYN|SquadRouteHandler.LK_CLIMB))&&abs(level.PointInSector(who.pos.xy).floorplane.ZAtPoint(who.pos.xy)-who.pos.z)<64){
			p.ph=1;SquadAILog.Mob(self,String.Format("shield broke: charges, %.1f m",best/HDCONST_ONEMETRE));A_Vocalize(seesound);
			return;
		}
		p.ask=h.Ask(pos.xy,who.pos.xy);p.ask.step=h.StepOf(self);p.ask.mob=h.IsMob(self);SquadWireRoute(p.ask);h.Now(p.ask);
		p.nextat=level.time+TICRATE;
	}
	void SquadPainScare(){ //it died
		if(!sqai_painpanic)return;
		Actor by=target;
		if(!by||by.health<1){double b=1e9;for(int i=0;i<MAXPLAYERS;i++)if(playeringame[i]&&players[i].mo&&Distance3D(players[i].mo)<b){b=Distance3D(players[i].mo);by=players[i].mo;}}
		double r=sqai_painpanicm*HDCONST_ONEMETRE;
		let it=BlockThingsIterator.Create(self,r);
		array<HDMobBase> near;
		while(it.Next()){
			let m=HDMobBase(it.thing);
			if(m&&m.bfriendly==bfriendly&&m.SquadPainSmall()&&Distance3D(m)<=r&&near.find(m)==near.size())near.push(m);
		}
		for(int i=0;i<near.size();i++){
			if(!SquadAI.Roll(sqai_painpanicin))continue;
			let m=near[i];
			if(!m.target&&by&&m.IsHostile(by)){m.target=by;m.lasttargetpos=by.pos;}
			let p=SquadPainPlan.Start(m,by?by:Actor(self),SquadPainPlan.PN_PANIC,sqai_painpanicsecs*frandom(0.75,1.25),m is "Babuin"?6:m is "FighterImp"?4.5:3.8);
			m.A_Vocalize(m.painsound);
			SquadAILog.Mob(m,"panics: "..GetTag().." died near it");
		}
	}
	void SquadPainOrder(){ //a Pain Lord sends Knaves, Imps and Babuins, a Knave only the small two
		bool lord=self is "Baron";double reach=(lord?sqai_painorderm:sqai_painrallym)*HDCONST_ONEMETRE;
		squadorderat=level.time+TICRATE*2;
		array<HDMobBase> got;
		for(int k=lord?0:1;k<2;k++){ //nearest first: Knaves, then Imps and Babuins
			int want=!lord?sqai_painrallysm:k?sqai_painordersm:sqai_painorderkn;
			while(want-->0){
				HDMobBase best=null;double bd=reach;
				let it=BlockThingsIterator.Create(self,bd);
				while(it.Next()){
					let m=HDMobBase(it.thing);
					if(!m||m==self||m.health<1||m.bdormant||m.bambush||m.bfriendly!=bfriendly||m.squadpainp&&m.squadpainp.kind<SquadPainPlan.PN_OWN||m.targetinsight||m is "HealerImp"&&sqai_healback||!(k?m is "FighterImp"||m is "Babuin":m is "Knave")||!inpainablesequence(m)||got.find(m)<got.size())continue;
					double d=Distance3D(m);if(d<=bd){bd=d;best=m;}
				}
				if(!best)break;
				got.push(best);
			}
		}
		if(!got.size())return;
		squadorderat=level.time+TICRATE*30;
		A_Vocalize(seesound,attenuation:0.5);
		SquadAILog.Mob(self,String.Format("orders %d others after the player",got.size()));
		for(int i=0;i<got.size();i++){
			let m=got[i];
			m.target=target;m.lasttargetpos=target.pos;m.bouncecount=0;
			let p=SquadPainPlan.Start(m,target,SquadPainPlan.PN_ORDER,20,m is "Babuin"?5.5:4.5);
			p.seen=target.pos;p.ph=p.Side(self)?1:2;
			if(!m.squadpnshoved)m.SetStateLabel("see"); //one being shoved finishes its slide first
			SquadAILog.Mob(m,p.ph==1?"Pain order: comes from the side":"Pain order: goes straight there");
		}
		if(sqai_healback)HealerImp.SquadFollowCall(self,got,reach);
	}
	override void Tick(){
		super.Tick();
		if(health<1){ //HD can hand a corpse health back for a moment (healers): only one that was up for a second dies
			bool died=squadpnalive>=TICRATE||squadpnalive&&!squadpnscared;squadpnalive=0;
			if(died){squadpnscared=true;if(squadpainp)squadpainp.Finish("");SquadPainScare();}
			return;
		}
		squadpnalive++;
		if(bfriendly||bdormant||isFrozen())return;
		if(!squadsh&&!(level.time%35))squadsh=HDMagicShield(FindInventory("HDMagicShield"));
		bool up=squadsh&&squadsh.amount>0;
		if(squadshup&&!up){squadshup=false;SquadShieldBroke();}
		squadshup=up;
		if(!(self is "Baron")){
			if(sqai_painrallysm>0&&target&&target.player&&target.health>0&&targetinsight&&level.time>=squadorderat)SquadPainOrder();
			return;
		}
		if(target&&target.player&&target.health>0&&targetinsight){
			squadseen=lasttargetpos;squadseenvel=lasttargetvel; //what its eyes last got, not where the player is now
			squadseenat=level.time;squadroomed=false;
			if(sqai_painorder&&level.time>=squadorderat)SquadPainOrder();
		}else if(squadseenat&&!squadroomed&&!squadpainp&&level.time-squadseenat>TICRATE*3/2&&(sqai_painroom||sqai_paincorner)&&target&&target.player&&target.health>0
			&&!CheckSight(target)&&InStateSequence(curstate,FindState("see"))){
			squadroomed=true;
			let p=SquadPainPlan.Start(self,target,SquadPainPlan.PN_ROOM,60,1.6);
			p.seen=squadseen;p.heading=squadseenvel;
		}
	}
}
