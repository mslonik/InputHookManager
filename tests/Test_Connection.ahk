/*
	Purpose:	Tests of the connection: InputHookClient.ahk with the manager as a separate program. Messages of Windows are real, the keyboard is simulated.
	How to run:	RunAll.ps1, or: AutoHotkey64.exe /ErrorStdOut=utf-8 Test_Connection.ahk | more
	License:	MIT, see LICENSE.
*/
#Include Common.ahk
#Include ..\InputHookClient.ahk
global T_Title := "InputHookManagerTest" ProcessExist(), T_Got := "", T_Text := "", T_Lost := 0, T_Hooks := 0, T_Problem := "", T_Act := ""
T_InputHookClient.Title := T_Title, T_InputHookClient.File := A_ScriptDir '\manager_process.ahk" "' T_Title	;the title is a parameter
OnExit((*) => T_CloseManager())
global Client := T_InputHookClient("Test", 2, {Char: T_OnChar, KeyDown: (Vk, *) => T_Add("(down " Vk ")"), KeyUp: (Vk, *) => T_Add("(up " Vk ")"), Forget: (*) => T_Add("(forget)"), Lost: (*) => T_Lose(), HookChanged: (*) => T_AddHook(), Problem: (Text) => T_SetProblem(Text)})
T_RunAll()

