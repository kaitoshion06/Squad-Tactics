// Squad Tactics: laser sight for the player's guns (sqai_laser). Use the item with a gun in hand to mount it on that gun;
// it stays on that gun through drops, spares and the backpack: two bits in HD's add-on status slot (HDWEP_MODFLAGS),
// which HD copies with every other slot. Keys: squad_laser (on/off), squad_laseroff (take it off, back to inventory);
// with a key unbound, Zoom + Mag Manager switches it on/off and Use + Mag Manager takes it off (LaserCombo).
// Beam along the line the gun on screen points (SquadLaserDot.Draw), dot where it lands; drawn with
// the sniper marine's beam pieces (SquadSnBeam). Marines that see the dot or a nearby part of the beam learn where
// you are (sqai_laserseen). Found: mounted on a killed sniper marine's rifle (sqai_lasersniper), mounted on map weapons
// (sqai_laserweapon), next to map ammo boxes (sqai_laserammo), HD's random backpack contents. Guns lying in the world with one show it built in (SquadLaserMark:
// laserart.py's floor sprites, lens in the colour of the last player holding it, red until then; other guns show it on top).
class SquadLaserSight:HDPickup{
	const MOUNTED=1<<20;
	const LIT=1<<21;
	const COLSHIFT=22; //bits 22-24: lens colour on the floor (sqai_lasercolor order, 0 = red)
	const RAINBOWBIT=1<<25; //lens cycles through the colours (Rainbow)
	const LENSRAINBOW=8; //Col()/PlayerCol() value for Rainbow
	static const int LENSCYCLE[]={0,4,3,1,6,2,5}; //red, orange, yellow, green, cyan, blue, purple
	//baked lens colour shown now for a Rainbow lens: next step every 6 tics
	clearscope static int LensNow(){return SquadLaserSight.LENSCYCLE[(level.maptime/6)%SquadLaserSight.LENSCYCLE.size()];}
	int lcol; //lens colour of this item on the floor: the dropper's
	default{
		//$Category "Gear/Hideous Destructor/Supplies"
		//$Title "Laser Sight"
		//$Sprite "SQLSA0"
		+inventory.invbar
		hdpickup.bulk 4;
		hdpickup.refid "lsr";
		tag "Laser sight";
		inventory.pickupmessage "Picked up a laser sight.";
		inventory.icon "SQLSA0";
		scale 0.6;
	}
	//any gun: no fists/tools/grenades/robots/medical gear/storage/melee
	static bool CanTake(HDWeapon w){
		return w
			&&!w.bMELEEWEAPON&&!w.bcheatnotweapon&&!w.bdebugonly
			&&!(w is "HDWeaponGrabber")&&!(w is "HDGrenadeThrower")&&!(w is "HDStorageItem")
			&&!(w is "HDWoundFixer")&&!(w is "PortableStimpack")&&!(w is "HDHealingPotion")
			&&!(w is "DERPUsable")&&!(w is "DERPController")&&!(w is "HERPUsable")&&!(w is "HERPController")
			&&!(w is "HDCapFlag")&&!(w is "HDCheatWep")&&!(w is "MagManager")&&!(w is "PickupManager")
			&&!(w is "NullWeapon")&&!(w is "WeaponStashSwitcher")&&!(w is "Tripwire")&&!(w is "HDJetPack")
			&&!(w is "Lumberjack")&&!(w is "AutoReloader");
	}
	static bool Has(HDWeapon w){return w&&(w.weaponstatus[HDWEP_MODFLAGS]&MOUNTED);}
	//line for HD's hold-Use help (hook in HDWeapon.SetHelpText)
	static string HelpLine(HDWeapon w){
		if(!Has(w))return "";
		let h=SquadLaserHandler(EventHandler.Find("SquadLaserHandler"));
		int own=h&&w.owner&&w.owner.player?h.ownkeys[w.owner.PlayerNumber()]:0;
		string s="";
		if(!(own&1))s=s.."\n"..w.LWPHELP_ZOOM.."+"..w.LWPHELP_USER3.."  Laser sight on/off";
		if(!(own&2))s=s.."\n"..w.LWPHELP_USE.."+"..w.LWPHELP_USER3.."  Take off laser sight";
		return s;
	}
	static void Toggle(HDPlayerPawn p,HDWeapon w){
		w.weaponstatus[HDWEP_MODFLAGS]^=LIT;
		p.A_StartSound("weapons/fmswitch",CHAN_AUTO,CHANF_OVERLAP,0.5);
	}
	//laser off the gun in hand, back into the pockets
	static void TakeOff(HDPlayerPawn p,HDWeapon w){
		w.weaponstatus[HDWEP_MODFLAGS]&=~(MOUNTED|LIT);
		p.A_GiveInventory("SquadLaserSight",1);
		p.A_StartSound("weapons/pocket",CHAN_AUTO,CHANF_OVERLAP);
		p.A_Log("Laser sight taken off the "..w.GetTag()..".",true);
		w.SetHelpText();
	}
	static int Col(HDWeapon w){return (w.weaponstatus[HDWEP_MODFLAGS]&RAINBOWBIT)?LENSRAINBOW:(w.weaponstatus[HDWEP_MODFLAGS]>>COLSHIFT)&7;}
	//lens colour on the floor (8 baked colours): the player's pick, Custom = the nearest of the 8
	static int PlayerCol(PlayerInfo pl){
		int pick=clamp(CVar.GetCVar('sqai_lasercolor',pl).GetInt(),0,SquadLaserDot.RAINBOW);
		if(pick==SquadLaserDot.RAINBOW)return LENSRAINBOW;
		return pick<SquadLaserDot.CUSTOM?pick:SquadLaserDot.Nearest(CVar.GetCVar('sqai_lasercustom',pl).GetInt());
	}
	static void SetCol(HDWeapon w,int c){
		int f=w.weaponstatus[HDWEP_MODFLAGS]&~((7<<COLSHIFT)|RAINBOWBIT);
		w.weaponstatus[HDWEP_MODFLAGS]=c==LENSRAINBOW?f|RAINBOWBIT:f|(c<<COLSHIFT);
	}
	override void OnDrop(actor dropper){
		super.OnDrop(dropper);
		if(dropper&&dropper.player)lcol=PlayerCol(dropper.player);
	}
	override void Tick(){
		super.Tick();
		int want=lcol==LENSRAINBOW?LensNow():lcol;
		if(!owner&&!bdestroyed&&frame!=want&&sprite==GetSpriteIndex("SQLS"))frame=want;
	}
	action void A_SquadMountLaser(){
		let w=player?HDWeapon(player.readyweapon):null;
		if(!SquadLaserSight.CanTake(w)){A_Log("Hold the gun you want the laser sight on.",true);return;}
		if(SquadLaserSight.Has(w)){A_Log("This gun already has a laser sight.",true);return;}
		w.weaponstatus[HDWEP_MODFLAGS]|=MOUNTED|LIT;
		SetCol(w,PlayerCol(player));
		w.SetHelpText();
		A_StartSound("weapons/pocket",CHAN_AUTO,CHANF_OVERLAP);
		A_Log("Laser sight mounted on the "..w.GetTag()..".",true);
		invoker.amount--;
		if(invoker.amount<1)invoker.destroy();
	}
	states{
	spawn:
		SQLS A -1;
		stop;
	use:
		TNT1 A 0 A_SquadMountLaser();
		fail;
	}
}

