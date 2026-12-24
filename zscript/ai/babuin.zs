// Babuin instincts (Babuins and cloaked Babuins, hostile ones only): blood scent, circling, feeding, being flung off by a roll or by mashing Use.
// Blood scent (sqai_babscent): one that doesn't see its target, or has none, smells players' blood on the floor (misc/blood.zs) within
// sqai_babsmell m, newer than sqai_babfresh s, and runs from drop to drop, to the newest it can walk straight to. Darkness and smoke don't matter; walls and
// shut doors block it. The blood only leads it along: it must see or hear a player to attack. Off = HD's own chase.
extend class Babuin{
	SquadBloodPool squadscent; //drop it runs to
	int squadscdat; //when what it knows was new: it saw its target, or the last drop it reached was made (only newer blood counts)
	int squadscchk,squadscprog,squadscgot; //next smell; last time it got closer to the drop; last drop reached
	double squadscbest;int squadscside;
	bool SquadScentPick(){
		squadscchk=level.time+18+random(0,4);
		let bh=SquadBloodHandler.Get();if(!bh)return false;
		vector3 nose=(pos.xy,pos.z+height*0.7);double r=sqai_babsmell*HDCONST_ONEMETRE;
		int oldest=level.time-int(sqai_babfresh*TICRATE),looks=0;
		let h=SquadRouteHandler.Get();SquadBloodPool got=null;vector2 last=(1e9,1e9);
		for(int i=bh.trail.size()-1;i>=0;i--){ //newest first
			let p=bh.trail[i];if(!p)continue;
			if(p.made<oldest||p.made<=squadscdat)break; //nothing newer is left
			if(!p.bleeder||p.bleeder.health<1||level.Vec3Diff(nose,p.pos).length()>r||(p.pos.xy-last).length()<HDCONST_ONEMETRE)continue;
			last=p.pos.xy;
			if(++looks>16)break;
			if(!SquadWire.Sees(nose,p.pos+(0,0,4),1e9))continue;
			got=p; //none in a straight walk = the oldest one looked at, the next along the path the player took
			if(!h||!h.done||h.WalkAs(self,pos.xy,p.pos.xy)>=0)break;
		}
		if(got){
			if(!squadscent)squadscgot=level.time;
			if(got==squadscent)return true;
			squadscent=got;squadscprog=level.time;squadscbest=1e9;
			if(target==got.bleeder)lasttargetpos=got.pos;
			SquadAILog.Every(self,"scent",3,String.Format("blood scent: runs to blood %.0f s old, %.1f m off",(level.time-got.made)/double(TICRATE),level.Vec3Diff(pos,got.pos).length()/HDCONST_ONEMETRE));
			return true;
		}
		return false;
	}
	void SquadSniff(int t){frame=4;tics=t;vel.xy*=0.3;if(!random(0,2))A_Vocalize(activesound,volume:0.6);} //stands with its nose down
	void SquadScentEnd(string why){squadscent=null;SquadAILog.Mob(self,"blood scent: "..why);}
	//true = it follows blood, HD's chase is skipped for this call
	bool SquadScentRun(int flags,double speedmult){
		if(!sqai_babscent||!sqai_bloodkeep||bfriendly||health<1||flags&(CHF_FLEE|CHF_DONTMOVE)||bfrightened||threat||latchtarget||!inpainablesequence(self)){squadscent=null;return false;}
		if(target&&target.health>0&&targetinsight){
			squadscdat=level.time;
			if(squadscent)SquadScentEnd("sees its target");
			return false;
		}
		if(pos.z>floorz&&!bonmobj)return false;
		let ht=Heat(FindInventory("Heat"));if(ht&&ht.realamount>100)return false; //on fire: HD's own panic
		if(!squadscent&&(level.time<squadscchk||!SquadScentPick()))return false;
		//what HD's chase does first: eyes, ears, grenades, then gas and fire (it never notices tripwires or door busters)
		if(target&&target.health>0)CheckTargetInSight();
		else{
			target=null;
			if(A_HDLook(LOF_NOJUMP)&&target){squadscdat=level.time;SquadScentEnd("notices its target");return false;}
		}
		if(target&&targetinsight){squadscdat=level.time;SquadScentEnd("sees its target");return false;}
		A_CheckImmediateThreats();if(threat){squadscent=null;return false;}
		int hz=SquadGas.Chase(self,speedmult);if(!hz)hz=SquadMonHaz(speedmult);
		if(hz)return hz>1;
		if(reactiontime>0)reactiontime--;
		if(level.time>=squadscchk)SquadScentPick(); //fresher blood in reach
		if(!squadscent)return false;
		vector2 d=level.Vec2Diff(pos.xy,squadscent.pos.xy);double l=d.length();
		if(l<radius*2){
			squadscdat=squadscent.made;squadscent=null;
			if(SquadScentPick()){if(!random(0,5)){SquadSniff(random(10,20));return true;}d=level.Vec2Diff(pos.xy,squadscent.pos.xy);l=d.length();}
			else{SquadScentEnd("the trail ends");movepos.xy=pos.xy+AngleToVector(angle,256);SquadSniff(random(20,40));return true;}
		}
		if(l<squadscbest-8){squadscbest=l;squadscprog=level.time;}
		if(level.time-squadscprog>TICRATE*2||level.time-squadscgot>TICRATE*8){ //stuck: leaves this drop for a newer one
			squadscdat=squadscent.made;squadscent=null;
			if(!SquadScentPick())SquadScentEnd("can't get to the blood");
			return false;
		}
		if(l<1)return true;
		CheckFootStepSound();
		if(!random(0,60))A_Vocalize(activesound,volume:0.7);
		SquadBabStep(VectorAngle(d.x,d.y),min(l,8),speedmult);
		return true;
	}
	//one push toward angle a at chase pace; a wall or somebody in the way = along it, the side that worked last first. face: looks there instead
	bool SquadBabStep(double a,double look,double speedmult,double face=1e9){
		bool ok=true;
		if(!CheckMove(pos.xy+AngleToVector(a,look))){
			ok=false;
			if(!squadscside)squadscside=randompick(-1,1);
			for(int i=0;i<8;i++){
				double b=a+(i&1?-squadscside:squadscside)*(i/2+1)*25;
				if(CheckMove(pos.xy+AngleToVector(b,8))){if(i&1)squadscside=-squadscside;a=b;break;}
			}
		}
		angle+=clamp(deltaangle(angle,face<1e9?face:a),-40,40);
		if(vel dot vel<=speed*5.)vel.xy+=AngleToVector(a,speed*0.16*speedmult); //HD's own push
		return ok;
	}
	//---- circling (sqai_babcircle): while another enemy is looking at the player, up to 2 Babuins at once stop their charge sqai_babring m
	//off, circle and growl. One goes in when the player looks away, reloads, bleeds or is badly hurt, comes within 4 m or hurts it, when no
	//other enemy has looked at the player for 1 s, or after sqai_babcirctime s. A lone one, or a third, charges ----
	actor squadcrwho;int squadcrwchk,squadcrwseen; //who it circles; next look for another enemy watching the player; when one last did
	bool SquadCircleBacked(){ //another enemy (Babuins too) is after the same player, faces them and sees them
		if(level.time>=squadcrwchk){
			squadcrwchk=level.time+9;
			let it=ThinkerIterator.Create("HDMobBase");HDMobBase m;
			while(m=HDMobBase(it.Next())){
				if(
					m==self||m.target!=target||m.health<1||!m.bismonster||m.bfriendly||m is "HDBarrel"||!m.targetinsight||HDMobBase.SquadIsDown(m)
					||absangle(m.angle,m.AngleTo(target))>60||!m.CheckSight(target)
				)continue;
				squadcrwseen=level.time;break;
			}
		}
		return squadcrwseen&&level.time-squadcrwseen<TICRATE;
	}
	bool SquadCircleFull(){ //2 others circle this player or are on their way to
		int n=0;let it=ThinkerIterator.Create("Babuin");Babuin b;
		while(b=Babuin(it.Next()))if(b!=self&&b.health>0&&!b.bfriendly&&b.target==target&&(b.squadcrst==1||b.squadcrst==2)&&++n>1)return true;
		return false;
	}
	int squadcrst,squadcrt0,squadcrat,squadcrseen,squadcrchk,squadcraway,squadcrrel,squadcrhp,squadcrside,squadcrwall; //st: 0 not rolled this fight, 1 on its way in, 2 circling, 3 attacks
	string SquadCircleWhy(){ //a reason to go in ("" = none)
		let p=target.player;double m=HDCONST_ONEMETRE;
		if(health<squadcrhp)return "hurt";
		squadcrhp=health; //it heals while hunting
		if(Distance3D(target)<4.2*m)return "you came close";
		if(p&&squadcrst==2){
			if(absangle(target.angle,target.AngleTo(self))>60){if(!squadcraway)squadcraway=level.time;else if(level.time-squadcraway>TICRATE/2)return "you looked away";}else squadcraway=0;
			if(squadcrrel&&level.time-squadcrrel<TICRATE&&level.time-squadcrrel>3&&!(p.weaponstate&WF_WEAPONREADY))return "you reload";
		}
		if(level.time<squadcrchk)return "";
		squadcrchk=level.time+9;
		if(target.health<50)return "you are badly hurt";
		if(HDBleedingWound.findbiggest(target))return "you bleed";
		return "";
	}
	//2 = circles (HD's chase skipped), 1 = still on its way in, 0 = HD's own chase
	int SquadCircle(statelabel missilestate,int flags,double speedmult){
		if(!target||target.health<1||squadcrst&&level.time-squadcrseen>TICRATE*10)squadcrst=0; //the fight is over
		if(squadcrst&&squadcrst!=3&&target!=squadcrwho)squadcrst=0; //it went for somebody else in between
		if(
			!sqai_babcircle||bfriendly||!target||target.health<1||!HDMobBase.SquadIsPlayer(target)||!missilestate||squadcrst==3&&!targetinsight
			||flags&(CHF_FLEE|CHF_DONTMOVE|CHF_WANDER)||bfrightened||threat||latchtarget||health<1||!inpainablesequence(self)||pos.z>floorz&&!bonmobj
		)return 0;
		if(squadcrst==2)CheckTargetInSight();
		if(targetinsight)squadcrseen=level.time;
		if(squadcrst==3)return 0;
		double m=HDCONST_ONEMETRE,d=Distance2D(target),ring=sqai_babring*m;
		if(!squadcrst){
			if(!targetinsight||d>ring+9*m)return 0;
			if(!SquadCircleBacked()){if(d<ring)squadcrst=3;return 0;} //alone: charges, and once inside the ring it stays with that
			squadcrwho=target;squadcrhp=health;squadcrchk=0;squadcraway=squadcrrel=squadcrwall=0;squadcrt0=level.time;squadcrside=randompick(-1,1);
			string why=SquadCircleWhy();
			if(why==""&&SquadCircleFull())why="two others circle already";
			if(why!=""||!SquadAI.Roll(sqai_babcirclechance)){squadcrst=3;SquadAILog.Mob(self,"circling: attacks at once"..(why!=""?", "..why:""));return 0;}
			squadcrst=1;
		}
		let ht=Heat(FindInventory("Heat"));if(ht&&ht.realamount>100)return 0;
		string why=SquadCircleWhy();
		if(why==""){
			if(!SquadCircleBacked())why="no other enemy looks at you";
			else if(squadcrst==1&&level.time-squadcrt0>TICRATE*8)why="no way to its circle";
			else if(squadcrst==2&&level.time-squadcrat>=sqai_babcirctime*TICRATE)why="waited long enough";
			else if(squadcrst==2&&level.time-squadcrseen>TICRATE)why="lost sight of you";
			else if(squadcrwall>=6)why="no room to circle";
		}
		if(why!=""){
			squadcrst=3;SquadAILog.Mob(self,"circling: goes in, "..why);
			if(!targetinsight)return 0;
			A_Vocalize(seesound);SetStateLabel("missile");return 2;
		}
		if(squadcrst==1){
			if(d>ring+m)return 1;
			squadcrst=2;squadcrat=level.time;let rw=new("SquadBabReloadWatch");rw.b=self;SquadAILog.Mob(self,String.Format("circling: %.1f m from you",d/m));
		}
		int hz=SquadGas.Chase(self,speedmult);if(!hz)hz=SquadMonHaz(speedmult);
		if(hz)return hz>1?2:0;
		if(reactiontime>0)reactiontime--;
		CheckFootStepSound();
		if(!random(0,14))A_Vocalize(activesound,pitch:frandom(0.8,0.9));
		//sideways round the player, easing onto the ring; its head stays on the player
		double to=AngleTo(target),off=clamp((d-ring)/m*25,-50,50);
		for(int i=0;i<2;i++){
			double a=to-squadcrside*(90-off);
			vector2 q=pos.xy+AngleToVector(a,16);double md=maxdropoffheight;maxdropoffheight=maxstepheight;bool ok=CheckMove(q,PCM_DROPOFF);maxdropoffheight=md;
			if(ok){SquadBabStep(a,8,speedmult*0.7,to);squadcrwall=max(0,squadcrwall-(level.time&1));return 2;}
			squadcrside=-squadcrside;squadcrwall++;
		}
		angle+=clamp(deltaangle(angle,to),-40,40);
		return 2;
	}
	//---- feeding (sqai_babfeed): with nothing to fight it walks to a corpse in sight and eats 20-60 s, seeing only what is right in front
	//of it and hearing players within sqai_babfeedhear m, up to sqai_babfeedn at one corpse; disturbed = attacks without circling. A corpse
	//eaten for sqai_babfeedgib s, all of them added up, is gibbed HD's own way (where HD can gib it), otherwise it is left as it is ----
	HDMobBase squadfd;int squadfdno,squadfdlook,squadfdt0,squadfdtil; //the corpse; no meal before; next look for one; walk started; eats until
	double squadfdang; //faces this way while eating
	int squadfdeat; //its eating is counted on the corpse up to here
	int squadfdside;vector2 squadfdwas; //which way it walks round others at the corpse; where it was a step ago
	void SquadFeedEnd(string why,bool angry){
		SquadAILog.Mob(self,"feeding: ends, "..why);
		if(angry){squadcrst=3;squadcrseen=level.time;}
		else lastheard=null; //what it ignored while eating
		squadfdno=level.time+TICRATE*(squadfdtil?60:20);
		squadfd=null;squadfdtil=0;
	}
	void SquadFeedBlood(){ //some monsters bleed with a bullet puff, and HD has monsters flee from those: plain blood for them, or it scares itself off
		vector3 at=squadfd.pos+(frandom(-4,4),frandom(-4,4),6);
		class<actor> bt=squadfd.bloodtype;
		if(!(bt is "NotQuiteBloodSplat")){squadfd.SpawnBlood(at,angle+180,2);return;}
		let x=spawn("BloodSplatSilent",at,ALLOW_REPLACE);
		if(x&&squadfd.BloodColor)x.Translation=squadfd.BloodTranslation;
	}
	bool SquadFeedFull(HDMobBase c){ //enough others eat this corpse or are on their way to it
		int n=0;let it=ThinkerIterator.Create("Babuin");Babuin b;
		while(b=Babuin(it.Next()))if(b!=self&&b.squadfd==c&&b.health>0&&++n>=sqai_babfeedn)return true;
		return false;
	}
	bool SquadFeedPick(){
		squadfdlook=level.time+TICRATE*2+random(0,TICRATE);
		if(random(0,2))return false;
		double r=sqai_babfeedm*HDCONST_ONEMETRE,bd=1e9;HDMobBase got=null;let h=SquadRouteHandler.Get();
		vector3 eye=(pos.xy,pos.z+height*0.8);
		let it=BlockThingsIterator.Create(self,r);
		while(it.Next()){
			let c=HDMobBase(it.thing);
			if(!c||c.health>0||!c.bcorpse||c is "Babuin"||c is "HDBarrel"||c is "Boner"||c.bnoblood||abs(c.pos.z-c.floorz)>4)continue;
			double d=Distance2D(c);
			if(d>=min(bd,r)||!SquadWire.Sees(eye,c.pos+(0,0,4),1e9)||h&&h.done&&h.WalkAs(self,pos.xy,c.pos.xy)<0||SquadFeedFull(c))continue;
			bd=d;got=c;
		}
		if(!got)return false;
		squadfd=got;squadfdside=0;squadfdt0=level.time;squadfdtil=0;
		SquadAILog.Mob(self,String.Format("feeding: goes to a dead %s %.1f m off",got.GetClassName(),bd/HDCONST_ONEMETRE));
		return true;
	}
	//true = on its way to a corpse or eating (HD's wandering skipped)
	bool SquadFeed(){
		if(!squadfd){
			if(!sqai_babfeed||bfriendly||health<1||target||bambush||goal||threat||level.time<squadfdno||level.time<squadfdlook||pos.z>floorz&&!bonmobj)return false;
			if(!SquadFeedPick())return false;
		}
		if(!sqai_babfeed||squadfd.health>0||!squadfd.bcorpse){SquadFeedEnd(squadfd.health>0?"it got up":"nothing left",false);return false;}
		if(threat||target){SquadFeedEnd("disturbed",true);return false;}
		int lf=LOF_NOJUMP;
		if(squadfdtil){ //A_HDLook takes its maxheardist as the least distance, so the reach is checked here
			actor snd=SquadHeardWho();
			if(!snd||Distance3D(snd)>sqai_babfeedhear*HDCONST_ONEMETRE)lf|=LOF_NOSOUNDCHECK;
		}
		if(A_HDLook(lf,lookfov:squadfdtil?60:-1)&&target){
			SquadFeedEnd("noticed "..(HDMobBase.SquadIsPlayer(target)?"you":"an enemy"),true);
			A_Vocalize(seesound);SetStateLabel("see");return true;
		}
		vector2 d=level.Vec2Diff(pos.xy,squadfd.pos.xy);double l=d.length();
		int hz=SquadGas.Chase(self,1.);if(!hz)hz=SquadMonHaz(1.);
		if(hz){SquadFeedEnd("gas or fire",false);return hz>1;}
		if(!squadfdtil){
			if(level.time-squadfdt0>TICRATE*12){SquadFeedEnd("can't get to it",false);return false;}
			bool near=l<=radius+10;double pace=0.5,a=l>0?VectorAngle(d.x,d.y):angle;
			if(!near&&l<radius*8){
				Babuin o=null;
				for(double k=8;!o&&(k<9||k<l-radius*3.2);k+=8)if(!CheckMove(pos.xy+d/l*k)){o=Babuin(blockingmobj);if(!o)break;}
				if(o&&o.squadfd==squadfd&&o.squadfdtil&&l<=radius*3.5&&!CheckMove(pos.xy+d/l*8))near=true; //another one eats there: this is as close as it gets
				else if(o){ //round the corpse to a free side, all the same way round, or two would meet and block each other; the other way at a wall
					if(!squadfdside)squadfdside=1;
					double off=90-clamp((l-radius*5.5)*3,-40,40);
					if(!CheckMove(pos.xy+AngleToVector(a+squadfdside*off,8))&&!blockingmobj)squadfdside=-squadfdside;
					if((pos.xy-squadfdwas).length()<1)off=150; //caught on somebody's corner: back a step
					a+=squadfdside*off;pace=1;
				}
			}
			squadfdwas=pos.xy;
			if(!near){CheckFootStepSound();SquadBabStep(a,8,pace);return true;}
			squadfdeat=level.time;squadfdtil=level.time+TICRATE*random(20,60);
			squadfdang=l>1?VectorAngle(d.x,d.y):angle;vel.xy=(0,0); //or it slides over the corpse and turns round
			SquadAILog.Mob(self,String.Format("feeding: eats for %.0f s",(squadfdtil-level.time)/double(TICRATE)));
		}
		squadfd.squadeaten+=level.time-squadfdeat;squadfdeat=level.time;
		if(level.time>=squadfdtil||l>radius+40){SquadFeedEnd(level.time>=squadfdtil?"full":"moved away",false);return false;}
		if(sqai_babfeedgib>0&&squadfd.squadeaten>=sqai_babfeedgib*TICRATE&&!squadfd.bgibbed&&!squadfd.bnoextremedeath&&squadfd.bodydamage<=squadfd.GetGibBodyDamage()){
			squadfd.bodydamage=squadfd.GetGibBodyDamage()+1; //HD's DamageTicker gibs it from here
			SquadAILog.Mob(self,"feeding: tore the corpse apart");
		}
		vel.xy*=0.3;
		angle+=clamp(deltaangle(angle,squadfdang),-40,40);
		int bite=(level.time/7)%3;
		frame=4+bite;tics=7; //E F G: its bite
		if(bite==1&&!random(0,1)){A_StartSound("babuin/bite",CHAN_WEAPON,volume:0.5,pitch:frandom(0.85,1.));SquadFeedBlood();}
		return true;
	}
	//a dying Pain Lord/Knave's panic or a Pain Lord's order (painlord.zs): everything of its own stands aside
	bool SquadPainRules(){
		if(!squadpainp)return false;
		if(squadfd)SquadFeedEnd("a Pain Lord or Knave matters more",false);
		squadscent=null;squadcrst=0;return true;
	}
	override void A_HDChase(statelabel meleestate,statelabel missilestate,int flags,double speedmult){
		if(SquadPainRules()){super.A_HDChase(meleestate,missilestate,flags,speedmult);return;}
		if(squadfd)SquadFeedEnd("disturbed",true);
		int c=SquadCircle(missilestate,flags,speedmult);
		if(c>1)return;
		if(c)missilestate=null; //on its way in to circle: no lunge yet
		if(!SquadScentRun(flags,speedmult))super.A_HDChase(meleestate,missilestate,flags,speedmult);
	}
	override void A_HDWander(int flags){ //idle: blood gets it going at its hunting pace
		if(SquadPainRules())super.A_HDWander(flags);
		else if(SquadScentRun(flags,1.)){if(squadfd)SquadFeedEnd("smells fresh blood",false);SetStateLabel("see");}
		else if(SquadFeed()){if(squadfd&&curstate.Frame==3&&InStateSequence(curstate,ResolveState("spawnwander")))SetStateLabel("spawnwander");} //never on to HD's sniffing, which looks and listens at full range
		else super.A_HDWander(flags);
	}
}
//while one circles: the player's reload key every tic, or a quick tap slips between two of its steps
class SquadBabReloadWatch:Thinker{
	Babuin b;
	override void Tick(){
		if(!b||b.squadcrst!=2||!b.target||b.health<1){Destroy();return;}
		if(b.target.player&&b.target.player.cmd.buttons&BT_RELOAD)b.squadcrrel=level.time;
	}
}
//---- flung off (sqai_babfling): each roll the player starts may throw off every Babuin or Lost Soul (lostsoul.zs) hanging on them, the way the player rolls,
//whichever side it hangs on; hitting a wall hurts it by its speed, from sqai_babflingkill m/s up it can kill a healthy one;
//a Babuin also hurts and shoves the enemies it flies into (sqai_babflinghit, from sqai_babflinghitspd m/s up) ----
extend class HDPlayerPawn{
	void SquadRollFling(int amt){ //from ForwardRoll, once fallroll is set
		if(fallroll!=amt||sqai_babfling<=0&&sqai_skullfling<=0)return; //only added to a roll already under way
		let it=ThinkerIterator.Create("HDMobBase");HDMobBase b;
		while(b=HDMobBase(it.Next()))if(b.SquadGrip()==self&&b.health>0&&SquadAI.Roll(b.SquadGripSkull()?sqai_skullfling:sqai_babfling))
			SquadBabFlight.Fling(b,self,amt>0?angle:angle+180,b.SquadGripSkull()?sqai_skullflingspd:sqai_babflingspd,"your roll");
	}
}
//---- hanging on a player: forces the weapon down (sqai_bablower) and only lets go when the player mashes Use (sqai_babmash), rolls, or
//squeezes it against a wall. Several share the presses, one after
//the other, straight away from the player, the faster the mashing the harder ----
extend class HDMobBase{
	virtual actor SquadGrip(){return null;} //who it hangs on
	virtual void SquadGripEnd(){}
	int squadgripat,squadgriplast; //since when it hangs on a player, last tic it did
	void SquadGripStamp(){if(level.time-squadgriplast>2)squadgripat=level.time;squadgriplast=level.time;}
	virtual bool SquadGripSkull(){return false;} //a Lost Soul: its own settings (sqai_skull*)
}
extend class Babuin{
	override actor SquadGrip(){return latchtarget;}
	override void SquadGripEnd(){latchtarget=null;}
	double SquadLatchSlip(){ //from its Tick while it hangs on: moved farther than this in one tic = it lets go
		let p=HDPlayerPawn(latchtarget);
		if(p&&p.player&&!p.player.bot&&p.player.mo==p){
			p.squadbabt=level.time;SquadGripStamp();
			if(sqai_babmash)return 100; //only a teleport
		}
		return frandom(10,100);
	}
}
extend class HDPlayerPawn{
	int squadbabt,squadskullt; //last tic a Babuin, a Lost Soul hung on this player
	array<int> squadmash; //when Use was pressed, this struggle
	double squadmashprog;int squadmashmost; //how near the next one is to off (0-1); most hanging on at once, this struggle: they share the presses
	int squadheldlast,squadmashagain; //last tic one hung on; how many times in a row it happened again soon after
	bool squadusewas,squadusehide;
	clearscope bool SquadHeldAt(int t) const{int d=level.time-t;return t>0&&d>=0&&d<3&&health>0;}
	clearscope bool SquadBabOn() const{return SquadHeldAt(squadbabt);}
	clearscope bool SquadSkullOn() const{return SquadHeldAt(squadskullt);}
	bool SquadBabLower(){return !incapacitated&&(sqai_bablower&&SquadBabOn()||sqai_skulllower&&SquadSkullOn());}
	int SquadMashNeed(bool skull){ //presses for all that hang on together: fewer each time it happens again soon, more for each extra one, never above the full number
		int full=max(2,skull?sqai_skullmashn:sqai_babmashn),less=skull?sqai_skullmashless:sqai_babmashless;
		int one=max(min(full,skull?sqai_skullmashmin:sqai_babmashmin),full-less*squadmashagain);
		return max(2,min(full,one+less*(squadmashmost-1)));
	}
	void SquadBabStruggle(){ //from PlayerThink, before the gun and the engine read this tic's keys
		bool use=!!(player.cmd.buttons&BT_USE),fresh=use&&!squadusewas;squadusewas=use;
		if(SquadBabLower()){ //lets go of the trigger, or a gun firing on full auto would never come down
			let w=HDWeapon(player.readyweapon);
			if(w&&(!w.bdontnull||w is "NullWeapon"))player.cmd.buttons&=~(BT_ATTACK|BT_ALTATTACK|BT_RELOAD|BT_USER1|BT_USER2|BT_USER3|BT_USER4);
		}
		bool bab=sqai_babmash&&SquadBabOn(),skull=sqai_skullmash&&SquadSkullOn();
		if(use&&(bab||skull||squadusehide)){squadusehide=true;player.cmd.buttons&=~BT_USE;player.oldbuttons&=~BT_USE;} //no doors, pickups or kicks from mashing, nor from the last press held on
		else squadusehide=false;
		if(!bab&&!skull){squadmash.clear();squadmashprog=0;squadmashmost=0;return;}
		array<HDMobBase> on;let it=ThinkerIterator.Create("HDMobBase");HDMobBase b;
		while(b=HDMobBase(it.Next()))if(b.health>0&&b.SquadGrip()==self&&(b.SquadGripSkull()?skull:bab)){ //longest on you first
			int i=0;while(i<on.size()&&on[i].squadgripat<=b.squadgripat)i++;
			on.insert(i,b);
		}
		if(on.size()){
			if(!squadmashmost){ //a new struggle
				int d=level.time-squadheldlast;
				squadmashagain=squadheldlast>0&&d>=0&&d<=(on[0].SquadGripSkull()?sqai_skullmashsecs:sqai_babmashsecs)*TICRATE?squadmashagain+1:0;
			}
			squadheldlast=level.time;
		}
		squadmashmost=max(squadmashmost,on.size());
		if(!fresh||!on.size())return;
		int n=squadmash.size();
		if(n&&level.time-squadmash[n-1]>TICRATE){squadmash.clear();squadmashprog=0;}
		squadmash.push(level.time);n=squadmash.size();
		double rate=(n-1)*double(TICRATE)/max(1,level.time-squadmash[0]);
		squadmashprog+=double(squadmashmost)/SquadMashNeed(on[0].SquadGripSkull());
		int k=0;
		for(;k<on.size()&&squadmashprog>0.999;k++){
			b=on[k];squadmashprog-=1;bool sk=b.SquadGripSkull();double top=sk?sqai_skullflingspd:sqai_babflingspd;
			SquadBabFlight.Fling(b,self,AngleTo(b),min(top,max(6,top*rate/max(1,sk?sqai_skullmashfast:sqai_babmashfast))),String.Format("mashing Use (%.1f presses/s)",rate));
		}
		if(!k)return;
		squadmashprog=max(0,squadmashprog);
		bool lb=false,ls=false; //what is still on
		for(;k<on.size();k++)if(on[k].SquadGripSkull())ls=true;else lb=true;
		if(bab&&!lb)squadbabt=0;
		if(skull&&!ls)squadskullt=0;
	}
}
//the tip while one hangs on you, drawn on each player's own screen (sqai_babtip, per player): white with a black outline, the key in green,
//the letters HD's own messages use. They bob, and the line gets a little bigger the nearer it is to off, with a kick on every press
extend class HDMobBase{int squadeaten;} //tics Babuins have eaten this corpse, all together
class SquadBabTip:EventHandler{
	override void WorldThingRevived(WorldEvent e){let m=HDMobBase(e.Thing);if(m)m.squadeaten=0;}
	static ui string Key(PlayerInfo pl){ //the player's Use key, "" = nothing to show
		let p=HDPlayerPawn(pl.mo);
		if(!p||!(sqai_babmash&&p.SquadBabOn()&&CVar.GetCVar('sqai_babtip',pl).GetBool())&&!(sqai_skullmash&&p.SquadSkullOn()&&CVar.GetCVar('sqai_skulltip',pl).GetBool()))return "";
		int a,b;[a,b]=Bindings.GetKeysForCommand("+use");
		return a?Bindings.NameKeys(a,0):"Use";
	}
	static ui double,double Push(HDPlayerPawn p,double now){ //how near to off (0-1, sinks when the mashing stops), kick of the last press (1 fading to 0)
		int n=p.squadmash.size();if(!n)return 0,0;
		double dt=now-p.squadmash[n-1];
		return min(1.,p.squadmashprog)*clamp(2-dt*2/TICRATE,0,1),clamp(1-dt/7,0,1);
	}
	const CAPTOP=2;const CAPS=10; //the font's capitals: first row, height
	static ui double Step(int c){return c==32?6:NewConsoleFont.GetCharWidth(c)+1.5;}
	static ui double Wide(string t,double s){
		double w=0;
		for(int i=0;i<int(t.CodePointCount());i++){int c=GetCode(t,i);w+=Step(c)*s;}
		return w;
	}
	static ui int GetCode(string t,int n){int c=0;int at=0;for(int i=0;i<=n;i++)[c,at]=t.GetNextCodePoint(at);return c;}
	override void RenderOverlay(RenderEvent e){
		string w[3];w[1]=Key(players[consoleplayer]);
		if(w[1]=="")return;
		w[0]="Smash ";w[2]=" to get it off!";let f=NewConsoleFont;
		double now=level.time+e.FracTic,prog,kick;[prog,kick]=Push(HDPlayerPawn(players[consoleplayer].mo),now);
		double sc=max(1.,Screen.GetHeight()/450.)*(1+0.15*prog+0.1*kick);
		double x=(Screen.GetWidth()-Wide(w[0],sc)-Wide(w[1],sc*1.35)-Wide(w[2],sc))*0.5,cy=Screen.GetHeight()*0.68;
		int n=0;
		for(int k=0;k<3;k++){
			double s=k==1?sc*1.35:sc;
			for(int i=0;i<int(w[k].CodePointCount());i++){
				int c=GetCode(w[k],i);
				if(c==32){x+=Step(c)*s;continue;}
				double gy=cy-(CAPS*0.5+CAPTOP)*s-sin(now*16-n*32)*1.6*sc;n++; //the letters bob in a wave
				for(int a=0;a<360;a+=45) //outline
					Screen.DrawChar(f,Font.CR_UNTRANSLATED,x+cos(a)*1.2*sc,gy+sin(a)*1.2*sc,c,DTA_ScaleX,s,DTA_ScaleY,s,DTA_FillColor,0x000000);
				Screen.DrawChar(f,Font.CR_UNTRANSLATED,x,gy,c,DTA_ScaleX,s,DTA_ScaleY,s,DTA_FillColor,k==1?0x77FF6F:0xFFFFFF);
				x+=Step(c)*s;
			}
		}
	}
}
extend class HDMobBase{
	bool SquadFlingClear(vector2 d){ //no wall within 18 units that way (monster-only blocking lines don't count)
		for(int i=8;i<20;i+=10){
			blockingline=null;
			if(SquadCheckWalls(pos.xy+d*i))continue;
			let l=blockingline;
			if(
				l&&l.backsector&&l.flags&Line.ML_BLOCKMONSTERS&&!(l.flags&(Line.ML_BLOCKING|Line.ML_BLOCKEVERYTHING))
				&&max(l.frontsector.floorplane.ZAtPoint(pos.xy),l.backsector.floorplane.ZAtPoint(pos.xy))<=pos.z+maxstepheight
				&&min(l.frontsector.ceilingplane.ZAtPoint(pos.xy),l.backsector.ceilingplane.ZAtPoint(pos.xy))>=pos.z+height
			)continue;
			return false;
		}
		return true;
	}
}
class SquadBabFlight:Thinker{
	HDMobBase b;actor by;vector2 was;int t; //its speed a tic ago
	double spin;int way;bool landed; //a Lost Soul whirls round 3 to 5 times: degrees left, which way; done flying, only finishing its turns
	vector3 from;array<actor> struck; //where it was a tic ago; enemies it already hit
	bool air; //a Lost Soul with weight (sqai_skullweight) until this ends: falls and skids like a Babuin
	static double Units(double ms){return ms*HDCONST_ONEMETRE/TICRATE;} //m/s to map units a tic
	static void Fling(HDMobBase b,actor by,double a,double ms,string how){ //a: the way it flies, ms: m/s
		a+=frandom(-15,15);
		b.SquadGripEnd();
		b.SetStateLabel("pain");
		b.vel=(Actor.AngleToVector(a,Units(ms)),frandom(3,5));
		b.A_StartSound("weapons/smack",CHAN_BODY,CHANF_OVERLAP,volume:0.6);
		let f=new("SquadBabFlight");f.b=b;f.by=by;f.was=b.vel.xy;f.from=b.pos;if(b.SquadGripSkull()){f.spin=360*random(3,5);f.way=randompick(-1,1);}
		f.air=sqai_skullweight&&b.SquadGripSkull()&&b.bnogravity;if(f.air)b.bfloat=b.bnogravity=false;
		SquadAILog.Mob(b,String.Format("flung off by %s at %.0f m/s",how,ms));
	}
	override void OnDestroy(){if(b&&air)b.bfloat=b.bnogravity=true;super.OnDestroy();}
	override void Tick(){
		if(!b||b.health<1||b.SquadGrip()||++t>TICRATE*3){Destroy();return;}
		if(b.IsFrozen()){t--;return;}
		if(spin>0){
			double d=min(spin,clamp(spin*0.08,20,90));spin-=d; //slows down towards the end
			b.A_SetAngle(b.angle+d*way,SPF_INTERPOLATE);
		}
		if(!landed){
			double v=was.length(),now=b.vel.xy.length();
			Strike(v,now<v*0.5);if(!b||b.health<1){Destroy();return;}
			if(v>Units(5)&&now<v*0.5&&!b.SquadFlingClear(was/v)){landed=true;Hit(v);if(!b||b.health<1){Destroy();return;}}
			else if(now<Units(5))landed=true;
		}
		if(landed&&spin<=0){Destroy();return;}
		if(b.bnogravity)b.vel*=0.95; //a Lost Soul without weight drifts, slowing down like after its own charge
		was=b.vel.xy;from=b.pos;
		b.tics=max(b.tics,2); //can't run or bite until it has slowed down
	}
	void Strike(double v,bool stopped){ //enemies on the stretch it flew this tic
		double ms=v/Units(1);
		if(sqai_babflinghit<=0||b.SquadGripSkull()||ms<max(1,sqai_babflinghitspd))return;
		vector2 d=was/v,a=from.xy,go=level.Vec2Diff(a,b.pos.xy);
		if(stopped)go+=d*b.radius; //it stops short of what is in its way
		double len=go.length();if(len>v+b.radius*2)return; //teleported
		int n=max(1,int(ceil(len/8)));double lo=min(from.z,b.pos.z),hi=max(from.z,b.pos.z)+b.height;
		array<actor> hit;
		let it=BlockThingsIterator.Create(b,len+128);
		while(it.Next()){
			let m=it.thing;
			if(!m||m==b||m==by||m.player||!m.bismonster||!m.bshootable||m.health<1||m is "HDBarrel"||by&&m.IsFriend(by)||struck.Find(m)<struck.Size()||hit.Find(m)<hit.Size())continue;
			let h=HDMobBase(m);if(h&&h.SquadGrip())continue; //still hangs on someone
			if(m.pos.z>=hi||m.pos.z+m.height<=lo)continue;
			vector2 o=level.Vec2Diff(a,m.pos.xy);double r=m.radius+b.radius+1;bool on=false;
			for(int i=0;i<=n&&!on;i++){vector2 q=o-go*(double(i)/n);on=abs(q.x)<r&&abs(q.y)<r;}
			if(on&&b.CheckSight(m))hit.Push(m);
		}
		for(int i=0;i<hit.Size()&&b;i++){
			let m=hit[i];if(!m||m.health<1)continue;
			struck.Push(m);
			int dmg=max(1,int(sqai_babflinghit*(ms/25)**2*frandom(0.75,1.25))),hp=m.health;
			b.A_StartSound("misc/punch",CHAN_BODY,CHANF_OVERLAP);
			b.A_StartSound("weapons/smack",CHAN_BODY,CHANF_OVERLAP,volume:min(1.,ms/25));
			if(!m.bdontthrust&&m.mass>0)m.vel.xy+=was*min(0.5,0.5*b.mass/m.mass);
			string s=String.Format("flies into %s at %.0f m/s, %d damage",m.GetClassName(),ms,dmg);
			m.DamageMobj(b,by,dmg,"falling",DMG_THRUSTLESS);
			if(b)SquadAILog.Mob(b,s..(m?String.Format(", health %d to %d",hp,m.health):""));
		}
	}
	void Hit(double v){
		double ms=v/Units(1),k=ms/max(1,b.SquadGripSkull()?sqai_skullflingkill:sqai_babflingkill);
		if(b.SquadGripSkull()&&!air){b.A_StartSound("weapons/smack",CHAN_BODY,CHANF_OVERLAP,volume:min(1.,k)*0.6);SquadAILog.Mob(b,String.Format("hits a wall at %.0f m/s, unhurt",ms));return;} //weightless: walls only stop it
		int dmg=int(b.SpawnHealth()*k*k*frandom(0.5,1.));
		b.A_StartSound("misc/punch",CHAN_BODY,CHANF_OVERLAP);
		b.A_StartSound("weapons/smack",CHAN_BODY,CHANF_OVERLAP,volume:min(1.,k));
		int hp=b.health;string s=String.Format("hits a wall at %.0f m/s, %d damage",ms,dmg);
		let m=b;
		if(dmg>0)m.DamageMobj(by,by,dmg,"falling",DMG_THRUSTLESS);
		if(m)SquadAILog.Mob(m,s..String.Format(", health %d to %d",hp,m.health));
	}
}
