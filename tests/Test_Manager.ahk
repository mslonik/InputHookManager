/*
	Purpose:	Unit tests of the manager. Keyboard, screen, time and connected programs are simulated, no key is really pressed.
	How to run:	RunAll.ps1, or: AutoHotkey64.exe /ErrorStdOut=utf-8 Test_Manager.ahk | more
	License:	MIT, see LICENSE.
*/
#Include Common.ahk
#Include ..\InputHookManager.ahk
global E := T_InputHookManager.Event
T_RunAll()

class T_FakeHook	;stands for InputHook
{
	__New(IsHolder) => (this.IsHolder := IsHolder, this.IsOn := false, this.Input := "", this.Count := 0, this.IsClosed := false, this.MinSendLevel := 1)
	Start() => this.IsOn := true
	Stop() => this.IsOn := false
}

class T_FakeManager extends T_InputHookManager	;the same logic, but the outside world is simulated
{
	__New()
	{
		this.Time := 1000, this.Screen := "", this.Sent := "", this.Late := "", this.LateKeys := [], this.Window1 := 1, this.Dead := Map(), this.Messages := [], this.IsQuit := false, this.Answers := Map(), this.Log := "", this.Keys := []
		super.__New(), this.StartHook(), this.Active := 1
	}
	NewHook(IsHolder) => T_FakeHook(IsHolder)
	StartHook() => (this.Hook := T_FakeHook(false), this.Hook.Start())
	Now() => this.Time
	Foreground() => this.Window1
	IsAlive(P) => !this.Dead.Has(P.Hwnd)
	IdleSystem() => 0
	IdleHook() => 0
	Quit() => this.IsQuit := true
	SetWatch(Time) => 0
	WaitForKey() => 0
	Tell(Text) => this.Messages.Push(Text)
	HideTold() => this.Messages := []
	PumpMessages()	;characters which were waiting in the queue of messages
	{
		local Text := this.Late, Keys := this.LateKeys, K
		this.Late := "", this.LateKeys := []
		loop parse, Text
			this.Press(A_LoopField)
		for K in Keys
			K()
	}
	Post(P, Kind, Seq := 0, Data := 0)
	{
		if (this.Dead.Has(P.Hwnd))
			return 0
		this.Log .= P.Hwnd ":" (Kind = E.Char ? "" : Kind = E.MenuChar ? "menu " : Kind = E.Forget ? "forget" : Kind = E.Welcome ? "welcome" : Kind = E.HookChanged ? "hook" : Kind = E.KeyDown ? "down " (Data & 0xFF) : "up " (Data & 0xFF)) (Kind = E.Char or Kind = E.MenuChar ? T_InputHookManager.Unpack(Data) : "") " "
		if (Kind = E.Char or Kind = E.MenuChar)
			this.Keys.Push([P.Hwnd, Seq, T_InputHookManager.Unpack(Data)])
		return 1
	}
	Type(Mode, Level, Text)
	{
		local M
		this.Sent .= "<" Mode Level ">" Text
		if (RegExMatch(Text, "i)^(\{Blind\})?\{BackSpace(?: (\d+))?\}$", &M))
			this.Screen := SubStr(this.Screen, 1, -(M[2] = "" ? 1 : M[2]))
		else
			this.Screen .= SubStr(Text, 1, 5) = "{Raw}" ? SubStr(Text, 6) : Text = "{Esc}" ? "" : Text
	}
	; - - - simulated user
	Press(Char)	;as Windows and InputHook do it: the character goes to the screen, unless it is held back
	{
		if (this.Holder)
			this.Holder.Input .= Char, this.OnHeldChar(this.Holder, Char)
		else
			this.Screen .= Char = Chr(27) ? "" : Char, this.OnChar(this.Hook, Char)
	}
	Back()
	{
		if (this.Holder)
			this.OnHeldKeyDown(this.Holder, 8, 14)
		else
			this.Screen := SubStr(this.Screen, 1, -1), this.Queue.Push({Kind: E.KeyDown, Data: 8, Held: false, IsKnown: false}), this.Pump()
	}
	Work()	;connected programs answer: Answers[Hwnd](Manager, Seq, Char) or nothing
	{
		local K
		while (this.Keys.Length)
		{
			K := this.Keys.RemoveAt(1)
			if (this.Answers.Has(K[1]))
				(this.Answers[K[1]])(this, K[1], K[2], K[3])
			else
				this.Answer(K[1], K[2])
		}
	}
	Write(Text)
	{
		loop parse, Text
			this.Press(A_LoopField), this.Work()
		return this.Screen
	}
}