//one player's laser: sits on the dot (red light there), owns the beam pieces
class SquadLaserDot:Actor{
	array<SquadSnBeam> beam;
	bool lit;int litcol; //light on + its colour (re-attached when the colour changes): this screen only
	bool landed; //the dot is on something (not sky): same on every co-op machine, what marines notice (never lit)
	//laser colours (sqai_lasercolor order, build.py LASER_COLS): dot core, dot glow (also the light), dot outer, own-view beam
	static const int COLCORE[]={0xff3030,0x40ff40,0x5070ff,0xffff40,0xffa040,0xd060ff,0x40ffff,0xffffff};
	static const int COLGLOW[]={0xff1010,0x10ff10,0x2040ff,0xffff10,0xff8010,0xb030ff,0x10ffff,0xf0f0f0};
	static const int COLOUT[]={0xff0000,0x00ff00,0x0020ff,0xffee00,0xff6000,0x9000ff,0x00e0ff,0xe0e0e0};
	static const int COLBEAM[]={0xff2020,0x30ff30,0x4060ff,0xffff30,0xff9020,0xc050ff,0x30ffff,0xffffff};
	const CUSTOM=8; //sqai_lasercolor value after the 8 presets: colour from the sqai_lasercustom picker
	const RAINBOW=9; //next value: colour cycles through the hues, once every RAINBOWTICS
	const RAINBOWTICS=105.;
	//full-brightness colour for hue at time t (tics)
	clearscope static int Hue(double t){
		double h=(t/RAINBOWTICS)%1.*6.;
		int k=int(h);double f=h-k;
		int up=int(255*f),dn=255-up;
		static const int RS[]={2,1,0,0,3,2}; //per sixth of the hue circle: 0 = off, 1 = falling, 2 = full, 3 = rising
		static const int GS[]={3,2,2,1,0,0};
		static const int BS[]={0,0,3,2,2,1};
		int ch[3];
		ch[0]=RS[k];ch[1]=GS[k];ch[2]=BS[k];
		int c=0;
		for(int i=0;i<3;i++){int v=ch[i]==2?255:ch[i]==3?up:ch[i]==1?dn:0;c=(c<<8)|v;}
		return c;
	}
	const SNIPERFRAME=24; //sniper marines' beam with Custom/Rainbow: frame SQLB Y = canvas SQLCAN16 (viewer's sqai_sncolor)
	const CANVASFRAME=8; //Custom: beam pieces use frame SQLB I + player number = canvas texture SQLCAN<n>, painted in the
	//colour this screen shows for that player (SquadLaserHandler.RenderOverlay); the engine doesn't tint models
	//dot core/glow/outer + beam colour for a pick (0-7 presets, CUSTOM = rgb)
	clearscope static int, int, int, int Cols(int pick,int rgb){
		if(pick<CUSTOM)return SquadLaserDot.COLCORE[pick],SquadLaserDot.COLGLOW[pick],SquadLaserDot.COLOUT[pick],SquadLaserDot.COLBEAM[pick];
		int c=rgb&0xffffff;
		int r=(c>>16)&255,g=(c>>8)&255,b=c&255;
		int core=((r+(255-r)/8)<<16)|((g+(255-g)/8)<<8)|(b+(255-b)/8); //core a touch whiter, like the presets
		return core,c,c,c;
	}
	clearscope static int Nearest(int rgb){
		int c=rgb&0xffffff,best=0,bd=0x7fffffff;
		for(int i=0;i<SquadLaserDot.COLBEAM.size();i++){
			int dr=((c>>16)&255)-((SquadLaserDot.COLBEAM[i]>>16)&255),dg=((c>>8)&255)-((SquadLaserDot.COLBEAM[i]>>8)&255),db=(c&255)-(SquadLaserDot.COLBEAM[i]&255);
			int dd=dr*dr+dg*dg+db*db;
			if(dd<bd){bd=dd;best=i;}
		}
		return best;
	}
	SquadSmokeSpans smk; //where the beam crosses smoke (drawing only)
	vector3 olds,olde;bool hadown; //own view beam: last tic's start and end (particles slide from there to this tic's)
	vector3 olddot;bool haddot; //last tic's dot (its particles slide from there to this tic's, like the beam)
	const OWNFWD=16.; //own view beam start: ahead of the eye (past HD's scope camera at the gun position, 13 units out)
	const OWNDOWN=10.8; //and below the eye, in the stretched view's units (9 map units looking level): under the scope camera (7 below), so scopes see the beam come from below; hidden behind the gun sprite
	default{+nointeraction +noblockmap +notonautomap radius 1;height 1;}
	void Off(){
		haddot=false;hadown=false;
		for(int i=0;i<beam.size();i++)if(beam[i])beam[i].destroy();
		beam.clear();landed=false;
		if(lit){A_RemoveLight('sqlaser');lit=false;}
	}
	override void OnDestroy(){Off();super.OnDestroy();}
	HDPlayerPawn pl; //whose laser: drawn in this actor's own tick, which runs after the players' (players think first), so the
	//beam uses this tic's turn and gun sway; drawn from the handler's WorldTick it lagged a tic and swung off the gun when turning
	override void Tick(){
		super.Tick();
		if(pl&&!bdestroyed)Draw(pl);
	}
	//reload poses: guns whose first-person frame turns the gun away from the aim (Hunter tube loading: upright, laser on the pump beside the hand; Thunder Buster switching fire mode: swung up and rolled, laser under the barrel = its left side; revolver with the cylinder open: turned on its side, pointing a little up;
	//Slayer, Doom art: B swung up closing, D broken open with the muzzles toward you, C/E lowered out of view;
	//L/M are Freedoom-only frames).
	//Per frame (sprite name + frame letter): the laser's spot on the 320x200 screen with the weapon at offset (0,32),
	//and where the muzzle points as (right, up, forward) in the gun's aim frame. Frames not listed point along the aim.
	const POSES=16;
	static const string POSEKEY[]={"SHTGB","SHTGG","SHTGC","SHTGH","SHTGD","SHTGI","SH2GB","SH2GC","SH2GD","SH2GE","SH2GL","SH2GM","THBGB","REVGE","REVGF","REVGG"};
	static const double POSESX[]={122,122,71,71,74,74,199,240,204,200,95,95,160,183,191,192};
	static const double POSESY[]={116,116,85,85,105,105,171,215,189,189,160,160,120,165,179,180};
	static const double POSEDR[]={-0.15,-0.15,-0.156,-0.156,-0.32,-0.32,0.49,1.1,1.1,1.1,-0.4,-0.4,0,0.159,0.21,0.216};
	static const double POSEDU[]={1,1,1,1,1,1,1,-1,-1,-1,-1,-1,1,0.215,0.215,0.215};
	static const double POSEDF[]={0.35,0.35,0.3,0.3,0.3,0.3,0.3,-0.3,-0.3,-0.3,0.1,0.1,0.3,1,1,1};
	int lastpose;Weapon posegun;
	int PoseOf(HDPlayerPawn p){
		let psp=p.player?p.player.FindPSprite(PSP_WEAPON):null;
		if(!psp||!psp.CurState)return -1;
		string sn=TexMan.GetName(psp.CurState.GetSpriteTexture(0,0,(0,0),psp.Sprite,psp.Frame)).Left(4);
		if(sn=="TNT1"&&lastpose>=0&&p.player.readyweapon==posegun)return lastpose; //Slayer below the view while the shells go in: still broken open
		if(sn=="SSHG")sn="SH2G"; //Super Shorty: the Slayer's frames
		string k=String.Format("%s%c",sn,65+psp.Frame);
		lastpose=-1;posegun=p.player.readyweapon;
		for(int i=0;i<POSES;i++)if(POSEKEY[i]==k){lastpose=i;break;}
		return lastpose;
	}
	//the view's forward, right and up as the engine draws them: it stretches the world's heights by level.pixelstretch (1.2)
	//before turning it to the view, gun sprites aren't part of that. Vectors in this stretched space: Flat() makes them world
	//vectors, Tall() the other way. Leaning rolls the view but not the gun sprite, so screen right and up turn with it
	static double TallPitch(double pt){return atan2(sin(pt)*level.pixelstretch,cos(pt));}
	static vector3 Flat(vector3 v){return (v.x,v.y,v.z/level.pixelstretch);}
	static vector3 Tall(vector3 v){return (v.x,v.y,v.z*level.pixelstretch);}
	static vector3, vector3, vector3 ViewAxes(HDPlayerPawn p){
		double va=p.angle,vp=SquadLaserDot.TallPitch(p.pitch);
		vector3 f=(cos(vp)*cos(va),cos(vp)*sin(va),-sin(vp)),r=(sin(va),-cos(va),0),up=(sin(vp)*cos(va),sin(vp)*sin(va),cos(vp));
		return f,r*cos(p.roll)-up*sin(p.roll),r*sin(p.roll)+up*cos(p.roll);
	}
	//320x200 screen units per unit of tangent
	static double ViewScale(HDPlayerPawn p){return 160./tan(clamp(p.player.fov,1.,179.)*0.5);}
	//where the gun drawn on screen points, not HD's gunangle/gunpitch: those miss the current tic's turn, and HD shifts the sprite
	//(crossbob) further than the aim's true projection, so on fast swings a laser along them leaves the barrel.
	//The sprite never moves up: aim above the view centre uses the real angle. Animations that slide the sprite (side saddles,
	//grenade loading, magazine changes: the states' offsets) take the laser along; raising and lowering the gun doesn't.
	vector2 GunShift(HDPlayerPawn p,PSprite psp){
		let w=HDWeapon(p.player.readyweapon);
		if(!psp||!w||!w.bdoneswitching)return (p.crossbob.x,max(0.,p.crossbob.y));
		return (psp.x,max(0.,psp.y-32));
	}
	static double UpAim(HDPlayerPawn p){return tan(clamp(SquadLaserDot.TallPitch(p.pitch+min(0.,p.crossbob.y)*p.player.fov/200.)-SquadLaserDot.TallPitch(p.pitch),-80.,0.));}
	vector3 oeye,ovf,ovr,ovu;double oupaim; //own view: last tic's eye, view axes and aim above the centre
	//where a point fixed to the gun on screen starts this tic: last tic's view, jump = the sprite's start offset minus its end one.
	//A new sprite frame shows at once, so the laser takes its new pose at once too
	vector3 OnGunBefore(vector3 q,vector3 eye,vector3 vf,vector3 vr,vector3 vu,vector2 jump,double vs){
		vector3 e=Tall(q-eye);
		double z=e dot vf;
		return oeye+Flat(ovf*z+ovr*((e dot vr)+z*jump.x/vs)+ovu*((e dot vu)-z*jump.y*1.2/vs));
	}
	//from the eye to the posed laser's spot on the gun sprite (plus the weapon's offset), projected at OWNFWD
	static vector3 PoseSpot(int pose,PSprite psp,vector3 vf,vector3 vr,vector3 vu,double vs){
		double sx=SquadLaserDot.POSESX[pose]-160+psp.x,sy=SquadLaserDot.POSESY[pose]-100+psp.y-32;
		return SquadLaserDot.Flat(vf*OWNFWD+vr*(sx*OWNFWD/vs)-vu*(sy*1.2*OWNFWD/vs));
	}
	void Draw(HDPlayerPawn p){
		vector3 vf,vr,vu;[vf,vr,vu]=ViewAxes(p);
		double vs=ViewScale(p);
		int pose=PoseOf(p);
		let psp=p.player.FindPSprite(PSP_WEAPON);
		vector2 gs=GunShift(p,psp);
		if(pose>=0)gs=(p.crossbob.x,max(0.,p.crossbob.y)); //posed: the pose has its own direction and start
		double dy=gs.y*1.2/vs+UpAim(p);
		vector3 ta=(vf+vr*(gs.x/vs)-vu*dy).unit();
		vector3 aim=Flat(ta);aim=aim.unit();
		double a=atan2(aim.y,aim.x),pt=-asin(clamp(aim.z,-1,1));
		vector3 gp=p.gunpos-HDMath.RotateVec3D((HDCONST_GUNPOSOFFSET,0,-1.5),p.gunangle,p.gunpitch)+aim*HDCONST_GUNPOSOFFSET-Flat(vu)*1.5;
		if(pose>=0){ //posed: aim turned by the pose's muzzle direction
			double fs=160./vs; //poses are set for a 90 degree view: same line on screen at any field of view, like the gun sprite
			vector3 dv=Flat(ta*POSEDF[pose]+(vr*POSEDR[pose]+vu*POSEDU[pose])*fs);dv=dv.unit();
			a=atan2(dv.y,dv.x);pt=-asin(clamp(dv.z,-1,1));
		}
		FLineTraceData t;
		if(pose>=0){ //posed: traced from the laser's own spot on the gun, so the beam runs exactly along the pose's direction; not when a wall is in between
			vector3 ep=level.Vec3Diff(p.pos,SquadSnBeam.CamEye(p,true));
			vector3 dq=PoseSpot(pose,psp,vf,vr,vu,vs);
			p.LineTrace(atan2(dq.y,dq.x),dq.length(),-asin(clamp(dq.z/dq.length(),-1,1)),0,ep.z,ep.xy dot (cos(atan2(dq.y,dq.x)),sin(atan2(dq.y,dq.x))),ep.xy dot (sin(atan2(dq.y,dq.x)),-cos(atan2(dq.y,dq.x))),data:t);
			if(t.HitType==TRACE_HitNone)gp=ep+dq;
		}
		vector2 gx=gp.xy;
		p.LineTrace(a,16384,pt,0,gp.z,gx dot (cos(a),sin(a)),gx dot (sin(a),-cos(a)),data:t);
		if(SquadMidTex.Stops(p.player.readyweapon))SquadMidTex.Beam(t); //on the bars of a grate where this gun's shots stop there
		vector3 g=p.pos+gp;
		vector3 d=level.Vec3Diff(g,t.HitLocation);
		double l=d.length();
		bool sky=HDF.linetracehitsky(t);
		if(l<4){Off();return;}
		vector3 u=d/l;
		//viewer: night vision = brighter, thermal = no laser; the owner's own view: dot only
		actor cam=players[consoleplayer].camera;
		double boost=1.;
		vector3 eye=g;
		bool own=cam==p;
		bool hide=!own&&!CVar.GetCVar('sqai_laserothers',players[consoleplayer]).GetBool(); //per-player cvar, the viewer's own value; viewer turned other players' lasers off: draw nothing for them (marines still see it)
		if(cam){
			eye=SquadSnBeam.CamEye(cam,true); //HD moves the camera with pitch and crouch (SetViewPos, world offset)
			let nv=PortableLiteAmp(cam.FindInventory("PortableLiteAmp"));
			if(nv&&nv.worn)boost=nv.squadthermon?0.:2.5;
		}
		if(hide)boost=0;
		//colour, drawing only (nothing below branches on it): own laser = owner's pick; others = the viewer's fixed pick, or
		//"their own colour" (0) = the owner's pick
		int oc=own?0:CVar.GetCVar('sqai_laserothercol',players[consoleplayer]).GetInt();
		int pick,rgb;
		if(oc>0){pick=oc-1;rgb=CVar.GetCVar('sqai_laserothercustom',players[consoleplayer]).GetInt();}
		else{pick=CVar.GetCVar('sqai_lasercolor',p.player).GetInt();rgb=CVar.GetCVar('sqai_lasercustom',p.player).GetInt();}
		pick=clamp(pick,0,RAINBOW);
		if(pick==RAINBOW)rgb=Hue(level.maptime);
		int cc,cg,co,cb;[cc,cg,co,cb]=Cols(pick,rgb);
		//beam pieces (seen by others): from under the front of the rifle on the player sprite (side frames: barrel two thirds
		//up the body, muzzle 34 units ahead) to the dot; HD's aim point (g) is at eye level in the body's middle.
		//The dot and the own-view beam keep g.
		vector3 hitp=t.HitLocation;
		g=level.Vec3Offset(p.pos,(Actor.AngleToVector(p.angle-90,5*p.scale.x)+Actor.AngleToVector(p.angle,24*p.scale.x),p.height*0.66));
		d=level.Vec3Diff(g,hitp);l=d.length();
		if(l<4){Off();return;}
		vector3 uo=u;u=d/l;
		double ba=atan2(u.y,u.x),bp=-asin(clamp(u.z,-1,1));
		double s0=0;
		let lc=SquadSnBeam.LayoutCam(g,null,p); //piece layout: same on every co-op machine (made for the nearest other player there)
		vector3 leye=lc?SquadSnBeam.CamEye(lc,true):g;
		double bl=l-1.5;
		array<double> segs;
		double sum=s0;
		while(sum<bl&&segs.size()<SquadSnBeam.MAXPIECES){
			double sl=max(0.5,SquadSnBeam.LENFAC*level.Vec3Diff(leye,level.Vec3Offset(g,u*sum)).length());
			if(segs.size()==SquadSnBeam.MAXPIECES-1)sl=max(sl,bl-sum);
			segs.push(sl);sum+=sl;
		}
		double fit=sum>s0?(bl-s0)/(sum-s0):1.;
		int n=own&&!multiplayer&&!sqai_laserseen?0:segs.size(); //alone: only so that marines can notice the beam
		if(!smk)smk=new("SquadSmokeSpans");
		if(!own&&boost>0)smk.Find(g,u,l);else smk.Clear(); //others' view: pieces in smoke brighter + glow //own view: particle beam instead (OwnBeam), the pieces are made for side views (co-op: kept, unseen)
		while(beam.size()>n){int k=beam.size()-1;if(beam[k])beam[k].destroy();beam.delete(k);}
		for(int i=0;i<n;i++){
			double sl=segs[i]*fit;
			double mid=s0+sl*0.5;
			vector3 q=level.Vec3Offset(g,u*mid);
			s0+=sl;
			let b=i<beam.size()?beam[i]:null;
			if(!b){
				b=SquadSnBeam(spawn("SquadSnBeam",q,ALLOW_REPLACE));
				if(i<beam.size())beam[i]=b;else beam.push(b);
			}else b.SetOrigin(q,true);
			b.angle=ba;b.pitch=bp; //SQLB A + n = skin n (build.py SNBEAM_MODELDEF); Custom = white skin tinted
			b.frame=pick<CUSTOM?pick:CANVASFRAME+p.PlayerNumber();
			b.scale=(sl,sl)/SquadSnBeam.MODELLEN;
			vector3 tc=level.Vec3Diff(q,eye);
			double tl=tc.length(),fw=tl>1?max(0.,(u dot tc)/tl):0.;
			fw*=fw;fw*=fw;fw*=fw;
			b.Shine(own?0.:((0.4+0.5*fw)*boost+0.6*boost*smk.At(mid))*SquadSnBeam.Flick(i)); //clearly visible from the side (the sniper marine beam stays faint there)
		}
		if(!own)smk.Glow(g,hitp,g,hitp,eye,boost,cb);
		u=uo;
		SetOrigin(t.HitLocation-u*4,true);landed=!sky;
		if(own&&boost>0){
			//start follows the gun sprite on screen: HD shifts it by crossbob (UpdateCrossbob: aim offset in degrees x 320/fov,
			//only ever down), which isn't the 3D projection of the aim, so the point is put where that screen offset lands
			vector3 s=eye+Flat(vf*OWNFWD+vr*(gs.x*OWNFWD/vs)-vu*(OWNDOWN+gs.y*1.2*OWNFWD/vs));
			if(pose>=0){ //posed: from the laser's spot on the gun sprite (plus the weapon's offset), projected at OWNFWD
				s=eye+PoseSpot(pose,psp,vf,vr,vu,vs);
			}
			vector3 e=t.HitLocation-u*1.5;
			if(psp&&hadown){
				let w=HDWeapon(p.player.readyweapon);
				vector2 jump=(psp.oldx-psp.x,w&&w.bdoneswitching?max(0.,psp.oldy-32)-max(0.,psp.y-32):0);
				olds=OnGunBefore(s,eye,vf,vr,vu,jump,vs);
				jump.y+=(oupaim-UpAim(p))*vs/1.2;
				olde=OnGunBefore(e,eye,vf,vr,vu,jump,vs);
				olddot=olde;haddot=true;
			}
			oeye=eye;ovf=vf;ovr=vr;ovu=vu;oupaim=UpAim(p);
			OwnBeam(s,e,boost,cb,eye);
		}else hadown=false;
		if(sky||hide){haddot=false;if(lit){A_RemoveLight('sqlaser');lit=false;}return;}
		//dot's light on walls/floor: viewer's own choice per laser kind (sqai_laserlight / sqai_laserotherlight), drawing only
		if(boost<=0||!CVar.GetCVar(own?'sqai_laserlight':'sqai_laserotherlight',players[consoleplayer]).GetBool()){if(lit){A_RemoveLight('sqlaser');lit=false;}}
		else if(!lit||litcol!=cg){A_AttachLight('sqlaser',DynamicLight.PointLight,cg,4,4);lit=true;litcol=cg;}
		if(boost<=0){haddot=false;return;}
		double da=min(1.,boost);
		//particles just off the surface, back toward the gun; one tic long and moving, so the dot keeps up with the gun on turns
		vector3 nd=t.HitLocation-u*1.5;
		if(!haddot)olddot=nd;
		vector3 o=olddot-pos,v=nd-olddot;
		olddot=nd;haddot=true;
		A_SpawnParticle(cc,SPF_FULLBRIGHT,1,1,0,o.x,o.y,o.z,v.x,v.y,v.z,startalphaf:da);
		A_SpawnParticle(cg,SPF_FULLBRIGHT,1,2,0,o.x,o.y,o.z,v.x,v.y,v.z,startalphaf:0.4*da);
		A_SpawnParticle(co,SPF_FULLBRIGHT,1,3.5,0,o.x,o.y,o.z,v.x,v.y,v.z,startalphaf:0.145*da);
	}
	//the owner's own view: a line of small round glowing particles (0.5 units) from just ahead of the eye to the dot, packed
	//tight near the eye and spread out with distance; each moves from last tic's beam to this tic's so it stays smooth when turning
	void OwnBeam(vector3 s,vector3 e,double boost,int col,vector3 eye){
		if(!hadown){olds=s;olde=e;hadown=true;}
		FSpawnParticleParams P;
		P.Style=STYLE_Add;P.Color1=col;P.Lifetime=1;P.FadeStep=-1;P.SizeStep=0;
		P.Flags=SPF_FULLBRIGHT|SPF_REPLACE;
		P.Texture=TexMan.CheckForTexture("glstuff/glpart.png");
		vector3 d0=olde-olds,d1=e-s;
		double l=d1.length(),f=0;
		if(!smk)smk=new("SquadSmokeSpans");
		if(l>0)smk.Find(s,d1/l,l);else smk.Clear(); //in smoke: brighter, bigger particles + glow
		int n=0;
		while(f<l&&n<600){
			double k=f/l;
			vector3 q0=olds+d0*k,q1=s+d1*k;
			P.Pos=q0;P.Vel=q1-q0;
			double sm=smk.At(f);
			P.Size=0.5*(0.75+0.5*SquadSnBeam.Noise(n))*(1+sm);
			P.StartAlpha=min(1.,boost*(0.3+0.4*SquadSnBeam.Noise(n+600))+0.6*boost*sm);
			level.SpawnParticle(P);
			f+=max(0.2,f*0.015);n++;
		}
		smk.Glow(s,e,olds,olde,eye,boost,col);
		olds=s;olde=e;
	}
	states{
	spawn:
		TNT1 A -1;
		stop;
	}
}

