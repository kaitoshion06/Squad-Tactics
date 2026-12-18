// Weapon keys in pickup order (sqai_pickslots): the first gun you carry is on key 1, the next on 2
// and so on up to 8 (more guns share key 8). Fists stay on key 1 after the first gun; items on
// keys 9 and 0 and anything else that is not a gun keep their usual key. Off = engine slots.
extend class HDPlayerPawn{
	// Gun types in pickup order: a type keeps its key while you carry one of it, so swapping in a
	// duplicate (HD moves one into your spares) does not move it to the back.
	array<class<Weapon> > sqpickorder;

	// A gun: not wimpy, not fists, normally on keys 1-8.
	bool SquadPickGun(Weapon w){
		if(!w||!player||w.bwimpy_weapon||w.bcheatnotweapon||w is "HDFist")return false;
		bool found;int slot,idx;
		[found,slot,idx]=player.weapons.LocateWeapon(w.GetClass());
		return found&&slot>=1&&slot<=8;
	}

	// Drop gun types no longer carried, append new ones (inventory chain is newest first).
	void SquadPickTrack(){
		for(int i=sqpickorder.size()-1;i>=0;i--){
			let cls=sqpickorder[i];
			if(!cls||!SquadPickGun(Weapon(FindInventory(cls,true))))sqpickorder.delete(i);
		}
		array<class<Weapon> > fresh;
		for(inventory it=inv;it;it=it.inv){
			let w=Weapon(it);
			if(!w)continue;
			class<Weapon> cls=w.GetClass();
			if(sqpickorder.find(cls)==sqpickorder.size()&&fresh.find(cls)==fresh.size()&&SquadPickGun(w))fresh.push(cls);
		}
		for(int i=fresh.size()-1;i>=0;i--)sqpickorder.push(fresh[i]);
	}

	// Carried weapons on a key (1-9, 0), first choice first.
	void SquadPickKey(int key,out array<Weapon> ws){
		ws.clear();
		if(key>=1&&key<=8){
			for(int i=0;i<sqpickorder.size();i++){
				let w=sqpickorder[i]?Weapon(FindInventory(sqpickorder[i],true)):null;
				if(min(i+1,8)==key&&w)ws.push(w);
			}
		}
		for(int j=player.weapons.SlotSize(key)-1;j>=0;j--){
			let w=Weapon(FindInventory(player.weapons.GetWeapon(key,j)));
			if(w&&!SquadPickGun(w)&&ws.find(w)==ws.size())ws.push(w);
		}
	}

	// All keys in order 1-9, 0.
	void SquadPickAll(out array<Weapon> ws){
		ws.clear();
		array<Weapon> k;
		for(int key=1;key<=10;key++){
			SquadPickKey(key%10,k);
			for(int i=0;i<k.size();i++)if(ws.find(k[i])==ws.size())ws.push(k[i]);
		}
	}

	// Next usable weapon in ws after cur (or the first one).
	Weapon SquadPickStep(array<Weapon> ws,Weapon cur,int dir,bool checkammo){
		int n=ws.size();
		if(!n)return null;
		int at=cur?ws.find(cur):n;
		int start=at<n?at:(dir>0?n-1:0);
		for(int s=1;s<=n;s++){
			let w=ws[((start+dir*s)%n+n)%n];
			if(w&&(!checkammo||w.CheckAmmo(Weapon.EitherFire,false)))return w;
		}
		return null;
	}

	Weapon SquadPickCur(){
		if(player.PendingWeapon!=WP_NOCHANGE&&player.PendingWeapon)return player.PendingWeapon;
		return player.ReadyWeapon;
	}

	override Weapon PickWeapon(int slot,bool checkammo){
		if(!player||!CVar.GetCVar('sqai_pickslots',player).GetBool())return super.PickWeapon(slot,checkammo);
		SquadPickTrack();
		array<Weapon> ws;
		SquadPickKey(slot,ws);
		let w=SquadPickStep(ws,player.ReadyWeapon,1,checkammo);
		return w?w:player.ReadyWeapon;
	}

	override Weapon PickNextWeapon(){
		if(!player||!CVar.GetCVar('sqai_pickslots',player).GetBool())return super.PickNextWeapon();
		SquadPickTrack();
		array<Weapon> ws;
		SquadPickAll(ws);
		let w=SquadPickStep(ws,SquadPickCur(),1,true);
		return w?w:player.ReadyWeapon;
	}

	override Weapon PickPrevWeapon(){
		if(!player||!CVar.GetCVar('sqai_pickslots',player).GetBool())return super.PickPrevWeapon();
		SquadPickTrack();
		array<Weapon> ws;
		SquadPickAll(ws);
		let w=SquadPickStep(ws,SquadPickCur(),-1,true);
		return w?w:player.ReadyWeapon;
	}
}

// Keeps the pickup order current every tic, so a gun picked up and dropped between key presses
// still lines up right.
class SquadPickSlotHandler:EventHandler{
	override void WorldTick(){
		for(int i=0;i<MAXPLAYERS;i++){
			if(!playeringame[i])continue;
			if(!CVar.GetCVar('sqai_pickslots',players[i]).GetBool())continue;  // each player's own setting (same on every PC)
			let p=HDPlayerPawn(players[i].mo);
			if(p)p.SquadPickTrack();
		}
	}
}
