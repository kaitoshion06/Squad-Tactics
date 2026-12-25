//HERP laser sight (sqai_herplaser): on along the gun while a HERP has a target. Hostile ones show it for a player only, in red,
//an engineer's in orange; a player's HERP has the colour of that player's own laser. Solid beam, on in FADEIN tics, gone FADEOUT tics after
//the HERP lets go of its target. Nothing in the game reads it.
extend class HERPBot{
	SquadHerpLaser squadlaser;
	//called every tic from Tick (build.py HERP)
	void SquadLaserTick(){
		if(squadlaser||!target||!SquadLaserAims())return;
		squadlaser=SquadHerpLaser(Spawn("SquadHerpLaser",pos,ALLOW_REPLACE));
		if(squadlaser)squadlaser.herp=self;
	}
	//by its states: one that ran dry or was switched off can keep its last target
	bool SquadLaserAims(){
		return sqai_herplaser&&health>0&&target&&(bfriendly||target.player)
			&&(InStateSequence(curstate,ResolveState("ready"))||InStateSequence(curstate,ResolveState("shoot"))||InStateSequence(curstate,ResolveState("swapmag")));
	}
}
//sits on the dot, owns the beam pieces
class SquadHerpLaser:Actor{
	const FADEIN=4.;
	const FADEOUT=35.;
	const ORANGE=4; //SquadLaserDot colour number, red is 0
	const GUNZ=6.; //where its bullets leave
	const GUNFWD=9.;
	HERPBot herp;
	double glow; //0-1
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
		glow=herp.SquadLaserAims()?min(1.,glow+1./FADEIN):glow-1./FADEOUT;
		if(glow<=0.001){destroy();return;}
		Draw();
	}
	//colour on this screen: beam frame, dot core/glow/outer, beam; false = this viewer hides other players' lasers
	bool, int, int, int, int, int Look(){
		int pick=0,rgb=0,fr=0;bool show=true;
		if(herp.squaddrm)fr=pick=ORANGE;
		else if(herp.bfriendly){
			PlayerInfo me=players[consoleplayer],ow=herp.master&&herp.master.player?herp.master.player:me;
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
	void Draw(){
		FLineTraceData t;
		herp.LineTrace(herp.angle,16384,herp.pitch,0,GUNZ,data:t);
		vector3 g=level.Vec3Offset(herp.pos,(Actor.AngleToVector(herp.angle,GUNFWD*cos(herp.pitch)),GUNZ-GUNFWD*sin(herp.pitch)));
		vector3 d=level.Vec3Diff(g,t.HitLocation);
		double l=d.length();
		if(l<4||t.Distance<=GUNFWD){Cut(0);haddot=false;return;}
		vector3 u=d/l;
		bool show;int fr,cc,cg,co,cb;[show,fr,cc,cg,co,cb]=Look();
		//viewer: thermal = no laser
		actor cam=players[consoleplayer].camera;
		vector3 eye=g;
		double al=show?glow:0.;
		if(cam){
			eye=SquadSnBeam.CamEye(cam,true);
			let nv=PortableLiteAmp(cam.FindInventory("PortableLiteAmp"));
			if(nv&&nv.worn&&nv.squadthermal)al=0;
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
			let b=i<beam.size()?beam[i]:null;
			if(!b){
				b=SquadSnBeam(Spawn("SquadSnBeam",q,ALLOW_REPLACE));
				if(i<beam.size())beam[i]=b;else beam.push(b);
			}else b.SetOrigin(q,true);
			b.angle=ba;b.pitch=bp;b.frame=fr;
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
