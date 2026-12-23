// AI presets: the menu page (build.py ai_menu_lumps), built-ins (generated SquadPresetData.BUILTIN_*) and
// eight saved presets in hidden string cvars. String cvars hold at most 255 chars, so each saved preset
// is split into chunks. A preset owns every server cvar in AI_MENU before "Everything else": marine
// behaviour, kit, spawns and Adaptive Tactics. Your weapons, goggles, items, robots and personal
// settings are never touched. A saved preset stores only values that differ from the defaults.
class SquadPresets {
	static string SlotName(int slot){
		let cv=CVar.FindCVar("sqai_up_name"..slot);
		return cv?cv.GetString():"";
	}
	static string SlotData(int slot){
		string s="";
		for(int c=0;c<SquadPresetData.Chunks();c++){
			let cv=CVar.FindCVar("sqai_up_data"..slot.."_"..c);
			if(!cv)break;
			string part=cv.GetString();
			if(part.IsEmpty())break;
			s=s..part;
		}
		if(s.Left(3)=="v1|")s=Upgrade(s);
		return s.Left(3)=="v2|"?Rescale(s):s;
	}
	// v2 presets are from before the "1 in N" chances became "in 10": the same chance on the new scale.
	static string Rescale(string data){
		array<string> toks;
		data.Mid(3).Split(toks,";");
		string s="v3|";bool first=true;
		for(int i=0;i<toks.Size();i++){
			string tok=toks[i];
			int eq=tok.IndexOf("=");
			if(eq<1)continue;
			string n=tok.Left(eq);
			double x=SquadDefaultsHandler.Rescale(n,tok.Mid(eq+1).ToDouble());
			if(x>=0){
				let cv=CVar.FindCVar(n);
				if(!cv||abs(x-cv.GetDefaultFloat())<0.0000005)continue;
				tok=n.."="..String.Format("%.6f",x);
			}
			if(!first)s=s..";";
			first=false;
			s=s..tok;
		}
		return s;
	}
	// v1 presets are from before some spawning sliders were split: each new one takes the shared one's value.
	static string Upgrade(string data){
		array<string> toks,names;
		data.Mid(3).Split(toks,";");
		for(int i=0;i<toks.Size();i++)names.Push(toks[i].Left(max(0,toks[i].IndexOf("="))));
		string s="v2|";bool first=true;
		for(int i=0;i<SquadPresetData.CVARS.Size();i++){
			string n=SquadPresetData.CVARS[i],src=n;
			for(int j=0;j<SquadPresetData.SPLIT_NEW.Size();j++)if(SquadPresetData.SPLIT_NEW[j]==n)src=SquadPresetData.SPLIT_OLD[j];
			int k=names.Find(src);
			if(k>=names.Size())continue;
			if(!first)s=s..";";
			first=false;
			s=s..n..toks[k].Mid(toks[k].IndexOf("="));
		}
		return s;
	}
	static bool SlotOk(int slot){return SlotName(slot)!=""&&SlotData(slot).Left(3)=="v3|";}
	static int IndexOf(string n){
		for(int i=0;i<SquadPresetData.CVARS.Size();i++)if(SquadPresetData.CVARS[i]==n)return i;
		return -1;
	}
	static void ResetAll(){
		for(int i=0;i<SquadPresetData.CVARS.Size();i++){
			let cv=CVar.FindCVar(SquadPresetData.CVARS[i]);
			if(cv&&abs(cv.GetFloat()-cv.GetDefaultFloat())>=0.0000005)cv.ResetToDefault(); //only changed ones: every write is a net command, all rows in one tic overflow the engine's buffer
		}
	}
	// "v3|name=value;name=value..." for the owned cvars that are not at their defaults, in AI_MENU order.
	static string Snapshot(){
		string s="v3|";bool first=true;
		for(int i=0;i<SquadPresetData.CVARS.Size();i++){
			string n=SquadPresetData.CVARS[i];
			let cv=CVar.FindCVar(n);
			if(!cv)continue;
			double v=cv.GetFloat(),d=cv.GetDefaultFloat();
			if(abs(v-d)<0.0000005)continue;
			string val;
			if(cv.GetRealType()==CVar.CVAR_Float)val=String.Format("%.6f",v);
			else val=String.Format("%d",cv.GetInt());
			if(!first)s=s..";";
			first=false;
			s=s..n.."="..val;
		}
		return s;
	}
	// Reset the owned cvars to defaults, then apply the values in the snapshot. Unknown names are ignored.
	static bool ApplyData(string data){
		if(data.Left(3)!="v3|")return false;
		ResetAll();
		string body=data.Mid(3);
		if(body.IsEmpty())return true;
		array<string> toks;
		body.Split(toks,";");
		for(int i=0;i<toks.Size();i++){
			string tok=toks[i];
			int eq=tok.IndexOf("=");
			if(eq<1)continue;
			string n=tok.Left(eq);
			if(IndexOf(n)<0)continue; // only preset-owned cvars
			let cv=CVar.FindCVar(n);
			if(!cv)continue;
			double x=tok.Mid(eq+1).ToDouble();
			if(cv.GetRealType()==CVar.CVAR_Float)cv.SetFloat(x);
			else cv.SetInt(int(x)); // int and bool
		}
		return true;
	}
	static bool ApplyBuiltin(int i){
		if(i<0||i>=SquadPresetData.BUILTIN_DATA.Size())return false;
		return ApplyData(SquadPresetData.BUILTIN_DATA[i]);
	}
	static bool ApplyUser(int slot){return SlotOk(slot)&&ApplyData(SlotData(slot));}
	// What the current settings look like: a built-in or saved preset's name if they match it, else "Custom".
	static string Match(){
		string snap=Snapshot();
		for(int i=0;i<SquadPresetData.BUILTIN_DATA.Size();i++)if(snap==SquadPresetData.BUILTIN_DATA[i])return SquadPresetData.BUILTIN_NAMES[i];
		for(int i=0;i<SquadPresetData.Slots();i++)if(SlotOk(i)&&SlotData(i)==snap)return SlotName(i);
		return "Custom";
	}
	static void ClearSlot(int slot){
		let nm=CVar.FindCVar("sqai_up_name"..slot);
		if(nm)nm.SetString("");
		for(int c=0;c<SquadPresetData.Chunks();c++){
			let cv=CVar.FindCVar("sqai_up_data"..slot.."_"..c);
			if(cv)cv.SetString("");
		}
	}
	static bool DeleteSlot(int slot){
		if(slot<0||slot>=SquadPresetData.Slots())return false;
		ClearSlot(slot);
		return true;
	}
	static void SetSlot(int slot,string nm,string data){
		let cv=CVar.FindCVar("sqai_up_name"..slot);
		if(cv)cv.SetString(nm);
		for(int c=0;c<SquadPresetData.Chunks();c++){
			let chunk=CVar.FindCVar("sqai_up_data"..slot.."_"..c);
			if(!chunk)continue;
			int off=c*SquadPresetData.ChunkSize();
			int dlen=data.Length();
			chunk.SetString(off<dlen?data.Mid(off,SquadPresetData.ChunkSize()):"");
		}
	}
	static string CleanName(string s){
		s.StripLeftRight(" ");
		string o="";
		int olen=0;
		int slen=s.Length();
		for(int i=0;i<slen&&olen<30;i++){
			int ch=s.ByteAt(i);
			if(ch<32||ch>126||ch==92||ch==34||ch==59||ch==61)continue; // printable ASCII except \ " ; =
			o.AppendCharacter(ch);
			olen++;
		}
		o.StripLeftRight(" ");
		return o;
	}
	static int SameName(string nm){
		for(int i=0;i<SquadPresetData.Slots();i++){
			string have=SlotName(i);
			if(have!=""&&have.CompareNoCase(nm)==0)return i;
		}
		return -1;
	}
	static int FirstEmpty(){
		for(int i=0;i<SquadPresetData.Slots();i++)if(SlotName(i)=="")return i;
		return -1;
	}
	// >= 0: the slot it went into. -1: empty name. -2: snapshot too long. -3: all slots full.
	static int Save(string raw){
		string nm=CleanName(raw);
		if(nm.IsEmpty())return -1;
		string data=Snapshot();
		int dlen=data.Length();
		if(dlen>SquadPresetData.ChunkSize()*SquadPresetData.Chunks())return -2;
		int slot=SameName(nm);
		if(slot<0)slot=FirstEmpty();
		if(slot<0)return -3;
		SetSlot(slot,nm,data);
		return slot;
	}
	static string TypedName(){
		let cv=CVar.GetCVar('sqai_presetname',players[consoleplayer]);
		return cv?cv.GetString():"";
	}
	static bool CanSave(){
		string nm=CleanName(TypedName());
		return nm!=""&&(SameName(nm)>=0||FirstEmpty()>=0);
	}
}

