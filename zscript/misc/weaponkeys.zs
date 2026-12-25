// Weapon keys page (Squad Tactics Miscellanea > Weapon keys): one bindable row per weapon, "use <class>"
// selects it if you carry it. Lists every weapon loaded (HD's and add-ons'), grouped by its usual
// number key. HD's number keys keep working.
class SquadWeaponKeys{
	// HD weapons a player can carry (add-on ones too): named, not replaced by another class, not a powered-up twin.
	static clearscope void List(out array<class<Weapon> > ws){
		ws.clear();
		array<string> tags;
		for(int i=0;i<AllActorClasses.size();i++){
			class<Weapon> c=(class<Weapon>)(AllActorClasses[i]);
			if(!c||!(c is "HDWeapon")||c is "NullWeapon"||Actor.GetReplacement(c)!=c)continue; //NullWeapon: sprinting
			let d=GetDefaultByType(c);
			if(d.bPowered_Up)continue;
			string tag=d.GetTag("");
			if(tag==""||tag==c.GetClassName()||tag.IndexOf("(cheat!)")>=0)continue; //no tag: base classes and helpers
			let pc=(class<Weapon>)(c.GetParentClass());
			if(pc&&GetDefaultByType(pc).GetTag("")==tag)continue; //same name as its parent: a variant (downed bandaging, test backpack, abstract fist base)
			int k=Key(c),j=0;
			while(j<ws.size()&&(Key(ws[j])<k||(Key(ws[j])==k&&tags[j]<=tag)))j++;
			ws.Insert(j,c);tags.Insert(j,tag);
		}
	}
	// Sort order: keys 1-9, then 0, then weapons on no key.
	static clearscope int Key(class<Weapon> c){
		int s=GetDefaultByType(c).SlotNumber;
		return s==0?10:s<0?11:s;
	}
}

class SquadWeaponKeysMenu:OptionMenu{
	override void Init(Menu parent,OptionMenuDescriptor desc){
		bool filled=false; //weapon rows go below the MENUDEF rows, once per game session
		for(int i=0;i<desc.mItems.size();i++)if(desc.mItems[i] is "OptionMenuItemControl")filled=true;
		if(!filled){
			if(desc.mItems.size())desc.mItems.Push(new("OptionMenuItemStaticText").Init(" "));
			array<class<Weapon> > ws;
			SquadWeaponKeys.List(ws);
			int last=-1;
			for(int i=0;i<ws.size();i++){
				int k=SquadWeaponKeys.Key(ws[i]);
				if(k!=last){
					if(last>=0)desc.mItems.Push(new("OptionMenuItemStaticText").Init(" "));
					desc.mItems.Push(new("OptionMenuItemStaticText").Init(k==11?"No number key":"Usually on key "..(k%10),1));
					last=k;
				}
				string tag=GetDefaultByType(ws[i]).GetTag();tag=tag.Left(1).MakeUpper()..tag.Mid(1);
				desc.mItems.Push(new("OptionMenuItemControl").Init(tag,"use "..ws[i].GetClassName()));
			}
			if(!ws.size())desc.mItems.Push(new("OptionMenuItemStaticText").Init("No weapons loaded"));
			desc.mItems.Push(new("OptionMenuItemStaticText").Init(" "));
			desc.mItems.Push(new("OptionMenuItemSquadKeysReset").Init("Reset everything in this page to default","sqai_reset_weaponkeys"));
		}
		super.Init(parent,desc);
	}
}

//weapon keys page reset (build.py MENUDEF has no row for it here: this is added after the weapon rows).
//resets sqai_pickslots (same as sqai_reset_weaponkeys); the key binds go back to unbound (they have no default).
class OptionMenuItemSquadKeysReset:OptionMenuItemSafeCommand{
	override bool MenuEvent(int mkey,bool fromcontroller){
		if(mkey==Menu.MKEY_MBYes){
			array<class<Weapon> > ws;
			SquadWeaponKeys.List(ws);
			for(int i=0;i<ws.size();i++)Bindings.UnbindACommand("use "..ws[i].GetClassName());
			//the engine drops a subclass's command while the yes/no box is still open: reset the page's setting here
			let cv=CVar.GetCVar("sqai_pickslots",players[consoleplayer]);
			if(cv)cv.ResetToDefault();
			Menu.MenuSound("menu/choose");
			return true;
		}
		return Super.MenuEvent(mkey,fromcontroller);
	}
}