//the laser sight drawn on a loose gun that has one; follows the gun, goes when it is picked up or the laser comes off
class SquadLaserMark:Actor{
	default{+nointeraction +noblockmap +notonautomap radius 1;height 1;scale 0.4;}
	SpriteID mine,base; //the gun's sprite with the laser built in, and HD's sprite it replaced (drawing only)
	int bi,shown; //its gun in SquadLaserGunSprites, lens colour drawn
	override void OnDestroy(){
		let w=HDWeapon(master);
		if(w&&mine&&w.sprite==mine)w.sprite=base;
		if(w&&w.owner&&w.owner.player&&SquadLaserSight.Has(w))SquadLaserSight.SetCol(w,SquadLaserSight.PlayerCol(w.owner.player)); //picked up: the new holder's colour
		super.OnDestroy();
	}
	static int LensCol(HDWeapon w){int c=SquadLaserSight.Col(w);return c==SquadLaserSight.LENSRAINBOW?SquadLaserSight.LensNow():c;}
	//is there a picture of this gun with the laser built in? Other mods' guns have none
	static bool Drawn(HDWeapon w){
		TextureID tex;if(w.curstate)tex=w.curstate.GetSpriteTexture(0,0,(0,0),w.sprite,w.frame);
		if(!tex.IsValid())return false;
		string sn=TexMan.GetName(tex).Left(4).MakeUpper();
		for(int i=0;i<SquadLaserGunSprites.BASES.size();i++)if(sn==SquadLaserGunSprites.BASES[i])return true;
		return false;
	}
	//swap the gun's floor sprite for the same frame with the laser built in (laserart.py), else show the laser at its bottom right
	void Swap(HDWeapon w){
		if(mine&&w.sprite==mine)return;
		mine=0;
		TextureID tex;if(w.curstate)tex=w.curstate.GetSpriteTexture(0,0,(0,0),w.sprite,w.frame);
		if(!tex.IsValid())return;
		string sn=TexMan.GetName(tex).Left(4).MakeUpper();
		for(int i=0;i<SquadLaserGunSprites.BASES.size();i++){
			if(sn!=SquadLaserGunSprites.BASES[i]||SquadLaserGunSprites.FRAMES[i].IndexOf(String.Format("%c",65+w.frame))<0)continue;
			base=w.sprite;bi=i;
			shown=LensCol(w);
			mine=GetSpriteIndex("SQ"..SquadLaserGunSprites.IDS[i]..shown);
			w.sprite=mine;
			return;
		}
	}
	override void Tick(){
		let w=HDWeapon(master);
		if(!w||w.owner||!SquadLaserSight.Has(w)||w.bnosector||w.binvisible||!sqai_laser){destroy();return;}
		Swap(w);
		int lc=LensCol(w);
		if(mine&&w.sprite==mine&&lc!=shown){shown=lc;mine=GetSpriteIndex("SQ"..SquadLaserGunSprites.IDS[bi]..lc);w.sprite=mine;} //Rainbow steps
		binvisible=mine&&w.sprite==mine;
		frame=lc;
		if(binvisible)return;
		Seat(w);
	}
	//a gun without a picture of its own with the laser: the full size laser sight, at the bottom right of whatever
	//sprite the gun shows. Scripts can't see where a barrel ends, so its height goes by the gun's shape: long guns and
	//handguns have the underside of the barrel just above the middle, bulky ones (under 2.7 times as wide as high) lower
	const LASW=24;const LASH=11; //the laser sight's picture in pixels, its origin at the bottom middle
	void Seat(HDWeapon w){
		SetOrigin(w.pos,true);
		TextureID tex;if(w.curstate)tex=w.curstate.GetSpriteTexture(0,0,(0,0),w.sprite,w.frame);
		if(!tex.IsValid()){spriteoffset=(0,0);return;}
		vector2 sz=TexMan.GetScaledSize(tex),so=TexMan.GetScaledOffset(tex);
		vector2 ws=(abs(w.scale.x),abs(w.scale.y));
		double down=sz.x>=35&&sz.x<sz.y*2.7?0.68:0.42;
		double right=(w.bXFLIP?so.x:sz.x-so.x)*ws.x;
		spriteoffset=w.spriteoffset+(right-LASW*0.5*scale.x,LASH*scale.y-(so.y-sz.y*down)*ws.y); //y counts downward
	}
	states{spawn:SQLS A -1;stop;}
}
class SquadLaserHandler:EventHandler{
	//loose guns with a laser sight get a SquadLaserMark
	void MarkGuns(){
		for(int i=marks.size()-1;i>=0;i--)if(!marks[i])marks.delete(i);
		if(!sqai_laser)return;
		let it=ThinkerIterator.Create("HDWeapon");
		HDWeapon w;
		while(w=HDWeapon(it.Next())){
			if(w.owner||!SquadLaserSight.Has(w)||w.bnosector||w.binvisible)continue;
			bool has=false;
			for(int i=0;i<marks.size();i++)if(marks[i].master==w){has=true;break;}
			if(has)continue;
			let m=SquadLaserMark(Actor.Spawn("SquadLaserMark",w.pos));
			if(m){m.master=w;marks.push(m);}
		}
	}
	SquadLaserDot dots[MAXPLAYERS];
	array<SquadLaserMark> marks; //one per loose gun with a laser sight on it
	array<HDWeapon> mapguns; //guns placed in the map: some have a laser sight mounted, other mods' guns one next to them (checked once they had a tic to be picked up)
	array<HDAmBox> mapboxes; //ammo boxes placed in the map: a laser sight next to some (checked once they had a tic to be picked up)
	//smoke puffs for lasers in smoke (SquadSmokeSpans), built at most once a tic and only when a beam asks (lasers off =
	//no work): HD's smoke (HDSmoke + gun/rocket smoke, own thinker list), HD's puffs showing the smoke sprite (flames
	//dying into smoke, bigger bullet dust puffs; HD's STAT_USER list) and burning debris (its trail is engine particles,
	//the chunk counts as a small puff). Drawing only.
	const PUFFMAX=128.; //largest puff radius counted
	array<double> smx,smy,smz,smr,sma; //puff middle, radius, thickness 0-1 (no vector arrays in ZScript)
	array<actor> smchunks; //HDSmokeChunk, collected as they spawn
	int smtic;
	void SmokeList(){
		if(smtic==level.maptime+1)return;
		smtic=level.maptime+1;
		smx.clear();smy.clear();smz.clear();smr.clear();sma.clear();
		let it=ThinkerIterator.Create("HDSmoke",Thinker.STAT_USER+2);
		actor a;
		while(a=Actor(it.Next()))AddPuff(a);
		int rsmk=Actor.GetSpriteIndex("RSMK");
		it=ThinkerIterator.Create("HDPuff",Thinker.STAT_USER);
		while(a=Actor(it.Next()))if(a.sprite==rsmk)AddPuff(a);
		it=ThinkerIterator.Create("SquadSmokePuff",SquadSmokePuff.STATNUM); //smoke grenade clouds (smoke.zs)
		while(a=Actor(it.Next()))AddPuff(a);
		for(int i=smchunks.size()-1;i>=0;i--){
			a=smchunks[i];
			if(!a){smchunks.delete(i);continue;}
			if(!a.bnosector&&!a.binvisible)Push(a.pos,12,0.35);
		}
	}
	void AddPuff(actor a){
		if(a.alpha<0.03||a.bnosector||a.binvisible||!a.curstate)return;
		TextureID tx=a.curstate.GetSpriteTexture(0,0,(0,0),a.sprite,a.frame);
		if(!tx.IsValid())return;
		vector2 sz=TexMan.GetScaledSize(tx),so=TexMan.GetScaledOffset(tx);
		double r=min(PUFFMAX,abs(a.scale.x)*sz.x*0.45); //the visible cloud is a bit smaller than the sprite square
		if(r<2)return;
		Push(a.pos+(0,0,(so.y-sz.y*0.5)*abs(a.scale.y)),r,min(1.,a.alpha*2)); //sprite middle; thickness: a fresh puff (alpha 0.5+) counts as full
	}
	void Push(vector3 p,double r,double al){smx.push(p.x);smy.push(p.y);smz.push(p.z);smr.push(r);sma.push(al);}
	override void WorldThingSpawned(WorldEvent e){
		if(e.Thing is "HDSmokeChunk")smchunks.push(e.Thing);
		let w=HDWeapon(e.Thing);
		if(w&&level.maptime<2&&!w.owner&&SquadLaserSight.CanTake(w))mapguns.push(w); //not by bdropped: HD's random spawners set it on most map guns
		let b=HDAmBox(e.Thing);
		if(b&&level.maptime<2)mapboxes.push(b);
	}
	int ownkeys[MAXPLAYERS]; //actions with a key of their own in Controls, their combo is off: 1 = on/off, 2 = take off
	//key binds are only known on each player's own machine: sent to everyone when they change
	override void UiTick(){
		if(level.maptime%10||!playeringame[consoleplayer])return;
		int a,b,c,d;
		[a,b]=Bindings.GetKeysForCommand("squad_laser");
		[c,d]=Bindings.GetKeysForCommand("squad_laseroff");
		int own=((a||b)?1:0)|((c||d)?2:0);
		if(own!=ownkeys[consoleplayer])EventHandler.SendNetworkEvent("sqlaser_ownkeys",own);
	}
	bool combo[MAXPLAYERS]; //a combo went to the laser: the Mag Manager key stays hidden from the gun till let go
	//With a laser gun in hand: Use + Mag Manager takes the laser off, Zoom + Mag Manager switches it on/off. Called before
	//the player's own think step (HDPlayerPawn.PlayerThink below), which is where the gun reads its keys: a handler's
	//WorldTick comes after it, too late to keep the mag manager from opening.
	void LaserCombo(HDPlayerPawn p){
		let pl=p.player;
		int i=p.PlayerNumber(),bt=pl.cmd.buttons;
		if(combo[i]){
			if(bt&BT_USER3){pl.cmd.buttons&=~BT_USER3;pl.oldbuttons&=~BT_USER3;}
			else combo[i]=false;
			return;
		}
		if(!(bt&(BT_USE|BT_ZOOM))||!(bt&BT_USER3)||(pl.oldbuttons&BT_USER3))return;
		let w=p.health>0?HDWeapon(pl.readyweapon):null;
		if(!SquadLaserSight.Has(w))return;
		if(ownkeys[i]&((bt&BT_USE)?2:1))return;
		combo[i]=true;
		pl.cmd.buttons&=~BT_USER3;
		if(bt&BT_USE)SquadLaserSight.TakeOff(p,w);
		else SquadLaserSight.Toggle(p,w);
	}
	//a Blur Sphere in use (or still fading out) keeps the laser off; it comes back by itself, the on/off switch isn't touched
	static bool Blurred(HDPlayerPawn p){
		let b=HDBlurSphere(p.FindInventory("HDBlurSphere"));
		return b&&(b.worn||b.intensity>=25);
	}
	//sqai_laserreload off (each player's own setting): no laser from the start of a reload or unload until the gun is ready again.
	//Also side saddles, loading the chamber by hand, the revolver's open cylinder and the Thunder Buster's fire mode switch
	static const string RELOADSEQ[]={"reload","altreload","unload","reloadstart","unloadstart","startreload","reload1","reload2","reload3",
		"reloadempty","insertbatteries","loadcommon","loadhand","loadhandloop","loadone","loadhandnext","loadclip","loadwholeclip","reloaddone",
		"unloadloop","unloaddone","loadchamber","unloadchamber","reloadend","reloadss","reloadssrestart","reloadssloop1","reloadssend","unloadss",
		"unloadssloop1","unloadssend","reloadstarthand","reloadfast","reloadpocket","reloadashell","rackreload","rackloadone","rackreloadend","rackunload",
		"unloadtube","unloadloopend","unloadend","reloadnopocket","cannibalize","unload2","nomagreload","altreloadend","loadheatintoemptychamber",
		"removeheatfromchamber","loadrocketintoemptychamber","unmag","dropmag","pocketmag","magout","loadmag","unloadmag","loadmagclean","loadmagdirty",
		"reallyloadmagdirty","unloadgrenade","loadgrenade","greloadend","altreloaddone","cellreload","cellunload","lowertoopen","uncell","cellout","loadcell",
		"unchamber","unmagpick","unmagshunt","unmag1","unmag2","mag2out","openforrepair","readytorepair","tryfix0","tryfix1","tryfix2","tryfix3","openslow"};
	static const string RELOADOVER[]={"ready","readyend","nope","reloadendend"}; //back in hand
	static const string RELOADFIRE[]={"fire","hold","shoot","shootgun"}; //fired straight out of a reload
	bool reloading[MAXPLAYERS];State reloadst[MAXPLAYERS];HDWeapon reloadgun[MAXPLAYERS];
	static bool InSeq(HDWeapon w,State st,string lb){
		State s=w.FindStateByString(lb);
		return s&&w.InStateSequence(st,s);
	}
	bool ReloadOff(int i,HDPlayerPawn p,HDWeapon w){
		if(CVar.GetCVar('sqai_laserreload',p.player).GetBool()){reloading[i]=false;reloadst[i]=null;return false;}
		let psp=p.player.FindPSprite(PSP_WEAPON);
		State st=psp?psp.CurState:null;
		if(w!=reloadgun[i]){reloading[i]=false;reloadst[i]=null;reloadgun[i]=w;}
		if(st&&st!=reloadst[i]){
			reloadst[i]=st;
			reloading[i]=ReloadStep(w,st,reloading[i]);
		}
		let rv=HDRevolver(w);
		return reloading[i]||(rv&&rv.cylinderopen);
	}
	//was = already reloading: steps shared with other moves (working the bolt or slide after a new magazine) don't change it
	static bool ReloadStep(HDWeapon w,State st,bool was){
		for(int k=0;k<SquadLaserHandler.RELOADOVER.size();k++)if(InSeq(w,st,SquadLaserHandler.RELOADOVER[k]))return false;
		if(InSeq(w,st,"chamber_manual"))return was;
		if(w is "ThunderBuster"&&InSeq(w,st,"firemode"))return true;
		for(int k=0;k<SquadLaserHandler.RELOADSEQ.size();k++){
			if(k==1&&w is "HDHandgun")continue; //pistols: that key swaps hands
			if(InSeq(w,st,SquadLaserHandler.RELOADSEQ[k]))return true;
		}
		for(int k=0;k<SquadLaserHandler.RELOADFIRE.size();k++)if(InSeq(w,st,SquadLaserHandler.RELOADFIRE[k]))return false;
		return was;
	}
	//a loose laser sight next to something lying in the map, slid out a random way
	static void Beside(actor a,double vmin,double vmax){
		let s=Actor.Spawn("SquadLaserSight",a.pos,ALLOW_REPLACE);
		if(s){s.angle=frandom(0,360);s.vel.xy=Actor.AngleToVector(s.angle,frandom(vmin,vmax));}
	}
	override void WorldTick(){
		if(mapguns.size()&&level.maptime>=2){
			for(int i=0;i<mapguns.size();i++){
				let w=mapguns[i];
				if(!w||w.owner||!sqai_laser||!SquadAI.Roll(sqai_laserweapon))continue;
				if(SquadLaserMark.Drawn(w))w.weaponstatus[HDWEP_MODFLAGS]|=SquadLaserSight.MOUNTED|SquadLaserSight.LIT;
				else Beside(w,2,3); //another mod's gun: a loose one next to it, clear of the gun's picture
			}
			mapguns.clear();
		}
		if(mapboxes.size()&&level.maptime>=2){
			for(int i=0;i<mapboxes.size();i++){
				let b=mapboxes[i];
				if(!b||b.bnosector||b.binvisible||!sqai_laser||!SquadAI.Roll(sqai_laserammo))continue;
				Beside(b,1,2);
			}
			mapboxes.clear();
		}
		if(!(level.maptime%8))MarkGuns();
		if(!(level.maptime%35))for(int i=smchunks.size()-1;i>=0;i--)if(!smchunks[i])smchunks.delete(i);
		for(int i=0;i<MAXPLAYERS;i++){
			let p=playeringame[i]?HDPlayerPawn(players[i].mo):null;
			let w=p&&p.player?HDWeapon(p.player.readyweapon):null;
			if(w&&SquadLaserSight.Has(w))SquadLaserSight.SetCol(w,SquadLaserSight.PlayerCol(p.player)); //floor lens colour once dropped
			bool on=sqai_laser&&p&&p.health>0&&w&&(w.weaponstatus[HDWEP_MODFLAGS]&(SquadLaserSight.MOUNTED|SquadLaserSight.LIT))==(SquadLaserSight.MOUNTED|SquadLaserSight.LIT)
				&&w.bdoneswitching&&!Blurred(p)&&!ReloadOff(i,p,w); //only once the gun is raised to its ready pose; off the moment it starts lowering (a swap mid-reload waits for the reload)
			if(!on){if(dots[i]){dots[i].destroy();dots[i]=null;}continue;}
			if(!dots[i])dots[i]=SquadLaserDot(Actor.Spawn("SquadLaserDot",p.pos+p.gunpos));
			dots[i].pl=p;
			if(sqai_laserseen&&!((level.time+i)%8))Seen(p,dots[i]);
		}
	}
	//UZDoom frees a canvas made in the middle of a garbage collection and then draws from the freed memory (crash, mostly after loading a save):
	//storing it in a field here right away makes the collector keep it
	transient ui Canvas skins[17];
	ui Canvas Skin(int i){
		if(!skins[i])skins[i]=TexMan.GetCanvas("SQLCAN"..i);
		return skins[i];
	}
	//Custom laser colours: each player's beam skin (canvas texture SQLCAN<n>) painted in the colour this screen shows for them:
	//your own = your sqai_lasercustom; others = your sqai_laserothercustom when that row is on Custom, else their own
	override void RenderOverlay(RenderEvent e){
		int oc=CVar.GetCVar('sqai_laserothercol',players[consoleplayer]).GetInt();
		for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i])continue;
			bool fixed=i!=consoleplayer&&oc>0;
			int pick=fixed?oc-1:CVar.GetCVar('sqai_lasercolor',players[i]).GetInt();
			int rgb=fixed?CVar.GetCVar('sqai_laserothercustom',players[consoleplayer]).GetInt():CVar.GetCVar('sqai_lasercustom',players[i]).GetInt();
			if(pick==SquadLaserDot.RAINBOW)rgb=SquadLaserDot.Hue(level.maptime+e.FracTic);
			let cv=Skin(i);
			if(cv)cv.Clear(0,0,4,4,Color(255,(rgb>>16)&255,(rgb>>8)&255,rgb&255));
		}
		int sp=CVar.GetCVar('sqai_sncolor',players[consoleplayer]).GetInt(); //sniper marines' beam skin
		if(sp>=SquadLaserDot.CUSTOM){
			int rgb=sp==SquadLaserDot.RAINBOW?SquadLaserDot.Hue(level.maptime+e.FracTic):CVar.GetCVar('sqai_sncustom',players[consoleplayer]).GetInt();
			let cv=Skin(16);
			if(cv)cv.Clear(0,0,4,4,Color(255,(rgb>>16)&255,(rgb>>8)&255,rgb&255));
		}
	}
	//marines that see the dot (within 50 m, in front of them) or a beam piece within 15 m learn your spot; a working Blur Sphere hides both from them
	void Seen(HDPlayerPawn p,SquadLaserDot d){
		if(p.bshadow)return;
		let h=SquadRushHandler(EventHandler.Find("SquadRushHandler"));
		if(!h)return;
		for(int i=0;i<h.aimees.size();i++){
			let m=h.aimees[i];
			if(!m||m.health<1||!m.SquadFoe(p)||(m.target==p&&m.SquadSees(p)))continue;
			bool spied=d.landed&&m.Distance3D(d)<50*HDCONST_ONEMETRE&&abs(Actor.deltaangle(m.angle,m.AngleTo(d)))<70&&m.CheckSight(d,SF_IGNOREVISIBILITY)&&!SquadSmoke.Blocks(m,d); //how it's drawn on this screen (alpha 0 under thermal or to its owner) must not matter: co-op machines differ
			for(int k=0;!spied&&k<d.beam.size();k+=4){
				let b=d.beam[k];
				spied=b&&m.Distance3D(b)<15*HDCONST_ONEMETRE&&abs(Actor.deltaangle(m.angle,m.AngleTo(b)))<70&&m.CheckSight(b,SF_IGNOREVISIBILITY)&&!SquadSmoke.Blocks(m,b);
			}
			if(!spied)continue;
			if(m.SquadAsleep()){m.SquadWake(p,p.pos,"saw your laser");continue;}
			if(!m.target||m.target.health<1||m.target==p){
				m.target=p;
				bool told=m.SquadTold(p,p.pos);
				let hu=HDHumanoid(m);bool zed=hu&&hu.squadraised&&!hu.squaddried;
				if(!told&&m.squadselfish&&!zed){if(!m.targetinsight)m.lasttargetpos=p.pos;told=true;} //its own eyes, not a teammate's call
				if(told)SquadAILog.Every(m,"laser",10,"saw your laser");
			}
		}
	}
	override void NetworkProcess(ConsoleEvent e){
		if(e.Name=="sqlaser_ownkeys"){
			if(e.Player<0||!playeringame[e.Player])return;
			ownkeys[e.Player]=e.Args[0];
			let w=HDWeapon(players[e.Player].readyweapon);
			if(SquadLaserSight.Has(w))w.SetHelpText();
			return;
		}
		if(e.Name!="sqlaser_toggle"&&e.Name!="sqlaser_remove")return;
		if(e.Player<0||!playeringame[e.Player])return;
		let p=HDPlayerPawn(players[e.Player].mo);
		let w=p&&p.player?HDWeapon(p.player.readyweapon):null;
		if(!SquadLaserSight.Has(w)){if(p)p.A_Log("No laser sight on this gun.",true);return;}
		if(e.Name=="sqlaser_toggle"){
			SquadLaserSight.Toggle(p,w);
			return;
		}
		SquadLaserSight.TakeOff(p,w);
	}
}