T_Replacer(Pairs*)	;simple program: replaces a triggerstring at the end of the text
{
	local Text := ""
	return Answer
	Answer(M, Hwnd, Seq, Char)
	{
		local i := 1
		Text .= Char
		while (i < Pairs.Length)
		{
			if (SubStr(Text, -StrLen(Pairs[i])) == Pairs[i])
			{
				if (M.Command(Hwnd, "Begin|" Seq "|" StrLen(Pairs[i])) = 1)
					M.Command(Hwnd, "Write|Input|0|" Pairs[i + 1]), Text := SubStr(Text, 1, -StrLen(Pairs[i])) Pairs[i + 1], M.Command(Hwnd, "End")
				return
			}
			i += 2
		}
		M.Answer(Hwnd, Seq)
	}
}

T_Connected(Pairs*)
{
	local M := T_FakeManager()
	M.Command(7, "Hello|2|1|Hotstrings"), M.Answers[7] := T_Replacer(Pairs*), M.Log := ""
	return M
}

Test_NothingConnected()	;ordinary typing
{
	local M := T_FakeManager()
	T_Equal(M.Write("abc"), "abc"), T_Equal(M.Queue.Length, 0), T_Equal(M.Sent, "")
}

Test_CharactersArePackedAsNumbers()
{
	local c
	for c in ["a", "ą", "🙂", "´x", "`n", "|"]
		T_Equal(T_InputHookManager.Unpack(T_InputHookManager.Pack(c)), c)
	T_Equal(T_InputHookManager.Width(T_InputHookManager.Pack("🙂")), 1), T_Equal(T_InputHookManager.Width(T_InputHookManager.Pack("´x")), 2), T_Equal(T_InputHookManager.Width(27), 0), T_Equal(T_InputHookManager.Width(10), 1)
}

Test_OneQuestionAtATime()
{
	local M := T_Connected()
	M.Press("a"), M.Press("b"), T_Equal(M.Log, "7:a "), T_Equal(M.Screen, "ab", "the screen never waits")
	M.Answer(7, M.Asked.Seq), T_Equal(M.Log, "7:a 7:b "), M.Answer(7, M.Asked.Seq), T_Equal(M.Asked, "")
}

Test_Replacement()
{
	local M := T_Connected("btw", "by the way")
	T_Equal(M.Write("x btw y"), "x by the way y"), T_Equal(M.Holder, "", "keys are not held back any more"), T_Equal(M.Hook.IsOn, 1)
}

Test_KeysTypedDuringReplacementAreWrittenAfterIt()
{
	local M := T_Connected("btw", "by the way", "cat", "dog")
	M.Write("bt"), M.Press("w"), M.Command(7, "Begin|" M.Asked.Seq "|3"), T_Equal(M.Screen, "")
	M.Press(" "), M.Press("c"), T_Equal(M.Screen, "", "they are held back"), M.Command(7, "Write|Input|0|by the way")
	M.Press("a"), M.Command(7, "End"), T_Equal(M.Screen, "by the way "), M.Keys.RemoveAt(1), M.Work(), T_Equal(M.Screen, "by the way ca")
	M.Press("t"), M.Work(), T_Equal(M.Screen, "by the way dog", "a held key can complete the next triggerstring"), T_Equal(M.Holder, "")
}