T_Add(Text)
{
	global T_Got .= Text
}
T_Lose()
{
	global T_Lost += 1
}
T_AddHook()
{
	global T_Hooks += 1
}
T_SetProblem(Text)
{
	global T_Problem := Text
}
T_OnChar(Char, IsMenu)	;replaces "btw" with "by the way"
{
	global T_Got .= IsMenu ? "[" Char "]" : Char, T_Text
	if (T_Act)
		return T_Act(Char, IsMenu)
	T_Text .= Char
	if (SubStr(T_Text, -3) = "btw" and Client.Begin(3) = 1)
		Client.Write("by the way"), Client.End(), T_Text := ""
}
T_CloseManager()
{
	local Pid := 0
	DetectHiddenWindows(true)
	while (Pid := WinExist(T_Title " ahk_class AutoHotkeyGUI") ? WinGetPID() : 0)
		ProcessClose(Pid), ProcessWaitClose(Pid, 2)
	try FileDelete(A_Temp "\" T_Title ".txt")
}
T_Do(W, L := 0) => DllCall("SendMessageTimeoutW", "Ptr", Client.Manager, "UInt", T_InputHookClient.Message("Test"), "Ptr", W, "Ptr", L, "UInt", 0, "UInt", 2000, "Ptr*", &R := 0)
T_Type(Text)
{
	loop parse, Text
		T_Do(1, Ord(A_LoopField))
}
T_Screen() => (T_Do(2), FileRead(A_Temp "\" T_Title ".txt", "UTF-8"))
T_New()
{
	global T_Got := "", T_Text := "", T_Act := ""
	T_Equal(Client.Connect(), 1, "connected"), T_Do(1, 8)
	T_Equal(T_Until(() => InStr(T_Got, Chr(8))), 1, "the first character"), T_Got := ""
}
T_After(Text) => SubStr(T_Screen(), InStr(T_Screen(), Chr(8), , -1) + 1) = Text

Test_ManagerIsStarted()
{
	local Start := A_TickCount
	T_Equal(Client.Connect(), 1), T_Equal(Client.IsWelcome, 1), T_Equal(Client.HookTime > 0, 1), T_Out("      connected after " A_TickCount - Start " ms")
}

Test_Replacement()
{
	T_New(), T_Type("a btw b"), T_Equal(T_Until(() => T_After("a by the way b")), 1, T_Screen()), T_Equal(T_Got, "a btw b")
}

Test_NothingIsLostWhenTheProgramIsBusy()	;it cannot take messages for a moment; they wait
{
	local Expected := "", i, End
	T_New()
	loop 200
		Expected .= Chr(97 + Mod(A_Index, 26))
	loop 20
	{
		T_Type(SubStr(Expected, (A_Index - 1) * 10 + 1, 10)), Critical("On"), End := A_TickCount + 30
		while (A_TickCount < End)
			i := Sqrt(A_Index)
		Critical("Off"), Sleep(-1)
	}
	T_Equal(T_Until(() => StrLen(T_Got) >= 200), 1, T_Got), T_Equal(T_Got, Expected)
}

Test_TimeOfAnswer()
{
	global T_Act
	local F := 0, a := 0, Times := "", T, Stamp := 0
	T_New(), DllCall("QueryPerformanceFrequency", "Int64*", &F), T_Act := (*) => DllCall("QueryPerformanceCounter", "Int64*", &Stamp)
	loop 500
	{
		Stamp := 0, DllCall("QueryPerformanceCounter", "Int64*", &a), T_Do(1, 97)
		while (!Stamp)
			Sleep(-1)
		Times .= Format("{:.3f}", (Stamp - a) * 1000 / F) "`n"
	}
	T := StrSplit(Sort(RTrim(Times, "`n"), "N"), "`n"), T_Out("      key -> manager -> program: typical " T[250] " ms, 99 % " T[495] " ms, worst " T[500] " ms"), T_Equal(T[250] < 5, 1)
}

Test_Menu()
{
	global T_Act := ""
	T_New(), T_Act := (Char, IsMenu) => IsMenu ? (Client.Begin(), Client.Write("two"), Client.End()) : Char = "m" ? (Client.Begin(1), Client.Menu(() => true)) : 0
	T_Type("xm2y"), T_Equal(T_Until(() => T_After("xtwoy")), 1, T_Screen()), T_Equal(T_Until(() => T_Got = "xm[2]y"), 1, T_Got)
}

Test_MenuIsConfirmedOnlyAsLongAsItIsOpen()
{
	global T_Act
	local IsOpen := true, Time := T_InputHookClient.KeepTime
	T_InputHookClient.KeepTime := 100, T_New(), T_Act := (Char, IsMenu) => Char = "m" ? (Client.Begin(1), Client.Menu(() => IsOpen)) : 0
	T_Type("m"), Sleep(1200), T_Type("x"), T_Equal(T_After(""), 1, "the menu is open longer than the limit of the manager"), IsOpen := false, T_Equal(T_Until(() => !Client.IsMenu), 1), T_Type("y")
	T_Equal(T_Until(() => T_After("y")), 1, T_Screen()), T_InputHookClient.KeepTime := Time
}

Test_LongSoundWhenAMenuOpens()	;found with real keys: the key typed ahead waited too long and text stayed blocked
{
	global T_Act
	T_New(), T_Act := (Char, IsMenu) => IsMenu ? (Client.Begin(), Client.Write("two"), Client.End()) : Char = "m" ? (Client.Begin(1), Client.Menu(() => true), Critical("On"), T_Busy(300), Critical("Off")) : 0
	T_Type("m2 c"), T_Equal(T_Until(() => T_After("two c")), 1, T_Screen()), T_Type("d"), T_Equal(T_Until(() => T_After("two cd")), 1, T_Screen())
}

Test_Pause()	;F10, picture menu
{
	T_New(), Client.IsPaused := true, T_Type("btw"), Sleep(100), Client.IsPaused := false, T_Type("d"), T_Equal(T_Until(() => T_Got = "d"), 1, T_Got), T_Equal(T_After("btwd"), 1)
}

Test_ChangeAndCatch()	;as ShiftFunctions: Shift before a letter gives a capital, Shift after a letter gives "Ą"
{
	global T_Act
	local Last := "", Results := ""
	T_New(), Client.WatchKeys(1), T_Act := OnChar, Client.On.KeyUp := OnUp
	T_Do(6, 65), T_Type("x"), T_Do(7, 65), T_Do(6, 0xA0), T_Do(7, 0xA0), T_Equal(T_Until(() => Client.IsCatching), 1), T_Type("a"), T_Equal(T_Until(() => T_After("xA")), 1, T_Screen()), T_Equal(Client.IsCatching, 0)
	T_Do(6, 0xA0), T_Do(7, 0xA0), T_Equal(T_Until(() => T_After("xĄ")), 1, T_Screen()), T_Type("a"), T_Do(6, 0xA0), T_Do(7, 0xA0), T_Type("bc"), T_Equal(T_Until(() => T_After("xĄĄbc")), 1, T_Screen()), T_Equal(Results, "111")
	T_Equal(Client.Change(1, "x"), 2, "only as an answer"), Client.On.KeyUp := (Vk, *) => T_Add("(up " Vk ")"), T_Equal(InStr(T_Got, "(down 65)") > 0, 1, "all keys")
	OnChar(Char, *) => (Last := Char, Client.IsCatching ? (Results .= Client.Change(1, "A"), Client.Catch(false)) : 0)
	OnUp(Vk, *) => Vk != 0xA0 ? 0 : Last = "x" ? (Last := "", Client.Catch(true)) : Results .= Client.Change(1, "Ą")
}

Test_ProgramCanBeRecognized()	;Hotstrings does not have to restart ShiftFunctions if it is connected
{
	global T_Hooks
	T_New(), T_Equal(T_InputHookClient.IsUsedBy(A_ScriptHwnd), 1), T_Equal(T_InputHookClient.IsUsedBy(DllCall("GetShellWindow", "Ptr")), 0)
	T_Hooks := 0, T_Equal(T_InputHookClient.MakeFirst(), 1), T_Equal(T_Until(() => T_Hooks = 1), 1)
}

Test_Watcher()	;second program, which only counts released keys
{
	local Seen := "", Second := T_InputHookClient("Stats", 0, {KeyUp: (Vk, Sc) => Seen .= Vk "/" Sc " ", Char: (*) => Seen .= "character", Forget: (*) => Seen .= "forget"}, 5)
	T_New(), T_Equal(Second.Connect(), 1), T_Type("btw"), T_Do(6, 65), T_Do(7, 65), T_Do(6, 163), T_Do(7, 163)
	T_Equal(T_Until(() => Seen = "65/285 163/285 "), 1, Seen), T_Equal(T_Until(() => T_After("by the way")), 1, "the first program works as before"), Second.Close(), T_Do(7, 65), Sleep(50), T_Equal(Seen, "65/285 163/285 ", "after the end")
}

Test_ErrorInTheProgram()	;the manager gets an answer although the function failed
{
	global T_Act := "", T_Errors := 0
	local OnFail := (*) => (T_Errors++, 1)
	T_New(), OnError(T_OnError, 0), OnError(OnFail), T_Act := (*) => (Error("test") is Error ? T_Fail() : 0)
	T_Type("a"), Sleep(100), T_Act := "", OnError(OnFail, 0), OnError(T_OnError), T_Type("b"), T_Equal(T_Until(() => InStr(T_Got, "b")), 1), T_Equal(T_Errors, 1)
}
T_Fail()
{
	throw Error("test")
}

Test_TypingWhenTheProgramIsBusy()	;it stopped for a moment: nothing is lost
{
	T_New(), Critical("On"), T_Type("a"), T_Busy(150), T_Type("b btw c btw d"), T_Busy(400), Critical("Off")
	T_Equal(T_Until(() => T_After("ab by the way c by the way d")), 1, T_Screen()), T_Equal(T_Until(() => T_Got = "ab btw c btw d"), 1, T_Got), T_Type(" btw"), T_Equal(T_Until(() => T_After("ab by the way c by the way d by the way")), 1, T_Screen())
}

Test_ProgramIsBusyVeryLong()	;it is disconnected and comes back
{
	T_New(), T_Type("a"), Critical("On"), T_Busy(1500), Critical("Off")
	T_Equal(T_Until(() => InStr(T_Got, "(forget)")), 1, T_Got), T_Type("btw"), T_Equal(T_Until(() => T_After("aby the way")), 1, T_Screen())
}
T_Busy(Time)
{
	local End := A_TickCount + Time, x
	while (A_TickCount < End)
		x := Sqrt(A_Index)
}

Test_ProgramClosedDuringReplacement()	;held keys have to appear
{
	local Pid := 0
	T_New(), Run('"' A_AhkPath '" "' A_ScriptDir '\client_process.ahk" "' T_Title '"', , , &Pid), Sleep(700)
	T_Type("ak"), Sleep(30), T_Type("xyz"), T_Equal(T_Until(() => T_After("axyz")), 1, T_Screen()), T_Equal(ProcessExist(Pid), 0), T_Equal(T_Until(() => InStr(T_Got, "xyz")), 1)
}

Test_HookWasInstalledAgain()
{
	local Old, Count
	T_New(), Old := Client.HookTime, Count := T_Hooks, Sleep(20), T_Do(3), T_Equal(T_Until(() => T_Hooks = Count + 1), 1), T_Equal(Client.HookTime > Old, 1)
}

Test_ManagerIsClosedDuringReplacement()	;the program is informed and the manager is started again
{
	global T_Lost
	local Start
	T_New(), T_Lost := 0, T_Equal(Client.Begin(), 1), T_CloseManager(), T_Equal(Client.Write("x"), 0, "the program knows that nothing was written"), Client.End()
	Start := A_TickCount, T_Equal(T_Until(() => T_Lost = 1 and Client.IsWelcome, 8000), 1), T_Out("      works again after " A_TickCount - Start " ms"), T_New(), T_Type("btw"), T_Equal(T_Until(() => T_After("by the way")), 1)
}

Test_HungManagerIsClosed()	;otherwise it could hold keys back for ever
{
	global T_Lost
	local Start, Pid := 0
	T_New(), T_Lost := 0, DllCall("GetWindowThreadProcessId", "Ptr", Client.Manager, "UInt*", &Pid), T_Equal(Client.Begin(), 1), T_Do(4), Sleep(30), Start := A_TickCount, T_Equal(Client.Write("x"), 0, "the program does not wait for ever")
	T_Equal(T_Until(() => T_Lost = 1 and Client.IsWelcome, 12000), 1), T_Out("      replaced after " A_TickCount - Start " ms"), T_Equal(ProcessExist(Pid), 0), T_New(), T_Type("btw"), T_Equal(T_Until(() => T_After("by the way")), 1)
}

Test_LongTextIsNotWrittenTwice()	;writing may take longer than the limit of one order, the manager is busy but not hung
{
	local Time := T_InputHookClient.OrderTime
	T_New(), T_InputHookClient.OrderTime := 300, T_Do(5, 1500), T_Equal(Client.Write("long"), 1), T_InputHookClient.OrderTime := Time, T_Equal(T_After("long"), 1, T_Screen())
}

Test_ManagerWhichIsNotReadyYet()	;its window exists, but it does not answer yet: it must not be taken for an old version
{
	local Quits := 0, W := Gui(, T_Title "Early"), Old := T_InputHookClient.Title, Second := T_InputHookClient("Second", 3, {}), Count := (*) => (Quits++, 0)
	OnMessage(T_InputHookClient.Message("Quit"), Count), T_InputHookClient.Title := T_Title "Early", Second.LastStart := A_TickCount
	Second.Tick(), Sleep(50), T_InputHookClient.Title := Old, OnMessage(T_InputHookClient.Message("Quit"), Count, 0), W.Destroy()
	T_Equal(Quits, 0), T_Equal(Second.Manager, 0)
}

Test_OlderManagerIsReplaced()
{
	local Pid := 0
	Client.Close(), Client.IsClosed := false, T_CloseManager(), Run('"' A_AhkPath '" "' T_InputHookClient.File '" 0.9.0', , , &Pid), Sleep(600), T_Equal(ProcessExist(Pid), Pid)
	Client.LastStart := 0, T_New(), T_Equal(ProcessExist(Pid), 0), T_Type("btw"), T_Equal(T_Until(() => T_After("by the way")), 1)
}

T_RunLow(Line)	;starts a program with lower rights than this one: the same relation as between an ordinary program and one which was run as administrator. Returns its process id
{
	local Token := 0, Low := 0, Sid := 0, Label := Buffer(16, 0), Info := Buffer(104, 0), Process := Buffer(24, 0), Command := Buffer(2000, 0), Pid := 0
	DllCall("advapi32\OpenProcessToken", "Ptr", DllCall("GetCurrentProcess", "Ptr"), "UInt", 0x8B, "Ptr*", &Token), DllCall("advapi32\DuplicateTokenEx", "Ptr", Token, "UInt", 0x2000000, "Ptr", 0, "Int", 2, "Int", 1, "Ptr*", &Low)
	DllCall("advapi32\ConvertStringSidToSidW", "Str", "S-1-16-4096", "Ptr*", &Sid), NumPut("Ptr", Sid, "UInt", 0x20, Label), DllCall("advapi32\SetTokenInformation", "Ptr", Low, "Int", 25, "Ptr", Label, "UInt", 16)	;25 = TokenIntegrityLevel
	StrPut(Line, Command), NumPut("UInt", 104, Info)
	if (DllCall("advapi32\CreateProcessAsUserW", "Ptr", Low, "Ptr", 0, "Ptr", Command, "Ptr", 0, "Ptr", 0, "Int", 0, "UInt", 0, "Ptr", 0, "Ptr", 0, "Ptr", Info, "Ptr", Process))
		Pid := NumGet(Process, 16, "UInt"), DllCall("CloseHandle", "Ptr", NumGet(Process, 0, "Ptr")), DllCall("CloseHandle", "Ptr", NumGet(Process, 8, "Ptr"))
	DllCall("LocalFree", "Ptr", Sid), DllCall("CloseHandle", "Ptr", Low), DllCall("CloseHandle", "Ptr", Token)
	return Pid
}

Test_ManagerWithLowerRights()	;it cannot send keys to the program, so the user has to know about it
{
	local Pid
	Client.Close(), Client.IsClosed := false, T_CloseManager(), T_SetProblem(""), Client.IsTold := false
	Pid := T_RunLow('"' A_AhkPath '" "' T_InputHookClient.File '"'), T_Equal(Pid > 0, 1), T_Equal(T_Until(() => DllCall("FindWindowW", "Ptr", 0, "Str", T_Title, "Ptr"), 4000), 1), Client.LastStart := A_TickCount
	T_Equal(Client.Connect(4000), 0), T_Equal(InStr(T_Problem, "same rights") > 0, 1, T_Problem), Client.Close(), Client.IsClosed := false, ProcessClose(Pid), ProcessWaitClose(Pid, 2), Client.IsTold := false
}

Test_ManagerWithHigherRights()	;the program cannot even ask it
{
	local Pid, h, Code := 0
	T_New(), Pid := T_RunLow('"' A_AhkPath '" "' A_ScriptDir '\client_process.ahk" "' T_Title '" rights'), h := DllCall("OpenProcess", "UInt", 0x101000, "Int", 0, "UInt", Pid, "Ptr")
	T_Equal(DllCall("WaitForSingleObject", "Ptr", h, "UInt", 8000), 0, "the message appeared"), DllCall("GetExitCodeProcess", "Ptr", h, "UInt*", &Code), DllCall("CloseHandle", "Ptr", h), T_Equal(Code, 42)
}

Test_ManagerCannotBeStarted()
{
	local File := T_InputHookClient.File, Time := T_InputHookClient.StartTime
	Client.Close(), Client.IsClosed := false, T_CloseManager(), T_InputHookClient.File := A_WinDir "\System32\nothing.ahk", T_InputHookClient.StartTime := 0, Client.Starts := 3, Client.DefineProp("Start", {Call: (*) => 0})
	Client.Connect(200), T_InputHookClient.File := File, T_InputHookClient.StartTime := Time, Client.DeleteProp("Start")
	T_Equal(InStr(T_Problem, "could not be started") > 0, 1), T_Equal(InStr(T_Problem, "nothing.ahk") > 0, 1)
}

Test_ManagerClosesItselfAfterTheLastProgram()
{
	local Pid
	Client.LastStart := 0, T_New(), DetectHiddenWindows(true), Pid := WinGetPID(Client.Manager), Client.Close(), T_Equal(ProcessWaitClose(Pid, 3), 0)
}