// Built-in row: applies SquadPresetData.BUILTIN_DATA[index].
class SquadPresetBuiltinItem:OptionMenuItem {
	int mPreset;
	void Setup(int preset){
		mPreset=preset;
		Super.Init(SquadPresetData.BUILTIN_NAMES[preset],"",false);
		mTooltip=SquadPresetData.BUILTIN_TIPS[preset]; // direct: SetTooltip is not available at the release's ZScript 4.5
	}
	override bool Activate(){
		if(!SquadPresets.ApplyBuiltin(mPreset))return false;
		Menu.MenuSound("menu/choose");
		return true;
	}
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		drawLabel(indent,y,selected?OptionMenuSettings.mFontColorSelection:OptionMenuSettings.mFontColor,isGrayed());
		return indent;
	}
}

// Non-selectable status row: at the top of the menu, read every frame so the name follows the settings.
class SquadPresetStatusItem:OptionMenuItem {
	void Setup(){
		Super.Init("Current: ......................................","",false);
	}
	override bool Selectable(){return false;}
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		string s="Current: "..SquadPresets.Match();
		int w=Menu.OptionWidth(s)*CleanXfac_1;
		drawText(indent-w,y,OptionMenuSettings.mFontColorValue,s,false);
		return indent;
	}
}

// A saved preset row. The label is read every frame so a save or delete shows up without rebuilding the menu.
class SquadPresetSlotItem:OptionMenuItem {
	int mSlot;
	void Setup(int slot){
		mSlot=slot;
		Super.Init("WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW","",false); // reserve width for the longest name
	}
	override bool Selectable(){return SquadPresets.SlotOk(mSlot);}
	override bool Activate(){
		if(!SquadPresets.SlotOk(mSlot))return false;
		SquadPresets.ApplyUser(mSlot);
		Menu.MenuSound("menu/choose");
		return true;
	}
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		string nm=SquadPresets.SlotName(mSlot);
		bool ok=SquadPresets.SlotOk(mSlot);
		string label=nm==""?"(empty)":(ok?nm:nm.." (unreadable)");
		int w=Menu.OptionWidth(label)*CleanXfac_1;
		drawText(indent-w,y,selected?OptionMenuSettings.mFontColorSelection:OptionMenuSettings.mFontColor,label,!ok);
		return indent;
	}
}