Test_KeysTypedBeforeHoldingAreErasedAndWrittenAgain()	;they are on the screen already, some of them are not reported yet
{
	local M := T_Connected("btw", "by the way")
	M.Write("bt"), M.Press("w"), M.Press("1"), M.Late := "23", M.Work()
	T_Equal(M.Screen, "by the way123"), T_Equal(M.Log, "7:b 7:t 7:w 7:1 7:2 7:3 ")
}

Test_BackspaceDuringReplacement()
{
	local M := T_Connected("btw", "by the way")
	M.Write("bt"), M.Press("w"), M.Command(7, "Begin|" M.Asked.Seq "|3"), M.Press("1"), M.Back(), M.Back(), M.Command(7, "Write|Input|0|by the way"), M.Command(7, "End"), M.Keys.RemoveAt(1), M.Work()
	T_Equal(M.Screen, "by the wa")
}

Test_BackspaceBeforeHolding()	;"btw" and Backspace very quickly: "w" is not on the screen any more
{
	local M := T_Connected("btw", "by the way")
	M.Write("x bt"), M.Press("w"), M.Back(), M.Work(), T_Equal(M.Screen, "x by the wa")
}

Test_EscIsNotErased()
{
	local M := T_Connected("btw", "by the way")
	M.Write("bt"), M.Press("w"), M.Press(Chr(27)), M.Work(), T_Equal(M.Screen, "by the way"), T_Equal(InStr(M.Sent, "{Esc}") > 0, 1)
}

Test_LateReplacement()	;the program was busy, the next characters are already on the screen and in its queue
{
	local M := T_Connected("btw", "by the way")
	M.Write("x "), M.Press("b"), M.Time += 150, M.Watch(), M.Press("t"), M.Press("w"), M.Press(" "), M.Press("y"), T_Equal(M.Screen, "x btw y"), T_Equal(M.Log, "7:x 7:  7:b 7:t 7:w 7:  7:y ", "nobody waits")
	M.Work(), T_Equal(M.Screen, "x by the way y"), T_Equal(M.Log, "7:x 7:  7:b 7:t 7:w 7:  7:y ", "nothing is asked twice"), T_Equal(M.Programs[1].Pending.Length, 0), T_Equal(M.Holder, ""), T_Equal(M.Write(" btw"), "x by the way y by the way")
}

Test_LateReplacements()	;two of them, Backspace, and a key pressed during the replacement
{
	local M := T_Connected("btw", "by the way", "cat", "dog"), A := M.Answers[7]
	M.Press("b"), M.Time += 150, M.Watch(), M.Press("t"), M.Press("w"), M.Press(" "), M.Press("c"), M.Press("a"), M.Press("x"), M.Back(), M.Press("t"), M.Press("!"), M.Work()
	T_Equal(M.Screen, "by the way cat!", "Backspace is written again, too"), T_Equal(M.Programs[1].Pending.Length, 0), T_Equal(M.Holder, "")
}

Test_LateReplacementAfterMouseClick()	;position of the cursor is not known
{
	local M := T_Connected("btw", "by the way")
	M.Press("b"), M.Time += 150, M.Watch(), M.Press("t"), M.Press("w"), M.OnMouse(), M.Press("y"), M.Work(), T_Equal(M.Screen, "btwy"), T_Equal(M.Owner, ""), T_Equal(M.Holder, "")
}

Test_VeryLateBeginIsRefused()
{
	local M := T_Connected(), Seq
	M.Press("a"), Seq := M.Asked.Seq, M.Time += 6000, M.Watch(), M.Press("b"), T_Equal(M.Command(7, "Begin|" Seq "|1"), 2), T_Equal(M.Screen, "ab"), T_Equal(M.Holder, "")
}

