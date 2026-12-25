// Imps (Healer, Fighter, Mage) and the Ninja Pirate's stalking (pirate.zs), hostile ones against players only. Health, damage and projectiles stay HD's.
// One plan at a time per monster in the same slot as the Pain Lords' (painlord.zs): a panic or an order takes the slot over, HD's chase keeps
// running under it for the eyes, claws and shots. Each part has its own switch; off = HD's own behaviour.
// Healer: walks to corpses, stays behind a friend, throws shield balls in front of friends, hover balls round itself while it raises.
// Fighter: pounce, step out of sight after a throw. Mage: keeps its distance, homing fireballs at where it last saw you with Fighters going round.
class SquadImpPlan:SquadPainPlan{
	enum ImpKind{PI_CORPSE=PN_OWN,PI_BEHIND,PI_HIDE,PI_POUNCE,PI_DUCK,PI_KEEP,PI_SIDE,PI_STALK,PI_FOLLOW}
	int hp0,t0,seenat,fatigue;Actor body;HDMobBase frd;
	vector2 dir;double v;bool shorted,loose; //loose: no steering any more, just falls
	static SquadImpPlan Go(HDMobBase mo,Actor foe,int kind,double secs,double mps){
		if(mo.squadpainp)mo.squadpainp.Finish("");
		let p=new("SquadImpPlan");
		p.mo=mo;p.foe=foe;p.kind=kind;p.til=level.time+int(secs*TICRATE);p.mps=mps;p.last=mo.pos.xy;
		p.hp0=mo.health;p.t0=p.seenat=level.time;p.fatigue=mo.firefatigue;
		mo.squadpainp=p;return p;
	}
	static int Of(HDMobBase m){return m.squadpainp?m.squadpainp.kind:-1;}
	static bool OnFire(Actor a){let ht=Heat(a.FindInventory("Heat"));return ht&&ht.realamount>100;}
	override int Chase(){
		switch(kind){
		case PI_CORPSE:case PI_SIDE:return 4;
		case PI_FOLLOW:return mo&&mo.threat?0:4; //HD walks it away from danger
		case PI_BEHIND:return ph==1&&random(0,5)?5:4; //throws now and then on the way
		case PI_KEEP:return level.time<nextat?5:4;
		case PI_DUCK:return 5;
		}
		return 7;
	}
	override void RouteKeep(SquadRoute r){if(kind==PI_STALK&&ph<3&&foe){r.keepat=foe.pos.xy;r.keepr=6*HDCONST_ONEMETRE;}}
	override bool KeepOff(vector2 to){return kind==PI_STALK&&ph<3&&foe&&SquadZap.SegDist(foe.pos.xy,mo.pos.xy,to)<6*HDCONST_ONEMETRE;}
	override void Tick(){
		if(!mo||mo.health<1||mo.bdormant){Finish("");return;}
		if(mo.isFrozen()||level.isFrozen()){til++;return;}
		if(kind!=PI_POUNCE){
			if(mo.threat&&kind!=PI_FOLLOW){Finish("plan dropped: something dangerous close by");return;}
			if(OnFire(mo)){Finish("plan dropped: on fire");return;}
			if(level.time>=til){
				if(kind==PI_STALK)NinjaPirate(mo).squadstno=level.time+TICRATE*8;
				Finish(kind==PI_HIDE?"no friends: hidden long enough, fights":"plan over: took too long");return;
			}
		}
		switch(kind){
		case PI_CORPSE:Corpse();break;
		case PI_BEHIND:Behind();break;
		case PI_HIDE:HideOut();break;
		case PI_POUNCE:Pounce();break;
		case PI_DUCK:Duck();break;
		case PI_KEEP:Keep();break;
		case PI_SIDE:Order();break;
		case PI_STALK:Stalk();break;
		case PI_FOLLOW:Follow();break;
		}
	}
	bool Look(){ //back to the plain walking frames; false = busy with something else (throwing, in pain)
		if(!Ready())return false;
		if(Seq("roam")||Seq("spawn")||Seq("spawn2"))mo.SetStateLabel("see");
		return mo&&mo.health>0&&Seq("see");
	}
	//---- Healer ----
	void Corpse(){
		let hi=HealerImp(mo);
		if(Seq("heal")){Finish("");return;}
		if(!hi||!body||body.health>0||!body.bcorpse){Finish("corpse: somebody else got it");return;}
		if(mo.target&&mo.targetinsight){Finish("corpse: drops it, sees its target");return;}
		if(!Ready())return;
		if(level.time<hi.squadhvt){mo.vel.xy=(0,0);return;} //its hover balls first
		if(mo.target&&mo.target.health>0){if(Seq("roam")||Seq("spawn")||Seq("spawn2"))mo.SetStateLabel("see");}
		else if(!Seq("spawn2"))mo.SetStateLabel("spawn2");
		if(!mo||mo.health<1)return;
		if(HDMobBase.CanHealThis(mo,body,mo.radius*1.4)){
			mo.vel.xy*=0.3;
			if(hi.HealNearbyCorpse(mo.radius*1.4))return; //the heal state ends the plan
			if(level.time<hi.squadhvt)return;
		}
		int r=Move(body.pos.xy);
		if(r==1)return;
		mo.vel.xy*=0.5;
		if(r<0||++stage>TICRATE){hi.squadhlbad.push(body);Finish(r<0?"corpse: no walking path":"corpse: can't raise it");}
	}
	int stage;
	//a spot 4-8 m behind a friend, seen from the player, nearest walk
	bool Behinds(){
		let h=SquadRouteHandler.Get();let hi=HealerImp(mo);if(!h||!h.done||!foe||!hi)return false;
		double mt=HDCONST_ONEMETRE,best=1e9,r=sqai_healbackm*mt;
		array<int> op;array<double> od;if(h.ReachAs(mo,mo.pos.xy,(sqai_healbackm+10)*mt,op,od,8000)<0)return false;
		HDMobBase got=null;
		let it=BlockThingsIterator.Create(mo,r);
		while(it.Next()){
			let f=HDMobBase(it.thing);
			if(!f||f==mo||f.Distance3D(mo)>r||!HealerImp.SquadCovers(f,mo))continue;
			vector2 u=level.Vec2Diff(foe.pos.xy,f.pos.xy);if(u.length()<1)continue;
			u=u.unit();
			for(int i=0;i<15;i++){
				vector2 q=f.pos.xy+u*(4.5+(i%5)*0.8)*mt+Actor.RotateVector(u,90)*(i<5?0:i<10?0.9:-0.9)*mt;
				if(!level.IsPointInLevel((q,0)))continue;
				int p=h.Near(q);
				if(p<0||h.rst[p]!=h.rid+1||h.rg[p]>=best||abs(h.FloorOf(p)-f.pos.z)>96)continue;
				if(h.PatchAt(q.x,q.y)<0)continue;
				best=h.rg[p];spot=q;got=f;
			}
		}
		if(got)frd=got;
		return got!=null;
	}
	bool IsBehind(vector2 q){
		if(!frd||!foe)return false;
		vector2 u=level.Vec2Diff(foe.pos.xy,frd.pos.xy),d=level.Vec2Diff(frd.pos.xy,q);if(u.length()<1)return false;
		u=u.unit();double al=d dot u;
		return al>2.5*HDCONST_ONEMETRE&&al<10*HDCONST_ONEMETRE&&abs(d.x*u.y-d.y*u.x)<2*HDCONST_ONEMETRE;
	}
	void Behind(){
		let hi=HealerImp(mo);
		if(!foe||foe.health<1||mo.target&&mo.target!=foe){Finish("stays behind: over");return;}
		if(mo.targetinsight)seenat=level.time;
		else if(level.time-seenat>TICRATE*2){Finish("stays behind: lost sight of the player");return;}
		if(mo.Distance3D(foe)<3*HDCONST_ONEMETRE){hi.squadbkchk=level.time+TICRATE*3;Finish("stays behind: the player is too close, fights");return;}
		if(!frd||!HealerImp.SquadCovers(frd,mo)){
			if(!Behinds()){Finish("stays behind: no friend left to hide behind");return;}
			ph=1;
		}
		if(!Look())return;
		if(level.time>=nextat){
			nextat=level.time+18;
			if(!IsBehind(ph==1?spot:mo.pos.xy)){
				if(!Behinds()){Finish("stays behind: no spot behind a friend");return;}
				ph=1;
			}
		}
		if(ph==1){
			int r=Move(spot);
			if(r<0){hi.squadbkchk=level.time+TICRATE*3;Finish("stays behind: can't get there");return;}
			if(r==2){ph=2;SquadAILog.Every(mo,"backin",10,String.Format("stays behind: in place, %.1f m behind a %s",mo.Distance2D(frd)/HDCONST_ONEMETRE,frd.GetClassName()));}
			return;
		}
		mo.vel.xy*=0.6;Turn(mo.AngleTo(foe));
	}
	//others were sent after the player: 5.5 m behind one of them along the way it walked, until this one sees the player itself. ph 1 follows, 3 waits
	array<double> trx,trz;int tri;
	void FollowNew(HDMobBase f){
		frd=f;trx.clear();trz.clear();tri=0;
		if(f){trx.push(f.pos.x);trz.push(f.pos.y);ph=1;}
	}
	HDMobBase FollowPick(){
		double r=sqai_healbackm*HDCONST_ONEMETRE;HDMobBase got=null;
		let it=BlockThingsIterator.Create(mo,r);
		while(it.Next()){
			let f=HDMobBase(it.thing);if(!f||f==mo||!HealerImp.SquadCovers(f,mo))continue;
			double d=f.Distance3D(mo);if(d<=r){r=d;got=f;}
		}
		return got;
	}
	void Stand(){mo.SquadRwEnd(HDMobBase.SRW_PAIN);mo.vel.xy*=0.6;}
	void FollowWait(string why){
		frd=null;ph=3;nextat=level.time+TICRATE*2;SquadAILog.Every(mo,"followwait",10,why);
	}
	void Follow(){
		let hi=HealerImp(mo);double mt=HDCONST_ONEMETRE;
		if(!foe||foe.health<1||mo.target&&mo.target!=foe){Finish("follows: over");return;}
		if(mo.targetinsight){hi.squadbkchk=0;Finish("follows: sees the player");return;}
		if(ph==1&&frd&&frd.health<1&&sqai_healbody){ //raises the one it followed if it can (SquadCorpsePick, once the body lies still), then follows it again
			body=frd;hi.squadflbody=frd;hi.squadfltil=level.time+TICRATE*20;hi.squadhlchk=level.time+10;
			SquadAILog.Mob(mo,"follows: the "..frd.GetClassName().." it followed died");
			frd=null;ph=3;nextat=level.time+TICRATE*4;
		}
		if(ph==1&&(!frd||!HealerImp.SquadCovers(frd,mo))){
			FollowNew(FollowPick());
			if(!frd)FollowWait("follows: nobody left to follow, waits");
			else SquadAILog.Mob(mo,"follows: now a "..frd.GetClassName());
		}else if(ph==3&&level.time>=nextat){
			nextat=level.time+TICRATE;let f=FollowPick();if(f)FollowNew(f);
		}
		if(frd){
			int n=trx.size()-1;
			if(level.Vec2Diff((trx[n],trz[n]),frd.pos.xy).length()>=48){trx.push(frd.pos.x);trz.push(frd.pos.y);}
		}
		if(mo.threat||!Look())return;
		if(!frd){Stand();return;}
		int n=trx.size()-1;double d=mo.Distance2D(frd);
		if(d<5.5*mt&&abs(mo.pos.z-frd.pos.z)<96&&mo.CheckSight(frd)){tri=n;Stand();Turn(mo.AngleTo(frd));return;}
		if(tri>=n&&d<3*mt){Stand();return;}
		mps=d>8*mt?5.5:4.5;
		let h=SquadRouteHandler.Get();
		if(h&&h.done&&!(level.time%8)&&tri<n){int k=min(tri+4,n);if(h.WalkAs(mo,mo.pos.xy,(trx[k],trz[k]))==0)tri=k;}
		int r=Move((trx[tri],trz[tri]));
		if(r<0){FollowWait("follows: can't get there, waits");return;}
		if(tri<n&&(r==2||level.Vec2Diff(mo.pos.xy,(trx[tri],trz[tri])).length()<32))tri++;
	}
	bool InView(){ //can the player's eyes see any of it; the same lines Hide() picks its spots by (CheckSight also counts the player's legs seen from here)
		vector3 e=HDMobBase.SquadEyeOf(foe);vector2 u=level.Vec2Diff(mo.pos.xy,foe.pos.xy);if(u.length()<1)return true;
		vector2 s=Actor.RotateVector(u.unit(),90)*mo.radius;double hd=mo.height*0.85;
		return SquadWire.Sees(e,mo.pos+(0,0,hd),1e9)||SquadWire.Sees(e,mo.pos+(0,0,16),1e9)||SquadWire.Sees(e,mo.pos+(s,hd),1e9)||SquadWire.Sees(e,mo.pos+(-s,hd),1e9);
	}
	void HideOut(){
		if(!foe||foe.health<1){Finish("");return;}
		if(!Look())return;
		if(ph==1){
			int r=Move(spot);
			if(r<0)Finish("no friends: cornered, fights");
			else if(r==2){ph=2;nextat=level.time+10;SquadAILog.Mob(mo,InView()?"no friends: at its spot, still in your sight":"no friends: hidden");}
			return;
		}
		mo.vel.xy*=0.6;Turn(mo.AngleTo(foe));
		if(level.time<nextat)return;
		nextat=level.time+10;
		if(!InView())return;
		seenx.push(spot.x);seeny.push(spot.y);
		if(++shots<4&&Hide(25)){ph=1;SquadAILog.Mob(mo,"no friends: you see it, tries another spot");}else Finish("no friends: found, fights");
	}
	//---- Fighter ----
	void Hold(int f){if(Seq("see")){mo.frame=f;mo.tics=max(mo.tics,2);}} //stands in that picture
	void Steer(FighterImp fi){ //turns after its target in the air and stretches the jump to reach it; spot = the last place of it with floor all the way
		double mt=HDCONST_ONEMETRE;
		if(sqai_imppounceturn>0&&foe&&foe.health>0&&(level.time-t0)*v<sqai_imppouncem*1.5*mt&&foe.pos.z-foe.floorz<=24&&foe.pos.z-seen.z<=64&&mo.SquadSees(foe)&&fi.SquadLeapWay(foe))spot=foe.pos.xy;
		vector2 d=level.Vec2Diff(mo.pos.xy,spot);double l=d.length();
		if(l<1||(d dot dir)<=0){loose=true;return;} //went past
		double a=atan2(dir.y,dir.x),m=sqai_imppounceturn/TICRATE;
		a+=clamp(Actor.deltaangle(a,atan2(d.y,d.x)),-m,m);
		dir=Actor.AngleToVector(a);mo.angle=a;
		double t=max(l/v,1);
		mo.vel.z=(mo.GetZAt(spot.x,spot.y,0,GZF_ABSOLUTEPOS)-mo.pos.z)/t+fi.squadlpg*t*0.5;
	}
	void Pounce(){
		double mt=HDCONST_ONEMETRE;let fi=FighterImp(mo);
		switch(ph){
		case 1: //the warning
			if(!foe||foe.health<1){Finish("pounce: called off");return;}
			if(mo.health<hp0||!Seq("see")){Finish("pounce: hurt before it jumped");return;}
			if(mo.threat){Finish("pounce: called off, something dangerous close by");return;}
			Hold(4);mo.vel.xy*=0.5;Turn(mo.AngleTo(foe),20);
			if(level.time<nextat)return;
			if(mo.Distance2D(foe)>(sqai_imppouncem+2)*mt||!mo.SquadSees(foe)||!fi.SquadLeapOk(foe)){Finish("pounce: no way to jump any more");return;}
			dir=level.Vec2Diff(mo.pos.xy,foe.pos.xy).unit();v=fi.squadlpv;
			mo.angle=atan2(dir.y,dir.x);
			mo.bnodropoff=false;mo.vel=(dir*v,fi.squadlpz);
			ph=2;t0=level.time;hp0=mo.health;spot=foe.pos.xy;seen=mo.pos;
			mo.A_StartSound(mo.meleesound,CHAN_BODY,CHANF_OVERLAP,0.6);
			SquadAILog.Mob(mo,String.Format("pounce: jumps, %.1f m",mo.Distance2D(foe)/mt));
			return;
		case 2: //in the air
			Hold(4);
			if(!shorted&&mo.health<hp0){shorted=loose=true;v*=0.2;mo.vel.xy=dir*v;SquadAILog.Mob(mo,"pounce: hurt in the air, drops short");}
			bool stopped=!shorted&&level.time-t0>1&&mo.vel.xy.length()<v*0.5; //ran into something
			if(foe&&!shorted&&foe.health>0){
				vector3 d=level.Vec3Diff(mo.pos,foe.pos);double r=mo.radius+foe.radius+(stopped?max(v,8):8);
				if(abs(d.x)<r&&abs(d.y)<r&&d.z<mo.height&&d.z>-foe.height){
					mo.angle=mo.AngleTo(foe);mo.pitch=0;
					mo.A_FireballerScratch("HDImpBall",random(10,30)); //HD's own claw
					if(!mo)return;
					mo.vel=(mo.vel.xy*0.2,min(mo.vel.z,-4));ph=3;nextat=level.time+3;stage=6;
					SquadAILog.Mob(mo,"pounce: hits");return;
				}
			}
			if(stopped)loose=true;
			if(level.time-t0>4&&(mo.pos.z<=mo.floorz||mo.bonmobj)||level.time-t0>TICRATE*3){
				mo.vel.xy*=0.3;
				vector2 q=mo.pos.xy+dir*mt;
				if(mo.GetZAt(q.x,q.y,0,GZF_ABSOLUTEPOS)<mo.pos.z-mo.maxstepheight)mo.vel.xy=(0,0); //no sliding on over a ledge
				Finish(shorted?"":"pounce: misses"); //back on its feet at once
				return;
			}
			if(!loose)Steer(fi);
			mo.vel.xy=dir*v;
			return;
		case 3:
			Hold(stage);
			if(level.time>=nextat&&(mo.pos.z<=mo.floorz||mo.bonmobj))Finish("");
			return;
		}
	}
	bool Peek(){ //a spot to throw from again, on the other side of what it hides behind if there is one; else where it threw from
		let h=SquadRouteHandler.Get();spot=seen.xy;
		if(!h||!h.done)return false;
		double mt=HDCONST_ONEMETRE;
		array<int> op;array<double> od;if(h.ReachAs(mo,mo.pos.xy,6*mt,op,od)<0)return false;
		vector3 eye=mo.lasttargetpos+(0,0,45);vector2 a=level.Vec2Diff(eye.xy,mo.pos.xy),b=level.Vec2Diff(mo.pos.xy,seen.xy);
		double s=a.x*b.y-a.y*b.x;
		for(int i=0;i<op.size();i++){
			int p=op[i];if(od[i]<mt||h.psz[p]<32||h.Shifts(p))continue;
			vector2 q=(h.px[p],h.py[p]),d=level.Vec2Diff(mo.pos.xy,q);
			if((a.x*d.y-a.y*d.x)*s>=0)continue;
			if(SquadWire.Sees(eye,(q,h.FloorOf(p)+mo.gunheight),1e9)){spot=q;return true;}
		}
		return false;
	}
	void Duck(){
		if(!foe||foe.health<1){Finish("");return;}
		if(!Look())return;
		if(ph==1){
			int r=Move(spot);
			if(r<0){Finish("duck: can't get there");return;}
			if(r!=2)return;
			if(InView()){
				seenx.push(spot.x);seeny.push(spot.y);
				if(++shots>2||!Hide(sqai_impduckm))Finish("duck: still in view, fights");
				return;
			}
			ph=2;nextat=level.time+random(TICRATE,TICRATE*3);SquadAILog.Mob(mo,String.Format("duck: out of your sight, waits %.1f s",(nextat-level.time)*1./TICRATE));
			return;
		}
		if(ph==2){
			mo.vel.xy*=0.6;Turn(mo.AngleTo(foe));
			if(mo.targetinsight&&mo.Distance3D(foe)<4*HDCONST_ONEMETRE){Finish("duck: found, fights");return;}
			if(level.time<nextat)return;
			bool other=Peek();ph=3;
			SquadAILog.Mob(mo,other?"duck: comes out on the other side":"duck: comes out where it went in");
			return;
		}
		if(InView()&&mo.SquadSees(foe)){
			let m=mo;Finish("duck: sees you, throws again");
			m.lasttargetpos=foe.pos;m.SetStateLabel("missile");return;
		}
		if(Move(spot,false)!=1)Finish("duck: over");
		else Turn(mo.AngleTo(foe));
	}
	//---- Mage ----
	bool KeepSpot(){ //nearest spot in the player's sight at the distance it wants, not past the player
		let h=SquadRouteHandler.Get();if(!h||!h.done||!foe)return false;
		double mt=HDCONST_ONEMETRE,lo=sqai_magenear*mt,hi=max(sqai_magefar,sqai_magenear+2)*mt;
		array<int> op;array<double> od;if(h.ReachAs(mo,mo.pos.xy,18*mt,op,od)<0)return false;
		vector3 eye=HDMobBase.SquadEyeOf(foe);vector2 tf=level.Vec2Diff(mo.pos.xy,foe.pos.xy);double fl=max(tf.length(),1);int looks=0;
		bool back=fl<lo;
		for(int i=0;i<op.size();i++){
			int p=op[i];if(h.psz[p]<32||h.Shifts(p))continue;
			vector2 q=(h.px[p],h.py[p]);double d=level.Vec2Diff(q,foe.pos.xy).length();
			if(d<(back?lo+mt:lo)||d>hi)continue;
			vector2 w=level.Vec2Diff(mo.pos.xy,q);
			if(back&&(w dot tf)>w.length()*fl*0.4)continue; //never by running past the player
			if(++looks>120)return false;
			if(SquadWire.Sees(eye,(q,h.FloorOf(p)+mo.height*0.8),1e9)){spot=q;return true;}
		}
		return false;
	}
	void Keep(){
		let ma=MageImp(mo);
		if(!foe||foe.health<1||mo.target&&mo.target!=foe){Finish("");return;}
		if(mo.targetinsight)seenat=level.time;
		else if(level.time-seenat>TICRATE*2){Finish("distance: lost sight of the player");return;}
		if(mo.firefatigue>fatigue)nextat=level.time+int(TICRATE*1.4); //walks on a bit after each throw
		fatigue=mo.firefatigue;
		if(!Look())return;
		int r=Move(spot,false);Turn(mo.AngleTo(foe),20);
		if(r==1&&!(ph&&level.time-t0>TICRATE&&mo.Distance2D(foe)>=(sqai_magenear+1.5)*HDCONST_ONEMETRE&&mo.Distance2D(foe)<=sqai_magefar*HDCONST_ONEMETRE))return;
		if(r<0){ma.squadmgno=level.time+TICRATE*3;Finish("distance: can't get there");return;}
		SquadAILog.Every(mo,"keepat",8,String.Format("distance: far enough, %.1f m from you",mo.Distance2D(foe)/HDCONST_ONEMETRE));
		Finish("");
	}
	//---- Ninja Pirate (pirate.zs) ----
	static bool AtBack(Actor f,vector2 q,double half){vector2 d=level.Vec2Diff(f.pos.xy,q);return Actor.absangle(f.angle,atan2(d.y,d.x))>half;}
	bool StalkSpot(){ //6.5-10 m behind the player's back, same floor, nothing solid between
		let h=SquadRouteHandler.Get();if(!h||!h.done||!foe)return false;
		double mt=HDCONST_ONEMETRE,best=1e9;
		array<int> op;array<double> od;h.rkeep=foe.pos.xy;h.rkeepr=max(0,min(6*mt,mo.Distance2D(foe)-8));
		int from=h.ReachAs(mo,mo.pos.xy,60*mt,op,od,8000);h.rkeepr=0;if(from<0)return false;
		vector3 eye=foe.pos+(0,0,foe.height*0.6);
		for(int i=0;i<op.size();i++){
			int p=op[i];if(h.psz[p]<32||h.Shifts(p)||abs(h.FloorOf(p)-foe.pos.z)>96)continue;
			vector2 q=(h.px[p],h.py[p]);double sd=level.Vec2Diff(foe.pos.xy,q).length();
			if(sd<6.5*mt||sd>10*mt||!AtBack(foe,q,120))continue;
			double c=od[i]-Actor.absangle(foe.angle,atan2(q.y-foe.pos.y,q.x-foe.pos.x))*3;
			if(c>=best||!SquadWire.Sees(eye,(q,h.FloorOf(p)+30),1e9))continue;
			best=c;spot=q;
		}
		return best<1e9;
	}
	void StalkGo(string why){ph=3;mps=7;til=level.time+TICRATE*6;chk=0;goal=(1e9,1e9);mo.SquadRwEnd(HDMobBase.SRW_PAIN);SquadAILog.Mob(mo,"stalks: attacks, "..why);}
	void StalkEnd(string why){NinjaPirate(mo).squadstno=level.time+TICRATE*8;Finish(why);}
	void Stalk(){
		double mt=HDCONST_ONEMETRE;let np=NinjaPirate(mo);
		if(!foe||foe.health<1||mo.target!=foe){Finish("stalks: over");return;}
		if(mo.bfrightened){StalkEnd("stalks: hurt, runs away");return;}
		if(!np.cloaked){if(ph<3)StalkEnd("stalks: no longer cloaked");else Finish("stalks: uncloaks to bite");return;}
		if(!Ready())return;
		double d=mo.Distance2D(foe);
		if(ph<3){
			if(mo.health<hp0)StalkGo("you hit it");
			else if(d<8*mt&&HDMobBase.SquadLooksAt(foe,mo,20)&&mo.CheckSight(foe))StalkGo("you look at it");
			hp0=mo.health;
		}
		if(ph==1){
			if(level.time>=nextat){
				nextat=level.time+TICRATE;
				double sd=level.Vec2Diff(foe.pos.xy,spot).length();
				if((!AtBack(foe,spot,110)||sd<6*mt||sd>11*mt)&&!StalkSpot()){StalkEnd("stalks: no way behind your back");return;}
				if(level.Vec2Diff(seen.xy,foe.pos.xy).length()>2*mt){seen=foe.pos;mo.SquadRwEnd(HDMobBase.SRW_PAIN);chk=0;} //you moved: a fresh way round you
			}
			int r=Move(spot);
			if(r<0)StalkEnd("stalks: no way behind your back");
			else if(r==2){ph=2;til=level.time+int(sqai_piratewait*TICRATE)+TICRATE*4;chk=level.time+int(sqai_piratewait*TICRATE);SquadAILog.Mob(mo,String.Format("stalks: behind you, %.1f m",d/mt));}
			return;
		}
		if(ph==2){
			mo.vel.xy*=0.6;Turn(mo.AngleTo(foe));
			if(d>12*mt||!AtBack(foe,mo.pos.xy,90)){
				if(StalkSpot()){ph=1;til=level.time+TICRATE*20;chk=0;SquadAILog.Every(mo,"again",5,"stalks: you turned or moved off, goes round again");}else StalkGo("no way behind you any more");
				return;
			}
			string why=np.SquadBusy(foe);
			if(why==""&&level.time>=chk)why="waited long enough";
			if(why!="")StalkGo(why);
			return;
		}
		if(d<mo.radius+foe.radius+32){
			let m=mo;StalkEnd("stalks: strikes");m.angle=m.AngleTo(foe);m.lasttargetpos=foe.pos;m.SetStateLabel("melee");return;
		}
		if(Move(foe.pos.xy)<0)StalkEnd("stalks: can't get to you");
	}
}
extend class HDMobBase{
	int squadimphurt; //last hit by a player (SquadImpHandler)
	bool SquadImpHunts(){return target&&target.health>0&&SquadIsPlayer(target)&&IsHostile(target);}
	bool SquadImpUp(){return inpainablesequence(self)&&(pos.z<=floorz||bonmobj)&&!threat&&!InStateSequence(curstate,FindState("pain"))&&!SquadImpPlan.OnFire(self);}
}
class SquadImpHandler:EventHandler{
	override void WorldThingDamaged(WorldEvent e){
		let m=HDMobBase(e.Thing);
		if(m&&e.Damage>0&&m.health>0&&e.DamageSource&&e.DamageSource.player&&e.DamageType!="bleedout"&&e.DamageType!="invisiblebleedout")m.squadimphurt=level.time;
	}
}
extend class FighterImp{
	override void Tick(){
		super.Tick();
		if(!self||health<1||bfriendly||bdormant||isFrozen())return;
		SquadImpTick();
	}
	int squadpcnext,squadpccool,squadpcrel,squadffwas,squaddkat,squadpcopen;string squadpcwhy;bool squadpcin,squadpcaway,squadpcload; //pounce: next plain roll, no leap before, reload key last down; throws seen; duck starts
	double squadlpv,squadlpz,squadlpg; //leap: speed, lift-off, its own gravity (long leaps stay about a metre high)
	bool SquadLeapWay(Actor foe){ //floor all the way to where it touches foe, who may stand closer to a wall than its body fits
		let h=SquadRouteHandler.Get();if(!h||!h.done)return false;
		vector2 d=level.Vec2Diff(pos.xy,foe.pos.xy);double l=d.length(),s=radius+foe.radius;
		if(l<=s)return true;
		vector2 to=pos.xy+d*(1-s/l);
		if(abs(GetZAt(to.x,to.y,0,GZF_ABSOLUTEPOS)-foe.floorz)>maxstepheight)return false;
		int f=h.WalkAs(self,pos.xy,to);
		return f>=0&&!(f&(SquadRouteHandler.LK_DYN|SquadRouteHandler.LK_CLIMB|SquadRouteHandler.LK_DROP));
	}
	bool SquadLeapOk(Actor foe){ //can it jump there: walkable all the way (no ledge, no gap), nothing in the way of its body
		vector2 d=level.Vec2Diff(pos.xy,foe.pos.xy);double l=d.length();if(l<1||abs(foe.pos.z-pos.z)>64||abs(foe.pos.z-foe.floorz)>24)return false;
		if(!SquadLeapWay(foe))return false;
		squadlpv=sqai_imppouncespd*HDCONST_ONEMETRE/TICRATE;
		double t=l/squadlpv,g=min(max(getgravity(),0.1),8*48/(t*t));squadlpg=g;squadlpz=(foe.pos.z-pos.z)/t+g*t*0.5;
		vector2 u=d/l;double zb=pos.z;bool ok=true,nd=bnodropoff;bnodropoff=false;
		for(double k=1;ok&&k<t;k++){
			SetZ(max(zb,zb+squadlpz*k-g*k*k*0.5));
			blockingmobj=null;
			if(!CheckMove(pos.xy+u*squadlpv*k)){ok=blockingmobj==foe;break;}
		}
		SetZ(zb);bnodropoff=nd;
		return ok;
	}
	void SquadPounceTick(){
		double d=target?Distance2D(target)/HDCONST_ONEMETRE:0;
		if(!sqai_imppounce||!SquadImpHunts()||d<4||d>sqai_imppouncem||!targetinsight&&!SquadSees(target)){squadpcin=false;return;} //targetinsight alone drops out whenever it turns while zigzagging
		let p=target.player;
		bool away=absangle(target.angle,target.AngleTo(self))>60,load=false;
		if(p){
			bool rdy=!!(p.weaponstate&WF_WEAPONREADY);
			if(p.cmd.buttons&BT_RELOAD)squadpcrel=level.time;
			load=!rdy&&(squadpcload||squadpcin&&squadpcrel&&level.time-squadpcrel<TICRATE&&p.cmd.buttons&BT_RELOAD);
		}
		if(!squadpcin){squadpcin=true;squadpcaway=away;squadpcload=load;squadpcnext=level.time+int(sqai_imppounceevery*TICRATE);return;}
		string why="";
		if(away&&!squadpcaway)why="you look away";else if(load&&!squadpcload)why="you reload";
		squadpcaway=away;squadpcload=load;
		if(why!=""){if(SquadAI.Roll(sqai_imppounceopen)){squadpcopen=level.time+TICRATE;squadpcwhy=why;}} //rolled once per opening, good for a second: it may be in the middle of a throw
		else if(level.time>=squadpcnext){squadpcnext=level.time+int(sqai_imppounceevery*TICRATE);if(SquadAI.Roll(sqai_imppouncein)){squadpcopen=level.time+TICRATE/2;squadpcwhy="just like that";}}
		if(squadpcopen&&level.time>=squadpcopen){squadpcopen=0;SquadAILog.Every(self,"nopounce",10,"pounce: wanted to, "..squadpcwhy..", but busy or no clear jump");return;}
		if(!squadpcopen||level.time%3)return;
		int k=SquadImpPlan.Of(self);
		if(k>=0&&k!=SquadImpPlan.PI_DUCK&&k!=SquadImpPlan.PI_SIDE||level.time<squadpccool||!SquadImpUp()||bambush||InStateSequence(curstate,FindState("melee"))||InStateSequence(curstate,FindState("lead"))||!SquadLeapOk(target))return; //aiming is no reason to wait, a throw under way is
		squadpcopen=0;why=squadpcwhy;
		squadpccool=level.time+int(sqai_imppouncecool*TICRATE);
		let pl=SquadImpPlan.Go(self,target,SquadImpPlan.PI_POUNCE,10,0);
		pl.ph=1;pl.nextat=level.time+int(sqai_imppouncewarn*TICRATE);
		SetStateLabel("see");frame=4;tics=2;
		A_StartSound(seesound,CHAN_VOICE,pitch:1.4); //the hiss
		SquadAILog.Mob(self,"pounce: warns, "..why);
	}
	void SquadDuckTick(){
		bool threw=firefatigue>squadffwas;squadffwas=firefatigue;
		if(!sqai_impduck){squaddkat=0;return;}
		if(threw&&!squaddkat&&!squadpainp&&SquadImpHunts()&&SquadLooksAt(target,self,8)&&CheckSight(target)&&SquadAI.Roll(sqai_impduckin))squaddkat=level.time+9; //the throw's own frames first
		if(!squaddkat||level.time<squaddkat)return;
		squaddkat=0;
		if(squadpainp||!SquadImpHunts()||!SquadImpUp()||InStateSequence(curstate,FindState("melee")))return;
		let p=SquadImpPlan.Go(self,target,SquadImpPlan.PI_DUCK,12,4.5);
		p.seen=pos;
		if(!p.Hide(sqai_impduckm)){p.Finish("");SquadAILog.Every(self,"noduck",15,"duck: no corner close by, strafes");return;}
		p.ph=1;SetStateLabel("see");
		SquadAILog.Mob(self,"duck: threw, steps out of your sight");
	}
	virtual void SquadImpTick(){SquadPounceTick();SquadDuckTick();}
}
extend class HealerImp{
	array<Actor> squadhlbad; //corpses it couldn't get to or raise
	int squadhlchk,squadbkchk,squadbkno,squadshchk,squadshnext,squadshat,squadhvt,squadfltil;HDMobBase squadshfor,squadflbody;Actor squadshfoe;
	static bool SquadCovers(HDMobBase f,HDMobBase by){ //big enough to hide behind: a Fighter or something bigger
		if(!f||f.health<1||f.bdormant||f.bfriendly!=by.bfriendly||!f.bismonster||f is "HealerImp"||f is "MageImp"||f is "HDBarrel"||f.IsHostile(by)||SquadIsDown(f))return false;
		let n=NinjaPirate(f);if(n&&n.cloaked)return false;
		return f is "FighterImp"||f.SpawnHealth()>=150&&!SquadLadder.IsMarine(f)&&!(f is "Babuin")&&f.height>=40;
	}
	static void SquadFollowCall(HDMobBase by,array<HDMobBase> sent,double reach){ //by has sent others after its target
		array<HealerImp> hs;let it=BlockThingsIterator.Create(by,reach);
		while(it.Next()){
			let m=HealerImp(it.thing);
			if(!m||m.health<1||m.bdormant||m.bambush||m.bfriendly!=by.bfriendly||m.squadpainp&&m.squadpainp.kind<SquadPainPlan.PN_OWN||m.targetinsight||!inpainablesequence(m)||m.Distance3D(by)>reach||hs.Find(m)<hs.size())continue;
			hs.push(m);
		}
		for(int i=0;i<hs.size();i++){
			let m=hs[i];HDMobBase f=null;double bd=1e9;
			for(int j=0;j<sent.size();j++)if(sent[j]&&SquadCovers(sent[j],m)){double d=m.Distance3D(sent[j]);if(d<bd){bd=d;f=sent[j];}}
			if(!f&&SquadCovers(by,m))f=by;
			if(!f)continue;
			m.target=by.target;m.lasttargetpos=by.target.pos;m.bouncecount=0;
			let p=SquadImpPlan.Go(m,by.target,SquadImpPlan.PI_FOLLOW,20,4.5);p.FollowNew(f);
			if(!m.squadpnshoved)m.SetStateLabel("see");
			SquadAILog.Mob(m,"follows: stays behind a "..f.GetClassName().." sent after the player");
		}
	}
	bool SquadShut(vector2 at,vector2 c){ //a Fighter or something bigger stands between at and c
		vector2 u=level.Vec2Diff(at,c);double l=u.length();if(l<1)return false;u/=l;
		let it=BlockThingsIterator.Create(self,sqai_healbodym*2*HDCONST_ONEMETRE);
		while(it.Next()){
			let f=HDMobBase(it.thing);if(!f||f==self||!SquadCovers(f,self))continue;
			vector2 d=level.Vec2Diff(at,f.pos.xy);double al=d dot u;
			if(al>0&&al<l&&abs(d.x*u.y-d.y*u.x)<2*HDCONST_ONEMETRE)return true;
		}
		return false;
	}
	bool SquadCompany(){ //any other living enemy of the player close by
		double r=sqai_healbackm*HDCONST_ONEMETRE;let it=BlockThingsIterator.Create(self,r);
		while(it.Next()){
			let f=HDMobBase(it.thing);
			if(f&&f!=self&&f.health>0&&f.bismonster&&!f.bdormant&&f.bfriendly==bfriendly&&!(f is "HDBarrel")&&!f.IsHostile(self)&&!SquadIsDown(f)&&Distance3D(f)<=r)return true;
		}
		return false;
	}
	void SquadCorpsePick(){
		squadhlchk=level.time+TICRATE+random(0,10);
		let h=SquadRouteHandler.Get();if(!h||!h.done)return;
		double r=sqai_healbodym*HDCONST_ONEMETRE;
		array<int> op;array<double> od;
		bool walked=false;Actor got=null;double gl=0;
		let fp=SquadImpPlan(squadpainp);Actor want=fp&&fp.kind==SquadImpPlan.PI_FOLLOW?fp.body:null; //the one it followed comes first
		array<Actor> cs;let it=BlockThingsIterator.Create(self,r);
		while(it.Next()){
			let c=it.thing;
			if(!c||c.health>0||!c.bcorpse||!c.FindState("raise")||c.tics>=0&&!c.curstate.bCanRaise||!c.CanResurrect(self,true)||!CanResurrect(c,false)||Heat.GetAmount(c)>=50||Distance3D(c)>r||squadhlbad.Find(c)<squadhlbad.size())continue;
			cs.push(c);
		}
		if(!cs.size()||h.ReachAs(self,pos.xy,r*2,op,od)<0)return;
		double nr=target&&SquadAI.Known(lasttargetpos)?sqai_healbodynear*HDCONST_ONEMETRE:0; //not close to where it knows the player, unless it is on its own
		if(nr>0&&!SquadCompany())nr=0;
		vector2 at=lasttargetpos.xy;double own=nr>0?level.Vec2Diff(at,pos.xy).length()-HDCONST_ONEMETRE:0;
		for(int i=0;i<cs.size();i++){
			let c=cs[i];
			if(got&&(got==want||c!=want&&c.SpawnHealth()<got.SpawnHealth()))continue;
			int p=h.Near(c.pos.xy);
			if(p<0||h.rst[p]!=h.rid+1||abs(h.FloorOf(p)-c.pos.z)>maxstepheight*2)continue;
			if(got&&c!=want&&c.SpawnHealth()==got.SpawnHealth()&&h.rg[p]>=gl)continue;
			bool taken=false;let ti=ThinkerIterator.Create("SquadImpPlan");SquadImpPlan q;
			while(q=SquadImpPlan(ti.Next()))if(q.kind==SquadImpPlan.PI_CORPSE&&q.body==c&&q.mo&&q.mo!=self){taken=true;break;}
			if(taken)continue;
			if(nr>0&&(level.Vec2Diff(at,c.pos.xy).length()<nr||h.ReachNear(p,at,min(nr,own)))&&!SquadShut(at,c.pos.xy)){SquadAILog.Every(self,"corpsenear",15,"corpse: leaves a dead "..c.GetClassName()..", too close to the player");continue;}
			got=c;gl=h.rg[p];
		}
		if(!got)return;
		let p=SquadImpPlan.Go(self,target,SquadImpPlan.PI_CORPSE,30,3.5);p.body=got;
		SquadAILog.Mob(self,String.Format("corpse: goes for a dead %s, %.1f m to walk",got.GetClassName(),gl/HDCONST_ONEMETRE));
	}
	void SquadBackPick(){
		squadbkchk=level.time+18;
		let p=SquadImpPlan.Go(self,target,SquadImpPlan.PI_BEHIND,1e6,4);
		if(p.Behinds()){p.ph=1;p.nextat=level.time+18;SquadAILog.Every(self,"back",10,"stays behind: gets behind a "..p.frd.GetClassName());return;}
		//friends close by but no room behind them: fights beside them
		bool any=false;let it=BlockThingsIterator.Create(self,sqai_healbackm*HDCONST_ONEMETRE);
		while(it.Next()){let f=HDMobBase(it.thing);if(f&&f!=self&&Distance3D(f)<=sqai_healbackm*HDCONST_ONEMETRE&&SquadCovers(f,self)){any=true;break;}}
		if(any||level.time<squadbkno){p.Finish("");squadbkchk=level.time+TICRATE*2;SquadAILog.Every(self,"beside",15,any?"stays behind: friends near, no room behind them, fights":"no friends: hid a moment ago, fights");return;}
		squadbkno=level.time+int((sqai_healhide+15)*TICRATE); //then 15 s of fighting before it runs again
		if(!p.Hide(25)){p.Finish("no friends: nowhere to run, fights");return;}
		p.kind=SquadImpPlan.PI_HIDE;p.ph=1;p.mps=4.5;p.til=level.time+int(sqai_healhide*TICRATE);
		SquadAILog.Mob(self,"no friends: runs out of your sight");
	}
	//the spot in front of f that a ball should fly to
	static vector3 SquadGuardSpot(Actor f,Actor foe,double m){
		vector2 u=level.Vec2Diff(f.pos.xy,foe.pos.xy);double l=max(u.length(),1);
		return level.Vec3Offset(f.pos,(u/l*min(m*HDCONST_ONEMETRE+f.radius,l*0.5),f.height*0.5-10));
	}
	bool SquadBallWay(vector3 to){ //room for the whole ball all the way
		vector3 a=pos+(0,0,gunheight+10);to.z+=10;vector2 s=Actor.RotateVector(level.Vec2Diff(a.xy,to.xy).unit(),90)*18;
		return SquadWire.Sees(a,to,1e9)&&SquadWire.Sees(a+(s,0),to+(s,0),1e9)&&SquadWire.Sees(a-(s,0),to-(s,0),1e9);
	}
	void SquadShieldPick(){
		squadshchk=level.time+5;
		if(!SquadImpUp()||InStateSequence(curstate,FindState("heal"))||InStateSequence(curstate,FindState("melee"))||InStateSequence(curstate,FindState("missile"))||InStateSequence(curstate,FindState("missile2")))return;
		double mt=HDCONST_ONEMETRE,r=sqai_healshieldm*mt,best=1e9;HDMobBase got=null;Actor gf=null;string why="";
		for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i])continue;
			let pl=players[i].mo;if(!pl||pl.health<1||!IsHostile(pl))continue;
			let it=BlockThingsIterator.Create(self,r);
			while(it.Next()){
				let f=HDMobBase(it.thing);
				if(!f||f==self||f.health<1||!f.bismonster||f.bfriendly!=bfriendly||f.bdormant||f is "HDBarrel"||f.IsHostile(self))continue;
				double d=Distance3D(f);if(d>r)continue;
				bool hurt=f.squadimphurt&&level.time-f.squadimphurt<TICRATE,rush=false;
				if(!hurt){
					int k=SquadImpPlan.Of(f);
					vector2 to=level.Vec2Diff(f.pos.xy,pl.pos.xy);double l=max(to.length(),1);
					rush=k==SquadPainPlan.PN_CHARGE||k==SquadImpPlan.PI_POUNCE||f.target==pl&&l<12*mt&&((f.vel.xy dot to)/l)>3*mt/TICRATE;
				}
				if(!hurt&&!rush)continue;
				double c=d+(hurt?0:1e5);
				if(c>=best||!pl.CheckSight(f)||!SquadBallWay(SquadGuardSpot(f,pl,1.2)))continue;
				best=c;got=f;gf=pl;why=hurt?"was hurt":"charges you";
			}
		}
		if(!got)return;
		squadshfor=got;squadshfoe=gf;squadshat=level.time;squadshnext=level.time+int(sqai_healshieldsecs*TICRATE);
		SetStateLabel("missile2");
		SquadAILog.Mob(self,String.Format("shield: for a %s that %s, %.1f m off",got.GetClassName(),why,Distance3D(got)/mt));
	}
	bool SquadShieldThrow(){ //missile2's ball: true = it went to a friend, not at its target
		let f=squadshfor;let e=squadshfoe;squadshfor=null;squadshfoe=null;
		if(!f||f.health<1||!e||level.time-squadshat>TICRATE)return false; //an older throw that pain cut short
		let b=SquadShieldBall(Spawn("SquadShieldBall",pos+(AngleToVector(AngleTo(f),4),gunheight),ALLOW_REPLACE));
		if(!b)return true;
		b.target=self;b.guard=f;b.foe=e;b.angle=AngleTo(f);
		b.vel=level.Vec3Diff(b.pos,SquadGuardSpot(f,e,1.2)).unit()*b.speed;
		return true;
	}
	void SquadHover(){ //the balls that cover a raise
		int n=sqai_healhovern;double mt=HDCONST_ONEMETRE;
		bool know=target&&target.health>0&&SquadAI.Known(lasttargetpos);
		double a=know?HDMath.AngleTo(pos.xy,lasttargetpos.xy):angle;int got=0;
		for(int i=0;i<n;i++){
			double b=know?a+(i-(n-1)*0.5)*50:a+i*360./n;
			vector3 q=level.Vec3Offset(pos,(AngleToVector(b,mt+radius),height*0.5-6));
			if(!level.IsPointInLevel(q)||!SquadWire.Sees(pos+(0,0,height*0.5),q,1e9))continue;
			let s=SquadShieldBall(Spawn("SquadShieldBall",q,ALLOW_REPLACE));if(!s)continue;
			s.target=self;
			if(!s.TestMobjLocation()){s.Destroy();continue;} //no room there
			s.hover=true;s.healer=self;s.home=q;s.angle=b;s.vel=(AngleToVector(b),0);got++;
		}
		SquadAILog.Mob(self,String.Format("raise: %d hover balls %s",got,know?"on your side":"round it"));
	}
	override Actor HealNearbyCorpse(double healradius){
		if(!sqai_healcover||sqai_healhovern<1||bfriendly){let c=super.HealNearbyCorpse(healradius);if(c)SquadAILog.Mob(self,"raise: raises a "..c.GetClassName());return c;}
		if(level.time<squadhvt)return null; //still throwing them
		if(!squadhvt||level.time-squadhvt>20){
			bool any=false;let it=BlockThingsIterator.Create(self,healradius);
			while(it.Next())if(HDMobBase.CanHealThis(self,it.thing,healradius)){any=true;break;}
			if(!any)return null;
			if(SquadAI.Roll(sqai_healcoverin)){
				squadhvt=level.time+10;SquadHover();
				vel.xy=(0,0);frame=6;tics=10;return null;
			}
		}
		let c=super.HealNearbyCorpse(healradius);
		if(c){squadhvt=0;SquadAILog.Mob(self,"raise: raises a "..c.GetClassName());}
		return c;
	}
	override void SquadImpTick(){
		if(level.time<squadhvt)vel.xy=(0,0);
		int k=SquadImpPlan.Of(self);
		bool sees=SquadImpHunts()&&targetinsight,up=SquadImpUp()&&!InStateSequence(curstate,FindState("heal"))&&level.time>=squadhvt;
		if(sees&&up&&sqai_healback&&(k<0||k==SquadImpPlan.PI_CORPSE||k==SquadImpPlan.PI_FOLLOW)&&level.time>=squadbkchk&&!InStateSequence(curstate,FindState("missile"))&&!InStateSequence(curstate,FindState("missile2"))&&!InStateSequence(curstate,FindState("melee")))SquadBackPick();
		if(squadflbody){
			if(level.time>=squadfltil||sees)squadflbody=null;
			else if(!squadpainp&&up&&squadflbody.health>0&&target&&SquadCovers(squadflbody,self)){
				let q=SquadImpPlan.Go(self,target,SquadImpPlan.PI_FOLLOW,20,4.5);q.FollowNew(squadflbody);
				SquadAILog.Mob(self,"follows: the "..squadflbody.GetClassName().." again");squadflbody=null;
			}
		}
		let p=SquadImpPlan(squadpainp);
		if(sqai_healshield&&level.time>=squadshnext&&level.time>=squadshchk&&up&&(!squadpainp||p&&(p.kind==SquadImpPlan.PI_BEHIND&&p.ph==2||p.kind==SquadImpPlan.PI_CORPSE||p.kind==SquadImpPlan.PI_FOLLOW)))SquadShieldPick();
		if(sqai_healbody&&up&&(!squadpainp||p&&p.kind==SquadImpPlan.PI_FOLLOW&&p.ph==3)&&!targetinsight&&(!target||SquadIsPlayer(target))&&!(bambush&&!target)&&level.time>=squadhlchk)SquadCorpsePick();
	}
}
extend class MageImp{
	vector3 squadmgseen;int squadmgat,squadmgno,squadmgvol,squadmgnext;bool squadmgsent; //where and when it last saw the player; volleys at that spot
	override void SquadImpTick(){
		if(!SquadImpHunts())return;
		double mt=HDCONST_ONEMETRE;
		if(targetinsight){
			squadmgseen=lasttargetpos;squadmgat=level.time;squadmgvol=0;squadmgsent=false;
			if(!sqai_magekeep||squadpainp||level.time<squadmgno||!SquadImpUp()||!InStateSequence(curstate,FindState("see"))&&!InStateSequence(curstate,FindState("roam")))return;
			double d=Distance2D(target)/mt;
			if(d>=sqai_magenear&&d<=max(sqai_magefar,sqai_magenear+2)+1)return;
			squadmgno=level.time+TICRATE;
			let p=SquadImpPlan.Go(self,target,SquadImpPlan.PI_KEEP,8,3.5);
			if(!p.KeepSpot()){squadmgno=level.time+TICRATE*3;p.Finish("");SquadAILog.Every(self,"keep",15,"distance: no room, stands and fights");return;}
			p.ph=1;
			SquadAILog.Every(self,"keep",8,String.Format("distance: %s, %.1f m from you",d<sqai_magenear?"backs off":"comes closer",d));
			return;
		}
		if(!sqai_mageflush||!squadmgat||squadpainp||level.time<squadmgnext||squadmgvol>2)return;
		int gone=level.time-squadmgat;
		if(gone<sqai_mageflushsecs*TICRATE||gone>(sqai_mageflushsecs+15)*TICRATE)return;
		squadmgnext=level.time+5;
		if(firefatigue>=HDCONST_MAXFIREFATIGUE||stamina>5||!SquadImpUp()||!InStateSequence(curstate,FindState("see"))&&!InStateSequence(curstate,FindState("roam")))return;
		if(level.Vec3Diff(squadmgseen,target.pos).length()>8*mt||CheckSight(target))return;
		squadmgnext=level.time+TICRATE*3;squadmgvol++;
		lasttargetpos=squadmgseen;lasttargetdist=level.Vec3Diff(pos,squadmgseen).length();angle=HDMath.AngleTo(pos.xy,squadmgseen.xy);
		if(!squadmgsent){squadmgsent=true;SquadSides();}
		SquadAILog.Mob(self,String.Format("flush: homing fireballs at where it last saw you, %.1f m off",lasttargetdist/mt));
		if(lasttargetdist>640)SetStateLabel("missile3");else SetStateLabel("missile2");
	}
	void SquadSides(){
		double r=20*HDCONST_ONEMETRE;array<HDMobBase> no;
		for(int n=0;n<sqai_mageflushn;){
			FighterImp best=null;double bd=r;
			let it=BlockThingsIterator.Create(self,r);
			while(it.Next()){
				let f=FighterImp(it.thing);
				if(!f||f is "HealerImp"||f is "MageImp"||f.health<1||f.bfriendly||f.bdormant||f.bambush||f.squadpainp||f.targetinsight||!f.SquadImpUp()||no.Find(f)<no.size())continue;
				double d=Distance3D(f);if(d<=bd){bd=d;best=f;}
			}
			if(!best)return;
			no.push(best);
			let p=SquadImpPlan.Go(best,target,SquadImpPlan.PI_SIDE,20,4.5);p.seen=squadmgseen;
			if(!p.Side(self)){p.Finish("");continue;}
			n++;p.ph=1;best.target=target;best.lasttargetpos=squadmgseen;best.bouncecount=0;
			best.SetStateLabel("see");
			SquadAILog.Mob(best,"flush: goes round to where the Mage last saw you");
		}
	}
}
//HD's shield ball with other flying: in front of a friend (then on toward the player), or hovering by a Healer that raises a corpse
class SquadShieldBall:ShieldImpBall{
	default{hdfireball.firefatigue 0;}
	HDMobBase guard;Actor foe;bool there;double along; //the friend, who it shields against, reached the spot in front of it
	bool hover;HealerImp healer;vector3 home,off;
	override bool CanCollideWith(Actor o,bool passive){ //lets its own side and their shots through
		if(!bmissile||!target||!o)return super.CanCollideWith(o,passive);
		if(o==target||o is "ShieldImpBall")return false;
		if(o.bismonster&&!o.IsHostile(target))return false;
		if(o.bmissile&&o.target&&!o.target.player&&!o.target.IsHostile(target))return false;
		return super.CanCollideWith(o,passive);
	}
	override int DamageMobj(Actor inflictor,Actor source,int damage,Name mod,int flags,double angle){
		if(source&&target&&!source.player&&!source.IsHostile(target))return 0; //its own side's blasts don't use it up
		if(bmissile&&target)SquadAILog.Every(target,"ballhit",1,String.Format("%s: ball stops a hit from %s",hover?"raise":"shield",source&&source.player?"you":source?""..source.GetClassName():"something"));
		return super.DamageMobj(inflictor,source,damage,mod,flags,angle);
	}
	void SquadSteer(){
		if(!bmissile)return;
		if(hover){
			if(!healer||healer.health<1||level.time>healer.squadhvt+3&&!healer.InStateSequence(healer.curstate,healer.FindState("heal"))){SetStateLabel("fade");return;}
			if(!off.x||!(GetAge()%12))off=(frandom(-13,13),frandom(-13,13),frandom(-6,6));
			vector3 d=level.Vec3Diff(pos,home+off);
			vel=d.length()>1?d.unit()*min(d.length()*0.15,1.2):(0.1,0,0);
			savedvel=vel.xy;return;
		}
		if(GetAge()>TICRATE*8){SetStateLabel("fade");return;}
		if(!guard||guard.health<1||!foe){savedvel=vel.xy;return;} //flies on as it is
		if(there)along+=0.16;
		vector3 d=level.Vec3Diff(pos,HealerImp.SquadGuardSpot(guard,foe,1.2+along));
		double l=d.length();if(l<32&&!there){there=true;SquadAILog.Mob(target,"shield: ball is in front of the "..guard.GetClassName());}
		double s=max(speed,guard.vel.xy.length()+4);
		vel=l>0.5?d/l*min(s,max(l*0.5,1)):(0.1,0,0);
		savedvel=vel.xy;
	}
	states{
	spawn:
		BAL1 A 0 nodelay{A_StartSound("imp/attack",CHAN_VOICE);savedvel=vel.xy;}
	fly:
		BAL1 AABB 1 bright SquadSteer();
		loop;
	fade:
		BAL1 A 0{bmissile=false;bshootable=false;vel=(0,0,0);A_StopSound(CHAN_BODY);}
		BAL1 CCDDEE 2 bright A_FadeOut(0.16);
		stop;
	}
}