// Save the current marine AI settings under the typed name. Same name replaces; a new name takes the first empty slot.
class SquadPresetSaveItem:OptionMenuItem {
	void Setup(){
		Super.Init("Save current settings as a preset","",false);
	}
	override bool Activate(){
		int r=SquadPresets.Save(SquadPresets.TypedName());
		if(r>=0){Menu.MenuSound("menu/choose");return true;}
		Menu.MenuSound("menu/change");
		if(r==-2)Menu.StartMessage("Preset not saved: it changes too many settings from the defaults to fit in a saved preset.",1);
		else if(r==-3)Menu.StartMessage("Preset not saved: all eight saved-preset slots are full. Delete one first.",1);
		else Menu.StartMessage("Preset not saved: type a name first.",1);
		return true;
	}
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		drawLabel(indent,y,selected?OptionMenuSettings.mFontColorSelection:OptionMenuSettings.mFontColorMore);
		return indent;
	}
}

// Limit the name field to 30 characters: a user cvar name + value may not exceed 254 characters in the config.
class SquadPresetNameField:OptionMenuItemTextField {
	override bool SetString(int i,String s){
		if(i==0)return Super.SetString(0,s.Left(30));
		return false;
	}
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		if(mEnter){
			String text=Represent();
			int tlen=Menu.OptionWidth(text,false)*CleanXfac_1;
			int newindent=screen.GetWidth()-tlen-CursorSpace();
			if(newindent<indent)indent=newindent;
		}
		drawLabel(indent,y,selected?OptionMenuSettings.mFontColorSelection:OptionMenuSettings.mFontColorMore,isGrayed());
		drawValue(indent,y,OptionMenuSettings.mFontColorValue,Represent(),isGrayed(),false);
		return indent;
	}
}

