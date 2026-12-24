// Squad Tactics: our own help texts, in the place of HD's random "TIP:" lines (spawning, a new map, dying). sqai_tips, per player:
// on = always ours, whatever HD's Help text option says; off = HD's as before. Tips on something that is switched off are left out.
// <use>, <zoom>, <fire mode>... become the keys of the player reading it.
extend class HDPlayerPawn{
	string squadtip; //our last tip as rolled; while helptip still starts with it, the drawing fills in the keys
	bool SquadShowTip(){ //true = shown, HD's own stays away
		string s=SquadTips.Pick(); //rolled whatever the setting is, so every player's game rolls the same
		if(!player||player.bot)return false;
		let c=CVar.GetCVar('sqai_tips',player);
		if(!c||!c.GetBool())return false;
		squadtip=s;
		usegametip(s);
		A_Log(SquadTips.Named(s),true);
		return true;
	}
}
class SquadTips{
	const VERSEN=1; //a Bible verse instead of a tip (in 10)
	static const string TIP[]={
		"You can swap between Thermal and Night Vision with the light amp goggles. Thermal vision allows you to see through smoke and shows invisible enemies.",
		"A monster can't see you through smoke, but it still hears you and may still fire into the smoke if it suspects you are still there.",
		"Coughing in tear gas? A stim clears it sooner and a radsuit keeps it out.",
		"Use a laser sight with a gun in hand to mount it. <laser> switches it on and off, <laser off> takes it off.",
		"A marine notices your laser. The dot or beam can wake it and tells it where you are.",
		"Tap <fire mode> on the Slayer to toggle between one and both barrels.",
		"<altfire> on the Vulcanette puts on a harness that steadies the gun.",
		"You can bind a key to any weapon or item in the Squad Tactics menus.",
		"Marines hear your footsteps. Walk or crouch when you're close, and stay out of water.",
		"A marine can hear you healing and even pulling pins, and it doesn't like to let that carelessness slide.",
		"Any marine that sees a grenade in your hand will not hesitate to shoot immediately.",
		"A Sniper's red laser on you means certain death is coming, break line of sight!",
		"Marines will look for cover when hurt or in need of a reload, and nearby allies may step up to provide cover fire.",
		"Keep firing at a marine in cover and it stays pinned.",
		"Don't camp too long. A marine will flush you out with grenades.",
		"Think that door will save you? Every marine comes equipped with a doorbuster.",
		"Watch doorways and narrow corridors for tripwires.",
		"A downed marine can be stimmed back up by a teammate. You can finish it off, or wait for targets to come help.",
		"A nearby marine on its last legs will not hesitate to take you down with it.",
		"A marine knows the basics of CQC. Don't go thinking you can fist fight it and leave unscathed.",
		"An Engineer guards objectives and will repair and place down HERPs until you kill it.",
		"Marines quickly adapt to weapons and strategies you lean on, but forget even faster. Mix it up!",
		"Enemies follow fresh blood.",
		"Marines can use lifts, teleporters and switches just like you. You are never safe.",
		"Babuin or Lost Soul hanging on you? Mash <use> with all your might! A roll can also fling a Babuin off.",
		"A Fighter Imp that hisses with its arms raised is about to leap. Step aside or face a beating.",
		"A Healer Imp sticks closely behind allies and likes to reserve its fireballs to shield its friends.",
		"Ninja Pirates like to circle around you and look for an opportunity to strike. Watch your six.",
		"A Pain Lord or Knave may charge and shove anything in its path when its shield breaks, be ready to move.",
		"Revenants often yearn to conquer the skies.",
		"Be kind and accepting of others.",
		"Too hard or too easy? Try Squad Tactics AI > Presets.",
		"Want marines that aim and react more like real players? Try the Reality difficulty.",
		"Don't like the way something works? Chances are you can change it to your exact liking in the Squad Tactics menus.",
		"Like pretty colors? Try custom laser and thermal colors in the Squad Tactics Miscellanea menu."
	};
	//King James wording
	static const string VERSE[]={
		"\"The voice of thy brother's blood crieth unto me from the ground.\" - Genesis 4:10",
		"\"For dogs have compassed me: the assembly of the wicked have inclosed me...\" - Psalm 22:16",
		"\"A thousand shall fall at thy side, and ten thousand at thy right hand; but it shall not come nigh thee.\" - Psalm 91:7",
		"\"Be sober, be vigilant; because your adversary the devil, as a roaring lion, walketh about, seeking whom he may devour.\" - 1 Peter 5:8",
		"\"...and the breath came into them, and they lived, and stood up upon their feet, an exceeding great army.\" - Ezekiel 37:10",
		"\"The wicked flee when no man pursueth: but the righteous are bold as a lion.\" - Proverbs 28:1",
		"\"...all they that take the sword shall perish with the sword.\" - Matthew 26:52",
		"\"And the light shineth in darkness; and the darkness comprehended it not.\" - John 1:5",
		"\"And in those days shall men seek death, and shall not find it; and shall desire to die, and death shall flee from them.\" - Revelation 9:6",
		"\"...behold a pale horse: and his name that sat on him was Death, and Hell followed with him.\" - Revelation 6:8",
		"\"Blessed be the LORD my strength, which teacheth my hands to war, and my fingers to fight.\" - Psalm 144:1",
		"\"Put on the whole armour of God, that ye may be able to stand against the wiles of the devil.\" - Ephesians 6:11"
	};
	static bool Fits(int i){ //what tip i is about is switched on (server settings only: all players' games must agree)
		switch(i){
		case 0:return sqai_thermal;
		case 1:return sqai_smoke;
		case 2:return sqai_gas;
		case 3:return sqai_laser;
		case 4:return sqai_laser&&sqai_laserseen;
		case 5:return sqai_slayertoggle;
		case 6:return sqai_vulcstrap;
		case 10:return sqai_nadeshoot;
		case 12:return sqai_coverrange>0;
		case 13:return sqai_coverrange>0&&sqai_supbuild>0;
		case 14:return sqai_campchance>0&&sqai_campfragchance>0;
		case 15:return sqai_bust&&sqai_bustcarry>0&&sqai_doorbust>0;
		case 16:return sqai_tripwire&&sqai_tripset>0;
		case 17:return sqai_helprange>0&&sqai_helpchance>0;
		case 18:return sqai_kamichance>0;
		case 19:return sqai_shove>0;
		case 20:return sqai_engcap>0&&(sqai_engplace||sqai_engrepair);
		case 21:return sqai_adapton&&sqai_adapt>0;
		case 22:return sqai_mobblood;
		case 23:return sqai_rttele;
		case 24:return sqai_babmash&&sqai_skullmash&&sqai_babfling>0;
		case 25:return sqai_imppounce;
		case 26:return sqai_healback&&sqai_healshield;
		case 27:return sqai_piratestalk;
		case 28:return sqai_painshove&&sqai_painchargen>0;
		case 29:return sqai_revjet&&sqai_revjetn>0;
		case 32:return skill!=4; //already on Reality
		}
		return true;
	}
	static string Pick(){
		if(random[squadtip](1,10)<=VERSEN)return SquadTips.VERSE[random[squadtip](0,SquadTips.VERSE.size()-1)];
		array<int> fit;
		for(int i=0;i<SquadTips.TIP.size();i++)if(Fits(i))fit.push(i);
		return "\crSQUAD TACTICS: \cu"..SquadTips.TIP[fit[random[squadtip](0,fit.size()-1)]];
	}
	static clearscope string Named(string s){ //for the console: the actions' names
		s.Replace("<laser off>","Use + Mag Manager");s.Replace("<laser>","Zoom + Mag Manager");
		s.Replace("<use>","Use");s.Replace("<zoom>","Zoom");s.Replace("<fire mode>","Firemode");s.Replace("<altfire>","Altfire");
		return s;
	}
	static ui string Key(string cmd,string nm){
		int a,b;[a,b]=Bindings.GetKeysForCommand(cmd);
		return "\cd"..(a?Bindings.NameKeys(a,0):nm).."\cu";
	}
	static ui string Combo(string own,string first,string nm){ //the action's own key if it has one (the combination is off then)
		int a,b;[a,b]=Bindings.GetKeysForCommand(own);
		return a?Key(own,""):Key(first,nm).." + "..Key("+user3","Mag Manager");
	}
	static ui string Shown(HDPlayerPawn p){ //what the status bar draws: ours with keys and line breaks, any other text as it is
		string s=p.helptip;
		if(p.squadtip==""||s.Left(p.squadtip.Length())!=p.squadtip)return s;
		s.Replace("<laser off>",Combo("squad_laseroff","+use","Use"));
		s.Replace("<laser>",Combo("squad_laser","+zoom","Zoom"));
		s.Replace("<use>",Key("+use","Use"));
		s.Replace("<zoom>",Key("+zoom","Zoom"));
		s.Replace("<fire mode>",Key("+user2","Firemode"));
		s.Replace("<altfire>",Key("+altattack","Altfire"));
		let c=CVar.GetCVar('sqai_sncolor',players[consoleplayer]);
		if(c&&c.GetInt())s.Replace("Sniper's red laser","Sniper's laser");
		let br=NewSmallFont.BreakLines(s,590);
		string o="";
		for(int i=0;i<br.Count();i++)o=o..(i?"\n":"")..br.StringAt(i);
		return o;
	}
}