//a Babuin hanging on (babuin.zs) and laser key combos, before the gun reads this tic's keys
extend class HDPlayerPawn{
	override void PlayerThink(){
		if(player&&player.mo==self&&!(player.cheats&CF_PREDICTING)){
			SquadBabStruggle();
			let h=SquadLaserHandler(EventHandler.Find("SquadLaserHandler"));
			if(h)h.LaserCombo(self);
		}
		super.PlayerThink();
	}
}

//laser light in smoke (drawing only, nothing in the game reads it): the stretches of one beam that pass through smoke
//puffs (SquadLaserHandler.SmokeList), how thick the smoke is along them, and a soft glow drawn there. The player laser
//and the sniper marine's beam each keep one.
class SquadSmokeSpans:Object play{
	const MAXSPANS=16; //thickest stretches kept per beam
	const GLOWMAX=150; //glow particles per beam per tic
	array<double> sc,sh,sd; //stretch middle (units from the beam start), half length, smoke thickness 0-1 there
	void Clear(){sc.clear();sh.clear();sd.clear();}
	//stretches of the line a + u*t, t 0 to len
	void Find(vector3 a,vector3 u,double len){
		Clear();
		let h=SquadLaserHandler(EventHandler.Find("SquadLaserHandler"));
		if(!h)return;
		h.SmokeList();
		if(!h.smx.size())return;
		vector3 e=a+u*len;
		double m=SquadLaserHandler.PUFFMAX;
		vector3 lo=(min(a.x,e.x)-m,min(a.y,e.y)-m,min(a.z,e.z)-m),hi=(max(a.x,e.x)+m,max(a.y,e.y)+m,max(a.z,e.z)+m);
		for(int i=0;i<h.smx.size();i++){
			vector3 c=(h.smx[i],h.smy[i],h.smz[i]);
			if(c.x<lo.x||c.x>hi.x||c.y<lo.y||c.y>hi.y||c.z<lo.z||c.z>hi.z)continue;
			double r=h.smr[i];
			vector3 rel=c-a;
			double t=rel dot u;
			if(t<-r||t>len+r)continue;
			double pp=max(0.,(rel dot rel)-t*t);
			if(pp>=r*r)continue;
			double hw=sqrt(r*r-pp),dn=h.sma[i]*sqrt(1.-pp/(r*r)); //through the middle of a puff = its full thickness
			if(sc.size()<MAXSPANS){sc.push(t);sh.push(hw);sd.push(dn);continue;}
			int w=0;
			for(int k=1;k<MAXSPANS;k++)if(sd[k]<sd[w])w=k;
			if(sd[w]<dn){sc[w]=t;sh[w]=hw;sd[w]=dn;}
		}
	}
	//smoke thickness at t along the beam, 0-1 (overlapping puffs add up)
	double At(double t){
		double s=0;
		for(int i=0;i<sc.size();i++){double x=(t-sc[i])/sh[i];if(x*x<1)s+=sd[i]*(1-x*x);}
		return min(1.,s);
	}
	//soft wide glow along the smoky stretches of the beam s->e (os->oe last tic: particles slide from there, like the
	//own-view beam); size grows with distance from the viewer's eye so it reads as a slightly thicker line near and far
	void Glow(vector3 s,vector3 e,vector3 os,vector3 oe,vector3 eye,double boost,int col){
		if(!sc.size()||boost<=0)return;
		vector3 d1=e-s,d0=oe-os;
		double l=d1.length();
		if(l<1)return;
		FSpawnParticleParams P;
		P.Style=STYLE_Add;P.Color1=col;P.Lifetime=1;P.FadeStep=-1;P.SizeStep=0;
		P.Flags=SPF_FULLBRIGHT|SPF_REPLACE;
		P.Texture=TexMan.CheckForTexture("glstuff/glpart.png");
		int n=0;
		for(int i=0;i<sc.size()&&n<GLOWMAX;i++){
			double t=max(0.,sc[i]-sh[i]),t1=min(l,sc[i]+sh[i]);
			while(t<t1&&n<GLOWMAX){
				bool done=false; //already glowing from an earlier stretch
				for(int j=0;j<i;j++)if(abs(t-sc[j])<sh[j]){done=true;break;}
				double fr=t/l;
				vector3 q1=s+d1*fr;
				double sz=(0.3+0.005*(q1-eye).length());
				if(!done){
					double dn=At(t);
					if(dn>0.03){
						vector3 q0=os+d0*fr;
						P.Pos=q0;P.Vel=q1-q0;
						P.Size=sz*(0.6+0.9*dn);
						P.StartAlpha=min(1.,boost*0.3*dn*(0.8+0.4*SquadSnBeam.Noise(n+1200)));
						level.SpawnParticle(P);
						n++;
					}
				}
				t+=max(1.,sz*0.5);
			}
		}
	}
}