Test_LateMenu()	;also the choice was typed ahead
{
	local M := T_Connected(), Seq
	M.Press("m"), Seq := M.Asked.Seq, M.Time += 150, M.Watch(), M.Press("2"), M.Press(" "), M.Press("c"), T_Equal(M.Screen, "m2 c"), T_Equal(M.Command(7, "Begin|" Seq "|1"), 1), T_Equal(M.Screen, ""), M.Log := "", M.Command(7, "Menu")
	M.Answer(7, Seq + 1), M.Answer(7, Seq + 2), M.Answer(7, Seq + 3), T_Equal(M.Log, "7:menu 2 ", "the client ignores ordinary characters when its menu is displayed"), M.Command(7, "Begin|" M.Asked.Seq "|0"), M.Command(7, "Write|Input|0|second"), M.Command(7, "End"), M.Keys := [M.Keys.Pop()], M.Work()
	T_Equal(M.Screen, "second c"), T_Equal(M.Log, "7:menu 2 7:  7:c "), T_Equal(M.Holder, "")
}

Test_MouseClickCancelsReplacement()
{
	local M := T_Connected("btw", "by the way")
	M.Write("bt"), M.Press("w"), M.OnMouse(), M.Work(), T_Equal(M.Screen, "btw"), T_Equal(M.Owner, ""), T_Equal(M.Holder, ""), T_Equal(InStr(M.Log, "7:forget") > 0, 1)
}

Test_TextIsForgottenInAnotherWindow()
{
	local M := T_Connected()
	M.Write("a"), M.Window1 := 2, M.Write("b"), T_Equal(M.Log, "7:a 7:forget 7:b ")
}

Test_KeysKeepTheirOrder()
{
	local M := T_Connected()
	M.Press("a"), M.Queue.Push({Kind: E.KeyDown, Data: 0x25, Held: false, IsKnown: false}), M.Pump(), M.Press("b"), T_Equal(M.Log, "7:a "), M.Work(), T_Equal(M.Log, "7:a 7:down 37 7:b ")
}

Test_NoAnswerIn100ms()
{
	local M := T_Connected()
	M.Press("a"), M.Press("b"), M.Time += 90, M.Watch(), T_Equal(M.Log, "7:a "), M.Time += 20, M.Watch(), T_Equal(M.Log, "7:a 7:b ", "the next key does not wait any longer"), M.Press("c"), T_Equal(M.Log, "7:a 7:b 7:c ")
	M.Work(), M.Press("d"), M.Press("e"), T_Equal(M.Log, "7:a 7:b 7:c 7:d ", "after the answers one question at a time again")
}

Test_SilentProgramIsNotAskedAnyMore()
{
	local M := T_Connected(), Seq
	M.Press("a"), Seq := M.Asked.Seq, M.Time += 4900, M.Watch(), M.Press("b"), T_Equal(M.Programs[1].IsSilent, 0), T_Equal(M.Messages.Length, 0, "a short break is not a problem")
	M.Time += 200, M.Watch(), T_Equal(M.Programs[1].IsSilent, 1), T_Equal(M.Messages.Length, 1), M.Log := "", M.Press("c"), T_Equal(M.Log, ""), T_Equal(M.Asked, ""), M.Watch(), T_Equal(M.Messages.Length, 1, "only once")
	M.Answer(7, Seq), T_Equal(M.Programs[1].IsSilent, 0), T_Equal(M.Messages.Length, 0, "the message disappears"), T_Equal(M.Log, "7:forget "), M.Press("d"), T_Equal(M.Log, "7:forget 7:d ")
}

Test_ProgramWhichWritesALongTextIsNotSilent()
{
	local M := T_Connected()
	M.Press("a"), M.Time += 150, M.Watch(), M.Press("b"), M.Command(7, "Begin|" M.Programs[1].Pending[1].Seq "|1")
	loop 10
		M.Time += 1000, M.Command(7, "Write|Input|0|x"), M.Watch()
	T_Equal(M.Programs[1].IsSilent, 0), T_Equal(M.Messages.Length, 0)
}

Test_ProgramClosedDuringReplacement()	;held keys must not be lost
{
	local M := T_Connected()
	M.Press("a"), M.Command(7, "Begin|" M.Asked.Seq "|1"), M.Press("x"), M.Press("y"), T_Equal(M.Screen, ""), M.Dead[7] := 1, M.Watch()
	T_Equal(M.Screen, "xy"), T_Equal(M.Holder, ""), T_Equal(M.Programs.Length, 0), T_Equal(M.Write("z"), "xyz")
}

