/*
	Purpose:	The manager as a separate program for Test_Connection.ahk. It has real messages and timers, but no keyboard hook: keys and screen are simulated.
	Parameters:	title, version
	License:	MIT, see LICENSE.
*/
#Requires AutoHotkey v2.0
#Warn All, StdOut
global T_IsTest := true
#Include ..\InputHookManager.ahk
T_InputHookManager.Title := A_Args[1], T_InputHookManager.EndTime := 400, T_InputHookManager.WriteTime := 1000, T_InputHookManager.SilentTime := 1000
if (A_Args.Length > 1)
	T_InputHookManager.Version := A_Args[2]
SetTimer(() => ExitApp(), -60000)	;never stays after the tests
T_ManagerProcess.Main()

class T_ManagerProcess extends T_InputHookManager
{
	Open()
	{
		this.Screen := "", this.Slow := 0, super.Open()
		OnMessage(T_InputHookManager.Message("Test"), ObjBindMethod(this, "OnTest"), 10)
	}
	StartHook() => this.Hook := {MinSendLevel: 1}
	NewWatcher() => {MinSendLevel: 0, Start: (*) => 0, Stop: (*) => 0}
	NewHook(IsHolder) => {Input: "", Count: 0, IsClosed: false, Start: (*) => 0, Stop: (*) => 0}
	WaitForKey() => 0
	KeysFor(Text, Back := 0, IsUnicode := false) => (Back > 0 ? "{BackSpace " Back "}" : "") (Text = "" ? "" : "{Raw}" Text)
	Foreground() => 1
	Tell(Text) => this.Screen .= "[message]"
	HideTold() => this.Screen := StrReplace(this.Screen, "[message]")
	RestartHook()
	{
		local P
		for P in this.Programs
			this.Post(P, T_InputHookManager.Event.HookChanged)
	}
	Type(Mode, Level, Text)
	{
		local End := A_TickCount + this.Slow
		this.IsSending := true
		while (A_TickCount < End)	;writes a long text; messages are checked, as in the command Send
			Sleep(-1)
		this.Slow := 0, this.Put(Text), this.IsSending := false
	}
	Put(Text)
	{
		if (RegExMatch(Text, "^\{BackSpace (\d+)\}", &M))
			this.Screen := SubStr(this.Screen, 1, -M[1]), Text := SubStr(Text, M.Len + 1)
		this.Screen .= SubStr(Text, 1, 5) = "{Raw}" ? SubStr(Text, 6) : Text
	}
	OnTest(W, L, *)	;W = 1: key with the code L; 2: writes the screen to a file; 3: hook was installed again; 6, 7: key with the code L down, up
	{
		local File := A_Temp "\" T_InputHookManager.Title ".txt"
		Critical("On")
		if (W = 1 and this.Holder)
			this.Holder.Input .= Chr(L), this.OnHeldChar(this.Holder, Chr(L))
		else if (W = 1)
			this.Screen .= Chr(L), this.OnChar(this.Hook, Chr(L))
		else if (W = 2)
			FileOpen(File, "w", "UTF-8").Write(this.Screen)
		else if (W = 3)
			this.RestartHook()
		else if (W = 6)
			this.OnKeyDown(this.Hook, L, 0)
		else if (W = 7)
			this.OnKeyUp(this.Hook, L, 0), this.Watcher ? this.OnWatchedKeyUp(this.Watcher, L, 0x11D) : 0
		else if (W = 5)
			this.Slow := L
		else if (W = 4)	;the main part of the program stops for ever, only the hook works
			SetTimer(() => DllCall("Sleep", "UInt", 50000), -1)
		return 1
	}
}
