// Revenant jetpacks: sqai_revjetn in 10 Revenants have one (not drawn: only flames, light and HD's jetpack sounds). Now and then, with its target in sight, it lifts off for a
// few seconds to strafe round the target or fly up to it, lands and walks again. It attacks as usual in the air, but a missile
// fired up there flies straight (SquadRevRocket). It keeps its distance: with its target within sqai_revjetaway m it flies off
// and fires from any range, where HD's own Revenant holds its missiles and comes to punch. No way to fly off = it acts like HD's own. The path is checked before lift-off, landing spot included. Off (sqai_revjet) = HD's own Revenant.
extend class Boner{
	int squadjet; //0 = not rolled yet, 1 = no jetpack, 2 = has one
	int squadjetst; //0 = on foot, 1 = starting up, 2 = flying, 3 = landing
	int squadjetnext,squadjetcool,squadjetend; //level.time: next look for a flight / rested since the last one (flying away doesn't wait for it) / this stage ends
	int squadjetside; //-1 or 1 = strafes that way round, 0 = flies up to its target, 2 = flies away from it (squadjetang)
	double squadjetang;
	bool squadjetstuck; //its target is close and it found no way to fly off: HD's own Revenant until it does or its target is farther away
	bool squadjetflip; //already turned round once in this flight
	double squadjetrise,squadjetfloor,squadjetlen; //height above the floor; floor it left; planned distance
	int squadjetfire,squadjetlast; //its missile of this flight: fired from (0 = done) / at the latest, level.time
	bool squadjetown; //that missile is under way: it doesn't tire it, so it fires as often as any other on the ground
	vector2 squadjethome; //where it lifted off
	bool squadjetslide; //rolled at lift-off: comes down at full speed and skids to a halt, instead of stopping in the air first
	int squadjetrun; //level.time: runs on after landing until then, before it stops to fire again
	double SquadJetSpeed(){return sqai_revjetspd*HDCONST_ONEMETRE/TICRATE;}
	class<actor> SquadJetShot(){return squadjetst>1?"SquadRevRocket":"BoneDrone";}
	double SquadJetAlt(){ //feet height it wants here
		double z=squadjetside?squadjetfloor:min(lasttargetpos.z,squadjetfloor+8*HDCONST_ONEMETRE);
		return min(max(z,floorz)+squadjetrise,ceilingz-height-4);
	}
	vector2 SquadJetDir(vector2 from){
		vector2 to=level.Vec2Diff(from,lasttargetpos.xy);
		if(to==(0,0))return (0,0);
		if(squadjetside==2)return AngleToVector(squadjetang);
		return squadjetside?RotateVector(to.unit(),squadjetside*(to.length()<(sqai_revjetaway+2)*HDCONST_ONEMETRE?95:80)):to.unit();
	}
	bool SquadJetSafe(vector2 p){ //can land there: no harmful floor, no deep pit
		return level.PointInSector(p).damageamount<1&&getzat(p.x,p.y,0,GZF_ABSOLUTEPOS)>=min(squadjetfloor,lasttargetpos.z)-default.maxdropoffheight;
	}
	double SquadJetStop(){return max(4.5,sqai_revjetaway+1)*HDCONST_ONEMETRE;} //flies up to this far from its target
	bool SquadJetThere(vector2 p){return level.Vec2Diff(p,lasttargetpos.xy).length()<SquadJetStop();}
	bool SquadJetClose(){return squadjet==2&&sqai_revjet&&target&&target.health>0&&target!=goal&&targetinsight&&Distance3D(target)<sqai_revjetaway*HDCONST_ONEMETRE;}
	bool SquadJetAway(double maxl){ //of 7 ways, straight back to sideways, the one that ends farthest from its target (not over 7 m farther than it wants to be)
		double best=0,ang=0,ln=0,m=HDCONST_ONEMETRE,d=level.Vec2Diff(pos.xy,lasttargetpos.xy).length(),a0=HDMath.AngleTo(lasttargetpos.xy,pos.xy);
		squadjetside=2;
		for(int i=0;i<7;i++){
			squadjetang=a0+(i&1?-30:30)*((i+1)/2);
			double l=SquadJetPath(min(maxl,(sqai_revjetaway+5)*m));if(l<3*m)continue;
			double e=level.Vec2Diff(pos.xy+AngleToVector(squadjetang,l),lasttargetpos.xy).length();
			if(e>best+0.5*m){best=e;ang=squadjetang;ln=l;}
		}
		if(best<d+2*m)return false;
		squadjetang=ang;squadjetlen=ln;return true;
	}
	double SquadJetPath(double maxl){ //how far it can fly that way with a landing spot at the end
		double alt=SquadJetAlt(),zb=pos.z,got=0;
		if(alt<zb+0.6*HDCONST_ONEMETRE)return 0; //no headroom
		bool nd=bnodropoff;bnodropoff=false;
		if(CheckMove(pos.xy)){
			vector2 p=pos.xy;setz(alt);
			for(double l=20;l<=maxl;l+=20){
				if(!squadjetside&&SquadJetThere(p))break;
				p+=SquadJetDir(p)*20;
				if(!CheckMove(p))break;
				if(SquadJetSafe(p))got=l;
			}
			setz(zb);
		}
		bnodropoff=nd;return got;
	}
	//how far it still goes from here if it comes down at speed now: 4 units down a tic, then the skid (floor friction takes about 1/11 of its speed a tic)
	double SquadJetCarry(){return max(0,pos.z-floorz)/4*SquadJetSpeed()+vel.xy.length()*10.7;}
	//looks along its way down (curved like its flight) and the skid after it (straight on). 0 = clear, 1 = a wall on the way, 2 = harmful floor or a deep pit
	int SquadJetAhead(){
		double air=max(0,pos.z-floorz)/4*SquadJetSpeed(),c=SquadJetCarry()+20;
		vector2 p=pos.xy,dir=vel.xy.length()>1?vel.xy.unit():SquadJetDir(p);
		for(double l=0;l<c;l+=20){
			if(l<air)dir=SquadJetDir(p);
			p+=dir*20;
			if(!CheckMove(p))return 1;
			if(!SquadJetSafe(p))return 2;
		}
		return 0;
	}
	bool SquadJetSlideNow(){ //time to come down at speed: to end up about where this flight was meant to end, or while there is still room to skid
		double left=(squadjetend-level.time)*SquadJetSpeed();
		if(!squadjetside)left=min(left,level.Vec2Diff(pos.xy,lasttargetpos.xy).length()-SquadJetStop());
		int w=SquadJetAhead();
		if(left>SquadJetCarry()&&w!=1)return false;
		if(w==2)squadjetslide=false; //lands the usual way
		return w!=2;
	}
	void SquadJetGo(string s){
		squadjetslide=SquadAI.Roll(sqai_revjetslide);
		squadjetst=1;squadjetend=level.time+12;
		A_StartSound("jetpack/on",CHAN_7);
		SquadAILog.Every(self,"jet",5,"jetpack: "..s);
	}
	void SquadJetStart(){
		squadjetnext=level.time+3;
		bool away=SquadJetClose();
		if(
			!target||target==goal||target.health<1||!targetinsight||threat&&!away||stunned>TICRATE||waterlevel>0||pos.z>floorz||bonmobj
			||!InStateSequence(curstate,ResolveState("see"))
		)return;
		double m=HDCONST_ONEMETRE,d=Distance2D(target);
		if(!away&&(d<5*m||level.time<squadjetcool))return;
		squadjetnext=level.time+18; //next try if this one finds no room
		double maxl=SquadJetSpeed()*sqai_revjettime*TICRATE*frandom[squadjet](0.7,1.3);
		squadjetfloor=floorz;squadjethome=pos.xy;squadjetflip=false;
		squadjetrise=frandom[squadjet](1.2,2.5)*m;
		if(away){
			squadjetstuck=!SquadJetAway(maxl);
			if(!squadjetstuck)SquadJetGo(String.Format("flies away from its target, %.0f m, %.0f m from it",squadjetlen/m,d/m));
			return;
		}
		bool near=d>SquadJetStop()+4*m&&(lasttargetpos.z>floorz+72||random[squadjet](0,1));
		for(int i=0;i<2;i++){
			if(near){
				squadjetside=0;
				if(d>SquadJetStop()+4*m)squadjetlen=SquadJetPath(maxl);else squadjetlen=0;
			}else{
				squadjetside=randompick[squadjet](-1,1);squadjetlen=SquadJetPath(maxl);
				if(squadjetlen<4*m){squadjetside=-squadjetside;squadjetlen=SquadJetPath(maxl);}
			}
			if(squadjetlen>=4*m){
				SquadJetGo(String.Format("%s, %.0f m, %.0f m from its target",squadjetside?"strafes":"flies up to its target",squadjetlen/m,d/m));
				return;
			}
			near=!near;
		}
	}
	//every flight has its missile 0.3 to 1.3 s after lift-off: at a random moment, then as soon as the shot is clear, at 1.3 s in any case. 8 tics = the wind-up
	void SquadJetMissile(){
		if(!squadjetfire||level.time<squadjetfire-8||!target||target.health<1||!InStateSequence(curstate,ResolveState("see")))return;
		if(
			level.time<squadjetlast-8&&(squadjetst==2||squadjetslide&&pos.z>floorz+40)
			&&!HDMobAI.TryShoot(self,angle:HDMath.AngleTo(pos.xy,lasttargetpos.xy),pitch:HDMath.PitchTo(pos,lasttargetpos))
		)return;
		squadjetfire=0;squadjetown=true;
		SetStateLabel("missile");
	}
	bool SquadJetFree(){bool f=squadjetown;squadjetown=false;return f;} //called as the missile state adds its tiredness
	void SquadJetOff(){
		squadjetst=0;squadjetfire=0;bnogravity=default.bnogravity;bclimber=default.bclimber;
		squadjetcool=level.time+int(sqai_revjetcool*TICRATE*frandom[squadjet](0.667,1.333));
		squadjetnext=level.time+TICRATE*2; //2 s on foot at least
		A_RemoveLight("squadjet");
	}
	//down: runs on at once, the way it was going (after flying up to its target off to one side), or the first way with 4 m of room
	void SquadJetRunOn(){
		squadjetrun=level.time+TICRATE;
		double a=vel.xy.length()>1?VectorAngle(vel.x,vel.y):HDMath.AngleTo(lasttargetpos.xy,pos.xy);
		int side=randompick[squadjet](-60,60);
		for(int i=squadjetside?0:1;i<5;i++){
			vector2 dir=AngleToVector(a+side*((i+1)/2)*(i&1?1:-1)),p=pos.xy;
			int n=0;for(;n<8;n++){p+=dir*20;if(!CheckMove(p,PCM_DROPOFF)||!SquadJetSafe(p))break;}
			if(n==8){movepos=(pos.xy+dir*1024,pos.z);return;}
		}
	}
	void SquadJetFx(){
		if(!(level.time&3)){
			A_StartSound("jetpack/fwoosh",CHAN_AUTO,CHANF_DEFAULT,0.6,pitch:1.2+0.1*(level.time&4));
			if(!(level.time&7))A_StartSound("jetpack/bang",CHAN_AUTO,CHANF_DEFAULT,0.35,pitch:1.3);
		}
		vector3 bk=(pos.xy-AngleToVector(angle,9*scale.x),pos.z+max(0,height-32*scale.y)); //low on its back
		for(int i=-1;i<2;i+=2){
			let f=spawn("SquadRevFlame",(bk.xy+AngleToVector(angle+90,i*5*scale.x),bk.z),ALLOW_REPLACE);
			if(f)f.vel=vel+(frandom[squadjet](-0.5,0.5),frandom[squadjet](-0.5,0.5),-6);
		}
	}
	void SquadJetFly(){
		if(health<1||waterlevel>1||!sqai_revjet||InStateSequence(curstate,ResolveState("falldown"))){SquadJetOff();return;} //the engine dies with it: it drops
		double m=HDCONST_ONEMETRE;
		if(squadjetst==1){
			if(level.time<squadjetend)return;
			squadjetst=2;
			squadjetfire=level.time+random[squadjet](11,45);squadjetlast=level.time+45;
			squadjetend=level.time+int(squadjetlen/SquadJetSpeed()+max(0,SquadJetAlt()-pos.z)/4)+5;
			A_AttachLight("squadjet",DynamicLight.FlickerLight,"ff9040",48,64);
		}
		bnogravity=true;bclimber=false;bnodropoff=false;
		vector3 want=(0,0,0);
		if(squadjetst==2){
			bool over=!target||target.health<1||level.time>=squadjetend||!squadjetside&&SquadJetThere(pos.xy);
			vector2 dir=SquadJetDir(pos.xy);
			if(squadjetslide&&level.time>squadjetlast-34&&SquadJetSlideNow()){
				squadjetst=3;squadjetend=level.time+TICRATE*5;
				if(squadjetfire)squadjetfire=min(squadjetfire,level.time+8); //its missile still goes off before it is down
			}else if(over){
				squadjetslide=false;
				vector2 home=level.Vec2Diff(pos.xy,squadjethome);
				if(SquadJetSafe(pos.xy)||home.length()<16||level.time>squadjetend+TICRATE*4){squadjetst=3;squadjetend=level.time+TICRATE*5;}
				else dir=home.unit(); //nowhere to land here: back to where it came from
			}
			if(squadjetst==2){
				double alt=SquadJetAlt();
				if(CheckMove(pos.xy+dir*20))want.xy=dir*SquadJetSpeed();
				else if(pos.z>=alt-8){ //something in the way: strafes back the other way, or lands
					if(abs(squadjetside)==1&&!squadjetflip){squadjetflip=true;squadjetside=-squadjetside;}
					else squadjetend=min(squadjetend,level.time);
				}
				want.z=clamp((alt-pos.z)*0.15,-3,5);
			}
		}
		if(squadjetst==3){
			if(squadjetslide&&SquadJetAhead()==2){squadjetslide=false;if(pos.z<=floorz+1)vel.xy=(0,0);} //its target moved and so did its way down: stops instead
			if(pos.z<=floorz+1||bonmobj||level.time>squadjetend){
				if(squadjetslide&&vel.xy.length()>2){
					SquadAILog.Every(self,"jetland",5,String.Format("jetpack: lands at %.0f m/s and skids",vel.xy.length()*TICRATE/HDCONST_ONEMETRE));
				}
				SquadJetOff();SquadJetRunOn();return;
			}
			want.z=-3.2;
			if(squadjetslide){
				vector2 dir=SquadJetDir(pos.xy);
				want=(CheckMove(pos.xy+dir*20)?dir*SquadJetSpeed():vel.xy,-4);
			}
		}
		vel+=(want-vel)*0.2;
		angle+=clamp(deltaangle(angle,HDMath.AngleTo(pos.xy,lasttargetpos.xy)),-12,12);
		if(InStateSequence(curstate,ResolveState("see")))frame=1; //legs hang still
		SquadJetMissile();
		SquadJetFx();
	}
	override void DeathDrop(){ //may leave its jetpack behind, once; raised again it has none then
		super.DeathDrop();
		if(squadjet<2||bhasdropped||!sqai_revjet||!SquadAI.Roll(sqai_revjetdrop))return;
		let j=DropNewItem("HDJetPack",256);if(!j)return;
		j.vel=vel+(frandom[squadjet](-0.4,0.4),frandom[squadjet](-0.4,0.4),0.6);
		squadjet=1;
		SquadAILog.Mob(self,"jetpack: dropped");
	}
	override void Tick(){
		super.Tick();
		if(!self||isfrozen())return;
		if(!squadjet){
			if(!sqai_revjet)return;
			squadjet=frandom[squadjet](0,9.999)<sqai_revjetn?2:1;
			squadjetnext=level.time+random[squadjet](TICRATE,TICRATE*4);
		}
		if(squadjetstuck&&target&&Distance3D(target)>=sqai_revjetaway*HDCONST_ONEMETRE)squadjetstuck=false;
		meleethreshold=squadjet==2&&sqai_revjet&&sqai_revjetaway>0&&!squadjetstuck?0:default.meleethreshold; //0 = fires from any range
		if(squadjet<2)return;
		if(level.time<squadjetrun&&frame==10&&health>0&&InStateSequence(curstate,ResolveState("missile")))SetStateLabel("see"); //its flight missile is away: no standing about after it
		if(squadjetst)SquadJetFly();
		else if(sqai_revjet&&health>0&&level.time>=squadjetnext)SquadJetStart();
	}
	override void A_HDChase(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(SquadJetClose()&&!squadjetstuck)bfrightened=true; //about to fly off: doesn't walk up to it
		if(squadjetst==1||squadjetfire||level.time<squadjetrun)missilestate=null; //its flight missile comes first (SquadJetMissile), and it runs before it stops to fire
		super.A_HDChase(meleestate,missilestate,squadjetst>1?flags|CHF_DONTMOVE:flags,speedmult); //in the air the jetpack does the moving
	}
}
class SquadRevFlame:Actor{
	default{+nointeraction +forcexybillboard +bright renderstyle "add";alpha 0.8;scale 0.22;}
	states{spawn:MISL BCD 1 A_FadeOut(0.15);stop;}
}
// A Revenant missile fired in flight: straight to where the target was, blows up on whatever it hits. Can be shot down like the homing one.
class SquadRevRocket:BoneDrone{
	default{-float -mbfbouncer +blockedbysolidactors}
	vector3 squaddir;double squadspd;
	override void PostBeginPlay(){
		super.PostBeginPlay();
		vector3 to=(AngleToVector(angle,cos(pitch)),-sin(pitch));
		let mm=HDMobBase(master);
		if(mm&&mm.target){
			vector3 d=level.Vec3Diff(pos,mm.lasttargetpos+(0,0,mm.target.height*0.6));
			if(d!=(0,0,0))to=d.unit();
		}
		squaddir=(to+(frandom[squadjet](-0.02,0.02),frandom[squadjet](-0.02,0.02),frandom[squadjet](-0.02,0.02))).unit();
		squadspd=10;vel=squaddir*squadspd;
	}
	override void Tick(){
		vector3 was=pos;double v=vel.length();
		super.Tick();
		if(!self||isfrozen()||health<1)return;
		if(GetAge()>1&&level.Vec3Diff(was,pos).length()<v*0.5||pos.z<=floorz||pos.z+height>=ceilingz||GetAge()>TICRATE*8){
			squadsetoff=!master||distance3dsquared(master)>128*128; //HD's rule: only a small bang right beside its Revenant
			A_Die();return;
		}
		squadspd=min(30,squadspd+2);vel=squaddir*squadspd;
	}
	states{
	spawn:
		FATB A 0 nodelay A_StartSound("skeleton/attack",CHAN_VOICE);
	idle:
	see:
	missile:
		FATB AB 2 A_StartSound("boner/drone",CHAN_BODY,CHANF_OVERLAP,volume:0.6,attenuation:0.5);
		loop;
	}
}