Test_ProgramStoppedDuringReplacement()	;it is running, but does nothing
{
	local M := T_Connected()
	M.Press("a"), M.Command(7, "Begin|" M.Asked.Seq "|1"), M.Press("x"), M.Time += 2900, M.Watch(), T_Equal(M.Screen, ""), M.Time += 200, M.Watch(), T_Equal(M.Screen, "x"), M.Work(), T_Equal(M.Holder, "")
	T_Equal(M.Command(7, "Begin|0|0"), 1), M.Time += 2900, M.Command(7, "Write|Input|0|1"), M.Time += 2900, M.Watch(), T_Equal(M.Owner != "", 1, "each order prolongs the time")
}

Test_ProgramClosedBeforeAnswer()
{
	local M := T_Connected()
	M.Press("a"), M.Press("b"), M.Dead[7] := 1, M.Watch(), T_Equal(M.Asked, ""), T_Equal(M.Queue.Length, 0), T_Equal(M.Write("c"), "abc")
}

Test_Menu()
{
	local M := T_Connected()
	M.Press("a"), M.Command(7, "Begin|" M.Asked.Seq "|1"), M.Press("9"), M.Command(7, "Menu"), T_Equal(M.Log, "7:a 7:menu 9 ", "typed before the menu was displayed")
	M.Press("2"), M.Press("x"), T_Equal(M.Log, "7:a 7:menu 9 ", "one at a time"), M.Answer(7, M.Asked.Seq), T_Equal(M.Log, "7:a 7:menu 9 7:menu 2 "), T_Equal(M.Screen, "")
	M.Command(7, "Begin|" M.Asked.Seq "|0"), M.Press("y"), M.Command(7, "Write|Input|0|second"), M.Command(7, "End"), M.Keys.RemoveAt(1), M.Keys.RemoveAt(1), M.Keys.RemoveAt(1), M.Work(), T_Equal(M.Screen, "secondxy", "keys typed after the choice are an ordinary text"), T_Equal(M.Holder, ""), T_Equal(M.Log, "7:a 7:menu 9 7:menu 2 7:x 7:y ")
}

Test_MenuChosenWithMouse()
{
	local M := T_Connected()
	M.Press("a"), M.Command(7, "Begin|" M.Asked.Seq "|1"), M.Command(7, "Menu")
	loop 60
		M.Time += 1000, M.Command(7, "Keep"), M.Watch()
	T_Equal(M.IsMenu, 1, "the user may think as long as necessary")
	M.OnMouse(), T_Equal(M.Log, "7:a 7:forget "), T_Equal(M.Command(7, "Begin|0|0"), 1), M.Command(7, "Write|Input|0|first"), M.Command(7, "End"), T_Equal(M.Write("x"), "firstx")
}

Test_MenuHasToBeConfirmed()	;no state may block keys without a limit
{
	local M := T_Connected()
	M.Command(7, "Begin|0|0"), M.Command(7, "Menu"), M.Time += 2900, M.Watch(), T_Equal(M.IsMenu, 1), M.Press("x"), M.Time += 200, M.Watch(), T_Equal(M.Owner, ""), T_Equal(M.IsMenu, 0), M.Work(), T_Equal(M.Holder, ""), T_Equal(M.Write("a"), "a")
}

Test_KeyForAMenuMayWaitLonger()	;the program is just playing a sound; keys are held back, so nothing can be too late
{
	local M := T_Connected(), Seq
	M.Press("a"), M.Press("2"), M.Command(7, "Begin|" M.Asked.Seq "|1"), M.Command(7, "Menu"), M.Press(" "), Seq := M.Asked.Seq, M.Time += 400, M.Watch(), M.Watch()
	T_Equal(M.Asked.Seq, Seq, "the next key still waits"), T_Equal(M.Command(7, "Begin|" Seq "|0"), 1), M.Command(7, "Write|Input|0|second"), M.Command(7, "End"), M.Keys := [M.Keys.Pop()], M.Work()
	T_Equal(M.Screen, "second "), T_Equal(M.Holder, "")
}

