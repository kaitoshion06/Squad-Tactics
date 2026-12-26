//Squad Tactics: what the game says when a marine kills a player (packed as zscript/squad_obituary.zs).
//The lines: OBITUARIES in build.py, LANGUAGE keys SQOB_<group>_1, _2, ... One is picked per death, by the clock:
//the same on every player's screen, and no random number is used up.
enum SquadObKinds{SOB_NONE,SOB_GUN,SOB_FRAG,SOB_MELEE,SOB_HERP,SOB_PISTOL}
extend class HDPlayerPawn{
	int squadobkind;Actor squadobby; //the last marine that hurt him, and with what: bleeding or burning to death goes by it
}
extend class HDMobBase{
	int squadfragat; //level.time one of his frags last went off
}
extend class HDHumanoid{
	//"" = not one of our marines
	string SquadObGroup(){
		if(SquadEngi())return "ENGINEER";
		if(self is "ShellShadeMarine")return "SHELLSHADE";
		if(self is "ChainsawMarine")return "CHAINSAW";
		string g="";
		if(self is "ShotgunMarine")g="SHOTGUN";
		else if(self is "SniperMarine")g="SNIPER";
		else if(self is "RocketMarine")g="ROCKET";
		else if(self is "ThunderMarine")g="THUNDER";
		else if(self is "VulcanetteMarine")g="VULC";
		else if(self is "BFGMarine")g="BFG";
		else if(self is "ZM66Marine")g="ZM66";
		else if(self is "SMGMarine")g="SMG";
		if(g!=""&&squadgun)switch(squadtype){ //fights on with a gun he picked up
			case SHG_SMG:return "SMG";
			case SHG_ZM66:return "ZM66";
			case SHG_VULC:return "VULC";
			case SHG_HUNTER:case SHG_SLAYER:return "SHOTGUN";
		}
		return g;
	}
	//his 9 mm comes from an SMG, not the pistol
	bool SquadObSmg(){
		if(squadgun)return squadtype==SHG_SMG;
		let o=HDOperator(self);return self is "SMGMarine"&&o&&o.wep>=0;
	}
	int SquadObKind(Actor victim,Actor inflictor,Name mod){
		if(inflictor is "SquadHerpBoom")return SOB_HERP;
		if(mod=="bleedout"||mod=="hot"||inflictor==victim)return SOB_NONE; //from an earlier hit
		if(inflictor==self&&(mod=="bashing"||mod=="jointlock"))return SOB_MELEE;
		if(inflictor is "HDFragGrenade"||inflictor is "HDFragGrenadeRoller")return SOB_FRAG;
		//launcher grenades throw the same fragments: only a frag of his going off right now counts
		if(inflictor&&inflictor.GetClass()=="HDB_frag"&&SquadObitHandler.FragOff(self))return SOB_FRAG;
		if(inflictor is "HDB_9"&&!SquadObSmg())return SOB_PISTOL;
		return SOB_GUN;
	}
	override string GetObituary(Actor victim,Actor inflictor,Name mod,bool playerattack){
		string g=SquadObGroup();
		if(g=="")return super.GetObituary(victim,inflictor,mod,playerattack);
		int k=SquadObKind(victim,inflictor,mod);
		let p=HDPlayerPawn(victim);
		if(k==SOB_NONE&&p&&p.squadobby==self)k=p.squadobkind;
		if(k==SOB_HERP)g="HERP";else if(k==SOB_FRAG)g="FRAG";else if(k==SOB_MELEE)g="MELEE";else if(k==SOB_PISTOL)g="PISTOL";
		string key="SQOB_"..g.."_";
		int n=0;
		while(Stringtable.Localize("$"..key..(n+1))!=key..(n+1))n++;
		if(n<1)return super.GetObituary(victim,inflictor,mod,playerattack);
		int r=((level.time*1103515245+12345)>>>16)&0x7fff; //mixed: bleeding and burning kill on every 4th tic or so
		return Stringtable.Localize("$"..key..(1+r%n));
	}
}
class SquadObitHandler:EventHandler{
	array<HDFragGrenadeRoller> rolls;
	static bool FragOff(HDMobBase m){
		if(m.squadfragat&&level.time-m.squadfragat<=10)return true; //its last fragments can land a few tics later
		let h=SquadObitHandler(EventHandler.Find("SquadObitHandler"));if(!h)return false;
		for(int i=0;i<h.rolls.size();i++){let r=h.rolls[i];if(r&&r.target==m&&r.bnointeraction)return true;}
		return false;
	}
	override void WorldThingSpawned(WorldEvent e){
		if(e.Thing is "HDFragGrenadeRoller"&&!(e.Thing is "SquadSmokeRoller"))rolls.push(HDFragGrenadeRoller(e.Thing));
	}
	override void WorldThingDestroyed(WorldEvent e){
		let r=HDFragGrenadeRoller(e.Thing);if(!r)return;
		int i=rolls.Find(r);if(i<rolls.size())rolls.Delete(i);else return;
		let m=HDMobBase(r.target);if(m&&r.bnointeraction)m.squadfragat=level.time;
	}
	override void WorldThingDamaged(WorldEvent e){
		let p=HDPlayerPawn(e.Thing);if(!p||!e.DamageSource)return;
		let m=HDHumanoid(e.DamageSource);
		if(!m){if(e.DamageSource!=p){p.squadobby=null;p.squadobkind=SOB_NONE;}return;}
		int k=m.SquadObKind(p,e.Inflictor,e.DamageType);if(k==SOB_NONE)return;
		p.squadobby=m;p.squadobkind=k;
	}
}
