//HERP laser sight (sqai_herplaser): along the gun, without its recoil. On as long as the HERP is switched on (sqai_herplaseralways), else only
//while it has a target, hostile ones then for a player only. Hostile ones red, an engineer's orange; a player's HERP has the colour of that
//player's own laser. Solid beam, on in FADEIN tics, gone in FADEOUT tics. Nothing in the game reads it.
extend class HERPBot{
	SquadHerpLaser squadlaser;
	//called every tic from Tick (build.py HERP)
	void SquadLaserTick(){
		if(squadlaser||!SquadLaserShows())return;
		squadlaser=SquadHerpLaser(Spawn("SquadHerpLaser",pos,ALLOW_REPLACE));
		if(squadlaser){squadlaser.herp=self;squadlaser.la=squadlaser.guna=angle;squadlaser.lp=pitch;}
	}
	//by its states: one that ran dry or was switched off can keep its last target
	bool SquadLaserFights(){
		return health>0&&target
			&&(InStateSequence(curstate,ResolveState("ready"))||InStateSequence(curstate,ResolveState("shoot"))||InStateSequence(curstate,ResolveState("swapmag")));
	}
	bool SquadLaserShows(){
		if(!sqai_herplaser||health<1)return false;
		if(sqai_herplaseralways&&bnobouncesound&&battery>0 //+nobouncesound = switched on
			&&!InStateSequence(curstate,ResolveState("off"))&&!InStateSequence(curstate,ResolveState("nopower")))return true;
		return target&&(bfriendly||target.player)&&SquadLaserFights();
	}
	//colour on this screen: beam frame, dot core/glow/outer, beam; false = this viewer hides other players' lasers
	bool, int, int, int, int, int SquadLaserLook(){
		int pick=0,rgb=0,fr=0;bool show=true;
		if(squaddrm)fr=pick=SquadHerpLaser.ORANGE;
		else if(bfriendly){
			PlayerInfo me=players[consoleplayer],ow=master&&master.player?master.player:me;
			int oc=ow==me?0:CVar.GetCVar('sqai_laserothercol',me).GetInt();
			show=ow==me||CVar.GetCVar('sqai_laserothers',me).GetBool();
			if(oc>0){pick=oc-1;rgb=CVar.GetCVar('sqai_laserothercustom',me).GetInt();}
			else{pick=CVar.GetCVar('sqai_lasercolor',ow).GetInt();rgb=CVar.GetCVar('sqai_lasercustom',ow).GetInt();}
			pick=clamp(pick,0,SquadLaserDot.RAINBOW);
			if(pick==SquadLaserDot.RAINBOW)rgb=SquadLaserDot.Hue(level.maptime);
			fr=pick<SquadLaserDot.CUSTOM?pick:SquadLaserDot.CANVASFRAME+(ow.mo?ow.mo.PlayerNumber():0); //that player's own beam skin
		}
		int cc,cg,co,cb;[cc,cg,co,cb]=SquadLaserDot.Cols(pick,rgb);
		return show,fr,cc,cg,co,cb;
	}
}
//HD's own scan dot is a red blood sprite: with another laser colour a glow of that colour takes its place, on in the same tics
extend class HERPScanDot{
	//called every tic from Tick (build.py HERP)
	void SquadDotColour(){
		let h=HERPBot(master);if(!h)return;
		bool show;int fr=0,cc,cg,co,cb;
		if(sqai_herplaser)[show,fr,cc,cg,co,cb]=h.SquadLaserLook();
		sprite=GetSpriteIndex(fr?"TNT1":"BLOD");
		if(!fr||stamina<1)return;
		vector3 o=level.Vec3Diff(pos,h.pos);
		double l=o.length();if(l>1)o*=1.5/l; //just off the wall
		A_SpawnParticle(cc,SPF_FULLBRIGHT,1,3,0,o.x,o.y,o.z);
		A_SpawnParticle(cg,SPF_FULLBRIGHT,1,6,0,o.x,o.y,o.z,startalphaf:0.5);
	}
}
//sits on the dot, owns the beam pieces
class SquadHerpLaser:Actor{
	const FADEIN=4.;
	const FADEOUT=35.;
	const ORANGE=4; //SquadLaserDot colour number, red is 0
	const GUNZ=6.; //where its bullets leave
	const GUNFWD=9.;
	const LENSUP=11.5;
	const LENSFWD=6.;
	const TURN=1.5; //degrees a tic
	HERPBot herp;
	double glow; //0-1
	double la,lp,guna; //where the laser points, the gun's angle a tic ago
	array<SquadSnBeam> beam;
	SquadSmokeSpans smk;
	vector3 olddot;bool haddot;
	default{+nointeraction +noblockmap +notonautomap radius 1;height 1;}
	void Cut(int n){while(beam.size()>n){int k=beam.size()-1;if(beam[k])beam[k].destroy();beam.delete(k);}}
	override void OnDestroy(){Cut(0);super.OnDestroy();}
	override void Tick(){
		super.Tick();
		if(bdestroyed)return;
		if(!herp){destroy();return;} //picked up or gone
		glow=herp.SquadLaserShows()?min(1.,glow+1./FADEIN):glow-1./FADEOUT;
		if(glow<=0.001){destroy();return;}
		Steady();
		Draw();
	}
	//stays put while the gun fires and kicks, turns to the target as fast as the gun does (HD's A_FaceTarget in "aim"), turns along with the
	//gun once that looks elsewhere. Without a target it follows the gun: that scans 3 degrees every other tic, half the gap a tic makes it smooth
	void Steady(){
		let t=herp.target;
		if(herp.SquadLaserFights()){
			if(herp.InStateSequence(herp.curstate,herp.ResolveState("aim"))){
				vector2 d=herp.Vec2To(t);
				la+=clamp(deltaangle(la,atan2(d.y,d.x)),-TURN,TURN);
				lp+=clamp(-atan2(t.pos.z+t.height-4-herp.pos.z-herp.height*0.5,d.length())-lp,-TURN,TURN);
			}
		}else if(herp.SquadLaserShows()){
			double da=deltaangle(la,herp.angle),dp=herp.pitch-lp;
			double ma=max(TURN,abs(da)*0.5),mp=max(TURN,abs(dp)*0.5);
			la+=clamp(da,-ma,ma);lp+=clamp(dp,-mp,mp);
		}else la+=deltaangle(guna,herp.angle);
		guna=herp.angle;
	}
	//the red pixel at the front of its head, where the beam starts. The sprite is a flat picture turned to the viewer, so the spot is taken
	//from the picture for the side being shown (LENSUP / side: pixels from the sprite's origin); in a netgame every machine needs the same spot
	vector3 Lens(){
		double up=LENSUP*herp.scale.y;
		actor cam=players[consoleplayer].camera;
		if(multiplayer||!cam)return level.Vec3Offset(herp.pos,(Actor.AngleToVector(herp.angle,LENSFWD),up));
		vector2 d=herp.Vec2To(cam);
		double rel=abs(deltaangle(herp.angle,atan2(d.y,d.x))),side;
		if(rel<22.5)side=-0.5;
		else if(rel<67.5||(rel>=112.5&&rel<157.5))side=2.5;
		else if(rel<112.5)side=11;
		else side=0; //from behind
		vector2 right=Actor.AngleToVector(cam.angle-90,1);
		if(side>0&&(Actor.AngleToVector(herp.angle,1) dot right)<0)side=-side; //head points to the left of the screen
		return level.Vec3Offset(herp.pos,(right*(side*herp.scale.x),up));
	}
	void Draw(){
		FLineTraceData t;
		herp.LineTrace(la,16384,lp,0,GUNZ,data:t);
		vector3 g=Lens();
		vector3 d=level.Vec3Diff(g,t.HitLocation);
		double l=d.length();
		if(l<4||t.Distance<=GUNFWD){Cut(0);haddot=false;return;}
		vector3 u=d/l;
		bool show;int fr,cc,cg,co,cb;[show,fr,cc,cg,co,cb]=herp.SquadLaserLook();
		//viewer: thermal = no laser
		actor cam=players[consoleplayer].camera;
		vector3 eye=g;
		double al=show?glow:0.;
		if(cam){
			eye=SquadSnBeam.CamEye(cam,true);
			let nv=PortableLiteAmp(cam.FindInventory("PortableLiteAmp"));
			if(nv&&nv.worn&&nv.squadthermon)al=0;
		}
		//piece layout as for the sniper marine's beam: same on every co-op machine
		let lc=SquadSnBeam.LayoutCam(g,herp.target);
		vector3 leye=lc?SquadSnBeam.CamEye(lc):g;
		double bl=l-1.5,sum=0;
		array<double> segs;
		while(sum<bl&&segs.size()<SquadSnBeam.MAXPIECES){
			double sl=max(0.5,SquadSnBeam.LENFAC*level.Vec3Diff(leye,level.Vec3Offset(g,u*sum)).length());
			if(segs.size()==SquadSnBeam.MAXPIECES-1)sl=max(sl,bl-sum);
			segs.push(sl);sum+=sl;
		}
		double fit=sum>0?bl/sum:1.,s0=0,ba=atan2(u.y,u.x),bp=-asin(clamp(u.z,-1,1));
		Cut(segs.size());
		for(int i=0;i<segs.size();i++){
			double sl=segs[i]*fit;
			vector3 q=level.Vec3Offset(g,u*(s0+sl*0.5));
			s0+=sl;
			let b=i<beam.size()?beam[i]:null;bool fresh=!b;
			if(!b){
				b=SquadSnBeam(Spawn("SquadSnBeam",q,ALLOW_REPLACE));
				if(i<beam.size())beam[i]=b;else beam.push(b);
			}else b.SetOrigin(q,true);
			b.angle=ba;b.pitch=bp;b.frame=fr;
			b.bInterpolateAngles=true;if(fresh)b.ClearInterpolation(); //pieces turn along with the beam between tics
			b.scale=(sl,sl)/SquadSnBeam.MODELLEN;
			b.alpha=al;
		}
		if(!smk)smk=new("SquadSmokeSpans");
		if(al>0){smk.Find(g,u,l);smk.Glow(g,t.HitLocation,g,t.HitLocation,eye,al,cb);}
		SetOrigin(t.HitLocation-u*4,true);
		if(al<=0||HDF.linetracehitsky(t)){haddot=false;return;}
		vector3 nd=t.HitLocation-u*1.5;
		if(!haddot)olddot=nd;
		vector3 o=level.Vec3Diff(pos,olddot),v=level.Vec3Diff(olddot,nd);
		olddot=nd;haddot=true;
		A_SpawnParticle(cc,SPF_FULLBRIGHT,1,1.5,0,o.x,o.y,o.z,v.x,v.y,v.z,startalphaf:al);
		A_SpawnParticle(cg,SPF_FULLBRIGHT,1,4,0,o.x,o.y,o.z,v.x,v.y,v.z,startalphaf:0.4*al);
		A_SpawnParticle(co,SPF_FULLBRIGHT,1,8,0,o.x,o.y,o.z,v.x,v.y,v.z,startalphaf:0.13*al);
	}
	states{
	spawn:
		TNT1 A -1;
		stop;
	}
}