// First Enter arms, second Enter deletes. Leaving the row disarms.
class SquadPresetDeleteItem:OptionMenuItem {
	int mSlot;
	bool mArmed;
	void Setup(int slot){
		mSlot=slot;
		Super.Init("WWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWWW","",false);
	}
	override bool Selectable(){return SquadPresets.SlotName(mSlot)!="";}
	override bool Activate(){
		string nm=SquadPresets.SlotName(mSlot);
		if(nm=="")return true;
		if(mArmed){
			SquadPresets.DeleteSlot(mSlot);
			mArmed=false;
			Menu.MenuSound("menu/choose");
		}else{
			mArmed=true;
			Menu.MenuSound("menu/change");
		}
		return true;
	}
	override int Draw(OptionMenuDescriptor desc,int y,int indent,bool selected){
		string nm=SquadPresets.SlotName(mSlot);
		bool ok=nm!="";
		if(!selected)mArmed=false;
		string label=!ok?"(empty)":(mArmed?"Press Enter again to delete":nm);
		int w=Menu.OptionWidth(label)*CleanXfac_1;
		drawText(indent-w,y,selected?OptionMenuSettings.mFontColorSelection:OptionMenuSettings.mFontColor,label,!ok);
		return indent;
	}
}

class SquadPresetMenu:OptionMenu {
	override void Init(Menu parent,OptionMenuDescriptor desc){
		if(desc.mItems.Size()==0){
			let cur=new("SquadPresetStatusItem");
			cur.Setup();
			desc.mItems.Push(cur);
			desc.mItems.Push(new("OptionMenuItemStaticText").Init(" "));
			desc.mItems.Push(new("OptionMenuItemStaticText").Init("Built-in presets",1));
			for(int i=0;i<SquadPresetData.BUILTIN_NAMES.Size();i++){
				let it=new("SquadPresetBuiltinItem");
				it.Setup(i);
				desc.mItems.Push(it);
			}
			desc.mItems.Push(new("OptionMenuItemStaticText").Init(" "));
			desc.mItems.Push(new("OptionMenuItemStaticText").Init("Your presets",1));
			for(int i=0;i<SquadPresetData.Slots();i++){
				let it=new("SquadPresetSlotItem");
				it.Setup(i);
				desc.mItems.Push(it);
			}
			desc.mItems.Push(new("OptionMenuItemStaticText").Init(" "));
			let fld=new("SquadPresetNameField");
			fld.Init("Preset name:",'sqai_presetname');
			desc.mItems.Push(fld);
			let sv=new("SquadPresetSaveItem");
			sv.Setup();
			desc.mItems.Push(sv);
			desc.mItems.Push(new("OptionMenuItemStaticText").Init("Same name replaces it; up to eight fit."));
			desc.mItems.Push(new("OptionMenuItemSubmenu").Init("Delete a saved preset...",'SquadPresetDeleteMenu'));
			desc.mItems.Push(new("OptionMenuItemStaticText").Init("Only marine AI settings change."));
			desc.mItems.Push(new("OptionMenuItemStaticText").Init("Weapons, goggles and other options stay as they are."));
		}
		Super.Init(parent,desc);
	}
}

class SquadPresetDeleteMenu:OptionMenu {
	override void Init(Menu parent,OptionMenuDescriptor desc){
		if(desc.mItems.Size()==0){
			desc.mItems.Push(new("OptionMenuItemStaticText").Init("Pick a saved preset to delete."));
			desc.mItems.Push(new("OptionMenuItemStaticText").Init("Press Enter twice to confirm."));
			for(int i=0;i<SquadPresetData.Slots();i++){
				let it=new("SquadPresetDeleteItem");
				it.Setup(i);
				desc.mItems.Push(it);
			}
			desc.mItems.Push(new("OptionMenuItemStaticText").Init(" "));
			desc.mItems.Push(new("OptionMenuItemSubmenu").Init("Back to presets",'SquadPresetMenu'));
		}else{
			for(int i=0;i<desc.mItems.Size();i++)if(desc.mItems[i] is "SquadPresetDeleteItem")SquadPresetDeleteItem(desc.mItems[i]).mArmed=false;
		}
		Super.Init(parent,desc);
	}
}
