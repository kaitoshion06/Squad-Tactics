// Blood trails for the other enemies on foot (sqai_mobblood): zombies, Imps, Ninja Pirates, Knaves, Pain Lords, Arch-Viles and the like. Marines
// (marinesearch.zs) and Babuins (babuin.zs) have their own. One that doesn't see its target, or strolls about without one, goes from drop to drop of a
// player's blood (misc/blood.zs) within sqai_mobbloodm m, newer than sqai_mobbloodfresh s, to the newest it can walk straight to. HD's own chase does
// everything else (eyes, ears, attacks, threats): only the direction it walks changes. Walls and shut doors block it. Off = HD's behaviour.
class SquadMobBlood play{
	SquadBloodPool drop; //the one it walks to
	int dat; //when what it knows was new: it saw or heard its target, or the last drop it reached was made (only newer blood counts)
	int chk,off,prog,fails;double best; //next look; pause until; last time it got closer; tries that got it nowhere
	bool straight; //it can walk straight to the drop
	vector2 last; //where it knew its target to be
}
extend class HDMobBase{
	SquadMobBlood squadbl;int squadblno; //0 not looked at yet, 1 follows blood, 2 never
	static bool SquadBlNever(HDMobBase m){
		return m.default.bfloat||m is "Babuin"||m is "Boner"||m is "Mancubus"||m is "Balor"||m is "SatanRobo"||m is "Spiderdemon"
			||m is "FlyZapper"||m is "FlySpitter"||m is "Hatchling"||m is "HDBarrel"||m is "HDBossBrain"||SquadLadder.IsMarine(m);
	}
	bool SquadBlPick(SquadMobBlood b){
		b.chk=level.time+(b.drop?18:30)+(int(abs(pos.x))&7);
		let bh=SquadBloodHandler.Get();if(!bh||!bh.trail.size())return false;
		vector3 eye=(pos.xy,pos.z+height*0.8);double r=sqai_mobbloodm*HDCONST_ONEMETRE;
		int oldest=level.time-int(sqai_mobbloodfresh*TICRATE),looks=0;
		let h=SquadRouteHandler.Get();SquadBloodPool got=null;bool line=false;vector2 at=(1e9,1e9);
		for(int i=bh.trail.size()-1;i>=0;i--){ //newest first
			let p=bh.trail[i];if(!p)continue;
			if(p.made<oldest||p.made<=b.dat)break; //nothing newer is left
			if(!p.bleeder||p.bleeder.health<1||target&&p.bleeder!=target)continue;
			if(level.Vec3Diff(eye,p.pos).length()>r||(p.pos.xy-at).length()<HDCONST_ONEMETRE)continue;
			at=p.pos.xy;
			if(++looks>16)break;
			if(!SquadWire.Sees(eye,p.pos+(0,0,4),1e9))continue;
			got=p; //none in a straight walk = the oldest one looked at, the next along the path the player took
			line=!h||!h.done||h.WalkAs(self,pos.xy,p.pos.xy)>=0;
			if(line)break;
		}
		if(!got)return false;
		b.straight=line;
		if(got==b.drop)return true;
		b.drop=got;b.prog=level.time;b.best=1e9;
		SquadAILog.Every(self,"scent",3,String.Format("blood trail: heads for blood %.0f s old, %.1f m off",(level.time-got.made)/double(TICRATE),level.Vec3Diff(pos,got.pos).length()/HDCONST_ONEMETRE));
		return true;
	}
	void SquadBlEnd(SquadMobBlood b,string why){b.drop=null;SquadAILog.Mob(self,"blood trail: "..why);}
	//(HD's Arch-Vile is always frightened: that alone doesn't stop it)
	//from SquadWayDir: the way to the next drop, (0,0) = no blood to follow
	vector2 SquadBloodDir(int flags){
		if(squadblno>1)return (0,0);
		if(!squadblno){squadblno=SquadBlNever(self)?2:1;if(squadblno>1)return (0,0);}
		let b=squadbl;int t=level.time;
		if(
			!sqai_mobblood||!sqai_bloodkeep||bfriendly||bfrightened&&!default.bfrightened||threat||squadpainp||goal||pos.z>floorz&&!bonmobj
			||flags&(CHF_FLEE|CHF_DONTMOVE|CHF_DONTCHANGEMOVEPOS)
			||target&&(!target.player||target.health<1||target.bfrightening)
		){if(b)b.drop=null;return (0,0);}
		if(!b){b=new("SquadMobBlood");squadbl=b;b.last=lasttargetpos.xy;b.chk=t+(int(abs(pos.y))&15);}
		if(target){
			bool heard=level.Vec2Diff(b.last,lasttargetpos.xy).length()>111; //3 m: it heard its target or was told where it is
			if(heard)b.last=lasttargetpos.xy;
			if(targetinsight||heard){
				b.dat=t;b.fails=0;
				if(b.drop)SquadBlEnd(b,targetinsight?"sees its target":"knows better where its target is");
				return (0,0);
			}
		}
		if(t<b.off)return (0,0);
		if(t>=b.chk){
			if(findstate("heal")){ //something to raise goes first, as in HD's chase
				let it=BlockThingsIterator.Create(self,HDCONST_SPEEDOFSOUND);
				while(it.Next())if(HDMobBase.CanHealThis(self,it.thing,0)){b.off=t+TICRATE*2;b.drop=null;return (0,0);}
			}
			SquadBlPick(b);
		}
		if(!b.drop)return (0,0);
		vector2 d=level.Vec2Diff(pos.xy,b.drop.pos.xy);
		if(d.length()<radius*2){
			let was=b.drop;int wd=b.dat,wp=b.prog;double wb=b.best;
			b.dat=was.made;b.drop=null;
			if(!SquadBlPick(b)){b.drop=was;SquadBlKnow(b);SquadBlEnd(b,"the trail ends");return (0,0);}
			if(!b.straight&&d.length()>10){b.drop=was;b.dat=wd;b.prog=wp;b.best=wb;} //the next one is round a corner: all the way to this one first
			else{b.fails=0;let nx=b.drop;b.drop=was;SquadBlKnow(b);b.drop=nx;d=level.Vec2Diff(pos.xy,nx.pos.xy);}
		}
		double l=d.length();
		if(l<b.best-8){b.best=l;b.prog=t;}
		else if(t-b.prog>TICRATE*2){ //something is in the way: HD's own turning for a moment, then leaves this drop for a newer one
			b.prog=t;b.best=1e9;b.off=t+20;
			if(++b.fails>2){b.fails=0;b.dat=b.drop.made;SquadBlEnd(b,"can't get to the blood");}
			return (0,0);
		}
		if(!target){ //strolling: blood puts it on the hunt
			SquadBlHunt(b);
		}
		return l<1?(0,0):d/l*1024;
	}
	void SquadBlHunt(SquadMobBlood b){target=b.drop.bleeder;SquadBlKnow(b);if(findstate("see"))SetStateLabel("see");}
	//an idle Pain Lord never strolls in HD, it only stands and looks: asked once a second (blood.zs)
	void SquadBlIdle(){
		if(target||goal||health<1||bfriendly||bambush||bdormant||bfrightened||threat||squadpainp||!sqai_mobblood||!InStateSequence(curstate,SpawnState))return;
		let b=squadbl;if(!b){b=new("SquadMobBlood");squadbl=b;b.last=lasttargetpos.xy;}
		if(level.time>=b.off&&SquadBlPick(b))SquadBlHunt(b);
	}
	//the drop is where it now thinks its target is
	void SquadBlKnow(SquadMobBlood b){lasttargetpos=b.drop.pos;b.last=lasttargetpos.xy;}
}
