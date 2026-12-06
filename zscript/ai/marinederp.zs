// Squad Tactics DERP kicks and DERP rush (mixed in by SquadQuickReact)
mixin class SquadDerp{
	//enemy DERP within 1.5 m and in sight: kick it (state squadkick). Alone: 1 in 2 kills it, flies 6-10 m.
	//Another kicking marine within 10 m: always kills it, and 1 in 2 passes it to the furthest one, who passes it to
	//the furthest from him (can be the first), who kicks it 6-10 m on.
	actor squadkickd; //DERP to kick (alive, or a passed wreck)
	int squadkickstep; //0 own kick, 1 first catch, 2 last catch
	actor squadkickfrom; //who passed it
	int squadkickat; //catch: level.time to start the wind-up
	//SquadRushHandler checks every 4 tics for marines within 1.5 m of each DERP: works from any state but these
	static const statelabel SQUADNOKICK[]={"reload","reloadmag","reloadgl","reloadrl","reloadrlloop","reloadsg","reloadsgloop","reloadsg2","reloadsgend","reloadssg","reloadzm66","reloadthunder","chamber","chambersg","loadamag","pain","falldown","death","raise","ungib","squadkick","squadkickwait","squadshove"};
	override void SquadDerpNear(actor d){
		if(squadselfish||health<1||d.health<1||d.bfriendly==bfriendly||distance3d(d)>sqai_kickr*HDCONST_ONEMETRE||!checksight(d))return;
		if(SquadDerpShoot(d))return; //adaptation: bullets or explosives for this one, no kick
		for(int i=0;i<SQUADNOKICK.size();i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return;
		squadkickd=d;squadkickstep=0;squadkickfrom=null;
		setstatelabel("squadkick");
	}
	override void SquadDerpCatch(actor d,int step,actor from,int at){
		squadkickd=d;squadkickstep=step;squadkickfrom=from;squadkickat=at;
		setstatelabel("squadkickwait");
	}
	//picked by SquadRushHandler to run at a DERP that targets someone else: flat out until the 1.5 m kick check fires (10 s cap)
	actor squadderpgo;
	int squadderpgotil;
	override actor SquadDerpRushing(){return squadderpgo;}
	override void SquadDerpRush(actor d){
		squadderpgo=d;squadderpgotil=level.time+int(sqai_derprushtime*TICRATE);
		if(squadholdtil>0)squadholdtil=-1;
		if(!target||target.health<1)target=d; //idle: HD's chase drops a targetless mob back to spawn
		for(int i=0;i<SQUADNOKICK.size();i++)if(InStateSequence(curstate,ResolveState(SQUADNOKICK[i])))return; //reloads etc. finish first
		setstatelabel("see"); //wake / break off an attack now
	}
	bool SquadDerpRunAt(int flags,double speedmult){
		let d=squadderpgo;
		if(!d)return false;
		if(d.health<1||level.time>=squadderpgotil||health<1||(d.player&&distance3d(d)<=2*HDCONST_ONEMETRE)){squadderpgo=null;return false;} //player rush: done at 2 m
		double sm=(self is "VulcanetteMarine")?1.:1.7; //max allowed: HD's hurry (shotgun roam2 asks 0.6); Vulcanette marines never sprint (only sent on a frag kamikaze)
		vector2 to=level.Vec2Diff(pos.xy,d.pos.xy);
		double l=max(to.length(),1.);
		to/=l;
		bool straight=CheckMove(pos.xy+to*min(l,radius+8));
		movepos.xy=d.pos.xy;
		actor tg=target;vector3 lp=lasttargetpos;
		target=d; //HD's path check only lets a mob push into its target: else the DERP itself blocks wide marines at about 2.4 m
		super.A_HDChase("squadnomelee",null,flags|CHF_DONTCHANGEMOVEPOS|(straight?CHF_DONTMOVE:0),sm);
		if(tg&&tg!=d){target=tg;lasttargetpos=lp;}
		if(straight){ //clear line: straight at it (HD's walk zig-zags at a target in view); blocked = HD's walk steers round
			vel.xy=to*min(vel.xy.length()+speed*sm*0.16,speed*sm*0.17); //HD's own push per chase call, capped at its measured run (4.6 units/tic at speed 16, 1.7x)
			A_FaceMovementDirection(0,20,20);
		}
		squadwndknown=lasttargetpos;
		return true;
	}
	//furthest kicking marine on its side within 10 m and in sight (the kick state comes with this mixin)
	actor SquadKickMate(){
		actor best=null;double bd=0;
		let it=BlockThingsIterator.Create(self,sqai_passr*HDCONST_ONEMETRE);
		while(it.Next()){
			let a=it.thing;
			if(a==self||a.health<1||a.bfriendly!=bfriendly||!a.FindState("squadkick")||(a is "HDMobBase"&&HDMobBase(a).squadselfish))continue;
			double dd=distance3d(a);
			if(dd>sqai_passr*HDCONST_ONEMETRE||dd<=bd||!checksight(a))continue;
			best=a;bd=dd;
		}
		return best;
	}
	void SquadKickIt(){
		let d=squadkickd;int step=squadkickstep;let from=squadkickfrom;
		squadkickd=null;squadkickstep=0;squadkickfrom=null;
		if(d==squadderpgo)squadderpgo=null; //got there: the handler picks again if it still targets someone
		if(!d||(!step&&d.health<1)||distance3d(d)>sqai_kickr*HDCONST_ONEMETRE+HDCONST_ONEMETRE*(step?1.5:0.5)){ //it crawled off during the wind-up, or the pass bounced past (catches get 1 m more)
			A_StartSound("misc/fwoosh",CHAN_WEAPON,CHANF_OVERLAP,0.3);
			return;
		}
		A_StartSound("weapons/smack",CHAN_WEAPON,CHANF_OVERLAP);
		if(pos.z<=floorz+1||bonmobj)vel=(0,0,sqrt(2*max(GetGravity(),0.01)*HDCONST_ONEMETRE*0.5)); //hop half a metre in place as the DERP flies (v = sqrt(2 g h))
		actor to=step<2?SquadKickMate():null;
		if(!step){
			if((to||SquadAI.Roll(sqai_kickkill))&&d.health>0)d.DamageMobj(self,self,d.health+1,"bashing",DMG_FORCED|DMG_NO_FACTOR|DMG_NO_ARMOR);
			if(to&&!SquadAI.Roll(sqai_kickpass))to=null; //1 in 2: no passing, just the kick
		}
		double g=max(d.GetGravity(),0.01);
		if(to){ //pass: lands half a metre short of the catcher, who winds up to meet it
			vector2 dir=to.pos.xy-d.pos.xy;
			double len=max(dir.length()-HDCONST_ONEMETRE*0.5,HDCONST_ONEMETRE);
			dir=dir.unit();
			double v=sqrt(len*g/sin(60));
			d.vel=(dir*v*cos(30),v*sin(30));
			HDMobBase(to).SquadDerpCatch(d,step+1,self,level.time+int(v/g)-6); //flight time = 2 v sin30 / g, wind-up 6 tics
			return;
		}
		//kick away 6-10 m: own kick away from the kicker, last catch onward from the passer
		vector2 dir=d.pos.xy-(from?from.pos.xy:pos.xy);
		dir=dir==(0,0)?Actor.AngleToVector(angle):dir.unit();
		//30 degree arc that lands 6-10 m out (flight = v^2 sin60 / g), SQUADKICKFLY of it in the air, the rest slides
		double v=sqrt(frandom(sqai_kickdist0,sqai_kickdist1)*HDCONST_ONEMETRE*SQUADKICKFLY*g/sin(60));
		d.vel=(dir*v*cos(30),v*sin(30));
	}
	const SQUADKICKFLY=0.77; //measured: landing slide adds about 30% (1.0 gave 8-13 m)
	states{
	squadkickwait: //catching a passed DERP: watch it come, wind up 6 tics before it lands
		#### A 1{
			A_Face(squadkickd,30,30);
			if(!squadkickd||level.time>=squadkickat)setstatelabel("squadkick");
		}
		loop;
	squadkick: //HD's own kick frames (mob.zs meleekick)
		#### B 3 A_Face(squadkickd,30,30);
		#### C 3 A_Face(squadkickd,30,30);
		#### A 6 SquadKickIt();
		#### A 0 setstatelabel("see");
	}
}