Test_BeginOfTheProgramWhichIsWriting()	;also with an old question
{
	local M := T_Connected()
	M.Command(7, "Begin|0|0"), T_Equal(M.Command(7, "Begin|999|0"), 1), M.Command(7, "Menu"), T_Equal(M.Command(7, "Begin|999|0"), 1), T_Equal(M.IsMenu, 0), M.Command(7, "End"), T_Equal(M.Holder, "")
}

Test_OrdersWithoutAQuestion()	;undo: the program begins on its own
{
	local M := T_Connected()
	M.Write("by the way"), T_Equal(M.Command(7, "Begin|0|10"), 1), M.Press("x"), M.Command(7, "Write|Input|0|btw"), M.Command(7, "End"), M.Work(), T_Equal(M.Screen, "btwx")
	M.Command(7, "Write|Raw|1|a|b|c"), T_Equal(SubStr(M.Sent, -11), "<Raw1>a|b|c", "a text may contain |")
}

Test_TwoProgramsAreAskedInFixedOrder()
{
	local M := T_FakeManager()
	M.Command(7, "Hello|2|1|Hotstrings"), M.Command(5, "Hello|1|1|ShiftFunctions"), M.Log := "", M.Press("a"), T_Equal(M.Log, "5:a "), M.Answer(5, M.Asked.Seq), T_Equal(M.Log, "5:a 7:a ")
	T_Equal(M.Command(5, "Begin|0|0"), 1), T_Equal(M.Command(7, "Write|Input|0|x"), 0, "only one program can write"), M.Command(5, "End"), T_Equal(M.Command(7, "Write|Input|0|x"), 1)
}

Test_SilentProgramDoesNotStopTheOtherOne()
{
	local M := T_FakeManager()
	M.Command(5, "Hello|1|1|First"), M.Command(7, "Hello|2|1|Second"), M.Log := "", M.Press("a"), M.Time += 150, M.Watch(), T_Equal(M.Log, "5:a 7:a ")
}

Test_ConnectionAndEnd()
{
	local M := T_FakeManager()
	T_Equal(M.Command(7, "Write|Input|0|x"), 2, "unknown program"), M.Command(7, "Hello|2|2|Hotstrings"), T_Equal(M.Log, "7:welcome "), T_Equal(M.Hook.MinSendLevel, 2), M.Command(7, "Level|0"), T_Equal(M.Level, 1, "own texts must not be read")
	M.Command(7, "Hello|2|1|Hotstrings"), T_Equal(M.Programs.Length, 1, "the same window again")
	M.Time += 60000, M.Watch(), T_Equal(M.IsQuit, 0), M.Command(7, "Bye"), M.Time += 4000, M.Watch(), T_Equal(M.IsQuit, 0), M.Time += 1500, M.Watch(), T_Equal(M.IsQuit, 1)
}

Test_NobodyConnected()
{
	local M := T_FakeManager()
	M.Time += 14000, M.Watch(), T_Equal(M.IsQuit, 0), M.Time += 2000, M.Watch(), T_Equal(M.IsQuit, 1)
}

Test_VersionsAreTheSame()
{
	local Client := FileRead(A_ScriptDir "\..\InputHookClient.ahk", "UTF-8"), M
	RegExMatch(Client, 'static Version := "([\d.]+)"', &M), T_Equal(M[1], T_InputHookManager.Version), T_Equal(InStr(Client, "InputHookClient " M[1]) > 0, 1)
	T_Equal(InStr(FileRead(A_ScriptDir "\..\InputHookManager.ahk", "UTF-8"), "InputHookManager " M[1]) > 0, 1), T_Equal(T_InputHookManager.Number("1.2.3"), 1002003)
}
